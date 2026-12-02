import 'package:flutter/material.dart';

/// Palette CORSO validée (canevas « CORSO appli client », novembre 2026).
///
/// Règle : l'orange sert aux actions et accents (environ 10 % de l'écran).
/// Sur un bouton orange, le texte est bleu nuit (contraste 5:1), jamais blanc.
abstract final class CorsoColors {
  static const orange = Color(0xFFF96500);
  static const orangeDark = Color(0xFFB84A00); // liens, texte orange
  static const orangeSoft = Color(0xFFFFF3EA); // fonds légers
  static const orangeLine = Color(0xFFF6DCC6);
  static const navy = Color(0xFF0D2743); // titres, texte
  static const asphalt = Color(0xFF6B6A68); // texte secondaire
  static const background = Color(0xFFF6F5F2);
  static const surface = Color(0xFFFFFFFF);

  /// Séparateurs et contours décoratifs (cartes).
  static const border = Color(0xFFE4E2DE);

  /// Contour des champs de saisie : 3,4:1 sur blanc, on voit où taper.
  static const fieldBorder = Color(0xFF8F8B84);

  /// Texte d'exemple des champs : 5,2:1 sur blanc (lisible au soleil).
  static const placeholder = Color(0xFF6E6C69);
  static const success = Color(0xFF1F7A45);
  static const successSoft = Color(0xFFE8F4EC);
  static const successText = Color(0xFF1F5E37);
  static const error = Color(0xFFC62828);
  static const errorSoft = Color(0xFFFDECEC);
  static const disabled = Color(0xFFF3E6DC);
  static const onDisabled = Color(0xFF8A7F77);
}

/// Polices embarquées dans corso_core (pas de téléchargement au lancement).
abstract final class CorsoFonts {
  static const _package = 'corso_core';

  /// Texte courant, champs, boutons.
  static TextStyle manrope({
    double? size,
    FontWeight weight = FontWeight.w500,
    Color? color,
    double? height,
    double? letterSpacing,
  }) => _font('Manrope', size, weight, color, height, letterSpacing);

  /// Titres et prix.
  static TextStyle saira({
    double? size,
    FontWeight weight = FontWeight.w700,
    Color? color,
    double? height,
    double? letterSpacing,
  }) => _font('Saira', size, weight, color, height, letterSpacing);

  /// Le mot CORSO uniquement.
  static TextStyle sairaItalic({
    double? size,
    FontWeight weight = FontWeight.w800,
    Color? color,
    double? letterSpacing,
  }) => _font('SairaItalic', size, weight, color, 1, letterSpacing);

  // Polices variables : le poids passe par l'axe « wght ».
  static TextStyle _font(
    String family,
    double? size,
    FontWeight weight,
    Color? color,
    double? height,
    double? letterSpacing,
  ) => TextStyle(
    fontFamily: family,
    package: _package,
    fontSize: size,
    fontWeight: weight,
    fontVariations: [FontVariation.weight(weight.value.toDouble())],
    color: color,
    height: height,
    letterSpacing: letterSpacing,
    fontFeatures: const [FontFeature.tabularFigures()],
  );
}

ThemeData corsoTheme() {
  const scheme = ColorScheme(
    brightness: Brightness.light,
    primary: CorsoColors.orange,
    onPrimary: CorsoColors.navy,
    secondary: CorsoColors.navy,
    onSecondary: Colors.white,
    tertiary: CorsoColors.orangeDark,
    onTertiary: Colors.white,
    error: CorsoColors.error,
    onError: Colors.white,
    surface: CorsoColors.surface,
    onSurface: CorsoColors.navy,
    onSurfaceVariant: CorsoColors.asphalt,
    outline: CorsoColors.border,
  );

  final buttonShape = RoundedRectangleBorder(
    borderRadius: BorderRadius.circular(16),
  );

  return ThemeData(
    useMaterial3: true,
    colorScheme: scheme,
    scaffoldBackgroundColor: CorsoColors.surface,
    fontFamily: 'Manrope',
    package: 'corso_core',
    textTheme: TextTheme(
      headlineMedium: CorsoFonts.saira(
        size: 30,
        color: CorsoColors.navy,
        height: 1.15,
      ),
      titleMedium: CorsoFonts.manrope(
        size: 15,
        weight: FontWeight.w700,
        color: CorsoColors.navy,
      ),
      bodyLarge: CorsoFonts.manrope(
        size: 16,
        color: CorsoColors.asphalt,
        height: 1.5,
      ),
      bodyMedium: CorsoFonts.manrope(size: 14, color: CorsoColors.navy),
      bodySmall: CorsoFonts.manrope(
        size: 13,
        color: CorsoColors.asphalt,
        height: 1.4,
      ),
      labelLarge: CorsoFonts.manrope(size: 14, weight: FontWeight.w600),
    ),
    filledButtonTheme: FilledButtonThemeData(
      style: ButtonStyle(
        minimumSize: const WidgetStatePropertyAll(Size.fromHeight(56)),
        shape: WidgetStatePropertyAll(buttonShape),
        elevation: const WidgetStatePropertyAll(0),
        textStyle: WidgetStatePropertyAll(
          CorsoFonts.manrope(size: 17, weight: FontWeight.w800),
        ),
        backgroundColor: WidgetStateProperty.resolveWith(
          (states) => states.contains(WidgetState.disabled)
              ? CorsoColors.disabled
              : CorsoColors.orange,
        ),
        foregroundColor: WidgetStateProperty.resolveWith(
          (states) => states.contains(WidgetState.disabled)
              ? CorsoColors.onDisabled
              : CorsoColors.navy,
        ),
        overlayColor: WidgetStatePropertyAll(
          CorsoColors.navy.withValues(alpha: 0.08),
        ),
      ),
    ),
    textButtonTheme: TextButtonThemeData(
      style: ButtonStyle(
        minimumSize: const WidgetStatePropertyAll(Size.fromHeight(48)),
        shape: WidgetStatePropertyAll(buttonShape),
        foregroundColor: const WidgetStatePropertyAll(CorsoColors.navy),
        textStyle: WidgetStatePropertyAll(
          CorsoFonts.manrope(size: 15, weight: FontWeight.w700),
        ),
      ),
    ),
    textSelectionTheme: const TextSelectionThemeData(
      cursorColor: CorsoColors.orange,
      selectionHandleColor: CorsoColors.orange,
    ),
  );
}
