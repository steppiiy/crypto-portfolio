import 'display_currency.dart';

/// One asset the user currently holds, combining manual and address balances.
class HeldAsset {
  final String symbol;
  final String name;
  final double quantity;
  final double? currentPriceEur;
  final double? currentPriceUsd;

  const HeldAsset({
    required this.symbol,
    required this.name,
    required this.quantity,
    this.currentPriceEur,
    this.currentPriceUsd,
  });

  double? priceFor(DisplayCurrency currency) =>
      currency == DisplayCurrency.usd ? currentPriceUsd : currentPriceEur;

  HeldAsset merged({
    required double quantity,
    double? currentPriceEur,
    double? currentPriceUsd,
  }) {
    return HeldAsset(
      symbol: symbol,
      name: name,
      quantity: this.quantity + quantity,
      currentPriceEur: currentPriceEur ?? this.currentPriceEur,
      currentPriceUsd: currentPriceUsd ?? this.currentPriceUsd,
    );
  }
}

/// Local what-if: one held asset at a typed target price, other assets unchanged.
class PriceSimulation {
  final double quantity;
  final double? currentPrice;
  final double targetPrice;
  final double? currentPortfolioTotal;

  const PriceSimulation({
    required this.quantity,
    required this.currentPrice,
    required this.targetPrice,
    required this.currentPortfolioTotal,
  });

  double get targetPositionValue => quantity * targetPrice;

  double? get currentPositionValue {
    final price = currentPrice;
    if (price == null) return null;
    return quantity * price;
  }

  /// Portfolio total if this asset is marked at [targetPrice] and the rest
  /// keep their current prices. Assets without a current price were not in
  /// [currentPortfolioTotal]; their target value is added on top.
  double get newPortfolioTotal {
    final currentTotal = currentPortfolioTotal ?? 0;
    final currentPos = currentPositionValue ?? 0;
    return currentTotal - currentPos + targetPositionValue;
  }

  double get portfolioDelta =>
      newPortfolioTotal - (currentPortfolioTotal ?? 0);

  /// Percent change of the whole portfolio versus the current total.
  double? get portfolioDeltaPercent {
    final now = currentPortfolioTotal;
    if (now == null || now == 0) return null;
    return (portfolioDelta / now) * 100;
  }

  /// [targetPrice] / [currentPrice].
  double? get multiplier {
    final price = currentPrice;
    if (price == null || price == 0) return null;
    return targetPrice / price;
  }
}
