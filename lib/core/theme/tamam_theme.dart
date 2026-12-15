import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

/// Light status bar icons, because every screen starts with emerald.
final heroOverlayStyle = SystemUiOverlayStyle.light.copyWith(
  statusBarColor: Colors.transparent,
);

/// Three colors: deep emerald, soft gold and ivory. Every other tone here is
/// a lighter or darker step of one of them.
@immutable
class TamamColors extends ThemeExtension<TamamColors> {
  const TamamColors({
    required this.background,
    required this.field,
    required this.line,
    required this.text,
    required this.muted,
    required this.accent,
    required this.onAccent,
    required this.error,
    required this.hero,
    required this.gold,
  });

  final Color background;
  final Color field;
  final Color line;
  final Color text;
  final Color muted;
  final Color accent;
  final Color onAccent;
  final Color error;

  /// The emerald behind page headers, and the gold drawn on it.
  final Color hero;
  final Color gold;

  static const onHero = Color(0xFFF8F3E7);
  static const onHeroMuted = Color(0xFFBCCBC1);

  static const light = TamamColors(
    background: Color(0xFFFCFAF5),
    field: Color(0xFFF4F0E6),
    line: Color(0xFFE8E2D4),
    text: Color(0xFF12211B),
    muted: Color(0xFF5C6861),
    accent: Color(0xFF0E4A38),
    onAccent: Color(0xFFF8F3E7),
    error: Color(0xFFA32A22),
    hero: Color(0xFF0B3A2C),
    gold: Color(0xFFCDAE6B),
  );

  static const dark = TamamColors(
    background: Color(0xFF09130F),
    field: Color(0xFF12201A),
    line: Color(0xFF1E3028),
    text: Color(0xFFF3EDDF),
    muted: Color(0xFFA2B0A7),
    accent: Color(0xFFD6B878),
    onAccent: Color(0xFF0A1F17),
    error: Color(0xFFF0B4AE),
    hero: Color(0xFF0B2C21),
    gold: Color(0xFFD6B878),
  );

  @override
  TamamColors copyWith() => this;

  @override
  TamamColors lerp(TamamColors? other, double t) {
    if (other == null) return this;
    Color mix(Color a, Color b) => Color.lerp(a, b, t)!;
    return TamamColors(
      background: mix(background, other.background),
      field: mix(field, other.field),
      line: mix(line, other.line),
      text: mix(text, other.text),
      muted: mix(muted, other.muted),
      accent: mix(accent, other.accent),
      onAccent: mix(onAccent, other.onAccent),
      error: mix(error, other.error),
      hero: mix(hero, other.hero),
      gold: mix(gold, other.gold),
    );
  }
}

extension TamamThemeContext on BuildContext {
  TamamColors get tamam => Theme.of(this).extension<TamamColors>()!;
}

/// No font family is set, so text uses the phone's own font.
ThemeData buildTamamTheme(Brightness brightness) {
  final colors = brightness == Brightness.dark
      ? TamamColors.dark
      : TamamColors.light;
  final scheme = ColorScheme.fromSeed(
    seedColor: TamamColors.light.accent,
    brightness: brightness,
    surface: colors.background,
    primary: colors.accent,
    onPrimary: colors.onAccent,
    onSurface: colors.text,
    onSurfaceVariant: colors.muted,
    outline: colors.muted,
    outlineVariant: colors.line,
    surfaceContainerHighest: colors.field,
    surfaceContainerHigh: colors.field,
    error: colors.error,
  );
  OutlineInputBorder border(Color color, [double width = 1]) =>
      OutlineInputBorder(
        borderRadius: BorderRadius.circular(14),
        borderSide: BorderSide(color: color, width: width),
      );
  Color selectable(Set<WidgetState> states) =>
      states.contains(WidgetState.selected) ? colors.accent : colors.muted;

  return ThemeData(
    useMaterial3: true,
    colorScheme: scheme,
    scaffoldBackgroundColor: colors.background,
    extensions: [colors],
    appBarTheme: AppBarTheme(
      backgroundColor: colors.hero,
      foregroundColor: TamamColors.onHero,
      systemOverlayStyle: heroOverlayStyle,
      elevation: 0,
      scrolledUnderElevation: 0,
    ),
    dividerTheme: DividerThemeData(color: colors.line, space: 1, thickness: 1),
    listTileTheme: ListTileThemeData(
      contentPadding: EdgeInsets.zero,
      iconColor: colors.muted,
    ),
    inputDecorationTheme: InputDecorationTheme(
      filled: true,
      fillColor: colors.field,
      border: border(colors.line),
      enabledBorder: border(colors.line),
      focusedBorder: border(colors.accent, 1.5),
    ),
    filledButtonTheme: FilledButtonThemeData(
      style: FilledButton.styleFrom(
        minimumSize: const Size(64, 54),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
      ),
    ),
    navigationBarTheme: NavigationBarThemeData(
      backgroundColor: colors.background,
      indicatorColor: Colors.transparent,
      elevation: 0,
      iconTheme: WidgetStateProperty.resolveWith(
        (states) => IconThemeData(color: selectable(states)),
      ),
      labelTextStyle: WidgetStateProperty.resolveWith(
        (states) => TextStyle(color: selectable(states), fontSize: 12),
      ),
    ),
  );
}
