import 'package:flutter/material.dart';

import '../custom_font_store.dart';
import '../font_repository.dart';
import '../settings_store.dart';
import '../smooth_scroll.dart';

/// 全局共享：字体 3 个分栏列表的平滑滚轮控制器（多 position 可共存）
final SmoothScrollController fontsScroll = SmoothScrollController();

/// 推荐标签词典：标签 -> 命中关键词（匹配字体显示名/文件名，不区分大小写）
const List<(String, List<String>)> _tagRules = <(String, List<String>)>[
  ('楷书', <String>['楷', 'kai']),
  ('行书', <String>['行', 'xing']),
  ('草书', <String>['草', 'cao']),
  ('隶书', <String>['隶']),
  ('篆书', <String>['篆']),
  ('宋体', <String>['宋', 'song']),
  ('仿宋', <String>['仿宋', 'fangsong']),
  ('黑体', <String>['黑', 'hei']),
  ('圆体', <String>['圆', 'yuan']),
  ('魏碑', <String>['魏']),
  ('瘦金体', <String>['瘦金']),
  ('硬笔', <String>['硬笔', 'yingbi']),
  ('毛笔', <String>['毛笔', 'maobi']),
  ('田英章', <String>['田英章']),
  ('荆霄鹏', <String>['荆霄鹏']),
  ('吴玉生', <String>['吴玉生']),
  ('庞中华', <String>['庞中华']),
  ('卢中南', <String>['卢中南']),
  ('司马彦', <String>['司马彦']),
  ('顾仲安', <String>['顾仲安']),
  ('启功', <String>['启功']),
];

/// 依据字体名/文件名匹配出的推荐标签（书体、笔型、常见作者）
List<String> _suggestedTags(FontInfo font) {
  final String text = '${font.displayName} ${font.id}'.toLowerCase();
  final List<String> tags = <String>[];
  for (final (String, List<String>) rule in _tagRules) {
    for (final String keyword in rule.$2) {
      if (text.contains(keyword.toLowerCase())) {
        tags.add(rule.$1);
        break;
      }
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
  // 标签栏多选（AND 组合筛选）
  final Set<String> _selectedTags = <String>{};

  @override
  void dispose() {
    _search.dispose();
    super.dispose();
  }

  /// 命中全部选中标签（AND）；未选标签时恒真
  bool _tagMatches(FontInfo font) {
    for (final String tag in _selectedTags) {
      if (!customFontStore.tagsOf(font).contains(tag)) {
        return false;
      }
    }
    return true;
  }

  /// 名称或标签命中搜索词（大小写不敏感），且命中全部选中标签
  bool _matches(FontInfo font) {
    if (!_tagMatches(font)) {
      return false;
    }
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
        final List<FontInfo> allFonts = FontRepository.fonts;
        // 剔除已无字体持有的选中标签（如对应字体被删除）
        final Set<String> allTagSet = <String>{
          for (final FontInfo font in allFonts) ...customFontStore.tagsOf(font),
        };
        _selectedTags.removeWhere((String tag) => !allTagSet.contains(tag));
        final bool filtering = _selectedTags.isNotEmpty;
        // 标签栏 = 当前选中组合下仍有字体持有的标签（冲突标签自动消失）
        final List<String> availableTags = <String>[];
        for (final FontInfo font in allFonts) {
          if (!_tagMatches(font)) {
            continue;
          }
          for (final String tag in customFontStore.tagsOf(font)) {
            if (!availableTags.contains(tag)) {
              availableTags.add(tag);
            }
          }
        }
        final List<FontInfo> favorites = <FontInfo>[
          for (final FontInfo font in allFonts)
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
        final String emptyHint =
            (searching || filtering) ? '无匹配字体' : '暂无字体';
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
              if (availableTags.isNotEmpty)
                SizedBox(
                  height: 44,
                  child: ListView(
                    scrollDirection: Axis.horizontal,
                    padding: const EdgeInsets.symmetric(horizontal: 12),
                    children: <Widget>[
                      for (final String tag in availableTags)
                        Padding(
                          padding: const EdgeInsets.symmetric(
                              horizontal: 4, vertical: 4),
                          child: FilterChip(
                            label: Text(tag),
                            selected: _selectedTags.contains(tag),
                            tooltip: _selectedTags.contains(tag)
                                ? '取消筛选'
                                : '按此标签筛选',
                            onSelected: (_) {
                              setState(() {
                                if (_selectedTags.contains(tag)) {
                                  _selectedTags.remove(tag);
                                } else {
                                  _selectedTags.add(tag);
                                }
                              });
                            },
                          ),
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
                      fonts: favorites,
                      emptyText: emptyHint == '无匹配字体'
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
                                emptyHint == '无匹配字体'
                                    ? '无匹配字体'
                                    : '暂无自定义字体',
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
                      emptyText:
                          emptyHint == '无匹配字体' ? '无匹配字体' : '',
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

  /// 编辑字体标签：推荐标签一键增删 + 自定义输入
  static Future<void> _editTags(BuildContext context, FontInfo font) async {
    final List<String>? tags = await showDialog<List<String>>(
      context: context,
      builder: (BuildContext ctx) =>
          _TagsDialog(font: font, suggestions: _suggestedTags(font)),
    );
    if (tags == null) {
      return; // 取消
    }
    await customFontStore.setTags(font, tags);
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

/// 标签编辑对话框：推荐标签以 chip 展示一键增删，
/// 首次编辑预选名称匹配出的推荐项；可输入自定义标签（回车添加）
class _TagsDialog extends StatefulWidget {
  const _TagsDialog({required this.font, required this.suggestions});

  final FontInfo font;
  final List<String> suggestions;

  @override
  State<_TagsDialog> createState() => _TagsDialogState();
}

class _TagsDialogState extends State<_TagsDialog> {
  final Set<String> _tags = <String>{};
  late final TextEditingController _controller;

  @override
  void initState() {
    super.initState();
    _tags.addAll(customFontStore.tagsOf(widget.font));
    if (_tags.isEmpty) {
      // 首次编辑：预选名称匹配出的推荐标签，可手动取消
      _tags.addAll(widget.suggestions);
    }
    _controller = TextEditingController();
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  void _toggle(String tag) {
    setState(() {
      if (_tags.contains(tag)) {
        _tags.remove(tag);
      } else if (_tags.length < 6) {
        _tags.add(tag);
      }
    });
  }

  void _addTyped() {
    final String tag = _controller.text.trim();
    if (tag.isEmpty || tag.length > 10) {
      _controller.clear();
      return;
    }
    _controller.clear();
    if (_tags.length >= 6 && !_tags.contains(tag)) {
      return;
    }
    setState(() => _tags.add(tag));
  }

  @override
  Widget build(BuildContext context) {
    final List<String> customs = _tags
        .where((String tag) => !widget.suggestions.contains(tag))
        .toList();
    return AlertDialog(
      title: const Text('编辑标签'),
      content: SizedBox(
        width: double.maxFinite,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: <Widget>[
            if (widget.suggestions.isNotEmpty)
              Wrap(
                spacing: 6,
                children: <Widget>[
                  for (final String tag in widget.suggestions)
                    FilterChip(
                      label: Text(tag),
                      selected: _tags.contains(tag),
                      onSelected: (_) => _toggle(tag),
                    ),
                ],
              ),
            if (customs.isNotEmpty)
              Padding(
                padding:
                    EdgeInsets.only(top: widget.suggestions.isEmpty ? 0 : 8),
                child: Wrap(
                  spacing: 6,
                  children: <Widget>[
                    for (final String tag in customs)
                      InputChip(
                        label: Text(tag),
                        onDeleted: () => _toggle(tag),
                      ),
                  ],
                ),
              ),
            Padding(
              padding: const EdgeInsets.only(top: 8),
              child: TextField(
                controller: _controller,
                autofocus: true,
                onSubmitted: (_) => _addTyped(),
                decoration: InputDecoration(
                  isDense: true,
                  labelText: '自定义标签（回车添加）',
                  suffixIcon: IconButton(
                    icon: const Icon(Icons.add),
                    onPressed: _addTyped,
                  ),
                ),
              ),
            ),
            Padding(
              padding: const EdgeInsets.only(top: 8),
              child: Text(
                '最多 6 个，每个不超过 10 字；可在字体页搜索',
                style: TextStyle(
                  color: Theme.of(context).hintColor,
                  fontSize: 12,
                ),
              ),
            ),
          ],
        ),
      ),
      actions: <Widget>[
        TextButton(
          onPressed: () => Navigator.pop(context),
          child: const Text('取消'),
        ),
        TextButton(
          onPressed: () => Navigator.pop(context, _tags.toList()),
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
