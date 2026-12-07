import 'package:flutter/material.dart';

import '../font_repository.dart';
import '../models.dart';
import '../settings_store.dart';
import '../smooth_scroll.dart';
import 'dialogs.dart';

final SmoothScrollController settingsScroll = SmoothScrollController();

/// 设置页：外观主题 / 反色模式 / 练字默认设置（SharedPreferences 持久化）
class SettingsScreen extends StatelessWidget {
  const SettingsScreen({super.key});

  @override
  Widget build(BuildContext context) {
    return AnimatedBuilder(
      animation: settings,
      builder: (BuildContext context, Widget? child) {
        final ThemeData theme = Theme.of(context);
        return ListView(
          controller: settingsScroll,
          padding: const EdgeInsets.symmetric(horizontal: 16),
          children: <Widget>[
            Padding(
              padding: const EdgeInsets.symmetric(vertical: 12),
              child: Text('设置', style: theme.textTheme.headlineMedium),
            ),
            _SectionLabel('外观'),
            _SettingRow(
              title: '外观主题',
              trailing: DropdownButton<AppThemeMode>(
                value: settings.themeMode,
                items: <DropdownMenuItem<AppThemeMode>>[
                  for (final AppThemeMode mode in AppThemeMode.values)
                    DropdownMenuItem<AppThemeMode>(
                      value: mode,
                      child: Text(mode.label),
                    ),
                ],
                onChanged: (AppThemeMode? mode) {
                  if (mode != null) {
                    settings.setThemeMode(mode);
                  }
                },
              ),
            ),
            const Divider(),
            _SettingRow(
              title: '反色模式',
              trailing: Switch(
                value: settings.inverted,
                onChanged: settings.setInverted,
              ),
            ),
            const Divider(),
            _SectionLabel('练字设置'),
            _SettingRow(
              title: '字体',
              onClick: () async {
                final String original = settings.fontId;
                final String? id = await showFontPickerDialog(
                  context,
                  settings.fontId,
                  onPreview: (String value) => settings.setFontId(value),
                );
                if (id == null) {
                  settings.setFontId(original);
                }
              },
              trailing: _ArrowTrailing(fontRepo.displayNameFor(settings.fontId)),
            ),
            const Divider(),
            _SettingRow(
              title: '墨色',
              onClick: () async {
                final int original = settings.inkColor;
                final int? color = await showInkColorPickerDialog(
                  context,
                  settings.inkColor,
                  onPreview: (int value) => settings.setInkColor(value),
                );
                if (color == null) {
                  settings.setInkColor(original);
                }
              },
              trailing: _ColorDotTrailing(color: settings.inkColor),
            ),
            const Divider(),
            _SettingRow(
              title: '纸色',
              onClick: () async {
                final int original = settings.paperColor;
                final int? color = await showPaperPickerDialog(
                  context,
                  settings.paperColor,
                  onPreview: (int value) => settings.setPaperColor(value),
                );
                if (color == null) {
                  settings.setPaperColor(original);
                }
              },
              trailing: _ColorDotTrailing(color: settings.paperColor),
            ),
            const Divider(),
            _SettingRow(
              title: '笔迹',
              onClick: () async {
                final BrushResult original = BrushResult(
                    settings.strokeColor,
                    settings.strokeWidthScale,
                    settings.speedWidth,
                    settings.pressureWidth);
                void apply(BrushResult r) {
                  settings.setStrokeColor(r.color);
                  settings.setStrokeWidthScale(r.widthScale);
                  settings.setSpeedWidth(r.speedWidth);
                  settings.setPressureWidth(r.pressureWidth);
                }
                final BrushResult? result = await showBrushSettingsDialog(
                  context,
                  settings.strokeColor,
                  settings.strokeWidthScale,
                  settings.speedWidth,
                  settings.pressureWidth,
                  onPreview: apply,
                );
                if (result == null) {
                  apply(original);
                }
              },
              trailing: Row(
                children: <Widget>[
                  Text(
                    '${settings.strokeWidthScale.toStringAsFixed(1)}x',
                    style: theme.textTheme.bodyMedium
                        ?.copyWith(color: theme.colorScheme.onSurface.withOpacity(0.65)),
                  ),
                  const SizedBox(width: 8),
                  _ColorDot(color: settings.strokeColor),
                  const _ArrowIcon(),
                ],
              ),
            ),
            const Divider(),
            _SettingRow(
              title: '排版',
              onClick: () async {
                final LayoutResult original = LayoutResult(
                    settings.gridStyle,
                    settings.columns,
                    settings.rows,
                    settings.gridColor);
                void apply(LayoutResult r) {
                  settings.setGridStyle(r.gridStyle);
                  settings.setColumns(r.columns);
                  settings.setRows(r.rows);
                  settings.setGridColor(r.gridColor);
                }
                final LayoutResult? result = await showLayoutSettingsDialog(
                  context,
                  false,
                  settings.gridStyle,
                  settings.columns,
                  settings.rows,
                  settings.gridColor,
                  onPreview: apply,
                );
                if (result == null) {
                  apply(original);
                }
              },
              trailing: _ArrowTrailing(
                  '${settings.gridStyle.label} · ${settings.columns}列 × ${settings.rows}行'),
            ),
            const Divider(),
            Padding(
              padding: const EdgeInsets.symmetric(vertical: 24),
              child: Text(
                '练字笔记 v1.0.0',
                textAlign: TextAlign.center,
                style: theme.textTheme.bodySmall
                    ?.copyWith(color: theme.colorScheme.onSurface.withOpacity(0.5)),
              ),
            ),
          ],
        );
      },
    );
  }
}

class _SectionLabel extends StatelessWidget {
  final String text;

  const _SectionLabel(this.text);

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(top: 16, bottom: 4),
      child: Text(
        text,
        style: Theme.of(context).textTheme.bodySmall?.copyWith(
              color: Theme.of(context).colorScheme.primary,
            ),
      ),
    );
  }
}

class _SettingRow extends StatelessWidget {
  final String title;
  final VoidCallback? onClick;
  final Widget trailing;

  const _SettingRow({
    required this.title,
    required this.trailing,
    this.onClick,
  });

  @override
  Widget build(BuildContext context) {
    final Widget row = Padding(
      padding: const EdgeInsets.symmetric(vertical: 6),
      child: Row(
        children: <Widget>[
          Expanded(child: Text(title)),
          trailing,
        ],
      ),
    );
    if (onClick == null) {
      return row;
    }
    return InkWell(onTap: onClick, child: row);
  }
}

class _ColorDot extends StatelessWidget {
  final int color;

  const _ColorDot({required this.color});

  @override
  Widget build(BuildContext context) {
    return Container(
      width: 26,
      height: 26,
      decoration: BoxDecoration(
        shape: BoxShape.circle,
        color: Color(color),
        border: Border.all(
          color: Theme.of(context).colorScheme.onSurface.withOpacity(0.2),
        ),
      ),
    );
  }
}

class _ColorDotTrailing extends StatelessWidget {
  final int color;

  const _ColorDotTrailing({required this.color});

  @override
  Widget build(BuildContext context) {
    return Row(
      children: <Widget>[
        _ColorDot(color: color),
        const _ArrowIcon(),
      ],
    );
  }
}

class _ArrowIcon extends StatelessWidget {
  const _ArrowIcon();

  @override
  Widget build(BuildContext context) {
    return Icon(
      Icons.keyboard_arrow_right,
      color: Theme.of(context).colorScheme.onSurface.withOpacity(0.4),
    );
  }
}

class _ArrowTrailing extends StatelessWidget {
  final String value;

  const _ArrowTrailing(this.value);

  @override
  Widget build(BuildContext context) {
    return Row(
      children: <Widget>[
        Text(
          value,
          style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                color: Theme.of(context).colorScheme.onSurface.withOpacity(0.65),
              ),
        ),
        const _ArrowIcon(),
      ],
    );
  }
}
