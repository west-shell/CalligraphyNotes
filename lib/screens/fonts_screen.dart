import 'package:flutter/material.dart';

import '../custom_font_store.dart';
import '../font_repository.dart';
import '../settings_store.dart';
import '../smooth_scroll.dart';

/// 全局共享：字体 3 个分栏列表的平滑滚轮控制器（多 position 可共存）
final SmoothScrollController fontsScroll = SmoothScrollController();

/// 字体页：仿文库样式，收藏/自定义/内置分栏；
/// 添加自定义字体按钮固定在自定义分栏底部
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
                      fonts: favorites,
                      emptyText: '暂无收藏字体，点列表右侧星标收藏',
                    ),
                    // 自定义分栏：列表 + 底部固定添加按钮
                    Column(
                      children: <Widget>[
                        Expanded(
                          child: _FontList(
                            fonts: FontRepository.customFonts,
                            emptyText: '暂无自定义字体',
                            deletable: true,
                          ),
                        ),
                        const Divider(height: 1),
                        SizedBox(
                          width: double.infinity,
                          child: TextButton.icon(
                            onPressed: () => _addFont(context),
                            icon: const Icon(Icons.add_circle_outline),
                            label: const Text('添加自定义字体'),
                          ),
                        ),
                      ],
                    ),
                    _FontList(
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

  /// 重命名字体；弹窗内提示字体文件内部记录的字体名
  static Future<void> _renameFont(
      BuildContext context, FontInfo font) async {
    final String? internal = await customFontStore.internalNameOf(font);
    if (!context.mounted) {
      return;
    }
    final String? newName = await showDialog<String>(
      context: context,
      builder: (BuildContext ctx) =>
          _RenameDialog(font: font, internalName: internal),
    );
    if (newName != null && newName.isNotEmpty && newName != font.displayName) {
      await customFontStore.rename(font, newName);
    }
  }
}

/// 单个分栏的字体列表：仿文库样式（分隔线列表）；空时显示提示文案
class _FontList extends StatelessWidget {
  const _FontList({
    required this.fonts,
    required this.emptyText,
    this.deletable = false,
  });

  final List<FontInfo> fonts;
  final String emptyText;
  final bool deletable;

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
    return ListView.separated(
      controller: fontsScroll,
      itemCount: fonts.length,
      separatorBuilder: (BuildContext context, int index) =>
          const Divider(height: 1),
      itemBuilder: (BuildContext context, int index) {
        final FontInfo font = fonts[index];
        return _FontTile(font: font, deletable: deletable);
      },
    );
  }
}

/// 单个字体行：点选切换；星标收藏；自定义字体带删除
class _FontTile extends StatelessWidget {
  const _FontTile({required this.font, this.deletable = false});

  final FontInfo font;
  final bool deletable;

  @override
  Widget build(BuildContext context) {
    final bool selected = settings.fontId == font.id;
    final bool favorite = settings.isFavoriteFont(font.id);
    return ListTile(
      tileColor: selected
          ? Theme.of(context).colorScheme.primary.withOpacity(0.12)
          : null,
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
          Radio<bool>(
            value: true,
            groupValue: selected,
            fillColor: MaterialStateProperty.resolveWith<Color?>(
              (Set<MaterialState> states) => states
                      .contains(MaterialState.selected)
                  ? Colors.blue
                  : null,
            ),
            onChanged: (bool? value) => settings.setFontId(font.id),
          ),
          if (deletable)
            PopupMenuButton<String>(
              icon: const Icon(Icons.more_vert),
              tooltip: '更多操作',
              onSelected: (String action) {
                if (action == 'rename') {
                  FontsScreen._renameFont(context, font);
                } else if (action == 'delete') {
                  FontsScreen._confirmDelete(context, font);
                }
              },
              itemBuilder: (BuildContext context) => <PopupMenuEntry<String>>[
                const PopupMenuItem<String>(
                  value: 'rename',
                  child: Text('重命名'),
                ),
                const PopupMenuItem<String>(
                  value: 'delete',
                  child: Text('删除'),
                ),
              ],
            ),
        ],
      ),
      onTap: () => settings.setFontId(font.id),
    );
  }
}

/// 重命名对话框：controller 由 State 持有并随卸载释放，
/// 避免 dialog 返回后立即 dispose 触发 "used after being disposed" 断言
class _RenameDialog extends StatefulWidget {
  const _RenameDialog({required this.font, this.internalName});

  final FontInfo font;
  final String? internalName;

  @override
  State<_RenameDialog> createState() => _RenameDialogState();
}

class _RenameDialogState extends State<_RenameDialog> {
  late final TextEditingController _controller;

  @override
  void initState() {
    super.initState();
    _controller = TextEditingController(text: widget.font.displayName);
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final String? internal = widget.internalName;
    return AlertDialog(
      title: const Text('重命名字体'),
      content: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: <Widget>[
          TextField(
            controller: _controller,
            autofocus: true,
            decoration: const InputDecoration(labelText: '显示名称'),
          ),
          if (internal != null && internal.isNotEmpty)
            Padding(
              padding: const EdgeInsets.only(top: 10),
              child: GestureDetector(
                // 点击内部字体名自动填充到输入框
                onTap: () {
                  _controller.text = internal;
                  _controller.selection = TextSelection.collapsed(
                      offset: _controller.text.length);
                },
                child: Text(
                  '内部字体名：$internal（点击填充）',
                  style: TextStyle(
                    color: Theme.of(context).hintColor,
                    fontSize: 12,
                  ),
                ),
              ),
            ),
        ],
      ),
      actions: <Widget>[
        TextButton(
          onPressed: () => Navigator.pop(context, null),
          child: const Text('取消'),
        ),
        TextButton(
          onPressed: () => Navigator.pop(context, _controller.text.trim()),
          child: const Text('确定'),
        ),
      ],
    );
  }
}
