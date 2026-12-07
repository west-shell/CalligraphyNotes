class FontInfo {
  final String id;
  final String displayName;

  /// Flutter fontFamily；系统字体为 null
  final String? fontFamily;

  const FontInfo(this.id, this.displayName, this.fontFamily);
}

/// 字体仓库：系统字体 + 自定义导入字体；
class FontRepository {
  /// 内置字体（仅系统字体）
  static const List<FontInfo> builtIns = <FontInfo>[
    FontInfo('sans', '系统字体', null),
  ];

  /// 运行时导入的自定义字体（FontLoader 注册），由 CustomFontStore 维护
  static final List<FontInfo> customFonts = <FontInfo>[];

  /// 全部字体 = 内置 + 自定义
  static List<FontInfo> get fonts =>
      <FontInfo>[...builtIns, ...customFonts];

  FontInfo fontFor(String id) {
    for (final FontInfo font in fonts) {
      if (font.id == id) {
        return font;
      }
    }
    return builtIns.first;
  }

  String displayNameFor(String id) => fontFor(id).displayName;
}

final FontRepository fontRepo = FontRepository();
