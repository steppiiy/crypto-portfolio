/// Coin the user can add. Id is the Binance base asset (BTC, ETH, …).
class Coin {
  final String id;
  final String symbol;
  final String name;
  final String? imageUrl;
  final double? currentPriceEur;
  final double? currentPriceUsd;

  const Coin({
    required this.id,
    required this.symbol,
    required this.name,
    this.imageUrl,
    this.currentPriceEur,
    this.currentPriceUsd,
  });

  factory Coin.fromJson(Map<String, dynamic> json) {
    return Coin(
      id: json['id'] as String,
      symbol: (json['symbol'] as String).toUpperCase(),
      name: json['name'] as String,
      imageUrl: json['image'] as String?,
      currentPriceEur: (json['current_price'] as num?)?.toDouble(),
      currentPriceUsd: (json['current_price_usd'] as num?)?.toDouble(),
    );
  }

  Map<String, dynamic> toJson() => {
    'id': id,
    'symbol': symbol,
    'name': name,
    'image': imageUrl,
    'current_price': currentPriceEur,
    'current_price_usd': currentPriceUsd,
  };
}
