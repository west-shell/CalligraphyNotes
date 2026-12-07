import 'package:flutter/material.dart';

import '../custom_font_store.dart';
import '../font_repository.dart';
import '../settings_store.dart';
import '../smooth_scroll.dart';

final SmoothScrollController favoritesScroll = SmoothScrollController();
final SmoothScrollController customScroll = SmoothScrollController();
final SmoothScrollController builtinScroll = SmoothScrollController();

/// 字体页：顶部固定标题栏 + 添加按钮，收藏/自定义/内置三个分栏
class FontsScreen extends StatelessWidget {
  const FontsScreen({super.key});

  @override
  Widget build(BuildContext context) {
    return AnimatedBuilder(
      animation: Listenable.merge(<Listenable>[settings, customFontStore]),
      builder: (BuildContext context, Widget? child) {
        final List<FontInfo> favorites = <FontInfo>[
          for (final FontInfo font in FontRepository.fonts)
            if (settings.isFavoriteFont(font.id)) font,
        ];
        return DefaultTabController(
          length: 3,
          child: Column(
            children: <Widget>[
              // 顶部固定：标题 + 添加按钮
              Padding(
                padding: const EdgeInsets.fromLTRB(16, 8, 4, 0),
                child: Row(
                  children: <Widget>[
                    Expanded(
                      child: Text('字体',
                          style: Theme.of(context).textTheme.headline5),
                    ),
                    IconButton(
                      icon: const Icon(Icons.add_circle_outline),
                      tooltip: '添加自定义字体',
                      onPressed: () => _addFont(context),
                    ),
                  ],
                ),
              ),
              TabBar(
                labelColor: Theme.of(context).colorScheme.primary,
                tabs: const <Tab>[
                  Tab(text: '收藏'),
                  Tab(text: '自定义'),
                  Tab(text: '内置'),
                ],
              ),
              Expanded(
                child: TabBarView(
                  children: <Widget>[
                    _FontList(
                      controller: favoritesScroll,
                      fonts: favorites,
                      emptyText: '暂无收藏字体，点卡片右侧星标收藏',
                    ),
                    _FontList(
                      controller: customScroll,
                      fonts: FontRepository.customFonts,
                      emptyText: '暂无自定义字体，点右上角 ⊕ 导入',
                      custom: true,
                    ),
                    _FontList(
                      controller: builtinScroll,
                      fonts: FontRepository.builtIns,
                      emptyText: '',
                    ),
                  ],
                ),
              ),
            ],
          ),
        );
      },
    );
  }

  /// 从系统选择器导入；取消静默，成功/失败给 SnackBar 反馈
  static Future<void> _addFont(BuildContext context) async {
    final String? error = await customFontStore.add();
    if (!context.mounted) {
      return;
    }
    if (error == null) {
      return; // 用户取消
    }
    if (error.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('已添加并切换到新字体')),
      );
    } else {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(error)),
      );
    }
  }

  /// 删除前确认，避免误删
  static Future<void> _confirmDelete(
      BuildContext context, FontInfo font) async {
    final bool? ok = await showDialog<bool>(
      context: context,
      builder: (BuildContext ctx) => AlertDialog(
        title: const Text('删除字体'),
        content: Text('确定删除「${font.displayName}」吗？'),
        actions: <Widget>[
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: const Text('取消'),
          ),
          TextButton(
            onPressed: () => Navigator.pop(ctx, true),
            child: const Text('删除'),
          ),
        ],
      ),
    );
    if (ok == true) {
      await customFontStore.remove(font);
    }
  }
}

/// 单个分栏的字体列表；空时显示提示文案
class _FontList extends StatelessWidget {
  const _FontList({
    required this.controller,
    required this.fonts,
    required this.emptyText,
    this.custom = false,
  });

  final SmoothScrollController controller;
  final List<FontInfo> fonts;
  final String emptyText;
  final bool custom;

  @override
  Widget build(BuildContext context) {
    if (fonts.isEmpty && emptyText.isNotEmpty) {
      return Center(
        child: Text(
          emptyText,
          style: TextStyle(color: Theme.of(context).hintColor),
        ),
      );
    }
    return ListView(
      controller: controller,
      padding: const EdgeInsets.all(12),
      children: <Widget>[
        for (final FontInfo font in fonts)
          _FontCard(font: font, deletable: custom),
      ],
    );
  }
}

/// 单个字体卡片：点选切换；星标收藏；自定义字体带删除
class _FontCard extends StatelessWidget {
  const _FontCard({required this.font, this.deletable = false});

  final FontInfo font;
  final bool deletable;

  @override
  Widget build(BuildContext context) {
    final bool selected = settings.fontId == font.id;
    final bool favorite = settings.isFavoriteFont(font.id);
    return Card(
      color: selected
          ? Theme.of(context).colorScheme.primary.withOpacity(0.12)
          : null,
      child: ListTile(
        title: Text(font.displayName),
        subtitle: font.fontFamily == null
            ? const Text('默认系统字体')
            : Text(
                '永和九年，惠风和畅',
                style: TextStyle(fontFamily: font.fontFamily),
              ),
        trailing: Row(
          mainAxisSize: MainAxisSize.min,
          children: <Widget>[
            IconButton(
              icon: Icon(favorite ? Icons.star : Icons.star_border),
              tooltip: favorite ? '取消收藏' : '收藏',
              onPressed: () => settings.toggleFontFavorite(font.id),
            ),
            if (selected) const Icon(Icons.check),
            if (deletable)
              IconButton(
                icon: const Icon(Icons.delete_outline),
                tooltip: '删除字体',
                onPressed: () =>
                    FontsScreen._confirmDelete(context, font),
              ),
          ],
        ),
        onTap: () => settings.setFontId(font.id),
      ),
    );
  }
}
