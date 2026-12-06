import 'package:flutter/material.dart';

import '../content_repository.dart';
import '../models.dart';
import '../smooth_scroll.dart';
import 'home_screen.dart' show navigateToPractice;

/// 全局共享：文库 9 个分类列表的平滑滚轮控制器（多 position 可共存）
final SmoothScrollController libraryScroll = SmoothScrollController();

/// 文库：分类 Tab + 诗文列表
class LibraryScreen extends StatelessWidget {
  const LibraryScreen({super.key});

  @override
  Widget build(BuildContext context) {
    return DefaultTabController(
      length: PoemCategory.values.length,
      child: Column(
        children: <Widget>[
          TabBar(
            isScrollable: true,
            tabs: <Tab>[
              for (final PoemCategory category in PoemCategory.values)
                Tab(text: category.label),
            ],
          ),
          Expanded(
            child: TabBarView(
              children: <Widget>[
                for (final PoemCategory category in PoemCategory.values)
                  _CategoryList(category: category),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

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
        return ListView.separated(
          controller: libraryScroll,
          itemCount: poems.length,
          separatorBuilder: (BuildContext context, int index) =>
              const Divider(height: 1),
          itemBuilder: (BuildContext context, int index) {
            final PoemItem poem = poems[index];
            return ListTile(
              title: Text(
                poem.title.isEmpty ? '无题' : poem.title,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
              ),
              subtitle: Text(
                poem.text,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
              ),
              trailing: TextButton(
                onPressed: () =>
                    navigateToPractice(context, poem.text, true),
                child: const Text('单字'),
              ),
              onTap: () =>
                  navigateToPractice(context, poem.text, false),
            );
          },
        );
      },
    );
  }
}
