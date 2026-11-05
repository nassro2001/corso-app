import 'package:flutter/material.dart';

/// Couleurs de la charte CORSO (business plan) : bleu bitume, orange,
/// gris asphalte. Les valeurs exactes sont à ajuster avec le logo du client.
class CorsoColors {
  static const bitumeBlue = Color(0xFF1F3A5F);
  static const orange = Color(0xFFF28C28);
  static const asphaltGrey = Color(0xFF4A4A4A);
}

ThemeData corsoTheme() {
  return ThemeData(
    colorScheme: ColorScheme.fromSeed(
      seedColor: CorsoColors.bitumeBlue,
      primary: CorsoColors.bitumeBlue,
      secondary: CorsoColors.orange,
    ),
    useMaterial3: true,
  );
}
