import 'package:material_ui/material_ui.dart';

abstract final class VaultDesign {
  static const phoneBreakpoint = 800.0;
  static const maxWidth = 1440.0;
  static const bodyFont = 'HostGrotesk';
  static const secretFont = 'AtkinsonMono';
  static const duration = Duration(milliseconds: 180);
  static const blue = Color(0xffa5b8d0);
  static const lilac = Color(0xffb29cce);
  static const sage = Color(0xffbdcc96);
  static const slate = Color(0xff9bafaa);
  static const tileInk = Color(0xff111820);
  static const tileIcon = Color(0xfff5f6f4);
  static const error = Color(0xffc84d48);
}

@immutable
class VaultColors extends ThemeExtension<VaultColors> {
  const VaultColors({
    required this.background,
    required this.surface,
    required this.raised,
    required this.ink,
    required this.muted,
    required this.rule,
    required this.accent,
    required this.onAccent,
    required this.selection,
    required this.phone,
  });
  final Color background,
      surface,
      raised,
      ink,
      muted,
      rule,
      accent,
      onAccent,
      selection;
  final bool phone;
  static VaultColors of(BuildContext context) =>
      Theme.of(context).extension<VaultColors>()!;
  factory VaultColors.forMode({required bool dark, required bool phone}) {
    if (phone) {
      return dark
          ? const VaultColors(
              background: Color(0xff090b0d),
              surface: Color(0xff141619),
              raised: Color(0xff22252a),
              ink: Color(0xfff1f3f5),
              muted: Color(0xffaaafb7),
              rule: Color(0xff30343a),
              accent: Color(0xffe9ecef),
              onAccent: Color(0xff13161b),
              selection: Color(0xff292d33),
              phone: true,
            )
          : const VaultColors(
              background: Color(0xfff0f2f5),
              surface: Color(0xffffffff),
              raised: Color(0xffe4e8ed),
              ink: Color(0xff171b21),
              muted: Color(0xff5c6470),
              rule: Color(0xffccd2da),
              accent: Color(0xff20262e),
              onAccent: Color(0xfff3f5f7),
              selection: Color(0xffdce2e9),
              phone: true,
            );
    }
    return dark
        ? const VaultColors(
            background: Color(0xff0c0f13),
            surface: Color(0xff15191f),
            raised: Color(0xff20262e),
            ink: Color(0xffeef1f5),
            muted: Color(0xffa4afbd),
            rule: Color(0xff343e4a),
            accent: Color(0xfff5bb3e),
            onAccent: Color(0xff292014),
            selection: Color(0xff3d2d0b),
            phone: false,
          )
        : const VaultColors(
            background: Color(0xfff4f6f8),
            surface: Color(0xffffffff),
            raised: Color(0xffedf0f4),
            ink: Color(0xff1c242e),
            muted: Color(0xff5b6675),
            rule: Color(0xffd7dde4),
            accent: Color(0xffa55d0f),
            onAccent: Color(0xffffffff),
            selection: Color(0xfffff0dc),
            phone: false,
          );
  }
  @override
  VaultColors copyWith() => this;
  @override
  VaultColors lerp(covariant VaultColors? other, double t) =>
      other == null || t < .5 ? this : other;
}

ThemeData vaultTheme({required bool dark, required bool phone}) {
  final c = VaultColors.forMode(dark: dark, phone: phone);
  final radius = BorderRadius.circular(phone ? 18 : 6);
  final scheme =
      ColorScheme.fromSeed(
        seedColor: c.accent,
        brightness: dark ? Brightness.dark : Brightness.light,
      ).copyWith(
        primary: c.accent,
        onPrimary: c.onAccent,
        surface: c.surface,
        onSurface: c.ink,
        onSurfaceVariant: c.muted,
        outline: c.rule,
        surfaceContainerHighest: c.raised,
        primaryContainer: c.selection,
        onPrimaryContainer: c.ink,
        error: dark ? const Color(0xffff918b) : VaultDesign.error,
        onError: dark ? const Color(0xff3b0607) : const Color(0xffffffff),
      );
  return ThemeData(
    useMaterial3: true,
    colorScheme: scheme,
    scaffoldBackgroundColor: c.background,
    fontFamily: VaultDesign.bodyFont,
    extensions: [c],
    textTheme: TextTheme(
      bodyMedium: TextStyle(fontSize: 16, color: c.ink),
      bodySmall: TextStyle(fontSize: 13, color: c.muted),
      titleLarge: TextStyle(
        fontSize: 28,
        fontWeight: FontWeight.w500,
        color: c.ink,
      ),
      titleMedium: TextStyle(
        fontSize: 18,
        fontWeight: FontWeight.w500,
        color: c.ink,
      ),
    ),
    dividerColor: c.rule,
    iconTheme: IconThemeData(color: c.ink, size: 20),
    filledButtonTheme: FilledButtonThemeData(
      style: FilledButton.styleFrom(
        minimumSize: Size(48, phone ? 48 : 44),
        shape: RoundedRectangleBorder(borderRadius: radius),
        textStyle: const TextStyle(
          fontFamily: VaultDesign.bodyFont,
          fontSize: 15,
          fontWeight: FontWeight.w500,
        ),
      ),
    ),
    outlinedButtonTheme: OutlinedButtonThemeData(
      style: OutlinedButton.styleFrom(
        minimumSize: Size(48, phone ? 48 : 44),
        foregroundColor: c.ink,
        side: BorderSide(color: c.rule),
        shape: RoundedRectangleBorder(borderRadius: radius),
      ),
    ),
    inputDecorationTheme: InputDecorationTheme(
      filled: true,
      fillColor: c.surface,
      contentPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 16),
      border: OutlineInputBorder(
        borderRadius: radius,
        borderSide: BorderSide(color: c.rule),
      ),
      enabledBorder: OutlineInputBorder(
        borderRadius: radius,
        borderSide: BorderSide(color: c.rule),
      ),
      focusedBorder: OutlineInputBorder(
        borderRadius: radius,
        borderSide: BorderSide(color: c.accent, width: 2),
      ),
      labelStyle: TextStyle(color: c.muted),
      hintStyle: TextStyle(color: c.muted),
    ),
    dialogTheme: DialogThemeData(
      backgroundColor: c.surface,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(22)),
    ),
    navigationBarTheme: NavigationBarThemeData(
      labelTextStyle: WidgetStateProperty.resolveWith(
        (states) => TextStyle(
          fontSize: 12,
          color: states.contains(WidgetState.selected) ? c.ink : c.muted,
        ),
      ),
      iconTheme: WidgetStateProperty.resolveWith(
        (states) => IconThemeData(
          color: states.contains(WidgetState.selected) ? c.onAccent : c.ink,
          size: 22,
        ),
      ),
    ),
    snackBarTheme: SnackBarThemeData(
      backgroundColor: c.raised,
      contentTextStyle: TextStyle(color: c.ink),
      behavior: SnackBarBehavior.floating,
    ),
    visualDensity: VisualDensity.standard,
  );
}

TextStyle secretStyle(BuildContext context) => TextStyle(
  fontFamily: VaultDesign.secretFont,
  fontSize: 16,
  color: VaultColors.of(context).ink,
  height: 1.5,
);
