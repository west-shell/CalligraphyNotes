import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';

const String _worksChannel = 'calligraphynotes/works';

/// 一件作品：相册图片 + 元数据（来源 MediaStore Pictures/CalligraphyNotes）
class WorkItem {
  final String uri;
  final String name;
  final String path;
  final int dateMs;
  final int size;

  const WorkItem({
    required this.uri,
    required this.name,
    required this.path,
    required this.dateMs,
    required this.size,
  });

  String get timeLabel {
    final DateTime t = DateTime.fromMillisecondsSinceEpoch(dateMs);
    String two(int v) => v.toString().padLeft(2, '0');
    return '${t.year}-${two(t.month)}-${two(t.day)} ${two(t.hour)}:${two(t.minute)}';
  }

  String get sizeLabel {
    const List<String> units = <String>['B', 'KB', 'MB'];
    double v = size.toDouble();
    int unit = 0;
    while (v >= 1024 && unit < units.length - 1) {
      v /= 1024;
      unit++;
    }
    return v >= 100 || unit == 0
        ? '${v.round()} ${units[unit]}'
        : '${v.toStringAsFixed(1)} ${units[unit]}';
  }
}

/// 作品仓库：通过平台通道查询/删除 MediaStore 相册作品
class WorksStore extends ChangeNotifier {
  WorksStore._();

  static final WorksStore instance = WorksStore._();

  List<WorkItem> _items = <WorkItem>[];
  List<WorkItem> get items => _items;

  bool _loading = false;
  bool get loading => _loading;

  /// 重新查询作品列表（时间倒序）
  Future<void> refresh() async {
    if (_loading) {
      return;
    }
    _loading = true;
    notifyListeners();
    try {
      const MethodChannel channel = MethodChannel(_worksChannel);
      final List<dynamic>? raw =
          await channel.invokeMethod<List<dynamic>>('listWorks');
      final List<WorkItem> parsed = <WorkItem>[];
      for (final dynamic entry in raw ?? <dynamic>[]) {
        final Map<dynamic, dynamic> map = entry as Map<dynamic, dynamic>;
        final String? uri = map['uri'] as String?;
        if (uri == null || uri.isEmpty) {
          continue;
        }
        parsed.add(WorkItem(
          uri: uri,
          name: (map['name'] as String?) ?? '',
          path: (map['path'] as String?) ?? '',
          dateMs: (map['dateMs'] as num?)?.toInt() ?? 0,
          size: (map['size'] as num?)?.toInt() ?? 0,
        ));
      }
      _items = parsed;
    } on MissingPluginException {
      _items = <WorkItem>[];
    } on PlatformException {
      _items = <WorkItem>[];
    } finally {
      _loading = false;
      notifyListeners();
    }
  }

  /// 导出单件作品到本地下载目录 Download/CalligraphyNotes，返回目标路径
  Future<String> exportToLocal(WorkItem item) async {
    const MethodChannel channel = MethodChannel(_worksChannel);
    final String? path = await channel.invokeMethod<String>(
      'exportToLocal',
      <String, dynamic>{'uri': item.uri, 'name': item.name},
    );
    return path ?? 'Download/CalligraphyNotes/${item.name}';
  }

  /// 删除单件作品并刷新
  Future<void> delete(WorkItem item) async {
    const MethodChannel channel = MethodChannel(_worksChannel);
    await channel.invokeMethod<void>(
        'deleteWork', <String, dynamic>{'uri': item.uri});
    await refresh();
  }

  /// 清空全部作品并刷新
  Future<void> deleteAll() async {
    const MethodChannel channel = MethodChannel(_worksChannel);
    for (final WorkItem item in List<WorkItem>.of(_items)) {
      try {
        await channel.invokeMethod<void>(
            'deleteWork', <String, dynamic>{'uri': item.uri});
      } on PlatformException {
        // 单条失败继续删其余
      }
    }
    await refresh();
  }
}

/// 全局作品仓库单例
final WorksStore worksStore = WorksStore._();
