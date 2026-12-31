/// Fiat currency used to display prices, totals and the chart.
enum DisplayCurrency {
  eur,
  usd;

  String get code => this == DisplayCurrency.eur ? 'EUR' : 'USD';

  /// Symbol shown next to amounts. USD is labeled USD (USDT is treated as USD).
  String get symbol => this == DisplayCurrency.eur ? '€' : 'USD';

  static DisplayCurrency fromCode(String? raw) {
    if (raw?.trim().toUpperCase() == 'USD') return DisplayCurrency.usd;
    return DisplayCurrency.eur;
  }
}
