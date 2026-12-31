import 'display_currency.dart';

/// One fungible balance read from a public address.
class WalletBalance {
  final String symbol;
  final String name;
  final double amount;
  final double? currentPriceEur;
  final double? currentPriceUsd;

  /// Short chain badge such as Hyperliquid or HyperEVM. Null for plain rows.
  final String? badge;

  /// When false the row is still shown, but Binance must not price it.
  /// Spam tokens that share a ticker stay visible with no invented value.
  final bool priceable;

  const WalletBalance({
    required this.symbol,
    required this.name,
    required this.amount,
    this.currentPriceEur,
    this.currentPriceUsd,
    this.badge,
    this.priceable = true,
  });

  double? priceFor(DisplayCurrency currency) =>
      currency == DisplayCurrency.usd ? currentPriceUsd : currentPriceEur;

  double? valueFor(DisplayCurrency currency) {
    final price = priceFor(currency);
    if (price == null) return null;
    return price * amount;
  }

  WalletBalance copyWith({
    String? symbol,
    String? name,
    double? amount,
    double? currentPriceEur,
    double? currentPriceUsd,
    String? badge,
    bool? priceable,
  }) {
    return WalletBalance(
      symbol: symbol ?? this.symbol,
      name: name ?? this.name,
      amount: amount ?? this.amount,
      currentPriceEur: currentPriceEur ?? this.currentPriceEur,
      currentPriceUsd: currentPriceUsd ?? this.currentPriceUsd,
      badge: badge ?? this.badge,
      priceable: priceable ?? this.priceable,
    );
  }

  factory WalletBalance.fromJson(Map<String, dynamic> json) {
    final badge = json['badge'] as String?;
    return WalletBalance(
      symbol: (json['symbol'] as String).toUpperCase(),
      name: json['name'] as String,
      amount: (json['amount'] as num).toDouble(),
      currentPriceEur: (json['currentPriceEur'] as num?)?.toDouble(),
      currentPriceUsd: (json['currentPriceUsd'] as num?)?.toDouble(),
      badge: badge == null || badge.trim().isEmpty ? null : badge,
      priceable: json['priceable'] as bool? ?? true,
    );
  }

  Map<String, dynamic> toJson() => {
    'symbol': symbol,
    'name': name,
    'amount': amount,
    'currentPriceEur': currentPriceEur,
    'currentPriceUsd': currentPriceUsd,
    'badge': badge,
    'priceable': priceable,
  };
}
