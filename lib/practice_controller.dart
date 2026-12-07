import 'dart:math' as math;

import 'package:flutter/material.dart';

import 'page_renderer.dart';

/// 练习页控制器：笔迹模型、翻页、撤销，对齐 Kotlin 版 PracticePageController
class PracticePageController extends ChangeNotifier {
  static const int defaultColumns = 10;
  static const int defaultRows = 16;

  final String text;

  int columns;
  int rows;

  final List<String> chars;

  bool _interleaved = false;

  Size cellSize = Size.zero;

  int _currentPage = 0;
  Stroke? _currentStroke;

  final Map<int, List<Stroke>> strokes = <int, List<Stroke>>{};

  // 双模式笔迹缓存：切换单字/整篇时各自保留（对齐 Kotlin setSingle）
  Map<int, List<Stroke>> _pageModeStrokes = <int, List<Stroke>>{};
  int _pageModePage = 0;
  Map<int, List<Stroke>> _singleModeStrokes = <int, List<Stroke>>{};
  int _singleModePage = 0;

  bool _single;

  bool speedWidth = true;
  bool pressureWidth = false;

  Offset? _lastPos;
  int _lastTime = 0;
  double _strokeBase = 0;

  PracticePageController(this.text,
      {required bool single,
      int? initialColumns,
      int? initialRows})
      : _single = single,
        columns = initialColumns ?? (single ? 1 : defaultColumns),
        rows = initialRows ?? (single ? 1 : defaultRows),
        chars = text
            .split('')
            .where((String c) => c.trim().isNotEmpty)
            .toList(growable: false);

  int get currentPage => _currentPage;

  Stroke? get currentStroke => _currentStroke;

  bool get single => _single;

  /// 整篇模式笔迹与页码（当前为整篇时即活动组）
  Map<int, List<Stroke>> get pageModeStrokes =>
      _single ? _pageModeStrokes : strokes;

  int get pageModePage => _single ? _pageModePage : _currentPage;

  /// 单字模式笔迹与页码（当前为单字时即活动组）
  Map<int, List<Stroke>> get singleModeStrokes =>
      _single ? strokes : _singleModeStrokes;

  int get singleModePage => _single ? _currentPage : _singleModePage;

  bool get interleaved => _interleaved;

  set interleaved(bool value) {
    if (_interleaved == value) {
      return;
    }
    _interleaved = value;
    if (_currentPage > totalPages - 1) {
      _currentPage = totalPages - 1;
    }
    _currentStroke = null;
    _lastPos = null;
    notifyListeners();
  }

  int get totalPages {
    int total;
    if (single) {
      total = chars.length;
    } else {
      total = (chars.length + _charsPerPage() - 1) ~/ _charsPerPage();
    }
    return total < 1 ? 1 : total;
  }

  /// 单字/整篇原地切换：当前组笔迹与页码存入缓存，恢复目标组，
  /// 两组笔迹互不影响（画布尺寸相同，坐标通用，无需缩放）
  void setSingle(bool value, {int? columns, int? rows}) {
    if (_single == value) {
      return;
    }
    if (value) {
      _pageModeStrokes = Map<int, List<Stroke>>.of(strokes);
      _pageModePage = _currentPage;
    } else {
      _singleModeStrokes = Map<int, List<Stroke>>.of(strokes);
      _singleModePage = _currentPage;
    }
    _single = value;
    this.columns = value ? 1 : (columns ?? defaultColumns);
    this.rows = value ? 1 : (rows ?? defaultRows);
    strokes.clear();
    final Map<int, List<Stroke>> restored =
        value ? _singleModeStrokes : _pageModeStrokes;
    restored.forEach((int pageNumber, List<Stroke> list) {
      if (list.isNotEmpty) {
        strokes[pageNumber] = list;
      }
    });
    _currentPage = (value ? _singleModePage : _pageModePage)
        .clamp(0, totalPages - 1);
    _currentStroke = null;
    _lastPos = null;
    notifyListeners();
  }

  double _cellDim() {
    final double w = cellSize.width;
    final double h = cellSize.height;
    final double dim = math.min(w / columns, h / rows);
    return dim < 1 ? 1 : dim;
  }

  int _charsPerPage() {
    if (single) {
      return 1;
    }
    if (interleaved) {
      return columns * ((rows + 1) ~/ 2);
    }
    return columns * rows;
  }

  /// 压感因子：轻触 0.45 至全按 1.0；未开启压感恒为 1
  double _pressureFactor(double pressure) {
    if (pressureWidth) {
      final double p = pressure.clamp(0.0, 1.0);
      return 0.45 + 0.55 * p;
    }
    return 1;
  }

  void beginStroke(Offset pos, {double pressure = 1}) {
    double base = _cellDim() * 0.045;
    if (base < 2) {
      base = 2;
    }
    _strokeBase = base;
    // 轻入笔：起笔约 40% 基准粗细，随后向目标粗细渐变
    _currentStroke = Stroke(
      <Offset>[pos],
      <double>[base * 0.4 * _pressureFactor(pressure)],
    );
    _lastPos = pos;
    _lastTime = _now();
    notifyListeners();
  }

  void extendStroke(Offset pos, {double pressure = 1}) {
    final Stroke? stroke = _currentStroke;
    if (stroke == null) {
      return;
    }
    final Offset? last = _lastPos;
    if (last == null) {
      return;
    }
    final double dx = pos.dx - last.dx;
    final double dy = pos.dy - last.dy;
    final double dist = math.sqrt(dx * dx + dy * dy);
    if (dist < 1.5) {
      return;
    }
    final int now = _now();
    final int dtMs = now - _lastTime;
    final double dt = dtMs < 1 ? 1 : dtMs.toDouble();
    final double speed = dist / dt * 1000;
    // 目标粗细由速度与压感共同决定，逐点平滑逼近
    double speedRatio = 1;
    if (speedWidth) {
      speedRatio = (1.05 - 0.72 * speed / 2200).clamp(0.33, 1.0);
    }
    final double target =
        _strokeBase * speedRatio * _pressureFactor(pressure);
    final double prev = stroke.widths.last;
    double width = prev + (target - prev) * 0.35;
    if (width < 1.5) {
      width = 1.5;
    }
    _currentStroke = Stroke(
      <Offset>[...stroke.points, pos],
      <double>[...stroke.widths, width],
    );
    _lastPos = pos;
    _lastTime = now;
    notifyListeners();
  }

  void endStroke() {
    final Stroke? stroke = _currentStroke;
    if (stroke != null && stroke.points.isNotEmpty) {
      final List<Stroke> existing = strokes[_currentPage] ?? <Stroke>[];
      strokes[_currentPage] = <Stroke>[...existing, stroke];
    }
    _currentStroke = null;
    _lastPos = null;
    notifyListeners();
  }

  void undo() {
    final List<Stroke>? existing = strokes[_currentPage];
    if (existing != null && existing.isNotEmpty) {
      if (existing.length == 1) {
        strokes.remove(_currentPage);
      } else {
        strokes[_currentPage] =
            existing.sublist(0, existing.length - 1);
      }
      notifyListeners();
    }
  }

  void clearPage() {
    strokes.remove(_currentPage);
    _currentStroke = null;
    _lastPos = null;
    notifyListeners();
  }

  void previousPage() {
    if (_currentPage > 0) {
      _currentPage -= 1;
      _currentStroke = null;
      _lastPos = null;
      notifyListeners();
    }
  }

  void nextPage() {
    if (_currentPage < totalPages - 1) {
      _currentPage += 1;
      _currentStroke = null;
      _lastPos = null;
      notifyListeners();
    }
  }

  void updateCellSize(Size size) {
    if (size.width > 0 && size.height > 0) {
      cellSize = size;
    }
  }

  void updateLayout(int newColumns, int newRows) {
    if (single) {
      return;
    }
    columns = newColumns.clamp(1, 20);
    rows = newRows.clamp(2, 30);
    if (_currentPage > totalPages - 1) {
      _currentPage = totalPages - 1;
    }
    _currentStroke = null;
    _lastPos = null;
    notifyListeners();
  }

  /// 从草稿恢复两组笔迹（整篇 + 单字）：按画布尺寸比例缩放坐标，
  /// 跨窗口尺寸保持对齐。不触发 notifyListeners ——
  /// 由调用方（build 过程中）负责刷新。
  void restoreDraft({
    required Map<int, List<Stroke>> pageStrokes,
    required int page,
    required Map<int, List<Stroke>> singleStrokes,
    required int singlePage,
    required Size savedSize,
    required bool single,
  }) {
    Map<int, List<Stroke>> scaled(Map<int, List<Stroke>> saved) {
      final Size current = cellSize;
      if (savedSize.width > 0 &&
          savedSize.height > 0 &&
          current.width > 0 &&
          current.height > 0) {
        final double sx = current.width / savedSize.width;
        final double sy = current.height / savedSize.height;
        final double sw = (sx + sy) / 2;
        final Map<int, List<Stroke>> result = <int, List<Stroke>>{};
        saved.forEach((int pageNumber, List<Stroke> list) {
          result[pageNumber] = <Stroke>[
            for (final Stroke stroke in list)
              Stroke(
                <Offset>[
                  for (final Offset o in stroke.points)
                    Offset(o.dx * sx, o.dy * sy)
                ],
                <double>[
                  for (final double width in stroke.widths) width * sw
                ],
              )
          ];
        });
        return result;
      }
      return Map<int, List<Stroke>>.of(saved);
    }

    _pageModeStrokes = scaled(pageStrokes);
    _pageModePage = page;
    _singleModeStrokes = scaled(singleStrokes);
    _singleModePage = singlePage;
    strokes.clear();
    final Map<int, List<Stroke>> active =
        single ? _singleModeStrokes : _pageModeStrokes;
    active.forEach((int pageNumber, List<Stroke> list) {
      if (list.isNotEmpty) {
        strokes[pageNumber] = list;
      }
    });
    if (_currentPage > totalPages - 1) {
      _currentPage = totalPages - 1;
    }
    _currentPage =
        (single ? singlePage : page).clamp(0, totalPages - 1);
    _currentStroke = null;
    _lastPos = null;
  }

  void cancelStroke() {
    _currentStroke = null;
    _lastPos = null;
    notifyListeners();
  }

  List<String> charsForPage(int page) {
    if (single) {
      if (page < chars.length) {
        return <String>[chars[page]];
      }
      return const <String>[];
    }
    final int perPage = _charsPerPage();
    final int from = page * perPage;
    if (from >= chars.length) {
      return const <String>[];
    }
    final int to = math.min(from + perPage, chars.length);
    return chars.sublist(from, to);
  }

  List<Stroke> strokesForPage(int page) =>
      strokes[page] ?? const <Stroke>[];

  List<String> get pageChars => charsForPage(_currentPage);

  List<Stroke> get pageStrokes => strokesForPage(_currentPage);

  int _now() => DateTime.now().millisecondsSinceEpoch;
}
