class FontInfo {
  final String id;
  final String displayName;

  /// Flutter fontFamily；系统字体为 null
  final String? fontFamily;

  const FontInfo(this.id, this.displayName, this.fontFamily);
}

class FontRepository {
  static const List<FontInfo> fonts = <FontInfo>[
    FontInfo('sans', '系统字体', null),
  ];

  FontInfo fontFor(String id) {
    for (final FontInfo font in fonts) {
      if (font.id == id) {
        return font;
      }
    }
    return fonts.first;
  }

  String displayNameFor(String id) => fontFor(id).displayName;
}

final FontRepository fontRepo = FontRepository();
