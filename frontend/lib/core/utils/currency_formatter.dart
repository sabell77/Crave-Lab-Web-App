class CurrencyFormatter {
  /// Safely parses num, String (from PHP PDO JSON), or null into a double
  static double toDouble(dynamic value) {
    if (value == null) return 0.0;
    if (value is num) return value.toDouble();
    if (value is String) {
      final cleaned = value.replaceAll('RM', '').trim();
      return double.tryParse(cleaned) ?? 0.0;
    }
    return 0.0;
  }

  /// Rounds MYR amounts to 2 decimal places to prevent floating-point drift
  static double roundMyr(double amount) {
    return double.parse(amount.toStringAsFixed(2));
  }

  /// Standard price display matching Hi-Fi Prototype: "RM 11.50"
  static String format(dynamic amount) {
    final val = toDouble(amount);
    return 'RM ${val.toStringAsFixed(2)}';
  }

  /// Paid add-on display in customisation & cart: "+RM 1.50"
  static String formatAddon(dynamic amount) {
    final val = toDouble(amount).abs();
    return '+RM ${val.toStringAsFixed(2)}';
  }

  /// Voucher, loyalty stamp & referral credit deductions: "-RM 4.90"
  static String formatDiscount(dynamic amount) {
    final val = toDouble(amount).abs();
    return '-RM ${val.toStringAsFixed(2)}';
  }
}
