import 'package:flutter/material.dart';

/// Palette CORSO validée (canevas « CORSO appli client », novembre 2026),
/// en version claire et sombre.
///
/// Règle : l'orange sert aux actions et accents (environ 10 % de l'écran).
/// Sur un bouton orange, le texte est bleu nuit ([CorsoColors.ink], contraste
/// 5:1), jamais blanc, en clair comme en sombre.
class CorsoPalette {
  const CorsoPalette({
    required this.brightness,
    required this.navy,
    required this.asphalt,
    required this.background,
    required this.surface,
    required this.border,
    required this.fieldBorder,
    required this.placeholder,
    required this.orangeDark,
    required this.orangeSoft,
    required this.orangeLine,
    required this.success,
    required this.successSoft,
    required this.successText,
    required this.error,
    required this.errorSoft,
    required this.disabled,
    required this.onDisabled,
    required this.divider,
    required this.fill,
    required this.tabInactive,
  });

  final Brightness brightness;

  /// Titres et texte (bleu nuit en clair, presque blanc en sombre).
  final Color navy;

  /// Texte secondaire.
  final Color asphalt;
  final Color background;

  /// Cartes, feuilles, barres.
  final Color surface;

  /// Séparateurs et contours décoratifs (cartes).
  final Color border;

  /// Contour des champs de saisie : 3:1 au moins sur la surface.
  final Color fieldBorder;

  /// Texte d'exemple des champs : 4,5:1 au moins sur la surface.
  final Color placeholder;

  /// Liens et texte orange : 4,5:1 au moins sur la surface.
  final Color orangeDark;

  /// Fonds légers orangés (choix sélectionné, pastilles).
  final Color orangeSoft;
  final Color orangeLine;
  final Color success;
  final Color successSoft;
  final Color successText;
  final Color error;
  final Color errorSoft;
  final Color disabled;
  final Color onDisabled;

  /// Séparateurs fins à l'intérieur d'une liste.
  final Color divider;

  /// Rails des contrôles segmentés, fonds neutres.
  final Color fill;

  /// Onglet non sélectionné (barre de navigation).
  final Color tabInactive;

  static const light = CorsoPalette(
    brightness: Brightness.light,
    navy: Color(0xFF0D2743),
    asphalt: Color(0xFF6B6A68),
    background: Color(0xFFF6F5F2),
    surface: Color(0xFFFFFFFF),
    border: Color(0xFFE4E2DE),
    fieldBorder: Color(0xFF8F8B84),
    placeholder: Color(0xFF6E6C69),
    orangeDark: Color(0xFFB84A00),
    orangeSoft: Color(0xFFFFF3EA),
    orangeLine: Color(0xFFF6DCC6),
    success: Color(0xFF1F7A45),
    successSoft: Color(0xFFE8F4EC),
    successText: Color(0xFF1F5E37),
    error: Color(0xFFC62828),
    errorSoft: Color(0xFFFDECEC),
    disabled: Color(0xFFF3E6DC),
    onDisabled: Color(0xFF8A7F77),
    divider: Color(0xFFF0EEEA),
    fill: Color(0xFFE7E4DE),
    tabInactive: Color(0xFF6E6C69),
  );

  /// Sombre : fond bleu nuit très foncé (pas noir pur), texte blanc cassé
  /// (Apple, Dark Mode : « soften the color of white backgrounds »).
  static const dark = CorsoPalette(
    brightness: Brightness.dark,
    navy: Color(0xFFEEF1F4),
    asphalt: Color(0xFFA7AFB8),
    background: Color(0xFF0A1119),
    surface: Color(0xFF141D28),
    border: Color(0xFF26313E),
    fieldBorder: Color(0xFF7D8896),
    placeholder: Color(0xFF9AA3AE),
    orangeDark: Color(0xFFFF9A52),
    orangeSoft: Color(0xFF2E1D10),
    orangeLine: Color(0xFF5C3619),
    success: Color(0xFF4CC27E),
    successSoft: Color(0xFF112A1C),
    successText: Color(0xFF8ADDAB),
    error: Color(0xFFFF7B73),
    errorSoft: Color(0xFF3A1817),
    disabled: Color(0xFF2B2622),
    onDisabled: Color(0xFF9C928A),
    divider: Color(0xFF212B37),
    fill: Color(0xFF222D3A),
    tabInactive: Color(0xFF9AA3AE),
  );

  /// Palette affichée : suit le réglage clair/sombre du téléphone (voir
  /// [CorsoAppearance]).
  static CorsoPalette current = light;
}

/// Couleurs de l'écran affiché, dans le mode (clair ou sombre) du téléphone.
abstract final class CorsoColors {
  static CorsoPalette get _p => CorsoPalette.current;

  /// Orange CORSO : identique en clair et en sombre.
  static const orange = Color(0xFFF96500);

  /// Bleu nuit fixe : texte sur l'orange, fonds bleu nuit (hors mode).
  static const ink = Color(0xFF0D2743);

  static Color get orangeDark => _p.orangeDark;
  static Color get orangeSoft => _p.orangeSoft;
  static Color get orangeLine => _p.orangeLine;
  static Color get navy => _p.navy;
  static Color get asphalt => _p.asphalt;
  static Color get background => _p.background;
  static Color get surface => _p.surface;
  static Color get border => _p.border;
  static Color get fieldBorder => _p.fieldBorder;
  static Color get placeholder => _p.placeholder;
  static Color get success => _p.success;
  static Color get successSoft => _p.successSoft;
  static Color get successText => _p.successText;
  static Color get error => _p.error;
  static Color get errorSoft => _p.errorSoft;
  static Color get disabled => _p.disabled;
  static Color get onDisabled => _p.onDisabled;
  static Color get divider => _p.divider;
  static Color get fill => _p.fill;
  static Color get tabInactive => _p.tabInactive;

  /// Mode sombre affiché.
  static bool get isDark => _p.brightness == Brightness.dark;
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

ThemeData corsoTheme([CorsoPalette p = CorsoPalette.light]) {
  final scheme = ColorScheme(
    brightness: p.brightness,
    primary: CorsoColors.orange,
    onPrimary: CorsoColors.ink,
    secondary: p.navy,
    onSecondary: p.surface,
    tertiary: p.orangeDark,
    onTertiary: p.surface,
    error: p.error,
    onError: p.surface,
    surface: p.surface,
    onSurface: p.navy,
    onSurfaceVariant: p.asphalt,
    outline: p.border,
  );

  final buttonShape = RoundedRectangleBorder(
    borderRadius: BorderRadius.circular(16),
  );

  return ThemeData(
    useMaterial3: true,
    colorScheme: scheme,
    brightness: p.brightness,
    scaffoldBackgroundColor: p.surface,
    canvasColor: p.surface,
    dividerColor: p.border,
    // Barres d'information : bleu nuit en clair, surface relevée en sombre.
    snackBarTheme: SnackBarThemeData(
      backgroundColor: p.brightness == Brightness.dark
          ? const Color(0xFF253242)
          : CorsoColors.ink,
      contentTextStyle: CorsoFonts.manrope(size: 15, color: Colors.white),
    ),
    bottomSheetTheme: BottomSheetThemeData(
      backgroundColor: p.surface,
      surfaceTintColor: Colors.transparent,
    ),
    dialogTheme: DialogThemeData(backgroundColor: p.surface),
    appBarTheme: AppBarTheme(
      backgroundColor: p.surface,
      foregroundColor: p.navy,
      surfaceTintColor: Colors.transparent,
    ),
    fontFamily: 'Manrope',
    package: 'corso_core',
    textTheme: TextTheme(
      headlineMedium: CorsoFonts.saira(size: 30, color: p.navy, height: 1.15),
      titleMedium: CorsoFonts.manrope(
        size: 15,
        weight: FontWeight.w700,
        color: p.navy,
      ),
      bodyLarge: CorsoFonts.manrope(size: 16, color: p.asphalt, height: 1.5),
      bodyMedium: CorsoFonts.manrope(size: 14, color: p.navy),
      bodySmall: CorsoFonts.manrope(size: 13, color: p.asphalt, height: 1.4),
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
              ? p.disabled
              : CorsoColors.orange,
        ),
        foregroundColor: WidgetStateProperty.resolveWith(
          (states) => states.contains(WidgetState.disabled)
              ? p.onDisabled
              : CorsoColors.ink,
        ),
        overlayColor: WidgetStatePropertyAll(p.navy.withValues(alpha: 0.08)),
      ),
    ),
    textButtonTheme: TextButtonThemeData(
      style: ButtonStyle(
        minimumSize: const WidgetStatePropertyAll(Size.fromHeight(48)),
        shape: WidgetStatePropertyAll(buttonShape),
        foregroundColor: WidgetStatePropertyAll(p.navy),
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

/// Met la palette CORSO au mode (clair ou sombre) du thème affiché. À placer
/// sous `MaterialApp` (paramètre `builder`). Quand le téléphone change de
/// mode, tout l'écran est redessiné, sans perdre l'état (saisies, position
/// dans la navigation).
class CorsoAppearance extends StatefulWidget {
  const CorsoAppearance({super.key, required this.child});

  final Widget child;

  @override
  State<CorsoAppearance> createState() => _CorsoAppearanceState();
}

class _CorsoAppearanceState extends State<CorsoAppearance> {
  Brightness? _shown;

  @override
  Widget build(BuildContext context) {
    final brightness = Theme.of(context).brightness;
    CorsoPalette.current = brightness == Brightness.dark
        ? CorsoPalette.dark
        : CorsoPalette.light;
    if (_shown != null && _shown != brightness) {
      // Les couleurs sont lues sans dépendance (CorsoColors) : on redessine
      // tous les widgets en dessous.
      void rebuild(Element e) {
        e.markNeedsBuild();
        e.visitChildren(rebuild);
      }

      (context as Element).visitChildren(rebuild);
    }
    _shown = brightness;
    return widget.child;
  }
}
