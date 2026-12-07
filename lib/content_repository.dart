import 'package:flutter/services.dart' show rootBundle;

import 'models.dart';

/// 诗文内容仓库：按分类懒加载 assets/data 下的 JSON，内存缓存
class ContentRepository {
  final Map<PoemCategory, List<PoemItem>> _cache =
      <PoemCategory, List<PoemItem>>{};

  Future<List<PoemItem>> loadCategory(PoemCategory category) async {
    final List<PoemItem>? cached = _cache[category];
    if (cached != null) {
      return cached;
    }
    List<PoemItem> result = const <PoemItem>[];
    try {
      final String raw =
          await rootBundle.loadString('assets/data/${category.fileName}');
      // 赋稳定 id（'<分类名>:<序号>'）供收藏使用
      final List<PoemItem> decoded = decodePoems(raw);
      result = <PoemItem>[
        for (int i = 0; i < decoded.length; i++)
          PoemItem(decoded[i].title, decoded[i].author, decoded[i].text,
              '${category.name}:$i'),
      ];
    } catch (_) {
      // 资源缺失时返回空列表，由界面展示空态
    }
    _cache[category] = result;
    return result;
  }

  /// 今日一帖：唐诗 + 宋词池按年内天数轮换，加载失败回退《静夜思》
  Future<PoemItem> dailyPoem() async {
    final List<PoemItem> pool = <PoemItem>[
      ...await loadCategory(PoemCategory.tang),
      ...await loadCategory(PoemCategory.song),
    ];
    if (pool.isEmpty) {
      return const PoemItem(
        '静夜思',
        '李白',
        '床前明月光，疑是地上霜。\n举头望明月，低头思故乡。',
      );
    }
    final int day = DateTime.now().difference(DateTime(2026)).inDays;
    return pool[day % pool.length];
  }

  /// 按练习文本反查诗文标题，找不到返回 null
  Future<String?> titleFor(String text) async {
    final String target = text.trim();
    if (target.isEmpty) {
      return null;
    }
    for (final PoemCategory category in PoemCategory.values) {
      final List<PoemItem> poems = await loadCategory(category);
      for (final PoemItem poem in poems) {
        if (poem.text.trim() == target && poem.title.isNotEmpty) {
          return poem.title;
        }
      }
    }
    return null;
  }
}

final ContentRepository contentRepo = ContentRepository();
