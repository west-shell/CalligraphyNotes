import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import 'models.dart';
import 'page_renderer.dart';

const String _worksChannel = 'calligraphynotes/works';

/// 一个待导出的页面：页号（从 0 开始，用于命名“第 N 页”）+ 字 + 笔迹
class ExportPage {
  final int pageNumber;
  final List<String> chars;
  final List<Stroke> strokes;

  const ExportPage(this.pageNumber, this.chars, this.strokes);
}

/// 文件名安全化：去掉文件系统非法字符并截断
String _fileNameSafe(String raw) {
  final String cleaned = raw
      .replaceAll(RegExp(r'[\\/:*?"<>|\r\n\t]+'), ' ')
      .replaceAll(RegExp(r'\s+'), ' ')
      .trim();
  if (cleaned.isEmpty) {
    return '练字作品';
  }
  return cleaned.length > 20 ? cleaned.substring(0, 20) : cleaned;
}

String _stamp() {
  final DateTime now = DateTime.now();
  String two(int v) => v.toString().padLeft(2, '0');
  return '${now.year}${two(now.month)}${two(now.day)}_'
      '${two(now.hour)}${two(now.minute)}${two(now.second)}';
}

/// 按画布逻辑尺寸离屏渲染一页，返回录好的 Picture（scale 倍分辨率）
ui.Picture _recordPage({
  required ExportPage page,
  required Size logical,
  required int columns,
  required int rows,
  required PracticeMode mode,
  required GridStyle gridStyle,
  required String fontId,
  required int inkColor,
  required int paperColor,
  required bool inverted,
  required int gridColor,
  required bool copyInterleaved,
  required int strokeColor,
  required double strokeWidthScale,
  required double scale,
}) {
  final ui.PictureRecorder recorder = ui.PictureRecorder();
  final Canvas canvas = Canvas(recorder);
  canvas.scale(scale);
  PracticePainter(
    chars: page.chars,
    columns: columns,
    rows: rows,
    mode: mode,
    gridStyle: gridStyle,
    fontId: fontId,
    inkColor: inkColor,
    paperColor: paperColor,
    inverted: inverted,
    gridColor: gridColor,
    copyInterleaved: copyInterleaved,
    strokeColor: strokeColor,
    strokeWidthScale: strokeWidthScale,
    strokes: page.strokes,
    currentStroke: null,
    zoomScale: 1,
    zoomOffset: Offset.zero,
  ).paint(canvas, logical);
  return recorder.endRecording();
}

/// PNG 图片写入系统相册 Pictures/CalligraphyNotes，成功返回 true
Future<bool> _saveImage(ui.Image image, String name) async {
  final ByteData? data =
      await image.toByteData(format: ui.ImageByteFormat.png);
  if (data == null) {
    return false;
  }
  const MethodChannel channel = MethodChannel(_worksChannel);
  await channel.invokeMethod<String>(
    'saveImage',
    <String, dynamic>{
      'bytes': data.buffer.asUint8List(data.offsetInBytes, data.lengthInBytes),
      'name': name,
    },
  );
  return true;
}

/// 导出练习页面到相册（Pictures/CalligraphyNotes）：
/// - stitch 为 true 且多页时纵向拼接为一张长图；
/// - 否则每页单独保存，命名“标题·第N页”。
/// 返回成功保存的张数（拼接长图计 1 张）。
Future<int> exportPracticePages({
  required List<ExportPage> pages,
  required bool stitch,
  required Size canvasSize,
  required int columns,
  required int rows,
  required PracticeMode mode,
  required GridStyle gridStyle,
  required String fontId,
  required int inkColor,
  required int paperColor,
  required bool inverted,
  required int gridColor,
  required bool copyInterleaved,
  required int strokeColor,
  required double strokeWidthScale,
  required String baseTitle,
}) async {
  if (pages.isEmpty) {
    return 0;
  }
  final bool toStitch = stitch && pages.length > 1;
  // 画布尺寸兜底：540x720 逻辑尺寸（2x 后约 1080x1440）
  final Size logical = canvasSize.width > 0 && canvasSize.height > 0
      ? canvasSize
      : const Size(540, 720);
  // 拼接长图时限制总高度不超过 GPU 纹理上限，超限自动降分辨率
  const double maxTexture = 4096;
  double scale = 2.0;
  if (toStitch && logical.height * pages.length * scale > maxTexture) {
    scale = math.max(1.0, maxTexture / (logical.height * pages.length));
  }
  final String safeTitle = _fileNameSafe(baseTitle);
  final String stamp = _stamp();
  final int pixelW = (logical.width * scale).round();
  final int pixelH = (logical.height * scale).round();

  final List<ui.Picture> pictures = <ui.Picture>[
    for (final ExportPage page in pages)
      _recordPage(
        page: page,
        logical: logical,
        columns: columns,
        rows: rows,
        mode: mode,
        gridStyle: gridStyle,
        fontId: fontId,
        inkColor: inkColor,
        paperColor: paperColor,
        inverted: inverted,
        gridColor: gridColor,
        copyInterleaved: copyInterleaved,
        strokeColor: strokeColor,
        strokeWidthScale: strokeWidthScale,
        scale: scale,
      ),
  ];

  int saved = 0;
  try {
    if (toStitch) {
      // 纵向拼接为一张长图
      final ui.PictureRecorder recorder = ui.PictureRecorder();
      final Canvas canvas = Canvas(recorder);
      for (int i = 0; i < pictures.length; i++) {
        canvas.save();
        canvas.translate(0, pixelH.toDouble() * i);
        canvas.drawPicture(pictures[i]);
        canvas.restore();
      }
      final ui.Picture combined = recorder.endRecording();
      final ui.Image image =
          await combined.toImage(pixelW, pixelH * pictures.length);
      combined.dispose();
      if (await _saveImage(image, '$safeTitle·$stamp.png')) {
        saved++;
      }
      image.dispose();
    } else {
      for (int i = 0; i < pictures.length; i++) {
        final ui.Image image = await pictures[i].toImage(pixelW, pixelH);
        final String name = pages.length > 1
            ? '$safeTitle·第${pages[i].pageNumber + 1}页_$stamp.png'
            : '$safeTitle·$stamp.png';
        if (await _saveImage(image, name)) {
          saved++;
        }
        image.dispose();
      }
    }
  } finally {
    for (final ui.Picture picture in pictures) {
      picture.dispose();
    }
  }
  return saved;
}
