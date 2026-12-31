import 'package:intl/intl.dart';

import '../models/display_currency.dart';

/// Formats a fiat amount in Italian style: comma decimals, dot thousands.
///
/// Values with absolute value >= 1 (and zero) keep 2 decimal places, e.g.
/// `1.234,50 €`. Values between 0 and 1 show at least 4 significant digits
/// after the leading zeros, e.g. `0,000004123 €`. Never uses scientific
/// notation.
String formatMoney(double value, DisplayCurrency currency) {
  return '${formatMoneyAmount(value)} ${currency.symbol}';
}

/// Amount only, without the currency symbol. Used by tests and compact labels.
String formatMoneyAmount(double value) {
  if (value.isNaN || value.isInfinite) return '—';
  if (value == 0) return '0,00';

  final sign = value < 0 ? '-' : '';
  final abs = value.abs();
  final decimals = abs >= 1 ? 2 : _decimalsForSmall(abs);
  final fixed = abs.toStringAsFixed(decimals);
  final rounded = double.tryParse(fixed);
  if (rounded == null || rounded == 0) return '0,00';
  // 0,99996 rounded to 4 decimals becomes 1,0000: show it as a normal total.
  if (abs < 1 && rounded >= 1) {
    return '$sign${_italianNumber(rounded.toStringAsFixed(2))}';
  }
  return '$sign${_italianNumber(fixed)}';
}

/// How many decimal places are needed to keep 4 significant digits when [abs]
/// is in `(0, 1)`.
int _decimalsForSmall(double abs) {
  var scaled = abs;
  var decimals = 0;
  while (scaled < 1000 && decimals < 18) {
    scaled *= 10;
    decimals++;
  }
  return decimals < 4 ? 4 : decimals;
}

String _italianNumber(String fixed) {
  final parts = fixed.split('.');
  final grouped = _groupThousands(parts[0]);
  if (parts.length == 1 || parts[1].isEmpty) return grouped;
  return '$grouped,${parts[1]}';
}

String _groupThousands(String digits) {
  final buf = StringBuffer();
  final n = digits.length;
  for (var i = 0; i < n; i++) {
    if (i > 0 && (n - i) % 3 == 0) buf.write('.');
    buf.write(digits[i]);
  }
  return buf.toString();
}

/// Short axis label, Italian compact notation (es. 1,2 mln €).
String formatCompactMoney(double value, DisplayCurrency currency) {
  try {
    final number = NumberFormat.compact(locale: 'it_IT').format(value);
    return currency == DisplayCurrency.eur ? '$number €' : '$number USD';
  } catch (_) {
    return formatMoney(value, currency);
  }
}

String formatTimeHm(DateTime time) {
  final local = time.toLocal();
  final hh = local.hour.toString().padLeft(2, '0');
  final mm = local.minute.toString().padLeft(2, '0');
  return '$hh:$mm';
}
