import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../draft_store.dart';
import '../works_repository.dart';
import 'practice_screen.dart';

/// 作品页：练习草稿横向列表 + 我的作品三列网格，详情可导出到本地
class HistoryScreen extends StatefulWidget {
  const HistoryScreen({super.key});

  @override
  State<HistoryScreen> createState() => _HistoryScreenState();
}

class _HistoryScreenState extends State<HistoryScreen> {
  @override
  void initState() {
    super.initState();
    // IndexedStack 常驻，仅在已有数据为空时主动刷新
    if (worksStore.items.isEmpty) {
      worksStore.refresh();
    }
  }

  void _openDraft(PracticeDraft draft) {
    Navigator.of(context).push(MaterialPageRoute<void>(
      builder: (BuildContext context) => PracticeScreen(
        text: draft.text,
        single: draft.single,
        draft: draft,
      ),
    ));
  }

  Future<void> _confirmDeleteDraft(PracticeDraft draft) async {
    final bool? ok = await showDialog<bool>(
      context: context,
      builder: (BuildContext context) => AlertDialog(
        title: const Text('删除草稿'),
        content: Text('删除后无法恢复，确定删除「${draft.title}」吗？'),
        actions: <Widget>[
          TextButton(
            onPressed: () => Navigator.of(context).pop(false),
            child: const Text('取消'),
          ),
          TextButton(
            onPressed: () => Navigator.of(context).pop(true),
            child:
                Text('删除', style: TextStyle(color: Theme.of(context).colorScheme.error)),
          ),
        ],
      ),
    );
    if (ok == true) {
      await draftStore.delete(draft.id);
    }
  }

  Future<void> _confirmDeleteAll(int count) async {
    final bool? ok = await showDialog<bool>(
      context: context,
      builder: (BuildContext context) => AlertDialog(
        title: const Text('清空作品'),
        content: Text('确定删除全部 $count 件作品？删除后无法恢复。'),
        actions: <Widget>[
          TextButton(
            onPressed: () => Navigator.of(context).pop(false),
            child: const Text('取消'),
          ),
          TextButton(
            onPressed: () => Navigator.of(context).pop(true),
            child: const Text('删除'),
          ),
        ],
      ),
    );
    if (ok == true) {
      await worksStore.deleteAll();
    }
  }

  Future<void> _showDetail(WorkItem item) async {
    await showDialog<void>(
      context: context,
      barrierDismissible: false,
      builder: (BuildContext context) => _WorkDetailDialog(
        item: item,
        onDelete: () async {
          Navigator.of(context).pop();
          await worksStore.delete(item);
        },
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final ThemeData theme = Theme.of(context);
    return Scaffold(
      body: RefreshIndicator(
        onRefresh: worksStore.refresh,
        child: ListView(
          padding: const EdgeInsets.fromLTRB(16, 8, 16, 16),
          children: <Widget>[
            // 练习草稿区：有草稿时显示
            AnimatedBuilder(
              animation: draftStore,
              builder: (BuildContext context, Widget? child) {
                final List<PracticeDraft> drafts = draftStore.drafts;
                if (drafts.isEmpty) {
                  return const SizedBox.shrink();
                }
                return Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: <Widget>[
                    Text('练习草稿', style: theme.textTheme.titleLarge),
                    SizedBox(
                      height: 96,
                      child: ListView.separated(
                        scrollDirection: Axis.horizontal,
                        padding: const EdgeInsets.symmetric(vertical: 8),
                        itemCount: drafts.length,
                        separatorBuilder: (BuildContext context, int index) =>
                            const SizedBox(width: 8),
                        itemBuilder: (BuildContext context, int index) =>
                            _DraftCard(
                          draft: drafts[index],
                          onOpen: () => _openDraft(drafts[index]),
                          onDelete: () =>
                              _confirmDeleteDraft(drafts[index]),
                        ),
                      ),
                    ),
                  ],
                );
              },
            ),
            // 我的作品标题行
            AnimatedBuilder(
              animation: worksStore,
              builder: (BuildContext context, Widget? child) {
                return Padding(
                  padding: const EdgeInsets.symmetric(vertical: 12),
                  child: Row(
                    children: <Widget>[
                      Expanded(
                        child:
                            Text('我的作品', style: theme.textTheme.headlineMedium),
                      ),
                      IconButton(
                        icon: const Icon(Icons.refresh),
                        tooltip: '刷新',
                        onPressed: worksStore.refresh,
                      ),
                      if (worksStore.items.isNotEmpty)
                        TextButton(
                          onPressed: () => _confirmDeleteAll(
                              worksStore.items.length),
                          child: Text('清空',
                              style:
                                  TextStyle(color: theme.colorScheme.error)),
                        ),
                    ],
                  ),
                );
              },
            ),
            // 作品网格 / 空态
            AnimatedBuilder(
              animation: worksStore,
              builder: (BuildContext context, Widget? child) {
                if (worksStore.loading && worksStore.items.isEmpty) {
                  return const SizedBox(
                    height: 240,
                    child: Center(child: CircularProgressIndicator()),
                  );
                }
                if (worksStore.items.isEmpty) {
                  return SizedBox(
                    height: 240,
                    child: Center(
                      child: Text(
                        '还没有保存的作品，去练一页字吧',
                        style: TextStyle(
                          color: theme.colorScheme.onSurface.withOpacity(0.6),
                        ),
                      ),
                    ),
                  );
                }
                return GridView.count(
                  crossAxisCount: 3,
                  shrinkWrap: true,
                  physics: const NeverScrollableScrollPhysics(),
                  mainAxisSpacing: 4,
                  crossAxisSpacing: 4,
                  children: <Widget>[
                    for (final WorkItem item in worksStore.items)
                      InkWell(
                        onTap: () => _showDetail(item),
                        child: Image.file(
                          File(item.path),
                          fit: BoxFit.cover,
                          cacheWidth: 300,
                          errorBuilder: (BuildContext context, Object error,
                                  StackTrace? stackTrace) =>
                              Container(
                            color: theme.dividerColor,
                            child: const Center(
                                child: Icon(Icons.broken_image_outlined)),
                          ),
                        ),
                      ),
                  ],
                );
              },
            ),
          ],
        ),
      ),
    );
  }
}

/// 草稿卡片：标题 + 时间 + 继续练习/删除（对齐 Kotlin DraftCard）
class _DraftCard extends StatelessWidget {
  final PracticeDraft draft;
  final VoidCallback onOpen;
  final VoidCallback onDelete;

  const _DraftCard({
    required this.draft,
    required this.onOpen,
    required this.onDelete,
  });

  @override
  Widget build(BuildContext context) {
    final ThemeData theme = Theme.of(context);
    return InkWell(
      onTap: onOpen,
      borderRadius: BorderRadius.circular(8),
      child: Container(
        width: 132,
        padding: const EdgeInsets.all(10),
        decoration: BoxDecoration(
          color: theme.colorScheme.onSurface.withOpacity(0.06),
          borderRadius: BorderRadius.circular(8),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: <Widget>[
            Text(
              draft.title,
              style: theme.textTheme.titleSmall,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
            ),
            Text(
              draft.shortTimeLabel,
              style: theme.textTheme.bodySmall?.copyWith(
                color: theme.colorScheme.onSurface.withOpacity(0.6),
              ),
            ),
            const Spacer(),
            Row(
              children: <Widget>[
                Expanded(
                  child: Text(
                    '继续练习',
                    style: TextStyle(
                      color: theme.colorScheme.primary,
                      fontSize: 12,
                    ),
                  ),
                ),
                SizedBox(
                  width: 24,
                  height: 24,
                  child: IconButton(
                    padding: EdgeInsets.zero,
                    iconSize: 18,
                    icon: Icon(
                      Icons.close,
                      size: 18,
                      color: theme.colorScheme.onSurface.withOpacity(0.5),
                    ),
                    tooltip: '删除草稿',
                    onPressed: onDelete,
                  ),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}

/// 作品详情弹窗：预览 + 导出到本地（Download/CalligraphyNotes）+ 删除
class _WorkDetailDialog extends StatefulWidget {
  final WorkItem item;
  final Future<void> Function() onDelete;

  const _WorkDetailDialog({required this.item, required this.onDelete});

  @override
  State<_WorkDetailDialog> createState() => _WorkDetailDialogState();
}

class _WorkDetailDialogState extends State<_WorkDetailDialog> {
  bool _exporting = false;

  Future<void> _exportToLocal() async {
    if (_exporting) {
      return;
    }
    setState(() => _exporting = true);
    final ScaffoldMessengerState messenger =
        ScaffoldMessenger.of(context);
    try {
      final String path = await worksStore.exportToLocal(widget.item);
      messenger
        ..hideCurrentSnackBar()
        ..showSnackBar(SnackBar(content: Text('已导出到 $path')));
    } on MissingPluginException {
      messenger
        ..hideCurrentSnackBar()
        ..showSnackBar(const SnackBar(content: Text('当前平台暂不支持导出')));
    } on PlatformException catch (e) {
      final bool canceled = e.code == 'canceled';
      messenger
        ..hideCurrentSnackBar()
        ..showSnackBar(SnackBar(
            content: Text(
                canceled ? '已取消导出' : '导出失败：${e.message ?? e.code}')));
    } catch (_) {
      messenger
        ..hideCurrentSnackBar()
        ..showSnackBar(const SnackBar(content: Text('导出失败，请重试')));
    } finally {
      if (mounted) {
        setState(() => _exporting = false);
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final ThemeData theme = Theme.of(context);
    final WorkItem item = widget.item;
    return Dialog(
      insetPadding: const EdgeInsets.all(16),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: <Widget>[
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 16, 8, 0),
            child: Row(
              children: <Widget>[
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: <Widget>[
                      Text(item.name,
                          style: theme.textTheme.titleMedium,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis),
                      const SizedBox(height: 2),
                      Text(
                        '${item.timeLabel} · ${item.sizeLabel}',
                        style: theme.textTheme.bodySmall,
                      ),
                    ],
                  ),
                ),
                IconButton(
                  icon: const Icon(Icons.close),
                  tooltip: '关闭',
                  onPressed: () => Navigator.of(context).pop(),
                ),
              ],
            ),
          ),
          Flexible(
            child: Padding(
              padding: const EdgeInsets.all(16),
              child: Image.file(
                File(item.path),
                fit: BoxFit.contain,
                errorBuilder: (BuildContext context, Object error,
                        StackTrace? stackTrace) =>
                    const Center(child: Text('图片无法加载')),
              ),
            ),
          ),
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 0, 16, 4),
            child: OutlinedButton.icon(
              icon: _exporting
                  ? const SizedBox(
                      width: 16,
                      height: 16,
                      child: CircularProgressIndicator(strokeWidth: 2),
                    )
                  : const Icon(Icons.file_download, size: 18),
              label: const Text('导出到本地'),
              onPressed: _exporting ? null : _exportToLocal,
            ),
          ),
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 0, 16, 8),
            child: Text(
              Platform.isAndroid
                  ? '导出到 Download/CalligraphyNotes'
                  : '选择位置保存图片',
              style: theme.textTheme.bodySmall?.copyWith(
                color: theme.colorScheme.onSurface.withOpacity(0.5),
              ),
            ),
          ),
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 0, 16, 12),
            child: Row(
              children: <Widget>[
                TextButton(
                  onPressed: () => Navigator.of(context).pop(),
                  child: const Text('关闭'),
                ),
                const Spacer(),
                TextButton(
                  onPressed: widget.onDelete,
                  child:
                      Text('删除', style: TextStyle(color: theme.colorScheme.error)),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}
