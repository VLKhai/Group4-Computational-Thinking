import 'package:material_ui/material_ui.dart';

const brand = Color(0xFF0F766E);
const brandDeep = Color(0xFF0B3B3C);
const accent = Color(0xFFF59E5B);
const good = Color(0xFF16A34A);
const warning = Color(0xFFEAA308);
const critical = Color(0xFFDC2626);

/// Colour and icon follow the category, never its rank.
const categoryStyles = <String, (Color, IconData)>{
  'Food': (Color(0xFF2A78D6), Icons.restaurant_rounded),
  'Transport': (Color(0xFFEB6834), Icons.two_wheeler_rounded),
  'Education': (Color(0xFF1BAF7A), Icons.school_rounded),
  'Entertainment': (Color(0xFFEDA100), Icons.movie_rounded),
  'Shopping': (Color(0xFFE87BA4), Icons.shopping_bag_rounded),
  'Other': (Color(0xFF008300), Icons.category_rounded),
  'Income': (Color(0xFF16A34A), Icons.south_west_rounded),
};

const _customCategoryColors = <Color>[
  Color(0xFF0EA5E9),
  Color(0xFF8B5CF6),
  Color(0xFFEC4899),
  Color(0xFF14B8A6),
  Color(0xFFF97316),
  Color(0xFF6366F1),
  Color(0xFF84CC16),
];

(Color, IconData) categoryStyle(String? category) {
  if (category == null || category == 'Transfer') {
    return (const Color(0xFF8A8A85), Icons.swap_horiz_rounded);
  }
  final builtIn = categoryStyles[category];
  if (builtIn != null) return builtIn;
  final color = _customCategoryColors[category.hashCode.abs() % _customCategoryColors.length];
  return (color, Icons.label_rounded);
}

ThemeData buildTheme(Brightness brightness) {
  final dark = brightness == Brightness.dark;
  final scheme = ColorScheme.fromSeed(seedColor: brand, brightness: brightness).copyWith(
    surface: dark ? const Color(0xFF111615) : const Color(0xFFF6F7F5),
    surfaceContainerLow: dark ? const Color(0xFF1A201F) : Colors.white,
    primary: dark ? const Color(0xFF5EEAD4) : brand,
  );
  return ThemeData(
    useMaterial3: true,
    colorScheme: scheme,
    fontFamily: 'BeVietnamPro',
    scaffoldBackgroundColor: scheme.surface,
    appBarTheme: AppBarTheme(
      backgroundColor: scheme.surface,
      surfaceTintColor: Colors.transparent,
      centerTitle: false,
      titleTextStyle: TextStyle(
        fontFamily: 'BeVietnamPro',
        fontSize: 22,
        fontWeight: FontWeight.w700,
        color: scheme.onSurface,
      ),
    ),
    cardTheme: CardThemeData(
      color: scheme.surfaceContainerLow,
      elevation: 0,
      margin: EdgeInsets.zero,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(22)),
    ),
    filledButtonTheme: FilledButtonThemeData(
      style: FilledButton.styleFrom(
        minimumSize: const Size(0, 52),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
        textStyle: const TextStyle(fontFamily: 'BeVietnamPro', fontWeight: FontWeight.w600),
      ),
    ),
    inputDecorationTheme: InputDecorationTheme(
      filled: true,
      fillColor: scheme.surfaceContainerHighest.withValues(alpha: 0.5),
      border: OutlineInputBorder(
        borderRadius: BorderRadius.circular(16),
        borderSide: BorderSide.none,
      ),
    ),
    pageTransitionsTheme: const PageTransitionsTheme(
      builders: {TargetPlatform.android: ZoomPageTransitionsBuilder()},
    ),
  );
}
