import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'page_renderer.dart';

/// 练习草稿：标题 + 文本 + 模式 + 整篇/单字两组笔迹与页码 + 画布尺寸
class PracticeDraft {
  final int id;
  final String title;
  final String text;
  final bool single;
  final int modeIndex;
  final int page;
  final Map<int, List<Stroke>> strokes;
  final int singlePage;
  final Map<int, List<Stroke>> singleStrokes;
  final double sizeW;
  final double sizeH;
  final int savedAt;

  const PracticeDraft({
    required this.id,
    required this.title,
    required this.text,
    required this.single,
    required this.modeIndex,
    required this.page,
    required this.strokes,
    required this.singlePage,
    required this.singleStrokes,
    required this.sizeW,
    required this.sizeH,
    required this.savedAt,
  });

  Size get size => Size(sizeW, sizeH);

  String get preview {
    final String collapsed =
        text.replaceAll(RegExp(r'\s+'), ' ').trim();
    return collapsed.length > 14 ? '${collapsed.substring(0, 14)}…' : collapsed;
  }

  String get timeLabel {
    final DateTime t = DateTime.fromMillisecondsSinceEpoch(savedAt);
    String two(int v) => v.toString().padLeft(2, '0');
    return '${t.month}月${t.day}日 ${two(t.hour)}:${two(t.minute)}';
  }

  /// 草稿卡片用的短时间：MM-dd HH:mm
  String get shortTimeLabel {
    final DateTime t = DateTime.fromMillisecondsSinceEpoch(savedAt);
    String two(int v) => v.toString().padLeft(2, '0');
    return '${two(t.month)}-${two(t.day)} ${two(t.hour)}:${two(t.minute)}';
  }
}

double _r1(double v) => (v * 10).roundToDouble() / 10;

/// 文本兜底标题：取前 10 个字
String _fallbackTitle(String text) {
  final String collapsed = text.replaceAll(RegExp(r'\s+'), ' ').trim();
  if (collapsed.isEmpty) {
    return '练字草稿';
  }
  return collapsed.length > 10
      ? '${collapsed.substring(0, 10)}…'
      : collapsed;
}

/// 草稿仓库：多草稿，SharedPreferences JSON 列表持久化，
/// id>0 更新已有草稿、id==0 新建草稿，保存/删除后通知 UI 刷新
class DraftStore extends ChangeNotifier {
  DraftStore._();

  static final DraftStore instance = DraftStore._();

  static const String _key = 'practice_drafts';
  static const String _legacyKey = 'practice_draft';

  final List<PracticeDraft> _drafts = <PracticeDraft>[];

  /// 按保存时间倒序的全部草稿
  List<PracticeDraft> get drafts =>
      List<PracticeDraft>.unmodifiable(_drafts);

  PracticeDraft? byId(int id) {
    for (final PracticeDraft draft in _drafts) {
      if (draft.id == id) {
        return draft;
      }
    }
    return null;
  }

  /// 启动时恢复草稿列表（幂等），并把旧版单槽草稿迁移过来
  Future<void> load() async {
    if (_drafts.isNotEmpty) {
      return;
    }
    final SharedPreferences prefs = await SharedPreferences.getInstance();
    final List<PracticeDraft> loaded = <PracticeDraft>[];
    try {
      final String? legacyRaw = prefs.getString(_legacyKey);
      if (legacyRaw != null && legacyRaw.isNotEmpty) {
        final PracticeDraft? legacy = _decodeDraft(legacyRaw);
        if (legacy != null) {
          loaded.add(legacy);
        }
        await prefs.remove(_legacyKey);
      }
      final String? raw = prefs.getString(_key);
      if (raw != null && raw.isNotEmpty) {
        final List<dynamic> list = jsonDecode(raw) as List<dynamic>;
        for (final dynamic entry in list) {
          final PracticeDraft? draft =
              _decodeDraft(jsonEncode(entry));
          if (draft != null) {
            loaded.add(draft);
          }
        }
      }
    } catch (_) {
      // 解析失败时保留已成功加载的部分
    }
    _drafts
      ..clear()
      ..addAll(loaded);
    _sort();
    notifyListeners();
  }

  /// 保存草稿：id > 0 更新对应草稿，id == 0 新建草稿；返回草稿 id
  Future<int> save({
    int id = 0,
    required String title,
    required String text,
    required bool single,
    required int modeIndex,
    required int page,
    required Map<int, List<Stroke>> strokes,
    required int singlePage,
    required Map<int, List<Stroke>> singleStrokes,
    required Size size,
  }) async {
    final int now = DateTime.now().millisecondsSinceEpoch;
    int newId = id;
    if (newId <= 0) {
      int maxId = 0;
      for (final PracticeDraft draft in _drafts) {
        if (draft.id > maxId) {
          maxId = draft.id;
        }
      }
      newId = now > maxId ? now : maxId + 1;
    }
    final PracticeDraft draft = PracticeDraft(
      id: newId,
      title: title,
      text: text,
      single: single,
      modeIndex: modeIndex,
      page: page,
      strokes: strokes,
      singlePage: singlePage,
      singleStrokes: singleStrokes,
      sizeW: size.width,
      sizeH: size.height,
      savedAt: now,
    );
    final int index =
        _drafts.indexWhere((PracticeDraft d) => d.id == newId);
    if (index >= 0) {
      _drafts[index] = draft;
    } else {
      _drafts.insert(0, draft);
    }
    _sort();
    notifyListeners();
    await _persist();
    return newId;
  }

  /// 删除指定草稿
  Future<void> delete(int id) async {
    _drafts.removeWhere((PracticeDraft d) => d.id == id);
    notifyListeners();
    await _persist();
  }

  /// 清空全部草稿
  Future<void> clearAll() async {
    if (_drafts.isEmpty) {
      return;
    }
    _drafts.clear();
    notifyListeners();
    await _persist();
  }

  void _sort() {
    _drafts.sort((PracticeDraft a, PracticeDraft b) =>
        b.savedAt.compareTo(a.savedAt));
  }

  Future<void> _persist() async {
    final SharedPreferences prefs = await SharedPreferences.getInstance();
    await prefs.setString(
      _key,
      jsonEncode(<Map<String, dynamic>>[
        for (final PracticeDraft draft in _drafts) _encodeDraft(draft),
      ]),
    );
  }

  static List<Map<String, dynamic>> _encodeStrokes(
      Map<int, List<Stroke>> strokeMap) {
    final List<Map<String, dynamic>> pages = <Map<String, dynamic>>[];
    strokeMap.forEach((int pageNumber, List<Stroke> list) {
      pages.add(<String, dynamic>{
        'p': pageNumber,
        's': <Map<String, dynamic>>[
          for (final Stroke stroke in list)
            <String, dynamic>{
              'x': <double>[
                for (final Offset o in stroke.points) _r1(o.dx)
              ],
              'y': <double>[
                for (final Offset o in stroke.points) _r1(o.dy)
              ],
              'w': <double>[
                for (final double width in stroke.widths) _r1(width)
              ],
            },
        ],
      });
    });
    return pages;
  }

  static Map<String, dynamic> _encodeDraft(PracticeDraft draft) {
    return <String, dynamic>{
      'id': draft.id,
      'title': draft.title,
      'text': draft.text,
      'single': draft.single,
      'mode': draft.modeIndex,
      'page': draft.page,
      'strokes': _encodeStrokes(draft.strokes),
      'singlePage': draft.singlePage,
      'singleStrokes': _encodeStrokes(draft.singleStrokes),
      'sw': _r1(draft.sizeW),
      'sh': _r1(draft.sizeH),
      'time': draft.savedAt,
    };
  }

  static Map<int, List<Stroke>> _decodeStrokes(
      Map<String, dynamic> map, String key) {
    final Map<int, List<Stroke>> strokes = <int, List<Stroke>>{};
    final List<dynamic> pages =
        map[key] as List<dynamic>? ?? <dynamic>[];
    for (final dynamic pageEntry in pages) {
      final Map<String, dynamic> pageMap =
          pageEntry as Map<String, dynamic>;
      final int pageNumber = (pageMap['p'] as num).toInt();
      final List<Stroke> list = <Stroke>[];
      final List<dynamic> rawStrokes =
          pageMap['s'] as List<dynamic>? ?? <dynamic>[];
      for (final dynamic rawStroke in rawStrokes) {
        final Map<String, dynamic> sm = rawStroke as Map<String, dynamic>;
        final List<double> xs = (sm['x'] as List<dynamic>)
            .map((dynamic e) => (e as num).toDouble())
            .toList();
        final List<double> ys = (sm['y'] as List<dynamic>)
            .map((dynamic e) => (e as num).toDouble())
            .toList();
        final List<double> ws = (sm['w'] as List<dynamic>)
            .map((dynamic e) => (e as num).toDouble())
            .toList();
        if (xs.isEmpty || xs.length != ys.length || xs.length != ws.length) {
          continue;
        }
        final List<Offset> points = <Offset>[
          for (int i = 0; i < xs.length; i++) Offset(xs[i], ys[i])
        ];
        list.add(Stroke(points, ws));
      }
      if (list.isNotEmpty) {
        strokes[pageNumber] = list;
      }
    }
    return strokes;
  }

  /// 解析单份草稿 JSON（兼容旧单槽/单组格式：
  /// 旧草稿只有一组笔迹，按 single 标志归入对应模式组）
  static PracticeDraft? _decodeDraft(String raw) {
    final Map<String, dynamic> map =
        jsonDecode(raw) as Map<String, dynamic>;
    final String text = map['text'] as String? ?? '';
    final bool single = map['single'] as bool? ?? false;
    final Map<int, List<Stroke>> pageStrokes =
        _decodeStrokes(map, 'strokes');
    final Map<int, List<Stroke>> singleStrokes =
        _decodeStrokes(map, 'singleStrokes');
    if (!map.containsKey('singleStrokes') && single) {
      // 旧格式：单字草稿的笔迹存在 'strokes' 里，迁移到单字组
      singleStrokes.addAll(pageStrokes);
      pageStrokes.clear();
    }
    final int savedAt = (map['time'] as num?)?.toInt() ?? 0;
    final String title = map['title'] as String? ?? '';
    return PracticeDraft(
      id: (map['id'] as num?)?.toInt() ?? savedAt,
      title: title.isNotEmpty ? title : _fallbackTitle(text),
      text: text,
      single: single,
      modeIndex: (map['mode'] as num?)?.toInt() ?? 0,
      page: (map['page'] as num?)?.toInt() ?? 0,
      strokes: pageStrokes,
      singlePage: (map['singlePage'] as num?)?.toInt() ?? 0,
      singleStrokes: singleStrokes,
      sizeW: (map['sw'] as num?)?.toDouble() ?? 0,
      sizeH: (map['sh'] as num?)?.toDouble() ?? 0,
      savedAt: savedAt,
    );
  }
}

/// 全局草稿仓库单例
final DraftStore draftStore = DraftStore._();
