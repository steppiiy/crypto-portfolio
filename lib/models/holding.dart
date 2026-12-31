import 'display_currency.dart';

/// A user holding: coin + quantity.
class Holding {
  final String coinId;
  final String symbol;
  final String name;
  final double quantity;
  final String? imageUrl;

  /// Last known price in EUR. Persisted so a failed refresh can still show it.
  final double? currentPriceEur;

  /// Last known price in USD (USDT treated as USD). Persisted like the EUR price.
  final double? currentPriceUsd;

  const Holding({
    required this.coinId,
    required this.symbol,
    required this.name,
    required this.quantity,
    this.imageUrl,
    this.currentPriceEur,
    this.currentPriceUsd,
  });

  double get valueEur =>
      currentPriceEur == null ? 0.0 : currentPriceEur! * quantity;

  double get valueUsd =>
      currentPriceUsd == null ? 0.0 : currentPriceUsd! * quantity;

  bool get hasPrice => currentPriceEur != null;

  double? priceFor(DisplayCurrency currency) =>
      currency == DisplayCurrency.usd ? currentPriceUsd : currentPriceEur;

  double? valueFor(DisplayCurrency currency) {
    final price = priceFor(currency);
    if (price == null) return null;
    return price * quantity;
  }

  Holding copyWith({
    String? coinId,
    String? symbol,
    String? name,
    double? quantity,
    String? imageUrl,
    double? currentPriceEur,
    double? currentPriceUsd,
  }) {
    return Holding(
      coinId: coinId ?? this.coinId,
      symbol: symbol ?? this.symbol,
      name: name ?? this.name,
      quantity: quantity ?? this.quantity,
      imageUrl: imageUrl ?? this.imageUrl,
      currentPriceEur: currentPriceEur ?? this.currentPriceEur,
      currentPriceUsd: currentPriceUsd ?? this.currentPriceUsd,
    );
  }

  factory Holding.fromJson(Map<String, dynamic> json) {
    return Holding(
      coinId: json['coinId'] as String,
      symbol: json['symbol'] as String,
      name: json['name'] as String,
      quantity: (json['quantity'] as num).toDouble(),
      imageUrl: json['imageUrl'] as String?,
      currentPriceEur: (json['currentPriceEur'] as num?)?.toDouble(),
      currentPriceUsd: (json['currentPriceUsd'] as num?)?.toDouble(),
    );
  }

  Map<String, dynamic> toJson() => {
    'coinId': coinId,
    'symbol': symbol,
    'name': name,
    'quantity': quantity,
    'imageUrl': imageUrl,
    'currentPriceEur': currentPriceEur,
    'currentPriceUsd': currentPriceUsd,
  };
}
