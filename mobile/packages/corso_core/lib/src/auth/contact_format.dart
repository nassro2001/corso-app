/// Numéros ivoiriens : 10 chiffres depuis 2021 ; les mobiles commencent par
/// 01 (Moov), 05 (MTN) ou 07 (Orange).
abstract final class IvorianPhone {
  static const countryCode = '+225';
  static const length = 10;

  /// Garde les chiffres seulement, 10 au maximum.
  static String digitsOf(String input) {
    final digits = input.replaceAll(RegExp(r'\D'), '');
    return digits.length > length ? digits.substring(0, length) : digits;
  }

  static bool isValidMobile(String digits) =>
      RegExp(r'^(01|05|07)\d{8}$').hasMatch(digits);

  /// « 0708123456 » → « 07 08 12 34 56 ».
  static String format(String digits) => digits
      .replaceAllMapped(RegExp(r'(\d{2})(?=\d)'), (m) => '${m[1]} ')
      .trimRight();

  /// « +225 07 08 12 34 56 ».
  static String international(String digits) =>
      '$countryCode ${format(digits)}';
}

bool isValidEmail(String input) =>
    RegExp(r'^[^\s@]+@[^\s@]+\.[^\s@]{2,}$').hasMatch(input.trim());
