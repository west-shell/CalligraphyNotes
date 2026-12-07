import 'package:flutter/material.dart';

import '../custom_font_store.dart';
import '../font_repository.dart';
import '../settings_store.dart';
import '../smooth_scroll.dart';

/// 全局共享：字体 3 个分栏列表的平滑滚轮控制器（多 position 可共存）
final SmoothScrollController fontsScroll = SmoothScrollController();

/// 解析标签输入：按中英文逗号/顿号/分号/空白切分，
/// 去重去空，最多 6 个、每个不超过 10 字
List<String> _parseTags(String raw) {
  final List<String> tags = <String>[];
  for (final String part in raw.split(RegExp(r'[，,、;；\s]+'))) {
    final String tag = part.trim();
    if (tag.isNotEmpty && tag.length <= 10 && !tags.contains(tag)) {
      tags.add(tag);
    }
    if (tags.length >= 6) {
      break;
    }
  }
  return tags;
}

/// 字体页：搜索 + 收藏/自定义/内置分栏（仿文库样式）；
/// 搜索匹配字体名称与标签；自定义分栏底部固定添加按钮
class FontsScreen extends StatefulWidget {
  const FontsScreen({super.key});

  @override
  State<FontsScreen> createState() => _FontsScreenState();
}

class _FontsScreenState extends State<FontsScreen> {
  final TextEditingController _search = TextEditingController();
  String _query = '';

  @override
  void dispose() {
    _search.dispose();
    super.dispose();
  }

  /// 名称或标签命中搜索词（大小写不敏感）
  bool _matches(FontInfo font) {
    if (_query.isEmpty) {
      return true;
    }
    final String query = _query.toLowerCase();
    if (font.displayName.toLowerCase().contains(query)) {
      return true;
    }
    return customFontStore
        .tagsOf(font)
        .any((String tag) => tag.toLowerCase().contains(query));
  }

  @override
  Widget build(BuildContext context) {
    return AnimatedBuilder(
      animation: Listenable.merge(<Listenable>[settings, customFontStore]),
      builder: (BuildContext context, Widget? child) {
        final bool searching = _query.isNotEmpty;
        final List<FontInfo> favorites = <FontInfo>[
          for (final FontInfo font in FontRepository.fonts)
            if (settings.isFavoriteFont(font.id) && _matches(font)) font,
        ];
        final List<FontInfo> custom = <FontInfo>[
          for (final FontInfo font in FontRepository.customFonts)
            if (_matches(font)) font,
        ];
        final List<FontInfo> builtIns = <FontInfo>[
          for (final FontInfo font in FontRepository.builtIns)
            if (_matches(font)) font,
        ];
        return DefaultTabController(
          length: 3,
          child: Column(
            children: <Widget>[
              Padding(
                padding: const EdgeInsets.fromLTRB(16, 8, 16, 4),
                child: TextField(
                  controller: _search,
                  onChanged: (String value) =>
                      setState(() => _query = value.trim()),
                  decoration: InputDecoration(
                    isDense: true,
                    hintText: '搜索字体名称或标签',
                    prefixIcon: const Icon(Icons.search),
                    suffixIcon: _query.isEmpty
                        ? null
                        : IconButton(
                            icon: const Icon(Icons.close),
                            tooltip: '清空搜索',
                            onPressed: () {
                              _search.clear();
                              setState(() => _query = '');
                            },
                          ),
                    border: OutlineInputBorder(
                      borderRadius: BorderRadius.circular(10),
                    ),
                  ),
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
                      fonts: favorites,
                      emptyText: searching
                          ? '无匹配字体'
                          : '暂无收藏字体，点列表右侧星标收藏',
                    ),
                    // 自定义分栏：列表 + 底部固定添加按钮
                    Column(
                      children: <Widget>[
                        Expanded(
                          child: _FontList(
                            fonts: custom,
                            emptyText:
                                searching ? '无匹配字体' : '暂无自定义字体',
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
                      fonts: builtIns,
                      emptyText: searching ? '无匹配字体' : '',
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

  /// 从系统选择器批量导入；取消静默，其余给 SnackBar 反馈
  static Future<void> _addFont(BuildContext context) async {
    final String? message = await customFontStore.add();
    if (!context.mounted || message == null || message.isEmpty) {
      return; // 用户取消
    }
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(content: Text(message)),
    );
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

  /// 编辑字体标签；确定后解析并保存
  static Future<void> _editTags(BuildContext context, FontInfo font) async {
    final String? raw = await showDialog<String>(
      context: context,
      builder: (BuildContext ctx) => _TagsDialog(font: font),
    );
    if (raw == null) {
      return; // 取消
    }
    await customFontStore.setTags(font, _parseTags(raw));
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

/// 单个字体行：点选切换；星标收藏；预览下展示标签；
/// ⋮ 菜单：编辑标签（全部字体）/ 重命名、删除（自定义字体）
class _FontTile extends StatelessWidget {
  const _FontTile({required this.font, this.deletable = false});

  final FontInfo font;
  final bool deletable;

  @override
  Widget build(BuildContext context) {
    final bool selected = settings.fontId == font.id;
    final bool favorite = settings.isFavoriteFont(font.id);
    final List<String> tags = customFontStore.tagsOf(font);
    return ListTile(
      tileColor: selected
          ? Theme.of(context).colorScheme.primary.withOpacity(0.12)
          : null,
      title: Text(font.displayName),
      subtitle: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: <Widget>[
          if (font.fontFamily == null)
            const Text('默认系统字体')
          else
            Text(
              '永和九年，惠风和畅',
              style: TextStyle(fontFamily: font.fontFamily),
            ),
          if (tags.isNotEmpty)
            Padding(
              padding: const EdgeInsets.only(top: 4),
              child: Wrap(
                spacing: 4,
                runSpacing: 2,
                children: <Widget>[
                  for (final String tag in tags) _TagChip(tag),
                ],
              ),
            ),
        ],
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
            fillColor: WidgetStateProperty.resolveWith<Color?>(
              (Set<WidgetState> states) => states
                      .contains(WidgetState.selected)
                  ? Colors.blue
                  : null,
            ),
            onChanged: (bool? value) => settings.setFontId(font.id),
          ),
          PopupMenuButton<String>(
            icon: const Icon(Icons.more_vert),
            tooltip: '更多操作',
            onSelected: (String action) {
              if (action == 'tags') {
                _FontsScreenState._editTags(context, font);
              } else if (action == 'rename') {
                _FontsScreenState._renameFont(context, font);
              } else if (action == 'delete') {
                _FontsScreenState._confirmDelete(context, font);
              }
            },
            itemBuilder: (BuildContext context) => <PopupMenuEntry<String>>[
              const PopupMenuItem<String>(
                value: 'tags',
                child: Text('编辑标签'),
              ),
              if (deletable) ...<PopupMenuEntry<String>>[
                const PopupMenuItem<String>(
                  value: 'rename',
                  child: Text('重命名'),
                ),
                const PopupMenuItem<String>(
                  value: 'delete',
                  child: Text('删除'),
                ),
              ],
            ],
          ),
        ],
      ),
      onTap: () => settings.setFontId(font.id),
    );
  }
}

/// 小号标签 chip
class _TagChip extends StatelessWidget {
  const _TagChip(this.label);

  final String label;

  @override
  Widget build(BuildContext context) {
    final ColorScheme scheme = Theme.of(context).colorScheme;
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 1),
      decoration: BoxDecoration(
        color: scheme.primary.withOpacity(0.08),
        borderRadius: BorderRadius.circular(4),
      ),
      child: Text(
        label,
        style: TextStyle(
          fontSize: 11,
          color: scheme.primary.withOpacity(0.9),
        ),
      ),
    );
  }
}

/// 标签编辑对话框：逗号/顿号/空格分隔多标签
class _TagsDialog extends StatefulWidget {
  const _TagsDialog({required this.font});

  final FontInfo font;

  @override
  State<_TagsDialog> createState() => _TagsDialogState();
}

class _TagsDialogState extends State<_TagsDialog> {
  late final TextEditingController _controller;

  @override
  void initState() {
    super.initState();
    _controller = TextEditingController(
      text: customFontStore.tagsOf(widget.font).join('，'),
    );
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      title: const Text('编辑标签'),
      content: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: <Widget>[
          TextField(
            controller: _controller,
            autofocus: true,
            decoration: const InputDecoration(
              labelText: '标签',
              hintText: '如：楷书、硬笔、临摹',
            ),
          ),
          Padding(
            padding: const EdgeInsets.only(top: 10),
            child: Text(
              '用逗号分隔，最多 6 个，每个不超过 10 字；可在字体页搜索',
              style: TextStyle(
                color: Theme.of(context).hintColor,
                fontSize: 12,
              ),
            ),
          ),
        ],
      ),
      actions: <Widget>[
        TextButton(
          onPressed: () => Navigator.pop(context),
          child: const Text('取消'),
        ),
        TextButton(
          onPressed: () => Navigator.pop(context, _controller.text),
          child: const Text('确定'),
        ),
      ],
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
