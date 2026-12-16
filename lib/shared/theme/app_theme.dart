import 'package:material_ui/material_ui.dart';

class AppTheme {
  static const _seed = Color(0xFF2E6B5E); // muted teal

  /// Side colours used everywhere left/right data is drawn.
  static const leftSide = Color(0xFF2E7DD1);
  static const rightSide = Color(0xFFE07A1F);

  static ThemeData _base(Brightness b) {
    final scheme = ColorScheme.fromSeed(seedColor: _seed, brightness: b);
    return ThemeData(
      colorScheme: scheme,
      cardTheme: CardThemeData(
        elevation: 0,
        color: scheme.surfaceContainerLow,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
        margin: EdgeInsets.zero,
      ),
      appBarTheme: const AppBarTheme(centerTitle: false),
    );
  }

  static ThemeData light() => _base(Brightness.light);
  static ThemeData dark() => _base(Brightness.dark);
}
