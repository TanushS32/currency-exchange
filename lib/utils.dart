import 'package:flutter/services.dart';
import 'package:intl/intl.dart';

String formatQty(double value) {
  if (value.isNaN || !value.isFinite) return '';
  // 6 decimal places, not 4: low-value currencies (e.g. VND, IDR trade
  // around 0.003-0.005 INR) need that extra precision, or the displayed
  // rate rounds away enough of itself that qty × displayed-rate stops
  // matching the actual stored amount once quantities run into the millions.
  var fixed = value.toStringAsFixed(6);
  fixed = fixed.replaceFirst(RegExp(r'\.?0+$'), '');
  return fixed;
}

final NumberFormat _inr = NumberFormat('#,##,##0', 'en_IN');
final NumberFormat _inr2 = NumberFormat('#,##,##0.00', 'en_IN');
final NumberFormat _qtyGrouped = NumberFormat('#,##,##0.######', 'en_IN');

/// Whole rupees with Indian grouping, for display: 124982 -> "1,24,982".
String formatMoney(double value) {
  if (value.isNaN || !value.isFinite) return '0';
  return _inr.format(value.round());
}

/// Whole rupees without grouping, for text fields that are parsed back.
String formatMoneyPlain(double value) {
  if (value.isNaN || !value.isFinite) return '0';
  return value.round().toString();
}

String formatMoney2(double value) {
  if (value.isNaN || !value.isFinite) return '0.00';
  return _inr2.format(value);
}

/// Quantity with Indian grouping for display (66,60,000 is easier to read than 6660000).
String formatQtyGrouped(double value) {
  if (value.isNaN || !value.isFinite) return '';
  return _qtyGrouped.format(double.parse(value.toStringAsFixed(6)));
}

String formatDateTime(DateTime dt) {
  final local = dt.toLocal();
  final d = local.day.toString().padLeft(2, '0');
  final m = local.month.toString().padLeft(2, '0');
  final y = local.year.toString();
  final hour12 = local.hour % 12 == 0 ? 12 : local.hour % 12;
  final min = local.minute.toString().padLeft(2, '0');
  final ampm = local.hour < 12 ? 'am' : 'pm';
  return '$d/$m/$y $hour12:$min $ampm';
}

/// Parses a number typed by a person: ignores commas/spaces/₹, and treats
/// anything negative, blank or invalid as 0.
double parseAmount(String text) {
  final n = double.tryParse(text.replaceAll(RegExp(r'[,\s₹]'), ''));
  if (n == null || n.isNaN || !n.isFinite || n < 0) return 0;
  return n;
}

/// Lets only a plain positive decimal into a field. Pasted "1,000" or
/// "₹ 500" are cleaned to 1000 / 500 instead of silently becoming 0, and a
/// minus sign can't be typed (it used to make totals negative).
class DecimalInputFormatter extends TextInputFormatter {
  static final _valid = RegExp(r'^\d*\.?\d*$');

  @override
  TextEditingValue formatEditUpdate(TextEditingValue oldValue, TextEditingValue newValue) {
    final cleaned = newValue.text.replaceAll(RegExp(r'[,\s₹]'), '');
    if (!_valid.hasMatch(cleaned)) return oldValue;
    if (cleaned == newValue.text) return newValue;
    return TextEditingValue(text: cleaned, selection: TextSelection.collapsed(offset: cleaned.length));
  }
}
