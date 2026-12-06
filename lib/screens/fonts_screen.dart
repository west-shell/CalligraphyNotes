import 'package:flutter/material.dart';

import '../font_repository.dart';
import '../settings_store.dart';
import '../smooth_scroll.dart';

final SmoothScrollController fontsScroll = SmoothScrollController();

/// 字体页：卡片预览 + 点选切换当前字体
class FontsScreen extends StatelessWidget {
  const FontsScreen({super.key});

  @override
  Widget build(BuildContext context) {
    return AnimatedBuilder(
      animation: settings,
      builder: (BuildContext context, Widget? child) {
        return ListView(
          controller: fontsScroll,
          padding: const EdgeInsets.all(12),
          children: <Widget>[
            for (final FontInfo font in FontRepository.fonts)
              Card(
                color: settings.fontId == font.id
                    ? Theme.of(context)
                        .colorScheme
                        .primary
                        .withOpacity(0.12)
                    : null,
                child: ListTile(
                  title: Text(font.displayName),
                  subtitle: font.fontFamily == null
                      ? const Text('默认系统字体')
                      : Text(
                          '永和九年，惠风和畅',
                          style: TextStyle(fontFamily: font.fontFamily),
                        ),
                  trailing: settings.fontId == font.id
                      ? const Icon(Icons.check)
                      : null,
                  onTap: () => settings.setFontId(font.id),
                ),
              ),
          ],
        );
      },
    );
  }
}
