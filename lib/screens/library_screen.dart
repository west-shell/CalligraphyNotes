import 'package:flutter/material.dart';

import '../content_repository.dart';
import '../custom_poem_store.dart';
import '../models.dart';
import '../settings_store.dart';
import '../smooth_scroll.dart';
import 'home_screen.dart' show navigateToPractice;

/// 全局共享：文库各分栏列表的平滑滚轮控制器（多 position 可共存）
final SmoothScrollController libraryScroll = SmoothScrollController();

/// 全部分类预加载（内部有缓存，收藏分栏复用），顶层 future 避免重建闪烁
final Future<List<List<PoemItem>>> _allCategories =
    Future.wait(<Future<List<PoemItem>>>[
  for (final PoemCategory category in PoemCategory.values)
    contentRepo.loadCategory(category),
]);

/// 文库：搜索 + 收藏/自定义/分类 Tab + 诗文列表；
/// 输入搜索词时整库检索（标题/作者/内容），清空恢复分栏
class LibraryScreen extends StatefulWidget {
  const LibraryScreen({super.key});

  @override
  State<LibraryScreen> createState() => _LibraryScreenState();
}

class _LibraryScreenState extends State<LibraryScreen> {
  final TextEditingController _search = TextEditingController();
  String _query = '';

  @override
  void dispose() {
    _search.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return AnimatedBuilder(
      animation: Listenable.merge(<Listenable>[settings, customPoemStore]),
      builder: (BuildContext context, Widget? child) {
        final bool searching = _query.isNotEmpty;
        return Column(
          children: <Widget>[
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 8, 16, 4),
              child: TextField(
                controller: _search,
                onChanged: (String value) =>
                    setState(() => _query = value.trim()),
                decoration: InputDecoration(
                  isDense: true,
                  hintText: '搜索标题、作者或内容',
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
            Expanded(
              child: searching
                  ? _SearchResults(query: _query)
                  : DefaultTabController(
                      length: PoemCategory.values.length + 2,
                      child: Column(
                        children: <Widget>[
                          TabBar(
                            isScrollable: true,
                            tabs: <Tab>[
                              const Tab(text: '收藏'),
                              const Tab(text: '自定义'),
                              for (final PoemCategory category
                                  in PoemCategory.values)
                                Tab(text: category.label),
                            ],
                          ),
                          Expanded(
                            child: TabBarView(
                              children: <Widget>[
                                const _FavoritesList(),
                                _CustomList(),
                                for (final PoemCategory category
                                    in PoemCategory.values)
                                  _CategoryList(category: category),
                              ],
                            ),
                          ),
                        ],
                      ),
                    ),
            ),
          ],
        );
      },
    );
  }
}

/// 待删除诗文 id（弹窗确认期间行可能重建，用静态变量传递）
String? _pendingDeleteId;

/// 添加自定义诗文
Future<void> _addPoem(BuildContext context) async {
  final _PoemInput? input = await showDialog<_PoemInput>(
    context: context,
    builder: (BuildContext ctx) => const _AddPoemDialog(),
  );
  if (input != null && input.text.trim().isNotEmpty) {
    await customPoemStore.add(input.title.trim(), '', input.text.trim());
  }
}

/// 删除自定义诗文（二次确认）
Future<void> _confirmDelete(BuildContext context) async {
  final PoemItem poem = customPoemStore.customs.firstWhere(
    (PoemItem p) => p.id == _pendingDeleteId,
    orElse: () => const PoemItem('', '', ''),
  );
  final bool? ok = await showDialog<bool>(
    context: context,
    builder: (BuildContext context) => AlertDialog(
      title: const Text('删除诗文'),
      content: Text('删除后无法恢复，确定删除「${poem.title.isEmpty ? '无题' : poem.title}」吗？'),
      actions: <Widget>[
        TextButton(
          onPressed: () => Navigator.of(context).pop(false),
          child: const Text('取消'),
        ),
        TextButton(
          onPressed: () => Navigator.of(context).pop(true),
          child: Text('删除',
              style:
                  TextStyle(color: Theme.of(context).colorScheme.error)),
        ),
      ],
    ),
  );
  if (ok == true && poem.id.isNotEmpty) {
    await customPoemStore.remove(poem.id);
  }
}

/// 搜索结果：整库检索（内置全部分类 + 自定义），匹配标题/作者/内容
class _SearchResults extends StatelessWidget {
  const _SearchResults({required this.query});

  final String query;

  @override
  Widget build(BuildContext context) {
    final String q = query.toLowerCase();
    bool match(PoemItem poem) =>
        poem.title.toLowerCase().contains(q) ||
        poem.author.toLowerCase().contains(q) ||
        poem.text.toLowerCase().contains(q);
    return FutureBuilder<List<List<PoemItem>>>(
      future: _allCategories,
      builder: (BuildContext context,
          AsyncSnapshot<List<List<PoemItem>>> snapshot) {
        if (snapshot.connectionState != ConnectionState.done) {
          return const Center(child: CircularProgressIndicator());
        }
        final List<PoemItem> results = <PoemItem>[
          for (final List<PoemItem> poems
              in snapshot.data ?? const <List<PoemItem>>[])
            for (final PoemItem poem in poems)
              if (match(poem)) poem,
          for (final PoemItem poem in customPoemStore.customs)
            if (match(poem)) poem,
        ];
        if (results.isEmpty) {
          return Center(child: Text('未找到「$query」相关诗文'));
        }
        return _PoemList(poems: results, emptyText: '');
      },
    );
  }
}

/// 收藏分栏：全部内置 + 自定义中已收藏的诗文
class _FavoritesList extends StatelessWidget {
  const _FavoritesList();

  @override
  Widget build(BuildContext context) {
    return FutureBuilder<List<List<PoemItem>>>(
      future: _allCategories,
      builder: (BuildContext context,
          AsyncSnapshot<List<List<PoemItem>>> snapshot) {
        if (snapshot.connectionState != ConnectionState.done) {
          return const Center(child: CircularProgressIndicator());
        }
        final List<PoemItem> favorites = <PoemItem>[
          for (final List<PoemItem> poems
              in snapshot.data ?? const <List<PoemItem>>[])
            for (final PoemItem poem in poems)
              if (settings.isFavoritePoem(poem.id)) poem,
          for (final PoemItem poem in customPoemStore.customs)
            if (settings.isFavoritePoem(poem.id)) poem,
        ];
        return _PoemList(
          poems: favorites,
          emptyText: '暂无收藏诗文，点列表右侧星标收藏',
        );
      },
    );
  }
}

/// 自定义分栏：列表 + 底部固定添加按钮
class _CustomList extends StatelessWidget {
  @override
  Widget build(BuildContext context) {
    return Column(
      children: <Widget>[
        Expanded(
          child: _PoemList(
            poems: customPoemStore.customs,
            emptyText: '暂无自定义诗文',
            deletable: true,
          ),
        ),
        const Divider(height: 1),
        SizedBox(
          width: double.infinity,
          child: TextButton.icon(
            onPressed: () => _addPoem(context),
            icon: const Icon(Icons.add_circle_outline),
            label: const Text('添加诗文'),
          ),
        ),
      ],
    );
  }
}

/// 单个分类的内置诗文列表
class _CategoryList extends StatelessWidget {
  final PoemCategory category;

  const _CategoryList({required this.category});

  @override
  Widget build(BuildContext context) {
    return FutureBuilder<List<PoemItem>>(
      future: contentRepo.loadCategory(category),
      builder:
          (BuildContext context, AsyncSnapshot<List<PoemItem>> snapshot) {
        if (snapshot.connectionState != ConnectionState.done) {
          return const Center(child: CircularProgressIndicator());
        }
        final List<PoemItem> poems =
            snapshot.data ?? const <PoemItem>[];
        if (poems.isEmpty) {
          return const Center(child: Text('暂无内容'));
        }
        return _PoemList(poems: poems, emptyText: '');
      },
    );
  }
}

/// 诗文列表：分隔线样式；空时显示提示文案
class _PoemList extends StatelessWidget {
  const _PoemList({
    required this.poems,
    required this.emptyText,
    this.deletable = false,
  });

  final List<PoemItem> poems;
  final String emptyText;
  final bool deletable;

  @override
  Widget build(BuildContext context) {
    if (poems.isEmpty) {
      if (emptyText.isEmpty) {
        return const SizedBox.shrink();
      }
      return Center(child: Text(emptyText));
    }
    return ListView.separated(
      controller: libraryScroll,
      itemCount: poems.length,
      separatorBuilder: (BuildContext context, int index) =>
          const Divider(height: 1),
      itemBuilder: (BuildContext context, int index) {
        final PoemItem poem = poems[index];
        return _PoemTile(poem: poem, deletable: deletable);
      },
    );
  }
}

/// 单个诗文行：标题 + 首行内容 + 星标收藏 + 字数；
/// 自定义诗文带 ⋮ 菜单（删除）
class _PoemTile extends StatelessWidget {
  const _PoemTile({required this.poem, this.deletable = false});

  final PoemItem poem;
  final bool deletable;

  @override
  Widget build(BuildContext context) {
    final bool favorite = settings.isFavoritePoem(poem.id);
    final String titleText = poem.title.isEmpty ? '无题' : poem.title;
    final TextStyle? authorStyle = Theme.of(context)
        .textTheme
        .bodySmall
        ?.copyWith(
            color: Theme.of(context)
                .colorScheme
                .onSurface
                .withOpacity(0.5));
    return ListTile(
      title: poem.author.isEmpty
          ? Text(
              titleText,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
            )
          : Text.rich(
              TextSpan(
                children: <InlineSpan>[
                  TextSpan(text: titleText),
                  TextSpan(text: ' · ${poem.author}', style: authorStyle),
                ],
              ),
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
            ),
      subtitle: Text(
        poem.text,
        maxLines: 1,
        overflow: TextOverflow.ellipsis,
      ),
      trailing: Row(
        mainAxisSize: MainAxisSize.min,
        children: <Widget>[
          Text(
            '${poem.text.replaceAll(RegExp(r'\s'), '').length}字',
            style: Theme.of(context)
                .textTheme
                .bodySmall
                ?.copyWith(
                    color: Theme.of(context)
                        .colorScheme
                        .onSurface
                        .withOpacity(0.5)),
          ),
          if (deletable)
            PopupMenuButton<String>(
              icon: const Icon(Icons.more_vert),
              tooltip: '更多操作',
              onSelected: (String action) {
                if (action == 'delete') {
                  _pendingDeleteId = poem.id;
                  _confirmDelete(context);
                }
              },
              itemBuilder: (BuildContext context) =>
                  <PopupMenuEntry<String>>[
                const PopupMenuItem<String>(
                  value: 'delete',
                  child: Text('删除'),
                ),
              ],
            ),
          IconButton(
            icon: Icon(favorite ? Icons.star : Icons.star_border),
            tooltip: favorite ? '取消收藏' : '收藏',
            onPressed: () => settings.togglePoemFavorite(poem.id),
          ),
        ],
      ),
      onTap: () => navigateToPractice(context, poem.text, false),
    );
  }
}

/// 添加诗文弹窗的返回值
class _PoemInput {
  const _PoemInput(this.title, this.text);

  final String title;
  final String text;
}

/// 添加诗文对话框：controller 由 State 持有并随卸载释放
class _AddPoemDialog extends StatefulWidget {
  const _AddPoemDialog();

  @override
  State<_AddPoemDialog> createState() => _AddPoemDialogState();
}

class _AddPoemDialogState extends State<_AddPoemDialog> {
  late final TextEditingController _title;
  late final TextEditingController _text;

  @override
  void initState() {
    super.initState();
    _title = TextEditingController();
    _text = TextEditingController();
  }

  @override
  void dispose() {
    _title.dispose();
    _text.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      title: const Text('添加诗文'),
      content: Column(
        mainAxisSize: MainAxisSize.min,
        children: <Widget>[
          TextField(
            controller: _title,
            decoration: const InputDecoration(labelText: '标题（可留空）'),
          ),
          TextField(
            controller: _text,
            autofocus: true,
            minLines: 3,
            maxLines: 6,
            decoration: const InputDecoration(labelText: '内容'),
          ),
        ],
      ),
      actions: <Widget>[
        TextButton(
          onPressed: () => Navigator.pop(context, null),
          child: const Text('取消'),
        ),
        TextButton(
          onPressed: () => Navigator.pop(
              context, _PoemInput(_title.text, _text.text)),
          child: const Text('确定'),
        ),
      ],
    );
  }
}
