import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'models.dart';
import 'settings_store.dart';

const String _customsKey = 'poem_customs';

/// 自定义诗文仓库：用户添加的诗文，SharedPreferences 持久化（JSON 条目）
class CustomPoemStore extends ChangeNotifier {
  final List<PoemItem> customs = <PoemItem>[];

  /// 启动时恢复持久化的自定义诗文（幂等）
  Future<void> load() async {
    final SharedPreferences prefs = await SharedPreferences.getInstance();
    final List<String>? saved = prefs.getStringList(_customsKey);
    customs.clear();
    if (saved != null) {
      for (final String raw in saved) {
        try {
          final Map<String, dynamic> map =
              jsonDecode(raw) as Map<String, dynamic>;
          customs.add(PoemItem(
            map['title'] as String? ?? '',
            map['author'] as String? ?? '',
            map['text'] as String? ?? '',
            map['id'] as String? ?? '',
          ));
        } catch (_) {
          // 无效条目跳过
        }
      }
    }
    notifyListeners();
  }

  /// 添加自定义诗文（id 用时间戳保证唯一且稳定）
  Future<void> add(String title, String author, String text) async {
    customs.add(PoemItem(
      title,
      author,
      text,
      'custom:${DateTime.now().microsecondsSinceEpoch}',
    ));
    await _save();
    notifyListeners();
  }

  /// 删除自定义诗文；若已被收藏则同步取消收藏
  Future<void> remove(String id) async {
    customs.removeWhere((PoemItem poem) => poem.id == id);
    if (settings.isFavoritePoem(id)) {
      settings.togglePoemFavorite(id);
    }
    await _save();
    notifyListeners();
  }

  Future<void> _save() async {
    final SharedPreferences prefs = await SharedPreferences.getInstance();
    await prefs.setStringList(_customsKey, <String>[
      for (final PoemItem poem in customs)
        jsonEncode(<String, String>{
          'id': poem.id,
          'title': poem.title,
          'author': poem.author,
          'text': poem.text,
        }),
    ]);
  }
}

final CustomPoemStore customPoemStore = CustomPoemStore();
