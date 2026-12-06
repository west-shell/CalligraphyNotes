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
              child: Text('设置', style: theme.textTheme.headline5),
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
                final String? id =
                    await showFontPickerDialog(context, settings.fontId);
                if (id != null) {
                  settings.setFontId(id);
                }
              },
              trailing: _ArrowTrailing(fontRepo.displayNameFor(settings.fontId)),
            ),
            const Divider(),
            _SettingRow(
              title: '墨色',
              onClick: () async {
                final int? color =
                    await showInkColorPickerDialog(context, settings.inkColor);
                if (color != null) {
                  settings.setInkColor(color);
                }
              },
              trailing: _ColorDotTrailing(color: settings.inkColor),
            ),
            const Divider(),
            _SettingRow(
              title: '纸色',
              onClick: () async {
                final int? color =
                    await showPaperPickerDialog(context, settings.paperColor);
                if (color != null) {
                  settings.setPaperColor(color);
                }
              },
              trailing: _ColorDotTrailing(color: settings.paperColor),
            ),
            const Divider(),
            _SettingRow(
              title: '笔迹',
              onClick: () async {
                final BrushResult? result = await showBrushSettingsDialog(
                  context,
                  settings.strokeColor,
                  settings.strokeWidthScale,
                  settings.speedWidth,
                  settings.pressureWidth,
                );
                if (result != null) {
                  settings.setStrokeColor(result.color);
                  settings.setStrokeWidthScale(result.widthScale);
                  settings.setSpeedWidth(result.speedWidth);
                  settings.setPressureWidth(result.pressureWidth);
                }
              },
              trailing: Row(
                children: <Widget>[
                  Text(
                    '${settings.strokeWidthScale.toStringAsFixed(1)}x',
                    style: theme.textTheme.bodyText2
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
                final LayoutResult? result = await showLayoutSettingsDialog(
                  context,
                  false,
                  settings.gridStyle,
                  settings.columns,
                  settings.rows,
                  settings.gridColor,
                );
                if (result != null) {
                  settings.setGridStyle(result.gridStyle);
                  settings.setColumns(result.columns);
                  settings.setRows(result.rows);
                  settings.setGridColor(result.gridColor);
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
                style: theme.textTheme.caption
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
        style: Theme.of(context).textTheme.caption?.copyWith(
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
          style: Theme.of(context).textTheme.bodyText2?.copyWith(
                color: Theme.of(context).colorScheme.onSurface.withOpacity(0.65),
              ),
        ),
        const _ArrowIcon(),
      ],
    );
  }
}
