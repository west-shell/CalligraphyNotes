import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'font_repository.dart';
import 'settings_store.dart';

const MethodChannel _fontsChannel = MethodChannel('calligraphynotes/fonts');
const String _namesKey = 'custom_font_names';
const String _fingerprintsKey = 'font_fingerprints';

/// 自定义字体仓库：系统选择器导入 ttf/otf 到应用字体目录，
/// FontLoader 运行时注册，启动时扫描目录恢复；支持重命名；
/// 内容指纹（FNV-1a）查重，同内容不同文件名不重复导入。
class CustomFontStore extends ChangeNotifier {
  String? _dir;
  final Set<String> _registered = <String>{};
  // 文件名 -> 用户自定义显示名（持久化）
  final Map<String, String> _customNames = <String, String>{};
  // 内容指纹 -> 文件名（持久化），哈希查重用
  final Map<String, String> _fingerprints = <String, String>{};

  /// 启动时扫描字体目录并注册全部字体（幂等）
  Future<void> load() async {
    if (_dir != null) {
      return;
    }
    try {
      await _loadNames();
      await _loadFingerprints();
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
      // 清理指向已不存在文件的指纹记录
      final bool pruned = _fingerprints.values
          .any((String fileName) => !_registered.contains(fileName));
      if (pruned) {
        _fingerprints.removeWhere(
            (String fp, String fileName) => !_registered.contains(fileName));
        _saveFingerprints();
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

  /// 从系统文件选择器批量导入字体（ttf/otf），导入成功后默认选用。
  /// 返回 null 表示用户取消，其余为可直接展示的结果消息。
  Future<String?> add() async {
    final List<Object?>? pickedList;
    try {
      pickedList =
          await _fontsChannel.invokeMethod<List<Object?>>('pickFont');
    } on PlatformException catch (e) {
      return e.message ?? '选择字体失败';
    }
    if (pickedList == null || pickedList.isEmpty) {
      return null;
    }
    int ok = 0;
    int failed = 0;
    int duplicated = 0;
    for (final Object? raw in pickedList) {
      final Map<Object?, Object?> picked = raw as Map<Object?, Object?>;
      final String? path = picked['path'] as String?;
      final String? name = picked['name'] as String?;
      if (path == null || path.isEmpty || name == null || name.isEmpty) {
        failed++;
        continue;
      }
      final File file = File(path);
      if (!await file.exists()) {
        failed++;
        continue;
      }
      final String? status = await _processFontFile(file, name);
      if (status == null) {
        final FontInfo font =
            FontInfo(_idFor(name), _displayName(name), _familyFor(name));
        FontRepository.customFonts.removeWhere((FontInfo f) => f.id == font.id);
        FontRepository.customFonts.add(font);
        ok++;
        continue;
      }
      // 失败或内容重复：删除已复制的文件
      try {
        await file.delete();
      } catch (_) {}
      if (status.isEmpty) {
        duplicated++;
      } else {
        failed++;
      }
    }
    if (ok > 0) {
      // 不改变当前选用字体，仅追加导入
      notifyListeners();
      return _importSummary(ok, failed, duplicated);
    }
    if (duplicated > 0) {
      return duplicated == 1 ? '该字体已存在，已跳过' : '所选字体均已存在，已跳过';
    }
    return '导入失败：所选文件无效或损坏';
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
    _fingerprints.removeWhere((String fp, String fn) => fn == fileName);
    _saveFingerprints();
    FontRepository.customFonts.removeWhere((FontInfo f) => f.id == font.id);
    if (settings.fontId == font.id) {
      settings.setFontId('sans');
    }
    notifyListeners();
  }

  /// 重命名字体：只改显示名（id/文件名/字体族不变），持久化保存
  Future<void> rename(FontInfo font, String displayName) async {
    final String fileName = _fileNameFor(font);
    if (fileName.isEmpty || displayName.isEmpty) {
      return;
    }
    _customNames[fileName] = displayName;
    final int index = FontRepository.customFonts
        .indexWhere((FontInfo f) => f.id == font.id);
    if (index >= 0) {
      final FontInfo old = FontRepository.customFonts[index];
      FontRepository.customFonts[index] =
          FontInfo(old.id, displayName, old.fontFamily);
    }
    await _saveNames();
    notifyListeners();
  }

  /// 解析字体文件内部的字体名（sfnt name 表），供重命名时提示
  Future<String?> internalNameOf(FontInfo font) async {
    final String? dir = _dir;
    final String fileName = _fileNameFor(font);
    if (dir == null || fileName.isEmpty) {
      return null;
    }
    try {
      final Uint8List bytes = await File('$dir/$fileName').readAsBytes();
      return _internalFontName(bytes);
    } catch (_) {
      return null;
    }
  }

  Future<void> _loadNames() async {
    final SharedPreferences prefs = await SharedPreferences.getInstance();
    final List<String>? saved = prefs.getStringList(_namesKey);
    if (saved == null) {
      return;
    }
    for (final String raw in saved) {
      final int eq = raw.indexOf('=');
      if (eq > 0 && eq < raw.length - 1) {
        _customNames[raw.substring(0, eq)] = raw.substring(eq + 1);
      }
    }
  }

  Future<void> _saveNames() async {
    final SharedPreferences prefs = await SharedPreferences.getInstance();
    await prefs.setStringList(_namesKey, <String>[
      for (final MapEntry<String, String> entry in _customNames.entries)
        '${entry.key}=${entry.value}',
    ]);
  }

  /// 注册单个字体文件（启动扫描路径），无效或重复文件静默跳过
  Future<void> _registerFile(File file) async {
    final String fileName = _baseName(file.path);
    if (fileName.isEmpty || _registered.contains(fileName)) {
      return;
    }
    if (await _processFontFile(file, fileName) != null) {
      return;
    }
    final FontInfo font =
        FontInfo(_idFor(fileName), _displayName(fileName), _familyFor(fileName));
    FontRepository.customFonts.removeWhere((FontInfo f) => f.id == font.id);
    FontRepository.customFonts.add(font);
  }

  /// 读取字节 + 魔数校验 + 指纹查重 + FontLoader 注册。
  /// 返回 null=成功；''=与已有字体内容重复；其他=错误信息。
  /// 指纹从已读入内存的字节计算（FNV-1a，约 GB/s），无额外文件 IO。
  Future<String?> _processFontFile(File file, String name) async {
    final Uint8List bytes;
    try {
      bytes = await file.readAsBytes();
    } catch (_) {
      return '读取字体文件失败';
    }
    if (!_looksLikeFont(bytes)) {
      return '不是有效的字体文件（支持 ttf/otf）';
    }
    final String fingerprint = _fingerprintOf(bytes);
    final String? existing = _fingerprints[fingerprint];
    if (existing != null && existing != name) {
      return '';
    }
    final FontLoader loader = FontLoader(_familyFor(name));
    loader.addFont(Future<ByteData>.value(
        ByteData.view(bytes.buffer, bytes.offsetInBytes, bytes.length)));
    await loader.load();
    _registered.add(name);
    _fingerprints[fingerprint] = name;
    _saveFingerprints();
    return null;
  }

  /// 内容指纹 = 字节长度 + FNV-1a 64 位哈希（查重用，非加密）
  static String _fingerprintOf(Uint8List bytes) {
    int hash = 0xcbf29ce484222325;
    for (final int b in bytes) {
      hash ^= b;
      hash *= 0x100000001b3;
    }
    return '${bytes.length}-${hash.toRadixString(16)}';
  }

  static String _importSummary(int ok, int failed, int duplicated) {
    final StringBuffer sb = StringBuffer('已导入 $ok 个字体');
    if (duplicated > 0) {
      sb.write('，$duplicated 个重复跳过');
    }
    if (failed > 0) {
      sb.write('，$failed 个失败');
    }
    return sb.toString();
  }

  Future<void> _loadFingerprints() async {
    final SharedPreferences prefs = await SharedPreferences.getInstance();
    final List<String>? saved = prefs.getStringList(_fingerprintsKey);
    if (saved == null) {
      return;
    }
    for (final String raw in saved) {
      final int eq = raw.indexOf('=');
      if (eq > 0 && eq < raw.length - 1) {
        _fingerprints[raw.substring(0, eq)] = raw.substring(eq + 1);
      }
    }
  }

  Future<void> _saveFingerprints() async {
    final SharedPreferences prefs = await SharedPreferences.getInstance();
    await prefs.setStringList(_fingerprintsKey, <String>[
      for (final MapEntry<String, String> entry in _fingerprints.entries)
        '${entry.key}=${entry.value}',
    ]);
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

  /// 显示名：优先用户重命名的名字，其次文件名去扩展名
  String _displayName(String fileName) {
    final String? saved = _customNames[fileName];
    if (saved != null && saved.isNotEmpty) {
      return saved;
    }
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

  /// 解析 sfnt name 表中的字体名。
  /// 优先 nameID 16（排版族名，中文字体通常更准）/ 1（族名）/ 4（全名），
  /// 平台优先 Windows(3) > Unicode(0) > Mac(1)；解析失败返回 null。
  static String? _internalFontName(Uint8List bytes) {
    if (bytes.length < 12) {
      return null;
    }
    final int numTables = _readU16(bytes, 4);
    for (int i = 0; i < numTables; i++) {
      final int entry = 12 + i * 16;
      if (entry + 16 > bytes.length) {
        return null;
      }
      final String tag = String.fromCharCodes(bytes, entry, entry + 4);
      if (tag == 'name') {
        return _parseNameTable(bytes, _readU32(bytes, entry + 8));
      }
    }
    return null;
  }

  static String? _parseNameTable(Uint8List bytes, int tableOff) {
    if (tableOff < 0 || tableOff + 6 > bytes.length) {
      return null;
    }
    final int count = _readU16(bytes, tableOff + 2);
    final int stringOff = tableOff + _readU16(bytes, tableOff + 4);
    String? best;
    int bestScore = -1;
    for (int i = 0; i < count; i++) {
      final int rec = tableOff + 6 + i * 12;
      if (rec + 12 > bytes.length) {
        break;
      }
      final int platform = _readU16(bytes, rec);
      final int encoding = _readU16(bytes, rec + 2);
      final int nameId = _readU16(bytes, rec + 6);
      final int length = _readU16(bytes, rec + 8);
      final int offset = _readU16(bytes, rec + 10);
      int score = 0;
      if (nameId == 16) {
        score += 3;
      } else if (nameId == 1) {
        score += 2;
      } else if (nameId == 4) {
        score += 1;
      } else {
        continue;
      }
      if (platform == 3) {
        score += 4;
      } else if (platform == 0) {
        score += 2;
      } else if (platform == 1 && encoding == 0) {
        score += 1;
      } else {
        continue;
      }
      final int strOff = stringOff + offset;
      if (strOff < 0 || strOff + length > bytes.length || length == 0) {
        continue;
      }
      final Uint8List str =
          Uint8List.sublistView(bytes, strOff, strOff + length);
      String decoded;
      if (platform == 3 || platform == 0) {
        decoded = _decodeUtf16Be(str);
      } else {
        decoded = String.fromCharCodes(str);
      }
      if (decoded.isEmpty) {
        continue;
      }
      if (score > bestScore) {
        bestScore = score;
        best = decoded;
      }
    }
    return best;
  }

  static int _readU16(Uint8List b, int off) => (b[off] << 8) | b[off + 1];

  static int _readU32(Uint8List b, int off) =>
      (b[off] << 24) | (b[off + 1] << 16) | (b[off + 2] << 8) | b[off + 3];

  static String _decodeUtf16Be(Uint8List b) {
    final StringBuffer sb = StringBuffer();
    for (int i = 0; i + 1 < b.length; i += 2) {
      sb.writeCharCode(_readU16(b, i));
    }
    return sb.toString();
  }
}

final CustomFontStore customFontStore = CustomFontStore();
