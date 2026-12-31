import '../models/display_currency.dart';
import '../models/trade.dart';

/// Average-cost (media ponderata) result for one asset.
class AssetTradeSummary {
  final String symbol;

  /// Quantity still held according to the recorded trades.
  final double quantity;

  /// Remaining cost basis (quantity × average cost), display currency.
  final double costBasis;

  /// Sum of all buys including fees, display currency.
  final double invested;

  /// Realized profit or loss from sells, display currency.
  final double realized;

  /// Live price in the display currency, null when unknown.
  final double? currentPrice;

  /// Quantity sold beyond what the recorded buys cover. It has no known cost,
  /// so it is left out of the realized result.
  final double unmatchedSellQuantity;

  /// Trades that could not be converted to the display currency.
  final int skippedTrades;

  final int tradeCount;

  /// Current quantity from manual holdings and wallets, null when none.
  final double? currentHoldingQuantity;

  const AssetTradeSummary({
    required this.symbol,
    required this.quantity,
    required this.costBasis,
    required this.invested,
    required this.realized,
    required this.currentPrice,
    required this.unmatchedSellQuantity,
    required this.skippedTrades,
    required this.tradeCount,
    required this.currentHoldingQuantity,
  });

  double? get averageCost => quantity > 0 ? costBasis / quantity : null;

  double? get marketValue =>
      currentPrice == null ? null : currentPrice! * quantity;

  double? get unrealized {
    if (quantity <= 0) return 0;
    final value = marketValue;
    if (value == null) return null;
    return value - costBasis;
  }

  /// True when the trades do not explain the current holding/wallet balance.
  bool get quantityMismatch {
    final current = currentHoldingQuantity ?? 0;
    final diff = (current - quantity).abs();
    final scale = current.abs() > quantity.abs()
        ? current.abs()
        : quantity.abs();
    return diff > 1e-9 && diff > scale * 0.001;
  }
}

class TradeTotals {
  final double invested;
  final double costBasis;
  final double realized;
  final double unrealized;

  /// Some open positions have no live price, so [unrealized] is partial.
  final bool unrealizedIncomplete;

  final int skippedTrades;

  const TradeTotals({
    required this.invested,
    required this.costBasis,
    required this.realized,
    required this.unrealized,
    required this.unrealizedIncomplete,
    required this.skippedTrades,
  });

  double get overall => realized + unrealized;

  double? get overallPercent => invested > 0 ? overall / invested * 100 : null;
}

class TradeLedgerResult {
  final List<AssetTradeSummary> assets;
  final TradeTotals totals;

  /// Realized P/L of each sell, by trade id, display currency.
  final Map<String, double> realizedByTrade;

  const TradeLedgerResult({
    required this.assets,
    required this.totals,
    required this.realizedByTrade,
  });

  AssetTradeSummary? asset(String symbol) {
    final key = Trade.normalizeSymbol(symbol);
    for (final item in assets) {
      if (item.symbol == key) return item;
    }
    return null;
  }
}

/// Average-cost accounting over the recorded trades.
///
/// Buy: cost basis += quantity × price + fee, quantity += quantity.
/// Sell: realized = (proceeds − fee) − average cost × quantity sold; the
/// cost basis drops by average cost × quantity sold.
/// Unrealized = current price × remaining quantity − remaining cost basis.
///
/// Each trade is converted into the display currency with its own EURUSDT
/// rate ([Trade.usdPerEur]); only when that is missing the current rate is used.
class TradeLedger {
  static const double _dust = 1e-12;

  static double? convert(
    double amount,
    Trade trade,
    DisplayCurrency target,
    double? currentUsdPerEur,
  ) {
    if (trade.currency == target) return amount;
    final rate = trade.usdPerEur ?? currentUsdPerEur;
    if (rate == null || rate <= 0) return null;
    return target == DisplayCurrency.usd ? amount * rate : amount / rate;
  }

  static List<Trade> chronological(Iterable<Trade> trades) {
    final list = trades.toList();
    list.sort((a, b) {
      final byDate = a.date.compareTo(b.date);
      if (byDate != 0) return byDate;
      return a.createdAt.compareTo(b.createdAt);
    });
    return list;
  }

  static TradeLedgerResult compute({
    required Iterable<Trade> trades,
    required DisplayCurrency currency,
    double? currentUsdPerEur,
    double? Function(String symbol)? priceOf,
    double? Function(String symbol)? currentQuantityOf,
  }) {
    final states = <String, _AssetState>{};
    final realizedByTrade = <String, double>{};

    for (final trade in chronological(trades)) {
      final state = states.putIfAbsent(trade.symbol, () => _AssetState());
      state.tradeCount++;
      if (trade.quantity <= 0) continue;
      final gross = convert(trade.gross, trade, currency, currentUsdPerEur);
      final fee = convert(trade.fee, trade, currency, currentUsdPerEur);
      if (gross == null || fee == null) {
        state.skipped++;
        continue;
      }
      if (trade.isBuy) {
        state.quantity += trade.quantity;
        state.cost += gross + fee;
        state.invested += gross + fee;
        continue;
      }
      final matched = trade.quantity < state.quantity
          ? trade.quantity
          : state.quantity;
      final unmatched = trade.quantity - matched;
      if (unmatched > _dust) state.unmatchedSell += unmatched;
      if (matched <= _dust) {
        realizedByTrade[trade.id] = 0;
        continue;
      }
      final average = state.cost / state.quantity;
      final share = matched / trade.quantity;
      final realized = (gross - fee) * share - average * matched;
      state.realized += realized;
      realizedByTrade[trade.id] = realized;
      state.quantity -= matched;
      state.cost -= average * matched;
      if (state.quantity <= _dust) {
        state.quantity = 0;
        state.cost = 0;
      }
    }

    final assets = <AssetTradeSummary>[];
    var invested = 0.0;
    var costBasis = 0.0;
    var realized = 0.0;
    var unrealized = 0.0;
    var incomplete = false;
    var skipped = 0;
    for (final entry in states.entries) {
      final state = entry.value;
      final summary = AssetTradeSummary(
        symbol: entry.key,
        quantity: state.quantity,
        costBasis: state.cost,
        invested: state.invested,
        realized: state.realized,
        currentPrice: priceOf?.call(entry.key),
        unmatchedSellQuantity: state.unmatchedSell,
        skippedTrades: state.skipped,
        tradeCount: state.tradeCount,
        currentHoldingQuantity: currentQuantityOf?.call(entry.key),
      );
      assets.add(summary);
      invested += summary.invested;
      costBasis += summary.costBasis;
      realized += summary.realized;
      skipped += summary.skippedTrades;
      final open = summary.unrealized;
      if (open == null) {
        incomplete = true;
      } else {
        unrealized += open;
      }
    }
    assets.sort((a, b) {
      final open = (b.quantity > 0 ? 1 : 0).compareTo(a.quantity > 0 ? 1 : 0);
      if (open != 0) return open;
      return b.costBasis.compareTo(a.costBasis) != 0
          ? b.costBasis.compareTo(a.costBasis)
          : a.symbol.compareTo(b.symbol);
    });

    return TradeLedgerResult(
      assets: assets,
      totals: TradeTotals(
        invested: invested,
        costBasis: costBasis,
        realized: realized,
        unrealized: unrealized,
        unrealizedIncomplete: incomplete,
        skippedTrades: skipped,
      ),
      realizedByTrade: realizedByTrade,
    );
  }

  /// Quantity the trades say is held for [symbol], skipping [excludeId].
  static double heldQuantity(
    Iterable<Trade> trades,
    String symbol, {
    String? excludeId,
  }) {
    final key = Trade.normalizeSymbol(symbol);
    var quantity = 0.0;
    for (final trade in chronological(trades)) {
      if (trade.symbol != key || trade.id == excludeId) continue;
      if (trade.isBuy) {
        quantity += trade.quantity;
      } else {
        quantity -= trade.quantity < quantity ? trade.quantity : quantity;
      }
    }
    return quantity;
  }
}

class _AssetState {
  double quantity = 0;
  double cost = 0;
  double invested = 0;
  double realized = 0;
  double unmatchedSell = 0;
  int skipped = 0;
  int tradeCount = 0;
}
