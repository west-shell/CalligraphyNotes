import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../models.dart';
import '../page_renderer.dart';
import '../practice_controller.dart';
import '../settings_store.dart';
import 'dialogs.dart';

/// 练习页：模式切换 + 工具条 + 书写画布 + 翻页
class PracticeScreen extends StatefulWidget {
  final String text;
  final bool single;

  const PracticeScreen({
    super.key,
    required this.text,
    required this.single,
  });

  @override
  State<PracticeScreen> createState() => _PracticeScreenState();
}

class _PracticeScreenState extends State<PracticeScreen> {
  late final PracticePageController controller;
  PracticeMode mode = PracticeMode.trace;
  bool fullscreen = false;

  double zoomScale = 1;
  Offset zoomOffset = Offset.zero;

  // 手势状态：单指书写，双指缩放/平移
  final Map<int, Offset> _pointers = <int, Offset>{};
  final Map<int, double> _pressures = <int, double>{};
  bool _isZooming = false;
  Set<int> _baselineIds = <int>{};
  double _baselineSpan = 0;
  Offset _baselineCentroid = Offset.zero;

  @override
  void initState() {
    super.initState();
    controller = PracticePageController(
      widget.text,
      single: widget.single,
      initialColumns: widget.single ? 1 : settings.columns,
      initialRows: widget.single ? 1 : settings.rows,
    );
    controller.speedWidth = settings.speedWidth;
    controller.pressureWidth = settings.pressureWidth;
    SystemChrome.setEnabledSystemUIMode(SystemUiMode.edgeToEdge);
  }

  @override
  void dispose() {
    SystemChrome.setEnabledSystemUIMode(SystemUiMode.edgeToEdge);
    controller.dispose();
    super.dispose();
  }

  void _toggleFullscreen(bool value) {
    setState(() => fullscreen = value);
    SystemChrome.setEnabledSystemUIMode(
        value ? SystemUiMode.immersiveSticky : SystemUiMode.edgeToEdge);
  }

  Offset _toPage(Offset screen, Size size) {
    final double cx = size.width / 2;
    final double cy = size.height / 2;
    return Offset(
      cx + (screen.dx - cx - zoomOffset.dx) / zoomScale,
      cy + (screen.dy - cy - zoomOffset.dy) / zoomScale,
    );
  }

  Offset _clampOffset(Offset offset, Size size) {
    final double halfW = size.width / 2 * (zoomScale - 1);
    final double halfH = size.height / 2 * (zoomScale - 1);
    double dx = offset.dx;
    double dy = offset.dy;
    if (halfW <= 0) {
      dx = 0;
    } else {
      dx = dx.clamp(-halfW, halfW);
    }
    if (halfH <= 0) {
      dy = 0;
    } else {
      dy = dy.clamp(-halfH, halfH);
    }
    return Offset(dx, dy);
  }

  Offset _centroid() {
    double x = 0;
    double y = 0;
    for (final Offset p in _pointers.values) {
      x += p.dx;
      y += p.dy;
    }
    return Offset(x / _pointers.length, y / _pointers.length);
  }

  double _span(Offset centroid) {
    double sum = 0;
    for (final Offset p in _pointers.values) {
      sum += math.sqrt(
          (p.dx - centroid.dx) * (p.dx - centroid.dx) +
              (p.dy - centroid.dy) * (p.dy - centroid.dy));
    }
    return sum / _pointers.length;
  }

  void _onPointerDown(PointerDownEvent event, Size size) {
    _pointers[event.pointer] = event.localPosition;
    _pressures[event.pointer] = event.pressure;
    if (_pointers.length == 1 && !_isZooming) {
      controller.beginStroke(_toPage(event.localPosition, size),
          pressure: event.pressure);
    } else if (_pointers.length >= 2) {
      if (!_isZooming) {
        _isZooming = true;
        controller.cancelStroke();
      }
      _baselineIds = _pointers.keys.toSet();
      _baselineSpan = _span(_centroid());
      _baselineCentroid = _centroid();
    }
  }

  void _onPointerMove(PointerMoveEvent event, Size size) {
    if (!_pointers.containsKey(event.pointer)) {
      return;
    }
    _pointers[event.pointer] = event.localPosition;
    _pressures[event.pointer] = event.pressure;
    if (_pointers.length >= 2) {
      if (!_isZooming) {
        _isZooming = true;
        controller.cancelStroke();
      }
      final Set<int> ids = _pointers.keys.toSet();
      final Offset centroid = _centroid();
      final double span = _span(centroid);
      if (_baselineIds.length != ids.length ||
          !_baselineIds.containsAll(ids) ||
          _baselineSpan <= 0) {
        _baselineIds = ids;
        _baselineSpan = span;
        _baselineCentroid = centroid;
      } else {
        final double spanRatio =
            _baselineSpan > 0 ? span / _baselineSpan : 1;
        setState(() {
          zoomScale = (zoomScale * spanRatio).clamp(0.5, 4.0);
          zoomOffset =
              _clampOffset(zoomOffset + centroid - _baselineCentroid, size);
        });
        _baselineIds = ids;
        _baselineSpan = span;
        _baselineCentroid = centroid;
      }
    } else if (!_isZooming) {
      controller.extendStroke(_toPage(event.localPosition, size),
          pressure: event.pressure);
    }
  }

  void _onPointerUp(int pointerId) {
    _pointers.remove(pointerId);
    _pressures.remove(pointerId);
    if (_pointers.isEmpty) {
      if (!_isZooming) {
        controller.endStroke();
      }
      _isZooming = false;
    } else if (_pointers.length == 1 && _isZooming) {
      // 剩一指时不恢复书写，等待全部抬起
      _baselineIds = _pointers.keys.toSet();
      _baselineSpan = _span(_centroid());
      _baselineCentroid = _centroid();
    }
  }

  Future<void> _pickFont() async {
    final String original = settings.fontId;
    final String? id = await showFontPickerDialog(
      context,
      settings.fontId,
      onPreview: (String value) => settings.setFontId(value),
    );
    if (id == null) {
      settings.setFontId(original);
    }
  }

  Future<void> _pickInk() async {
    final int original = settings.inkColor;
    final int? color = await showInkColorPickerDialog(
      context,
      settings.inkColor,
      onPreview: (int value) => settings.setInkColor(value),
    );
    if (color == null) {
      settings.setInkColor(original);
    }
  }

  Future<void> _pickPaper() async {
    final int original = settings.paperColor;
    final int? color = await showPaperPickerDialog(
      context,
      settings.paperColor,
      onPreview: (int value) => settings.setPaperColor(value),
    );
    if (color == null) {
      settings.setPaperColor(original);
    }
  }

  Future<void> _pickBrush() async {
    final BrushResult original = BrushResult(
        settings.strokeColor,
        settings.strokeWidthScale,
        settings.speedWidth,
        settings.pressureWidth);
    void apply(BrushResult r) {
      settings.setStrokeColor(r.color);
      settings.setStrokeWidthScale(r.widthScale);
      settings.setSpeedWidth(r.speedWidth);
      settings.setPressureWidth(r.pressureWidth);
      controller.speedWidth = r.speedWidth;
      controller.pressureWidth = r.pressureWidth;
    }
    final BrushResult? result = await showBrushSettingsDialog(
        context,
        settings.strokeColor,
        settings.strokeWidthScale,
        settings.speedWidth,
        settings.pressureWidth,
        onPreview: apply);
    if (result == null) {
      apply(original);
    }
  }

  Future<void> _pickLayout() async {
    final LayoutResult original = LayoutResult(settings.gridStyle,
        controller.columns, controller.rows, settings.gridColor);
    void apply(LayoutResult r) {
      settings.setGridStyle(r.gridStyle);
      settings.setGridColor(r.gridColor);
      settings.setLayout(r.columns, r.rows);
      controller.updateLayout(r.columns, r.rows);
    }
    final LayoutResult? result = await showLayoutSettingsDialog(
        context,
        widget.single,
        settings.gridStyle,
        controller.columns,
        controller.rows,
        settings.gridColor,
        onPreview: apply);
    if (result == null) {
      apply(original);
    }
  }

  Future<void> _pickCopyLayout() async {
    final CopyLayout original = settings.copyLayout;
    final CopyLayout? layout = await showCopyLayoutDialog(
      context,
      settings.copyLayout,
      onPreview: (CopyLayout value) => settings.setCopyLayout(value),
    );
    if (layout == null) {
      settings.setCopyLayout(original);
    }
  }

  @override
  Widget build(BuildContext context) {
    return AnimatedBuilder(
      animation: Listenable.merge(<Listenable>[settings, controller]),
      builder: (BuildContext context, Widget? child) {
        final bool copyInterleaved =
            settings.copyLayout == CopyLayout.interleaved;
        controller.interleaved =
            mode == PracticeMode.copy && copyInterleaved;
        return Scaffold(
          appBar: fullscreen
              ? null
              : AppBar(
                  title: Text(widget.single ? '单字练习' : '整篇练习'),
                  actions: <Widget>[
                    IconButton(
                      icon: const Icon(Icons.undo),
                      tooltip: '撤销',
                      onPressed: controller.undo,
                    ),
                    IconButton(
                      icon: const Icon(Icons.clear),
                      tooltip: '清空本页',
                      onPressed: controller.clearPage,
                    ),
                    IconButton(
                      icon: const Icon(Icons.fullscreen),
                      tooltip: '全屏',
                      onPressed: () => _toggleFullscreen(true),
                    ),
                  ],
                ),
          body: Column(
            children: <Widget>[
              if (!fullscreen) ...<Widget>[
                SingleChildScrollView(
                  scrollDirection: Axis.horizontal,
                  padding:
                      const EdgeInsets.symmetric(horizontal: 12, vertical: 2),
                  child: Row(
                    children: <Widget>[
                      for (final PracticeMode item in PracticeMode.values)
                        Padding(
                          padding: const EdgeInsets.only(right: 8),
                          child: ChoiceChip(
                            label: Text(item == PracticeMode.copy &&
                                    !widget.single
                                ? '临摹·${settings.copyLayout.label.replaceAll('临摹', '')}'
                                : item.label),
                            selected: mode == item,
                            onSelected: (_) =>
                                setState(() => mode = item),
                          ),
                        ),
                      if (mode == PracticeMode.copy && !widget.single)
                        SizedBox(
                          height: 30,
                          width: 30,
                          child: IconButton(
                            padding: EdgeInsets.zero,
                            iconSize: 18,
                            icon: const Icon(Icons.tune),
                            tooltip: '临摹方式',
                            onPressed: _pickCopyLayout,
                          ),
                        ),
                    ],
                  ),
                ),
                Row(
                  children: <Widget>[
                    IconButton(
                      icon: const Icon(Icons.font_download),
                      tooltip: '字体',
                      onPressed: _pickFont,
                    ),
                    IconButton(
                      icon: const Icon(Icons.format_color_text),
                      tooltip: '字色',
                      onPressed: _pickInk,
                    ),
                    IconButton(
                      icon: const Icon(Icons.brush),
                      tooltip: '笔迹',
                      onPressed: _pickBrush,
                    ),
                    IconButton(
                      icon: const Icon(Icons.palette),
                      tooltip: '纸色',
                      onPressed: _pickPaper,
                    ),
                    IconButton(
                      icon: const Icon(Icons.grid_view),
                      tooltip: '排版',
                      onPressed: _pickLayout,
                    ),
                    IconButton(
                      icon: const Icon(Icons.filter_center_focus),
                      tooltip: '重置缩放',
                      onPressed: zoomScale != 1 || zoomOffset != Offset.zero
                          ? () => setState(() {
                                zoomScale = 1;
                                zoomOffset = Offset.zero;
                              })
                          : null,
                    ),
                  ],
                ),
              ],
              Expanded(
                child: LayoutBuilder(
                  builder:
                      (BuildContext context, BoxConstraints constraints) {
                    final Size size = constraints.biggest;
                    controller.updateCellSize(size);
                    return RepaintBoundary(
                      child: Listener(
                        onPointerDown: (PointerDownEvent event) =>
                            _onPointerDown(event, size),
                        onPointerMove: (PointerMoveEvent event) =>
                            _onPointerMove(event, size),
                        onPointerUp: (PointerUpEvent event) =>
                            _onPointerUp(event.pointer),
                        onPointerCancel: (PointerCancelEvent event) =>
                            _onPointerUp(event.pointer),
                        child: ClipRect(
                          child: CustomPaint(
                            isComplex: true,
                            willChange: true,
                            size: size,
                            painter: PracticePainter(
                              chars: controller.pageChars,
                              columns: controller.columns,
                              rows: controller.rows,
                              mode: mode,
                              gridStyle: settings.gridStyle,
                              fontId: settings.fontId,
                              inkColor: settings.inkColor,
                              paperColor: settings.paperColor,
                              inverted: settings.inverted,
                              gridColor: settings.gridColor,
                              copyInterleaved: copyInterleaved,
                              strokeColor: settings.strokeColor,
                              strokeWidthScale: settings.strokeWidthScale,
                              strokes: controller.pageStrokes,
                              currentStroke: controller.currentStroke,
                              zoomScale: zoomScale,
                              zoomOffset: zoomOffset,
                            ),
                          ),
                        ),
                      ),
                    );
                  },
                ),
              ),
              if (!fullscreen && controller.totalPages > 1)
                Padding(
                  padding: const EdgeInsets.symmetric(vertical: 2),
                  child: Row(
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: <Widget>[
                      IconButton(
                        icon: const Icon(Icons.keyboard_arrow_left),
                        onPressed: controller.currentPage > 0
                            ? controller.previousPage
                            : null,
                      ),
                      Padding(
                        padding: const EdgeInsets.symmetric(horizontal: 4),
                        child: Text(widget.single
                            ? '第 ${controller.currentPage + 1}/${controller.totalPages} 字'
                            : '第 ${controller.currentPage + 1}/${controller.totalPages} 页'),
                      ),
                      IconButton(
                        icon: const Icon(Icons.keyboard_arrow_right),
                        onPressed: controller.currentPage <
                                controller.totalPages - 1
                            ? controller.nextPage
                            : null,
                      ),
                    ],
                  ),
                ),
            ],
          ),
          floatingActionButton: fullscreen
              ? Padding(
                  padding: const EdgeInsets.all(12),
                  child: FloatingActionButton(
                    mini: true,
                    onPressed: () => _toggleFullscreen(false),
                    child: const Icon(Icons.fullscreen_exit),
                  ),
                )
              : null,
          floatingActionButtonLocation:
              FloatingActionButtonLocation.endTop,
        );
      },
    );
  }
}
