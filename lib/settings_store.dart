import 'package:flutter/foundation.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'models.dart';

/// 全局练字设置：SharedPreferences 持久化（Android / OpenHarmony 双平台）
class SettingsStore extends ChangeNotifier {
  String fontId = 'sans';
  int inkColor = 0xFF2C2420;
  int paperColor = 0xFFF5EFE0;
  bool inverted = false;
  AppThemeMode themeMode = AppThemeMode.system;
  GridStyle gridStyle = GridStyle.mizi;
  int gridColor = -1; // -1 表示跟随纸色自动
  CopyLayout copyLayout = CopyLayout.interleaved;
  int columns = 10;
  int rows = 16;
  // 默认朱红：反色（深色纸）下深色笔迹不可见，红色双色底均可辨识
  int strokeColor = 0xFFC62828;
  double strokeWidthScale = 1.0;
  bool speedWidth = true;
  bool pressureWidth = false;
  // 收藏的字体 id（内置与自定义均可收藏）
  List<String> favoriteFontIds = <String>[];
  // 收藏的诗文 id（内置与自定义均可收藏）
  List<String> favoritePoemIds = <String>[];

  bool _loaded = false;
  bool get loaded => _loaded;

  /// 启动时恢复持久化设置（幂等）
  Future<void> load() async {
    if (_loaded) {
      return;
    }
    final SharedPreferences prefs = await SharedPreferences.getInstance();
    fontId = prefs.getString('font_id') ?? fontId;
    inkColor = prefs.getInt('ink_color') ?? inkColor;
    paperColor = prefs.getInt('paper_color') ?? paperColor;
    inverted = prefs.getBool('inverted') ?? inverted;
    themeMode = decodeThemeMode(prefs.getString('theme_mode'));
    gridStyle = decodeGridStyle(prefs.getString('grid_style'));
    gridColor = prefs.getInt('grid_color') ?? gridColor;
    copyLayout = decodeCopyLayout(prefs.getString('copy_layout'));
    columns = prefs.getInt('layout_columns') ?? columns;
    rows = prefs.getInt('layout_rows') ?? rows;
    strokeColor = prefs.getInt('stroke_color') ?? strokeColor;
    strokeWidthScale = prefs.getDouble('stroke_width_scale') ?? strokeWidthScale;
    speedWidth = prefs.getBool('speed_width') ?? speedWidth;
    pressureWidth = prefs.getBool('pressure_width') ?? pressureWidth;
    favoriteFontIds =
        prefs.getStringList('font_favorites') ?? favoriteFontIds;
    favoritePoemIds =
        prefs.getStringList('poem_favorites') ?? favoritePoemIds;
    _loaded = true;
    notifyListeners();
  }

  void setFontId(String value) {
    fontId = value;
    _saveString('font_id', value);
    notifyListeners();
  }

  void setInkColor(int value) {
    inkColor = value;
    _saveInt('ink_color', value);
    notifyListeners();
  }

  void setPaperColor(int value) {
    paperColor = value;
    _saveInt('paper_color', value);
    notifyListeners();
  }

  void setInverted(bool value) {
    inverted = value;
    _saveBool('inverted', value);
    notifyListeners();
  }

  void setThemeMode(AppThemeMode value) {
    themeMode = value;
    _saveString('theme_mode', value.name);
    notifyListeners();
  }

  void setGridStyle(GridStyle value) {
    gridStyle = value;
    _saveString('grid_style', value.name);
    notifyListeners();
  }

  void setGridColor(int value) {
    gridColor = value;
    _saveInt('grid_color', value);
    notifyListeners();
  }

  void setCopyLayout(CopyLayout value) {
    copyLayout = value;
    _saveString('copy_layout', value.name);
    notifyListeners();
  }

  void setColumns(int value) {
    columns = value;
    _saveInt('layout_columns', value);
    notifyListeners();
  }

  void setRows(int value) {
    rows = value;
    _saveInt('layout_rows', value);
    notifyListeners();
  }

  void setLayout(int newColumns, int newRows) {
    columns = newColumns;
    rows = newRows;
    _saveInt('layout_columns', newColumns);
    _saveInt('layout_rows', newRows);
    notifyListeners();
  }

  void setStrokeColor(int value) {
    strokeColor = value;
    _saveInt('stroke_color', value);
    notifyListeners();
  }

  void setStrokeWidthScale(double value) {
    strokeWidthScale = value;
    _saveDouble('stroke_width_scale', value);
    notifyListeners();
  }

  void setSpeedWidth(bool value) {
    speedWidth = value;
    _saveBool('speed_width', value);
    notifyListeners();
  }

  void setPressureWidth(bool value) {
    pressureWidth = value;
    _saveBool('pressure_width', value);
    notifyListeners();
  }

  bool isFavoriteFont(String id) => favoriteFontIds.contains(id);

  /// 收藏/取消收藏字体（幂等切换）
  void toggleFontFavorite(String id) {
    if (favoriteFontIds.contains(id)) {
      favoriteFontIds = <String>[
        for (final String f in favoriteFontIds)
          if (f != id) f
      ];
    } else {
      favoriteFontIds = <String>[...favoriteFontIds, id];
    }
    _saveStringList('font_favorites', favoriteFontIds);
    notifyListeners();
  }

  bool isFavoritePoem(String id) => favoritePoemIds.contains(id);

  /// 收藏/取消收藏诗文（幂等切换）
  void togglePoemFavorite(String id) {
    if (favoritePoemIds.contains(id)) {
      favoritePoemIds = <String>[
        for (final String f in favoritePoemIds)
          if (f != id) f
      ];
    } else {
      favoritePoemIds = <String>[...favoritePoemIds, id];
    }
    _saveStringList('poem_favorites', favoritePoemIds);
    notifyListeners();
  }

  Future<void> _saveString(String key, String value) async {
    final SharedPreferences prefs = await SharedPreferences.getInstance();
    await prefs.setString(key, value);
  }

  Future<void> _saveInt(String key, int value) async {
    final SharedPreferences prefs = await SharedPreferences.getInstance();
    await prefs.setInt(key, value);
  }

  Future<void> _saveDouble(String key, double value) async {
    final SharedPreferences prefs = await SharedPreferences.getInstance();
    await prefs.setDouble(key, value);
  }

  Future<void> _saveBool(String key, bool value) async {
    final SharedPreferences prefs = await SharedPreferences.getInstance();
    await prefs.setBool(key, value);
  }

  Future<void> _saveStringList(String key, List<String> value) async {
    final SharedPreferences prefs = await SharedPreferences.getInstance();
    await prefs.setStringList(key, value);
  }
}

/// 解析持久化的主题模式，未知值回退跟随系统
AppThemeMode decodeThemeMode(String? raw) {
  for (final AppThemeMode mode in AppThemeMode.values) {
    if (mode.name == raw) {
      return mode;
    }
  }
  return AppThemeMode.system;
}

/// 解析持久化的格线样式，未知值回退米字格
GridStyle decodeGridStyle(String? raw) {
  for (final GridStyle style in GridStyle.values) {
    if (style.name == raw) {
      return style;
    }
  }
  return GridStyle.mizi;
}

/// 解析持久化的临摹方式，未知值回退隔行临摹
CopyLayout decodeCopyLayout(String? raw) {
  for (final CopyLayout layout in CopyLayout.values) {
    if (layout.name == raw) {
      return layout;
    }
  }
  return CopyLayout.interleaved;
}

final SettingsStore settings = SettingsStore();
