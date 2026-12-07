import 'dart:convert';
import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'font_repository.dart';
import 'settings_store.dart';

const MethodChannel _fontsChannel = MethodChannel('calligraphynotes/fonts');
const String _metaKey = 'font_meta';
const String _fingerprintsKey = 'font_fingerprints';
const String _tempPrefix = '.tmp_import_';
// 旧版散置键，仅用于一次性迁移到 font_meta
const String _legacyNamesKey = 'custom_font_names';
const String _legacyTagsKey = 'font_tags';

/// 单个字体文件的导入结果
enum _ImportStatus { imported, duplicate, invalid }

class _ImportResult {
  const _ImportResult(this.status,
      {this.name, this.existingName, this.family, this.error});
  final _ImportStatus status;
  final String? name; // 落盘后的最终文件名（重名冲突时自动改名）
  final String? existingName; // 重复时对应已有字体的文件名
  final String? family; // 注册的字体族名（内容哈希派生）
  final String? error;
}

/// 字体元数据（统一表 font_meta 的一条记录，按字体 id 索引）
class _FontMeta {
  _FontMeta({this.displayName, this.tags = const <String>[]});
  String? displayName; // 用户重命名的显示名；null = 按文件名派生
  List<String> tags; // 自定义标签
}

/// 自定义字体仓库：系统选择器导入 ttf/otf 到应用字体目录，
/// FontLoader 运行时注册，启动时扫描目录恢复；支持重命名与标签；
/// 内容指纹（FNV-1a）查重，同内容不同文件名不重复导入。
class CustomFontStore extends ChangeNotifier {
  String? _dir;
  final Set<String> _registered = <String>{};
  // 字体 id -> 元数据（显示名 + 标签，持久化，含内置字体）
  final Map<String, _FontMeta> _meta = <String, _FontMeta>{};
  // 内容指纹 -> 文件名（持久化），哈希查重用
  final Map<String, String> _fingerprints = <String, String>{};

  /// 启动时扫描字体目录并注册全部字体（幂等）
  Future<void> load() async {
    if (_dir != null) {
      return;
    }
    try {
      await _loadMeta();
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
          if (_baseName(entity.path).startsWith(_tempPrefix)) {
            // 上次导入中断遗留的临时文件
            await _deleteQuietly(entity);
            continue;
          }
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
    if (pickedList == null) {
      return null; // 用户取消
    }
    if (pickedList.isEmpty) {
      return '导入失败：无法读取所选文件';
    }
    int imported = 0;
    final List<String> dupNames = <String>[];
    final List<String> failNames = <String>[];
    final List<String> renamed = <String>[];
    for (final Object? raw in pickedList) {
      final Map<Object?, Object?> picked = raw as Map<Object?, Object?>;
      final String? path = picked['path'] as String?;
      final String? name = picked['name'] as String?;
      if (path == null || path.isEmpty || name == null || name.isEmpty) {
        failNames.add(name ?? '未知文件');
        continue;
      }
      final File file = File(path);
      if (!await file.exists()) {
        failNames.add(name);
        continue;
      }
      final _ImportResult result =
          await _processFontFile(file, name, renameToFinal: true);
      if (result.status == _ImportStatus.imported) {
        final String finalName = result.name ?? name;
        if (finalName != name) {
          renamed.add(_displayName(finalName));
        }
        _upsertFontEntry(finalName, result.family);
        imported++;
        continue;
      }
      // 重复或无效：只清理临时文件，不触碰已有字体的正式文件
      await _deleteQuietly(file);
      if (result.status == _ImportStatus.duplicate) {
        dupNames.add(_displayName(result.existingName ?? name));
      } else {
        failNames.add(name);
      }
    }
    if (imported > 0) {
      // 不改变当前选用字体，仅追加导入
      notifyListeners();
    }
    return _importSummary(imported, dupNames, failNames, renamed);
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
    if (displayName.isEmpty) {
      return;
    }
    _metaOf(font.id).displayName = displayName;
    final int index = FontRepository.customFonts
        .indexWhere((FontInfo f) => f.id == font.id);
    if (index >= 0) {
      final FontInfo old = FontRepository.customFonts[index];
      FontRepository.customFonts[index] =
          FontInfo(old.id, displayName, old.fontFamily);
    }
    await _saveMeta();
    notifyListeners();
  }

  /// 字体的自定义标签（无标签返回空列表）
  List<String> tagsOf(FontInfo font) =>
      _meta[font.id]?.tags ?? const <String>[];

  /// 设置字体标签（空列表即清除），持久化保存
  Future<void> setTags(FontInfo font, List<String> tags) async {
    _metaOf(font.id).tags = List<String>.of(tags);
    await _saveMeta();
    notifyListeners();
  }

  /// 取（或创建）某字体的元数据记录
  _FontMeta _metaOf(String fontId) =>
      _meta.putIfAbsent(fontId, _FontMeta.new);

  /// 加载统一元数据表；旧版散置数据（custom_font_names/font_tags）
  /// 一次性迁移合并进 font_meta
  Future<void> _loadMeta() async {
    final SharedPreferences prefs = await SharedPreferences.getInstance();
    final String? raw = prefs.getString(_metaKey);
    if (raw != null) {
      try {
        final Map<String, dynamic> decoded =
            jsonDecode(raw) as Map<String, dynamic>;
        decoded.forEach((String id, dynamic value) {
          if (value is Map<String, dynamic>) {
            final _FontMeta meta = _FontMeta(
              displayName: value['name'] as String?,
            );
            final dynamic tagsRaw = value['tags'];
            if (tagsRaw is List) {
              meta.tags = <String>[
                for (final Object? t in tagsRaw)
                  if (t is String && t.isNotEmpty) t,
              ];
            }
            _meta[id] = meta;
          }
        });
      } catch (_) {
        // 损坏数据当作空表，后续保存会覆盖
      }
      return;
    }
    // 旧键迁移
    final List<String>? names = prefs.getStringList(_legacyNamesKey);
    if (names != null) {
      for (final String entry in names) {
        final int eq = entry.indexOf('=');
        if (eq > 0 && eq < entry.length - 1) {
          _metaOf('custom:${entry.substring(0, eq)}').displayName =
              entry.substring(eq + 1);
        }
      }
    }
    final List<String>? tags = prefs.getStringList(_legacyTagsKey);
    if (tags != null) {
      for (final String entry in tags) {
        final List<String> parts = entry.split('|');
        if (parts.length >= 2 && parts[0].isNotEmpty) {
          _metaOf(parts[0]).tags = parts.sublist(1);
        }
      }
    }
    if (_meta.isNotEmpty) {
      await _saveMeta();
    }
  }

  Future<void> _saveMeta() async {
    final SharedPreferences prefs = await SharedPreferences.getInstance();
    final Map<String, Map<String, Object?>> raw =
        <String, Map<String, Object?>>{
      for (final MapEntry<String, _FontMeta> entry in _meta.entries)
        entry.key: <String, Object?>{
          if (entry.value.displayName != null &&
              entry.value.displayName!.isNotEmpty)
            'name': entry.value.displayName,
          if (entry.value.tags.isNotEmpty) 'tags': entry.value.tags,
        },
    };
    await prefs.setString(_metaKey, jsonEncode(raw));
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

  /// 注册单个字体文件（启动扫描路径），无效或重复文件静默跳过
  Future<void> _registerFile(File file) async {
    final String fileName = _baseName(file.path);
    if (fileName.isEmpty || _registered.contains(fileName)) {
      return;
    }
    final _ImportResult result = await _processFontFile(file, fileName);
    if (result.status == _ImportStatus.duplicate) {
      return; // 与已有字体内容重复，不重复列出
    }
    _upsertFontEntry(fileName, result.family);
  }

  /// 读取字节 + 魔数校验 + 指纹查重 + FontLoader 注册。
  /// [renameToFinal] 为 true 时（导入路径），校验通过后把临时文件
  /// 原子改名为正式文件；启动扫描传 false（文件已在正式位置）。
  /// 指纹从已读入内存的字节计算（FNV-1a，约 GB/s），无额外文件 IO。
  Future<_ImportResult> _processFontFile(File file, String name,
      {bool renameToFinal = false}) async {
    final Uint8List bytes;
    try {
      bytes = await file.readAsBytes();
    } catch (_) {
      return const _ImportResult(_ImportStatus.invalid,
          error: '读取字体文件失败');
    }
    if (!_looksLikeFont(bytes)) {
      return const _ImportResult(_ImportStatus.invalid,
          error: '不是有效的字体文件（支持 ttf/otf）');
    }
    final String fingerprint = _fingerprintOf(bytes);
    final String? existing = _fingerprints[fingerprint];
    if (existing != null) {
      if (renameToFinal || existing != name) {
        // 同内容：已导入过（同名 = 同一文件，异名 = 重复字体）；
        // 启动扫描（renameToFinal=false）命中自身指纹仍需放行完成注册
        return _ImportResult(_ImportStatus.duplicate, existingName: existing);
      }
    }
    String finalName = name;
    if (renameToFinal) {
      final String? dir = _dir;
      if (dir == null) {
        return const _ImportResult(_ImportStatus.invalid,
            error: '字体目录不可用');
      }
      if (await File('$dir/$name').exists()) {
        // 同文件名不同内容：不同文件，自动改名共存，不覆盖已有字体
        finalName = await _uniqueName(dir, name);
      }
      try {
        await file.rename('$dir/$finalName');
      } catch (_) {
        return const _ImportResult(_ImportStatus.invalid,
            error: '写入字体目录失败');
      }
    }
    // 字体族名按内容哈希派生：内容变化 = 新族名 = 新字体，
    // 规避 FontLoader 无法替换已注册字体族的限制
    final String family = 'cf_$fingerprint';
    final FontLoader loader = FontLoader(family);
    loader.addFont(Future<ByteData>.value(
        ByteData.view(bytes.buffer, bytes.offsetInBytes, bytes.length)));
    await loader.load();
    _registered.add(finalName);
    _fingerprints[fingerprint] = finalName;
    _saveFingerprints();
    return _ImportResult(_ImportStatus.imported,
        name: finalName, family: family);
  }

  /// 生成不冲突的文件名：base_2.ext、base_3.ext …
  Future<String> _uniqueName(String dir, String name) async {
    final int dot = name.lastIndexOf('.');
    final String base = dot > 0 ? name.substring(0, dot) : name;
    final String ext = dot > 0 ? name.substring(dot) : '';
    for (int i = 2; i < 1000; i++) {
      final String candidate = '${base}_$i$ext';
      if (!_registered.contains(candidate) &&
          !await File('$dir/$candidate').exists()) {
        return candidate;
      }
    }
    return '${base}_${DateTime.now().millisecondsSinceEpoch}$ext';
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

  void _upsertFontEntry(String name, String? family) {
    final FontInfo font = FontInfo(
        _idFor(name), _displayName(name), family ?? _familyFor(name));
    FontRepository.customFonts.removeWhere((FontInfo f) => f.id == font.id);
    FontRepository.customFonts.add(font);
  }

  static String _importSummary(int imported, List<String> dupNames,
      List<String> failNames, List<String> renamed) {
    final List<String> parts = <String>[];
    if (imported > 0) {
      parts.add('已导入 $imported 个字体');
    }
    if (renamed.isNotEmpty) {
      parts.add('重名自动改名：${_shortList(renamed)}');
    }
    if (dupNames.isNotEmpty) {
      parts.add('跳过重复 ${dupNames.length} 个：${_shortList(dupNames)}');
    }
    if (failNames.isNotEmpty) {
      parts.add('失败 ${failNames.length} 个：${_shortList(failNames)}');
    }
    return parts.isEmpty ? '未选择字体' : parts.join('，');
  }

  /// 超过 3 个只列前 3 个，避免提示过长
  static String _shortList(List<String> names) {
    if (names.length <= 3) {
      return names.join('、');
    }
    return '${names.sublist(0, 3).join('、')} 等 ${names.length} 个';
  }

  static Future<void> _deleteQuietly(File file) async {
    try {
      await file.delete();
    } catch (_) {}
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

  /// 显示名：优先元数据表里的重命名，其次文件名去扩展名
  String _displayName(String fileName) {
    final String? saved = _meta['custom:$fileName']?.displayName;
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
