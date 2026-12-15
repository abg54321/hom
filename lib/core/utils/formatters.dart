import 'package:intl/intl.dart';

class NexusFormatters {
  NexusFormatters._();

  static String formatTemp(double value, {String unit = 'C'}) {
    if (unit == 'F') {
      final f = (value * 9 / 5) + 32;
      return '${f.toStringAsFixed(1)}°F';
    }
    return '${value.toStringAsFixed(1)}°C';
  }

  static String formatHumidity(double value) => '${value.toStringAsFixed(0)}%';

  static String formatWatts(double watts) {
    if (watts >= 1000) {
      return '${(watts / 1000).toStringAsFixed(2)} kW';
    }
    return '${watts.toStringAsFixed(0)} W';
  }

  static String formatKwh(double kwh) => '${kwh.toStringAsFixed(2)} kWh';

  static String formatCurrency(
    double amount, {
    String currency = 'USD',
    bool isArabic = true,
  }) {
    if (currency.toUpperCase() == 'IQD') {
      final formatted = amount.toStringAsFixed(0);
      return isArabic ? '$formatted د.ع' : '$formatted IQD';
    }
    return '\$${amount.toStringAsFixed(2)}';
  }

  static String formatTime(DateTime dt, {bool isArabic = true}) {
    return DateFormat('HH:mm', isArabic ? 'ar' : 'en').format(dt);
  }

  static String formatDateTime(DateTime dt, {bool isArabic = true}) {
    return DateFormat('MM/dd HH:mm', isArabic ? 'ar' : 'en').format(dt);
  }

  static String greeting({required bool isArabic, DateTime? now}) {
    final hour = (now ?? DateTime.now()).hour;
    if (hour < 12) {
      return isArabic ? 'صباح الخير' : 'Good Morning';
    } else if (hour < 17) {
      return isArabic ? 'طاب مساؤك' : 'Good Afternoon';
    }
    return isArabic ? 'مساء الخير' : 'Good Evening';
  }
}
