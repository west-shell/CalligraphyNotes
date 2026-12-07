import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';

import 'font_repository.dart';
import 'settings_store.dart';

const MethodChannel _fontsChannel = MethodChannel('calligraphynotes/fonts');

/// 自定义字体仓库：系统选择器导入 ttf/otf 到应用字体目录，
/// FontLoader 运行时注册，启动时扫描目录恢复。
class CustomFontStore extends ChangeNotifier {
  String? _dir;
  final Set<String> _registered = <String>{};

  /// 启动时扫描字体目录并注册全部字体（幂等）
  Future<void> load() async {
    if (_dir != null) {
      return;
    }
    try {
      final String? dir =
          await _fontsChannel.invokeMethod<String>('getFontsDir');
      if (dir == null || dir.isEmpty) {
        return;
      }
      _dir = dir;
      final Directory directory = Directory(dir);
      if (!await directory.exists()) {
        return;
      }
      await for (final FileSystemEntity entity in directory.list()) {
        if (entity is File) {
          await _registerFile(entity);
        }
      }
      if (FontRepository.customFonts.isNotEmpty) {
        notifyListeners();
      }
    } on PlatformException {
      // 平台通道未实现时保持空列表
    } on MissingPluginException {
      // 桌面端等无实现环境，忽略
    }
  }

  /// 从系统文件选择器导入字体。
  /// 返回 null 表示用户取消；空字符串表示成功；其他为错误信息。
  Future<String?> add() async {
    final Map<Object?, Object?>? picked;
    try {
      picked =
          await _fontsChannel.invokeMethod<Map<Object?, Object?>>('pickFont');
    } on PlatformException catch (e) {
      return e.message ?? '选择字体失败';
    }
    if (picked == null) {
      return null;
    }
    final String? path = picked['path'] as String?;
    final String? name = picked['name'] as String?;
    if (path == null || path.isEmpty || name == null || name.isEmpty) {
      return '选择字体失败';
    }
    final File file = File(path);
    if (!await file.exists()) {
      return '字体文件不存在';
    }
    final String? error = await _tryRegister(file, name);
    if (error != null) {
      try {
        await file.delete();
      } catch (_) {}
      return error;
    }
    final FontInfo font =
        FontInfo(_idFor(name), _displayName(name), _familyFor(name));
    FontRepository.customFonts.removeWhere((FontInfo f) => f.id == font.id);
    FontRepository.customFonts.add(font);
    // 导入成功后自动切换到新字体
    settings.setFontId(font.id);
    notifyListeners();
    return '';
  }

  /// 删除自定义字体（文件 + 注册项）；删除当前字体时回退系统字体
  Future<void> remove(FontInfo font) async {
    final String? dir = _dir;
    final String fileName = _fileNameFor(font);
    if (dir != null && fileName.isNotEmpty) {
      final File file = File('$dir/$fileName');
      try {
        if (await file.exists()) {
          await file.delete();
        }
      } catch (_) {}
    }
    _registered.remove(fileName);
    FontRepository.customFonts.removeWhere((FontInfo f) => f.id == font.id);
    if (settings.fontId == font.id) {
      settings.setFontId('sans');
    }
    notifyListeners();
  }

  /// 注册单个字体文件（启动扫描路径），无效文件静默跳过
  Future<void> _registerFile(File file) async {
    final String fileName = _baseName(file.path);
    if (fileName.isEmpty || _registered.contains(fileName)) {
      return;
    }
    final String? error = await _tryRegister(file, fileName);
    if (error != null) {
      return;
    }
    _registered.add(fileName);
    final FontInfo font =
        FontInfo(_idFor(fileName), _displayName(fileName), _familyFor(fileName));
    FontRepository.customFonts.removeWhere((FontInfo f) => f.id == font.id);
    FontRepository.customFonts.add(font);
  }

  /// 读取字节 + 魔数校验 + FontLoader 注册；返回错误信息或 null
  Future<String?> _tryRegister(File file, String name) async {
    final Uint8List bytes;
    try {
      bytes = await file.readAsBytes();
    } catch (_) {
      return '读取字体文件失败';
    }
    if (!_looksLikeFont(bytes)) {
      return '不是有效的字体文件（支持 ttf/otf）';
    }
    final FontLoader loader = FontLoader(_familyFor(name));
    loader.addFont(Future<ByteData>.value(
        ByteData.view(bytes.buffer, bytes.offsetInBytes, bytes.length)));
    await loader.load();
    _registered.add(name);
    return null;
  }

  /// sfnt 魔数校验：ttf(0x00010000) / OTTO / true / ttcf / wOFF
  static bool _looksLikeFont(Uint8List bytes) {
    if (bytes.length < 4) {
      return false;
    }
    const List<List<int>> magics = <List<int>>[
      <int>[0x00, 0x01, 0x00, 0x00],
      <int>[0x4F, 0x54, 0x54, 0x4F],
      <int>[0x74, 0x72, 0x75, 0x65],
      <int>[0x74, 0x74, 0x63, 0x66],
      <int>[0x77, 0x4F, 0x46, 0x46],
    ];
    for (final List<int> magic in magics) {
      if (bytes[0] == magic[0] &&
          bytes[1] == magic[1] &&
          bytes[2] == magic[2] &&
          bytes[3] == magic[3]) {
        return true;
      }
    }
    return false;
  }

  static String _idFor(String fileName) => 'custom:$fileName';

  static String _familyFor(String fileName) => 'custom_$fileName';

  static String _displayName(String fileName) {
    final String base = _baseName(fileName);
    final int dot = base.lastIndexOf('.');
    final String name = dot > 0 ? base.substring(0, dot) : base;
    return name.isEmpty ? '自定义字体' : name;
  }

  static String _fileNameFor(FontInfo font) {
    const String prefix = 'custom:';
    return font.id.startsWith(prefix)
        ? font.id.substring(prefix.length)
        : '';
  }

  static String _baseName(String path) {
    final int slash = path.lastIndexOf('/');
    final String name = slash >= 0 ? path.substring(slash + 1) : path;
    return name.isEmpty ? path : name;
  }
}

final CustomFontStore customFontStore = CustomFontStore();
