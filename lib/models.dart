import 'dart:convert';

class PoemItem {
  final String title;
  final String author;
  final String text;
  // 稳定 id：内置诗文为 '<分类名>:<序号>'，自定义为 'custom:<时间戳>'，用于收藏
  final String id;

  const PoemItem(this.title, this.author, this.text, [this.id = '']);
}

enum PoemCategory {
  common('常用字', 'changyong.json'),
  tang('唐诗', 'tangshi.json'),
  song('宋词', 'songci.json'),
  ancient('古文', 'guwen.json'),
  sutra('佛经', 'fojing.json'),
  lunyu('论语', 'lunyu.json'),
  shijing('诗经', 'shijing.json'),
  yuanqu('元曲', 'yuanqu.json'),
  lyrics('歌词', 'geci.json');

  final String label;
  final String fileName;

  const PoemCategory(this.label, this.fileName);
}

enum PracticeMode {
  trace('描红'),
  copy('临摹'),
  free('空写');

  final String label;

  const PracticeMode(this.label);
}

enum CopyLayout {
  interleaved('隔行临摹'),
  corner('角标临摹');

  final String label;

  const CopyLayout(this.label);
}

enum GridStyle {
  mizi('米字格'),
  tian('田字格'),
  jiu('九宫格'),
  fang('方格'),
  heng('横线'),
  none('无格线');

  final String label;

  const GridStyle(this.label);
}

enum AppThemeMode {
  system('跟随系统'),
  light('浅色'),
  dark('深色');

  final String label;

  const AppThemeMode(this.label);
}

/// 解析诗文 JSON：content 优先，其次 list 数组逐行拼接
List<PoemItem> decodePoems(String raw) {
  final List<dynamic> list = jsonDecode(raw) as List<dynamic>;
  return list.map((dynamic item) {
    final Map<String, dynamic> map = item as Map<String, dynamic>;
    final String title = (map['title'] ?? '') as String;
    final String author = (map['author'] ?? '') as String;
    final String content = (map['content'] ?? '') as String;
    String text = content;
    if (text.trim().isEmpty && map['list'] != null) {
      final List<dynamic> lines = map['list'] as List<dynamic>;
      text = lines.map((dynamic l) => l as String).join('\n');
    }
    return PoemItem(title, author, text);
  }).toList();
}
