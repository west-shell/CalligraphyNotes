import 'dart:math' as math;
import 'dart:ui' as ui show Picture, PictureRecorder;

import 'package:flutter/material.dart';

import 'font_repository.dart';
import 'models.dart';

/// 一笔笔迹：点序列 + 每点粗细
class Stroke {
  final List<Offset> points;
  final List<double> widths;

  const Stroke(this.points, this.widths);
}

class PageLayout {
  final double cell;
  final double startX;
  final double startY;

  const PageLayout(this.cell, this.startX, this.startY);
}

/// 居中计算格子布局，四周留 4 逻辑像素边距
PageLayout computePageLayout(Size size, int columns, int rows) {
  const double margin = 4;
  final double cellW = (size.width - margin * 2) / columns;
  final double cellH = (size.height - margin * 2) / rows;
  final double cell = cellW < cellH ? cellW : cellH;
  final double startX = (size.width - cell * columns) / 2;
  final double startY = (size.height - cell * rows) / 2;
  return PageLayout(cell, startX, startY);
}

/// 浅色纸用深色格线，深色纸用浅色格线
int gridColorFor(int paper) {
  final int r = (paper >> 16) & 0xFF;
  final int g = (paper >> 8) & 0xFF;
  final int b = paper & 0xFF;
  return (r * 299 + g * 587 + b * 114) / 1000 > 128
      ? 0x26000000
      : 0x26FFFFFF;
}

/// TextPainter 缓存：同一字/字号/字体/颜色复用，书写时不反复排版
final Map<String, TextPainter> _tpCache = <String, TextPainter>{};

/// 静态页面内容（格线+范字）的 Picture 缓存
ui.Picture? _pagePicture;
String? _pagePictureKey;

TextPainter _cachedTextPainter(
    String char, double fontSize, String? fontFamily, Color color) {
  final String key = '$char|$fontSize|$fontFamily|${color.toARGB32()}';
  final TextPainter? cached = _tpCache[key];
  if (cached != null) {
    return cached;
  }
  if (_tpCache.length > 400) {
    _tpCache.clear();
  }
  final TextPainter tp = TextPainter(
    text: TextSpan(
      text: char,
      style: TextStyle(
        fontSize: fontSize,
        fontFamily: fontFamily,
        color: color,
      ),
    ),
    textDirection: TextDirection.ltr,
  )..layout();
  _tpCache[key] = tp;
  return tp;
}

/// 8 开 8 关的虚线段，追加进 Path 统一描边（避免数千次 drawLine 调用）
void _addDashedPath(Path path, Offset from, Offset to) {
  final double dx = to.dx - from.dx;
  final double dy = to.dy - from.dy;
  final double length = dx * dx + dy * dy;
  if (length <= 0) {
    return;
  }
  final double total = math.sqrt(length);
  if (total <= 0) {
    return;
  }
  final double ux = dx / total;
  final double uy = dy / total;
  double drawn = 0;
  bool on = true;
  while (drawn < total) {
    const double seg = 8;
    final double remain = total - drawn;
    final double step = remain < seg ? remain : seg;
    if (on) {
      path.moveTo(from.dx + ux * drawn, from.dy + uy * drawn);
      path.lineTo(
          from.dx + ux * (drawn + step), from.dy + uy * (drawn + step));
    }
    drawn += step;
    on = !on;
  }
}

void _drawStroke(
    Canvas canvas, Stroke stroke, Color color, double widthScale) {
  final Paint paint = Paint()
    ..color = color
    ..style = PaintingStyle.stroke
    ..strokeCap = StrokeCap.round
    ..strokeJoin = StrokeJoin.round
    ..isAntiAlias = true;
  if (stroke.points.length == 1) {
    final Paint dot = Paint()
      ..color = color
      ..style = PaintingStyle.fill
      ..isAntiAlias = true;
    final Offset p = stroke.points[0];
    canvas.drawCircle(p, stroke.widths[0] * widthScale, dot);
    return;
  }
  for (int i = 1; i < stroke.points.length; i++) {
    paint.strokeWidth =
        (stroke.widths[i - 1] + stroke.widths[i]) * widthScale;
    canvas.drawLine(stroke.points[i - 1], stroke.points[i], paint);
  }
}

/// 练习页渲染器：纸色 → 格线 → 范字 → 笔迹，与 Kotlin 版 PageRenderer 对齐
class PracticePainter extends CustomPainter {
  final List<String> chars;
  final int columns;
  final int rows;
  final PracticeMode mode;
  final GridStyle gridStyle;
  final String fontId;
  final int inkColor;
  final int paperColor;
  final bool inverted;
  final int gridColor;
  final bool copyInterleaved;
  final int strokeColor;
  final double strokeWidthScale;
  final List<Stroke> strokes;
  final Stroke? currentStroke;
  final double zoomScale;
  final Offset zoomOffset;

  PracticePainter({
    required this.chars,
    required this.columns,
    required this.rows,
    required this.mode,
    required this.gridStyle,
    required this.fontId,
    required this.inkColor,
    required this.paperColor,
    required this.inverted,
    required this.gridColor,
    required this.copyInterleaved,
    required this.strokeColor,
    required this.strokeWidthScale,
    required this.strokes,
    required this.currentStroke,
    required this.zoomScale,
    required this.zoomOffset,
  });

  @override
  void paint(Canvas canvas, Size size) {
    final int paper = inverted ? inkColor : paperColor;
    final int ink = inverted ? paperColor : inkColor;
    final Paint paperPaint = Paint()..color = Color(paper);
    canvas.drawRect(Offset.zero & size, paperPaint);

    // 静态内容（格线+范字）录制成 Picture 缓存：仅在内容变化时重录，
    // 书写/缩放/弹窗动画只回放，避免每帧数千次绘制调用
    final String? fontFamily = fontRepo.fontFor(fontId).fontFamily;
    final String pictureKey = '${chars.join()}|$columns|$rows|${mode.index}'
        '|${gridStyle.index}|$fontFamily|$inkColor|$paperColor|$inverted'
        '|$gridColor|$copyInterleaved|${size.width}|${size.height}';
    if (_pagePicture == null || _pagePictureKey != pictureKey) {
      _pagePicture?.dispose();
      final ui.PictureRecorder recorder = ui.PictureRecorder();
      final Canvas pageCanvas = Canvas(recorder);
      final PageLayout layout = computePageLayout(size, columns, rows);
      _drawGrid(pageCanvas, layout, size);
      _drawGuideChars(pageCanvas, layout, ink, fontFamily);
      _pagePicture = recorder.endRecording();
      _pagePictureKey = pictureKey;
    }

    canvas.save();
    canvas.translate(zoomOffset.dx, zoomOffset.dy);
    if (zoomScale != 1.0) {
      final double cx = size.width / 2;
      final double cy = size.height / 2;
      canvas.translate(cx, cy);
      canvas.scale(zoomScale, zoomScale);
      canvas.translate(-cx, -cy);
    }
    canvas.drawPicture(_pagePicture!);
    for (final Stroke stroke in strokes) {
      _drawStroke(canvas, stroke, Color(strokeColor), strokeWidthScale);
    }
    if (currentStroke != null) {
      _drawStroke(
          canvas, currentStroke!, Color(strokeColor), strokeWidthScale);
    }
    canvas.restore();
  }

  void _drawGrid(Canvas canvas, PageLayout layout, Size size) {
    if (gridStyle == GridStyle.none) {
      return;
    }
    final int paper = inverted ? inkColor : paperColor;
    final int lineColor = gridColor >= 0 ? gridColor : gridColorFor(paper);
    final Paint dashedPaint = Paint()
      ..color = Color(lineColor)
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1
      ..isAntiAlias = true;
    final Paint solidPaint = Paint()
      ..color = Color(lineColor)
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1
      ..isAntiAlias = true;
    final Paint framePaint = Paint()
      ..color = Color(lineColor)
      ..style = PaintingStyle.stroke
      ..strokeWidth = 2
      ..isAntiAlias = true;

    final double gridW = layout.cell * columns;
    final double gridH = layout.cell * rows;
    // 所有线段合并进少量 Path，把数千次 drawLine 降为个位数 drawPath
    final Path solidPath = Path();
    final Path dashedPath = Path();

    if (gridStyle == GridStyle.heng) {
      for (int r = 0; r <= rows; r++) {
        final double y = layout.startY + layout.cell * r;
        solidPath.moveTo(layout.startX, y);
        solidPath.lineTo(layout.startX + gridW, y);
      }
    } else {
      canvas.drawRect(
        Rect.fromLTWH(layout.startX, layout.startY, gridW, gridH),
        framePaint,
      );
      for (int c = 1; c < columns; c++) {
        final double x = layout.startX + layout.cell * c;
        solidPath.moveTo(x, layout.startY);
        solidPath.lineTo(x, layout.startY + gridH);
      }
      for (int r = 1; r < rows; r++) {
        final double y = layout.startY + layout.cell * r;
        solidPath.moveTo(layout.startX, y);
        solidPath.lineTo(layout.startX + gridW, y);
      }
      if (gridStyle == GridStyle.tian || gridStyle == GridStyle.mizi) {
        for (int c = 0; c < columns; c++) {
          for (int r = 0; r < rows; r++) {
            final double cx =
                layout.startX + layout.cell * (c + 0.5);
            _addDashedPath(
                dashedPath,
                Offset(cx, layout.startY + layout.cell * r),
                Offset(cx, layout.startY + layout.cell * (r + 1)));
            final double cy =
                layout.startY + layout.cell * (r + 0.5);
            _addDashedPath(
                dashedPath,
                Offset(layout.startX + layout.cell * c, cy),
                Offset(layout.startX + layout.cell * (c + 1), cy));
            if (gridStyle == GridStyle.mizi) {
              _addDashedPath(
                  dashedPath,
                  Offset(layout.startX + layout.cell * c,
                      layout.startY + layout.cell * r),
                  Offset(layout.startX + layout.cell * (c + 1),
                      layout.startY + layout.cell * (r + 1)));
              _addDashedPath(
                  dashedPath,
                  Offset(layout.startX + layout.cell * (c + 1),
                      layout.startY + layout.cell * r),
                  Offset(layout.startX + layout.cell * c,
                      layout.startY + layout.cell * (r + 1)));
            }
          }
        }
      }
      if (gridStyle == GridStyle.jiu) {
        for (int c = 0; c < columns; c++) {
          for (int r = 0; r < rows; r++) {
            for (int t = 1; t <= 2; t++) {
              final double fx =
                  layout.startX + layout.cell * (c + t / 3);
              _addDashedPath(
                  dashedPath,
                  Offset(fx, layout.startY + layout.cell * r),
                  Offset(fx, layout.startY + layout.cell * (r + 1)));
              final double fy =
                  layout.startY + layout.cell * (r + t / 3);
              _addDashedPath(
                  dashedPath,
                  Offset(layout.startX + layout.cell * c, fy),
                  Offset(layout.startX + layout.cell * (c + 1), fy));
            }
          }
        }
      }
    }
    if (solidPath.getBounds().isEmpty && gridStyle != GridStyle.heng) {
      // 无实线段时跳过
    } else {
      canvas.drawPath(solidPath, solidPaint);
    }
    if (dashedPath.getBounds().isEmpty) {
      // 无虚线段
    } else {
      canvas.drawPath(dashedPath, dashedPaint);
    }
  }

  void _drawGuideChars(
      Canvas canvas, PageLayout layout, int ink, String? fontFamily) {
    if (mode == PracticeMode.free) {
      return;
    }
    if (mode == PracticeMode.copy && copyInterleaved && rows > 1) {
      // 隔行临摹：偶数行画半透明范本，奇数行留白对照书写
      final Color modelColor =
          Color((ink & 0x00FFFFFF) | 0x46000000);
      for (int i = 0; i < chars.length; i++) {
        final int c = i % columns;
        final int modelRow = (i ~/ columns) * 2;
        if (modelRow >= rows) {
          break;
        }
        final TextPainter tp = _cachedTextPainter(
            chars[i], layout.cell * 0.72, fontFamily, modelColor);
        final double cx = layout.startX + layout.cell * (c + 0.5);
        final double cy = layout.startY + layout.cell * (modelRow + 0.5);
        tp.paint(canvas,
            Offset(cx - tp.width / 2, cy - tp.height / 2));
      }
      return;
    }
    final double guideFraction = mode == PracticeMode.trace ? 0.72 : 0.28;
    final Color guideColor =
        Color((ink & 0x00FFFFFF) | 0x42000000);
    final int cellCount = columns * rows;
    if (mode == PracticeMode.copy) {
      // 角标临摹：范字缩小紧贴左上角，整格留白书写
      for (int i = 0; i < chars.length; i++) {
        if (i >= cellCount) {
          break;
        }
        final int c = i % columns;
        final int r = i ~/ columns;
        final TextPainter tp = _cachedTextPainter(
            chars[i], layout.cell * guideFraction, fontFamily,
            guideColor);
        final double x =
            layout.startX + layout.cell * c + layout.cell * 0.04;
        final double top =
            layout.startY + layout.cell * r + layout.cell * 0.04;
        tp.paint(canvas, Offset(x, top));
      }
    } else {
      // 描红：居中半透明范字，直接覆盖描写
      for (int i = 0; i < chars.length; i++) {
        if (i >= cellCount) {
          break;
        }
        final int c = i % columns;
        final int r = i ~/ columns;
        final TextPainter tp = _cachedTextPainter(
            chars[i], layout.cell * guideFraction, fontFamily,
            guideColor);
        final double cx = layout.startX + layout.cell * (c + 0.5);
        final double cy = layout.startY + layout.cell * (r + 0.5);
        tp.paint(canvas,
            Offset(cx - tp.width / 2, cy - tp.height / 2));
      }
    }
  }

  @override
  bool shouldRepaint(PracticePainter oldDelegate) => true;
}
