import 'package:flutter/material.dart';

import '../font_repository.dart';
import '../models.dart';
import '../smooth_scroll.dart';

class ColorPreset {
  final String name;
  final int color;

  const ColorPreset(this.name, this.color);
}

/// 练字常用墨色
const List<ColorPreset> inkPresets = <ColorPreset>[
  ColorPreset('墨黑', 0xFF1C1A18),
  ColorPreset('深灰', 0xFF4A4A4A),
  ColorPreset('朱红', 0xFFC62828),
  ColorPreset('橘红', 0xFFE65100),
  ColorPreset('赭石', 0xFF795548),
  ColorPreset('藤黄', 0xFFC99700),
  ColorPreset('竹青', 0xFF2E7D32),
  ColorPreset('松绿', 0xFF00695C),
  ColorPreset('花青', 0xFF1565C0),
  ColorPreset('群青', 0xFF283593),
  ColorPreset('紫毫', 0xFF6A1B9A),
  ColorPreset('霜白', 0xFFF5F5F5),
];

const List<ColorPreset> paperPresets = <ColorPreset>[
  ColorPreset('宣纸白', 0xFFFAF7EF),
  ColorPreset('米色', 0xFFF5EFE0),
  ColorPreset('毛边黄', 0xFFEFE3C2),
  ColorPreset('淡青', 0xFFEAF2EC),
  ColorPreset('藕荷', 0xFFF3EDEA),
  ColorPreset('深灰', 0xFF2E2B28),
  ColorPreset('墨黑', 0xFF1C1A18),
  ColorPreset('靛蓝', 0xFF1F2A44),
];

/// 格线颜色预设：-1 表示自动（跟随纸色明暗）
const List<int> gridColorChoices = <int>[
  0xFFC62828,
  0xFFE65100,
  0xFF9C7A50,
  0xFF9E9E9E,
  0xFF1565C0,
  0xFF2E7D32,
  0xFF212121,
  0xFFF5F5F5,
];

/// 设置弹窗通用骨架：全屏遮罩 + 居中卡片 + 取消/确定
class SettingsDialog extends StatefulWidget {
  final String title;
  final VoidCallback onConfirm;
  final VoidCallback onCancel;
  final Widget content;

  const SettingsDialog({
    super.key,
    required this.title,
    required this.onConfirm,
    required this.onCancel,
    required this.content,
  });

  @override
  State<SettingsDialog> createState() => _SettingsDialogState();
}

class _SettingsDialogState extends State<SettingsDialog> {
  // WSA 鼠标滚轮原始增量仅 ±1/格，默认行为表现为一格滚 1 像素；
  // 接入平滑滚动控制器归一化增量为 64px/格并带动画
  final SmoothScrollController _scroll = SmoothScrollController();

  @override
  void dispose() {
    _scroll.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      onTap: widget.onCancel,
      child: Container(
        color: Colors.black54,
        alignment: Alignment.center,
        padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 32),
        child: GestureDetector(
          onTap: () {},
          child: Material(
            borderRadius: BorderRadius.circular(12),
            elevation: 8,
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 400),
              child: SingleChildScrollView(
                controller: _scroll,
                child: Padding(
                  padding: const EdgeInsets.all(20),
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: <Widget>[
                      Text(widget.title,
                          style: Theme.of(context).textTheme.titleMedium),
                      const SizedBox(height: 16),
                      widget.content,
                      const SizedBox(height: 8),
                      Row(
                        mainAxisAlignment: MainAxisAlignment.end,
                        children: <Widget>[
                          TextButton(
                              onPressed: widget.onCancel,
                              child: const Text('取消')),
                          TextButton(
                              onPressed: widget.onConfirm,
                              child: const Text('确定')),
                        ],
                      ),
                    ],
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class ColorSwatch extends StatelessWidget {
  final Color color;
  final bool selected;
  final VoidCallback onTap;

  const ColorSwatch({
    super.key,
    required this.color,
    required this.selected,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final bool light = color.computeLuminance() > 0.5;
    return GestureDetector(
      onTap: onTap,
      child: Container(
        width: 38,
        height: 38,
        decoration: BoxDecoration(
          shape: BoxShape.circle,
          color: color,
          border: Border.all(
            width: selected ? 3 : 1.5,
            color: selected
                ? Theme.of(context).colorScheme.primary
                : (light ? Colors.black45 : Colors.white54),
          ),
        ),
      ),
    );
  }
}

class PaletteGrid extends StatelessWidget {
  final List<int> colors;
  final int selectedColor;
  final ValueChanged<int> onSelect;
  final bool showName;

  const PaletteGrid({
    super.key,
    required this.colors,
    required this.selectedColor,
    required this.onSelect,
    this.showName = false,
  });

  @override
  Widget build(BuildContext context) {
    return Wrap(
      spacing: 8,
      runSpacing: showName ? 14 : 8,
      children: <Widget>[
        for (final int value in colors)
          showName
              ? SizedBox(
                  width: 76,
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: <Widget>[
                      ColorSwatch(
                        color: Color(value),
                        selected: value == selectedColor,
                        onTap: () => onSelect(value),
                      ),
                      const SizedBox(height: 6),
                      Text(
                        _presetName(value),
                        style: const TextStyle(fontSize: 11),
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                      ),
                    ],
                  ),
                )
              : ColorSwatch(
                  color: Color(value),
                  selected: value == selectedColor,
                  onTap: () => onSelect(value),
                ),
      ],
    );
  }

  String _presetName(int value) {
    for (final ColorPreset preset in inkPresets) {
      if (preset.color == value) {
        return preset.name;
      }
    }
    for (final ColorPreset preset in paperPresets) {
      if (preset.color == value) {
        return preset.name;
      }
    }
    return '';
  }
}

Future<T?> showSettingsDialog<T>({
  required BuildContext context,
  required String title,
  required WidgetBuilder content,
  T? Function()? onConfirm,
}) {
  return showDialog<T>(
    context: context,
    barrierColor: Colors.transparent,
    builder: (BuildContext dialogContext) {
      return SettingsDialog(
        title: title,
        onCancel: () => Navigator.of(dialogContext).pop(),
        onConfirm: () {
          Navigator.of(dialogContext).pop(onConfirm?.call());
        },
        content: Builder(builder: content),
      );
    },
  );
}

/// 选择字体
Future<String?> showFontPickerDialog(BuildContext context,
    String selectedFontId,
    {ValueChanged<String>? onPreview}) {
  String draft = selectedFontId;
  return showSettingsDialog<String>(
    context: context,
    title: '选择字体',
    content: (BuildContext dialogContext) {
      return StatefulBuilder(
        builder: (BuildContext context, void Function(void Function()) setState) {
          void update(String value) {
            setState(() => draft = value);
            onPreview?.call(draft);
          }
          return Column(
            mainAxisSize: MainAxisSize.min,
            children: <Widget>[
              for (final FontInfo font in FontRepository.fonts)
                InkWell(
                  onTap: () => update(font.id),
                  child: Padding(
                    padding: const EdgeInsets.symmetric(vertical: 4),
                    child: Row(
                      children: <Widget>[
                        Radio<String>(
                          value: font.id,
                          groupValue: draft,
                          onChanged: (String? value) =>
                              update(value ?? draft),
                        ),
                        Text(font.displayName),
                        if (font.fontFamily != null) ...<Widget>[
                          const SizedBox(width: 8),
                          Text(
                            '永和九年',
                            style: TextStyle(
                                fontFamily: font.fontFamily,
                                color: Theme.of(context)
                                    .colorScheme
                                    .onSurface
                                    .withOpacity(0.5)),
                          ),
                        ],
                      ],
                    ),
                  ),
                ),
            ],
          );
        },
      );
    },
    onConfirm: () => draft,
  );
}

/// 选择墨色
Future<int?> showInkColorPickerDialog(BuildContext context, int selectedColor,
    {ValueChanged<int>? onPreview}) {
  int draft = selectedColor;
  return showSettingsDialog<int>(
    context: context,
    title: '选择墨色',
    content: (BuildContext dialogContext) {
      return StatefulBuilder(
        builder: (BuildContext context, void Function(void Function()) setState) {
          return PaletteGrid(
            colors: <int>[for (final ColorPreset p in inkPresets) p.color],
            selectedColor: draft,
            onSelect: (int value) {
              setState(() => draft = value);
              onPreview?.call(draft);
            },
          );
        },
      );
    },
    onConfirm: () => draft,
  );
}

/// 选择纸色
Future<int?> showPaperPickerDialog(BuildContext context, int selectedColor,
    {ValueChanged<int>? onPreview}) {
  int draft = selectedColor;
  return showSettingsDialog<int>(
    context: context,
    title: '选择纸色',
    content: (BuildContext dialogContext) {
      return StatefulBuilder(
        builder: (BuildContext context, void Function(void Function()) setState) {
          return SizedBox(
            width: 300,
            child: PaletteGrid(
              colors: <int>[for (final ColorPreset p in paperPresets) p.color],
              selectedColor: draft,
              onSelect: (int value) {
                setState(() => draft = value);
                onPreview?.call(draft);
              },
              showName: true,
            ),
          );
        },
      );
    },
    onConfirm: () => draft,
  );
}

class BrushResult {
  final int color;
  final double widthScale;
  final bool speedWidth;
  final bool pressureWidth;

  const BrushResult(
      this.color, this.widthScale, this.speedWidth, this.pressureWidth);
}

/// 笔迹设置
Future<BrushResult?> showBrushSettingsDialog(
    BuildContext context,
    int strokeColor,
    double widthScale,
    bool speedWidth,
    bool pressureWidth,
    {ValueChanged<BrushResult>? onPreview}) {
  int draftColor = strokeColor;
  double draftWidth = widthScale;
  bool draftSpeed = speedWidth;
  bool draftPressure = pressureWidth;
  return showSettingsDialog<BrushResult>(
    context: context,
    title: '笔迹设置',
    content: (BuildContext dialogContext) {
      return StatefulBuilder(
        builder: (BuildContext context, void Function(void Function()) setState) {
          void apply() {
            onPreview?.call(BrushResult(
                draftColor, draftWidth, draftSpeed, draftPressure));
          }
          return Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: <Widget>[
              Text('笔画粗细：${draftWidth.toStringAsFixed(1)}x'),
              Slider(
                value: draftWidth,
                min: 0.4,
                max: 3,
                onChanged: (double value) {
                  setState(() => draftWidth = value);
                  apply();
                },
              ),
              SwitchListTile(
                contentPadding: EdgeInsets.zero,
                title: const Text('快慢调节粗细'),
                value: draftSpeed,
                onChanged: (bool value) {
                  setState(() => draftSpeed = value);
                  apply();
                },
              ),
              SwitchListTile(
                contentPadding: EdgeInsets.zero,
                title: const Text('压感调节粗细'),
                value: draftPressure,
                onChanged: (bool value) {
                  setState(() => draftPressure = value);
                  apply();
                },
              ),
              const SizedBox(height: 12),
              const Text('笔迹颜色'),
              const SizedBox(height: 8),
              PaletteGrid(
                colors: <int>[for (final ColorPreset p in inkPresets) p.color],
                selectedColor: draftColor,
                onSelect: (int value) {
                  setState(() => draftColor = value);
                  apply();
                },
              ),
            ],
          );
        },
      );
    },
    onConfirm: () => BrushResult(draftColor, draftWidth, draftSpeed, draftPressure),
  );
}

class LayoutResult {
  final GridStyle gridStyle;
  final int columns;
  final int rows;
  final int gridColor;

  const LayoutResult(
      this.gridStyle, this.columns, this.rows, this.gridColor);
}

/// 排版设置
Future<LayoutResult?> showLayoutSettingsDialog(
    BuildContext context,
    bool singleMode,
    GridStyle gridStyle,
    int columns,
    int rows,
    int gridColor,
    {ValueChanged<LayoutResult>? onPreview}) {
  GridStyle draftStyle = gridStyle;
  int draftColumns = columns;
  int draftRows = rows;
  int draftGridColor = gridColor;
  return showSettingsDialog<LayoutResult>(
    context: context,
    title: '排版设置',
    content: (BuildContext dialogContext) {
      return StatefulBuilder(
        builder: (BuildContext context, void Function(void Function()) setState) {
          void apply() {
            onPreview?.call(LayoutResult(
                draftStyle, draftColumns, draftRows, draftGridColor));
          }
          return Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: <Widget>[
              if (!singleMode) ...<Widget>[
                Text('每行字数：$draftColumns'),
                Slider(
                  value: draftColumns.toDouble(),
                  min: 1,
                  max: 20,
                  divisions: 19,
                  onChanged: (double value) {
                    setState(() => draftColumns = value.round());
                    apply();
                  },
                ),
                const SizedBox(height: 8),
                Text('每页行数：$draftRows'),
                Slider(
                  value: draftRows.toDouble(),
                  min: 4,
                  max: 20,
                  divisions: 16,
                  onChanged: (double value) {
                    setState(() => draftRows = value.round());
                    apply();
                  },
                ),
                const SizedBox(height: 8),
              ],
              const Text('格线样式'),
              const SizedBox(height: 4),
              Wrap(
                spacing: 4,
                runSpacing: 4,
                children: <Widget>[
                  for (final GridStyle style in GridStyle.values)
                    ChoiceChip(
                      label: Text(style.label),
                      selected: style == draftStyle,
                      onSelected: (_) {
                        setState(() => draftStyle = style);
                        apply();
                      },
                    ),
                ],
              ),
              if (draftStyle != GridStyle.none) ...<Widget>[
                const SizedBox(height: 16),
                const Text('格线颜色'),
                const SizedBox(height: 8),
                Wrap(
                  spacing: 8,
                  runSpacing: 8,
                  crossAxisAlignment: WrapCrossAlignment.center,
                  children: <Widget>[
                    ChoiceChip(
                      label: const Text('自动'),
                      selected: draftGridColor < 0,
                      onSelected: (_) {
                        setState(() => draftGridColor = -1);
                        apply();
                      },
                    ),
                    for (final int value in gridColorChoices)
                      ColorSwatch(
                        color: Color(value),
                        selected: value == draftGridColor,
                        onTap: () {
                          setState(() => draftGridColor = value);
                          apply();
                        },
                      ),
                  ],
                ),
              ],
            ],
          );
        },
      );
    },
    onConfirm: () => LayoutResult(draftStyle, draftColumns, draftRows, draftGridColor),
  );
}

/// 临摹方式
Future<CopyLayout?> showCopyLayoutDialog(
    BuildContext context, CopyLayout copyLayout,
    {ValueChanged<CopyLayout>? onPreview}) {
  CopyLayout draft = copyLayout;
  return showSettingsDialog<CopyLayout>(
    context: context,
    title: '临摹方式',
    content: (BuildContext dialogContext) {
      return StatefulBuilder(
        builder: (BuildContext context, void Function(void Function()) setState) {
          void update(CopyLayout value) {
            setState(() => draft = value);
            onPreview?.call(draft);
          }
          return Column(
            mainAxisSize: MainAxisSize.min,
            children: <Widget>[
              for (final CopyLayout layout in CopyLayout.values)
                InkWell(
                  onTap: () => update(layout),
                  child: Padding(
                    padding: const EdgeInsets.symmetric(vertical: 4),
                    child: Row(
                      children: <Widget>[
                        Radio<CopyLayout>(
                          value: layout,
                          groupValue: draft,
                          onChanged: (CopyLayout? value) =>
                              update(value ?? draft),
                        ),
                        Text(layout.label),
                      ],
                    ),
                  ),
                ),
              const SizedBox(height: 8),
              Text(
                draft == CopyLayout.interleaved
                    ? '范本行与书写行上下相邻，对照书写'
                    : '每格左上角显示缩小范字，整格留白书写',
                style: Theme.of(context).textTheme.bodySmall,
              ),
            ],
          );
        },
      );
    },
    onConfirm: () => draft,
  );
}

/// 导出图片的页范围
enum ExportScope { current, all, stroked }

/// 导出选项：页范围 + 是否拼接为长图
class ExportOptions {
  final ExportScope scope;
  final bool stitch;

  const ExportOptions(this.scope, this.stitch);
}

/// 导出图片弹窗：选择导出范围（当前页/全部页/有笔迹的页）与是否拼接为长图
Future<ExportOptions?> showExportOptionsDialog(
  BuildContext context, {
  required int currentPage,
  required int totalPages,
  required int strokedCount,
}) {
  ExportScope scope = ExportScope.current;
  bool stitch = true;
  return showDialog<ExportOptions>(
    context: context,
    builder: (BuildContext context) {
      return StatefulBuilder(
        builder: (BuildContext context, StateSetter setState) {
          final bool stitchVisible = scope != ExportScope.current;
          final bool canExport =
              scope != ExportScope.stroked || strokedCount > 0;
          return AlertDialog(
            title: const Text('导出图片'),
            content: SingleChildScrollView(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: <Widget>[
                  const Text('导出范围'),
                  RadioListTile<ExportScope>(
                    dense: true,
                    value: ExportScope.current,
                    groupValue: scope,
                    title: Text('当前页（第 ${currentPage + 1}/$totalPages 页）'),
                    onChanged: (ExportScope? value) {
                      if (value != null) {
                        setState(() => scope = value);
                      }
                    },
                  ),
                  RadioListTile<ExportScope>(
                    dense: true,
                    value: ExportScope.all,
                    groupValue: scope,
                    title: Text('全部页（共 $totalPages 页）'),
                    onChanged: (ExportScope? value) {
                      if (value != null) {
                        setState(() => scope = value);
                      }
                    },
                  ),
                  RadioListTile<ExportScope>(
                    dense: true,
                    value: ExportScope.stroked,
                    groupValue: scope,
                    title: Text('有笔迹的页（$strokedCount 页）'),
                    onChanged: (ExportScope? value) {
                      if (value != null) {
                        setState(() => scope = value);
                      }
                    },
                  ),
                  const Divider(),
                  SwitchListTile(
                    dense: true,
                    title: const Text('拼接为长图'),
                    value: stitch,
                    // 当前页只有一页，拼接无意义，置灰
                    onChanged: stitchVisible
                        ? (bool value) => setState(() => stitch = value)
                        : null,
                  ),
                  Padding(
                    padding: const EdgeInsets.fromLTRB(16, 0, 16, 4),
                    child: Text(
                      !stitchVisible
                          ? '当前页无需拼接'
                          : stitch
                              ? '选中页将纵向拼接为一张长图'
                              : '每页单独保存为一张作品',
                      style: Theme.of(context).textTheme.bodySmall,
                    ),
                  ),
                  if (scope == ExportScope.stroked && strokedCount == 0)
                    Padding(
                      padding: const EdgeInsets.fromLTRB(16, 4, 16, 0),
                      child: Text(
                        '还没有书写内容，请先练字或改选其他范围',
                        style: TextStyle(color: Theme.of(context).colorScheme.error),
                      ),
                    ),
                ],
              ),
            ),
            actions: <Widget>[
              TextButton(
                onPressed: () => Navigator.of(context).pop(),
                child: const Text('取消'),
              ),
              TextButton(
                onPressed: canExport
                    ? () => Navigator.of(context)
                        .pop(ExportOptions(scope, stitch))
                    : null,
                child: const Text('导出'),
              ),
            ],
          );
        },
      );
    },
  );
}
