import 'display_currency.dart';

enum TradeSide {
  buy,
  sell;

  String get code => this == TradeSide.buy ? 'buy' : 'sell';

  String get label => this == TradeSide.buy ? 'Acquisto' : 'Vendita';

  static TradeSide fromCode(String? raw) =>
      raw == 'sell' ? TradeSide.sell : TradeSide.buy;
}

/// One buy or sell the user recorded, past or present.
///
/// Price and fee are in [currency], the currency the trade was made in.
/// [usdPerEur] is the EURUSDT rate at the trade time, so showing the trade in
/// the other currency later uses the rate of that day, not today's.
class Trade {
  final String id;
  final DateTime date;
  final String symbol;
  final TradeSide side;
  final double quantity;
  final double price;
  final DisplayCurrency currency;
  final double fee;
  final String? note;
  final String? network;
  final double? usdPerEur;
  final int createdAt;

  const Trade({
    required this.id,
    required this.date,
    required this.symbol,
    required this.side,
    required this.quantity,
    required this.price,
    required this.currency,
    this.fee = 0,
    this.note,
    this.network,
    this.usdPerEur,
    this.createdAt = 0,
  });

  bool get isBuy => side == TradeSide.buy;

  /// Quantity × price, before the fee, in the trade currency.
  double get gross => quantity * price;

  static String normalizeSymbol(String raw) =>
      raw.trim().toUpperCase().replaceAll(RegExp(r'^\$+'), '');

  Trade copyWith({
    DateTime? date,
    String? symbol,
    TradeSide? side,
    double? quantity,
    double? price,
    DisplayCurrency? currency,
    double? fee,
    String? note,
    String? network,
    double? usdPerEur,
    bool clearUsdPerEur = false,
  }) {
    return Trade(
      id: id,
      date: date ?? this.date,
      symbol: symbol ?? this.symbol,
      side: side ?? this.side,
      quantity: quantity ?? this.quantity,
      price: price ?? this.price,
      currency: currency ?? this.currency,
      fee: fee ?? this.fee,
      note: note ?? this.note,
      network: network ?? this.network,
      usdPerEur: clearUsdPerEur ? null : (usdPerEur ?? this.usdPerEur),
      createdAt: createdAt,
    );
  }

  factory Trade.fromJson(Map<String, dynamic> json) {
    String? text(Object? value) {
      final s = value?.toString().trim();
      return s == null || s.isEmpty ? null : s;
    }

    return Trade(
      id: json['id'].toString(),
      date: DateTime.fromMillisecondsSinceEpoch((json['date'] as num).toInt()),
      symbol: normalizeSymbol(json['symbol'] as String),
      side: TradeSide.fromCode(json['side'] as String?),
      quantity: (json['quantity'] as num).toDouble(),
      price: (json['price'] as num).toDouble(),
      currency: DisplayCurrency.fromCode(json['currency'] as String?),
      fee: (json['fee'] as num?)?.toDouble() ?? 0,
      note: text(json['note']),
      network: text(json['network']),
      usdPerEur: (json['usdPerEur'] as num?)?.toDouble(),
      createdAt: (json['createdAt'] as num?)?.toInt() ?? 0,
    );
  }

  Map<String, dynamic> toJson() => {
    'id': id,
    'date': date.millisecondsSinceEpoch,
    'symbol': symbol,
    'side': side.code,
    'quantity': quantity,
    'price': price,
    'currency': currency.code,
    'fee': fee,
    'note': note,
    'network': network,
    'usdPerEur': usdPerEur,
    'createdAt': createdAt,
  };
}
