import 'package:flutter/material.dart';

/// A plain palette: neutral surfaces, readable text and one green accent.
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
  });

  final Color background;
  final Color field;
  final Color line;
  final Color text;
  final Color muted;
  final Color accent;
  final Color onAccent;
  final Color error;

  static const light = TamamColors(
    background: Colors.white,
    field: Color(0xFFF5F5F5),
    line: Color(0xFFE6E6E6),
    text: Color(0xFF1A1A1A),
    muted: Color(0xFF666666),
    accent: Color(0xFF1F6B4F),
    onAccent: Colors.white,
    error: Color(0xFFB3261E),
  );

  static const dark = TamamColors(
    background: Color(0xFF121212),
    field: Color(0xFF1E1E1E),
    line: Color(0xFF2E2E2E),
    text: Color(0xFFEDEDED),
    muted: Color(0xFFA6A6A6),
    accent: Color(0xFF7CC4A4),
    onAccent: Color(0xFF10241B),
    error: Color(0xFFF2B8B5),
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
    outlineVariant: colors.line,
    error: colors.error,
  );
  OutlineInputBorder border(Color color, [double width = 1]) =>
      OutlineInputBorder(
        borderRadius: BorderRadius.circular(10),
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
      backgroundColor: colors.background,
      foregroundColor: colors.text,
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
        minimumSize: const Size(64, 50),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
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
