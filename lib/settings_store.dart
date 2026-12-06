import 'package:flutter/foundation.dart';

import 'models.dart';

/// 全局练字设置（内存版，持久化后续接入）
class SettingsStore extends ChangeNotifier {
  String fontId = 'sans';
  int inkColor = 0xFF2C2420;
  int paperColor = 0xFFF5EFE0;
  bool inverted = false;
  GridStyle gridStyle = GridStyle.mizi;
  int gridColor = -1; // -1 表示跟随纸色自动
  CopyLayout copyLayout = CopyLayout.interleaved;
  int columns = 10;
  int rows = 16;
  int strokeColor = 0xFF2C2420;
  double strokeWidthScale = 1.0;
  bool speedWidth = true;
  bool pressureWidth = false;

  void setFontId(String value) {
    fontId = value;
    notifyListeners();
  }

  void setInkColor(int value) {
    inkColor = value;
    notifyListeners();
  }

  void setPaperColor(int value) {
    paperColor = value;
    notifyListeners();
  }

  void setGridStyle(GridStyle value) {
    gridStyle = value;
    notifyListeners();
  }

  void setGridColor(int value) {
    gridColor = value;
    notifyListeners();
  }

  void setCopyLayout(CopyLayout value) {
    copyLayout = value;
    notifyListeners();
  }

  void setLayout(int newColumns, int newRows) {
    columns = newColumns;
    rows = newRows;
    notifyListeners();
  }

  void setStrokeColor(int value) {
    strokeColor = value;
    notifyListeners();
  }

  void setStrokeWidthScale(double value) {
    strokeWidthScale = value;
    notifyListeners();
  }

  void setSpeedWidth(bool value) {
    speedWidth = value;
    notifyListeners();
  }

  void setPressureWidth(bool value) {
    pressureWidth = value;
    notifyListeners();
  }
}

final SettingsStore settings = SettingsStore();
