import 'package:intl/intl.dart';

final _qty = NumberFormat('#,##0.########', 'it_IT');
final _pct = NumberFormat('#,##0.00', 'it_IT');

String formatQty(double value) {
  try {
    return _qty.format(value);
  } catch (_) {
    return value.toString();
  }
}

/// Quantity with up to 16 useful decimals, Italian separators, no rounding
/// of leading digits. Used when listing exact balances to copy.
String formatQtyPrecise(double value) {
  if (value.isNaN || value.isInfinite) return '—';
  try {
    return NumberFormat('#,##0.################', 'it_IT').format(value);
  } catch (_) {
    return value.toString();
  }
}

/// Price multiple, e.g. × 4,44.
String formatMultiplier(double value) {
  if (value.isNaN || value.isInfinite) return '—';
  try {
    return '× ${NumberFormat('#,##0.####', 'it_IT').format(value)}';
  } catch (_) {
    return '× ${value.toString()}';
  }
}

/// Signed percent, es. +12,34 %.
String formatPercent(double value) {
  final sign = value > 0 ? '+' : '';
  try {
    return '$sign${_pct.format(value)} %';
  } catch (_) {
    return '$sign${value.toStringAsFixed(2)} %';
  }
}

String formatDateTime(DateTime time) {
  final local = time.toLocal();
  String two(int v) => v.toString().padLeft(2, '0');
  return '${two(local.day)}/${two(local.month)}/${local.year} '
      '${two(local.hour)}:${two(local.minute)}';
}

/// Plain number for an input field: no thousands separator, comma decimal.
/// Keeps full precision; never rounds to 2 decimal places.
String editableNumber(double value) {
  if (value.isNaN || value.isInfinite) return '';
  if (value == value.roundToDouble() && value.abs() < 1e15) {
    return value.toStringAsFixed(0);
  }
  var decimals = 12;
  final abs = value.abs();
  if (abs > 0 && abs < 1) {
    var scaled = abs;
    var leading = 0;
    while (scaled < 1 && leading < 16) {
      scaled *= 10;
      leading++;
    }
    final needed = leading + 8;
    if (needed > decimals) decimals = needed > 16 ? 16 : needed;
  }
  var text = value.toStringAsFixed(decimals);
  text = text.replaceFirst(RegExp(r'0+$'), '').replaceFirst(RegExp(r'\.$'), '');
  return text.replaceAll('.', ',');
}

/// Reads "1.234,56", "1234,56", "1234.56" or "1,234.56".
double? parseDecimal(String raw) {
  var text = raw.trim().replaceAll(' ', '').replaceAll('\u00a0', '');
  text = text.replaceAll('€', '').replaceAll('\$', '');
  if (text.isEmpty) return null;
  final lastComma = text.lastIndexOf(',');
  final lastDot = text.lastIndexOf('.');
  if (lastComma >= 0 && lastDot >= 0) {
    if (lastComma > lastDot) {
      text = text.replaceAll('.', '').replaceAll(',', '.');
    } else {
      text = text.replaceAll(',', '');
    }
  } else if (lastComma >= 0) {
    if (','.allMatches(text).length > 1) return null;
    text = text.replaceAll(',', '.');
  } else if (lastDot >= 0 && '.'.allMatches(text).length > 1) {
    text = text.replaceAll('.', '');
  }
  final value = double.tryParse(text);
  if (value == null || value.isNaN || value.isInfinite) return null;
  return value;
}
