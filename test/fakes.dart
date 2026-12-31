import 'package:crypto_portfolio/models/chain_kind.dart';
import 'package:crypto_portfolio/models/chart_range.dart';
import 'package:crypto_portfolio/models/coin.dart';
import 'package:crypto_portfolio/models/display_currency.dart';
import 'package:crypto_portfolio/models/holding.dart';
import 'package:crypto_portfolio/models/portfolio_point.dart';
import 'package:crypto_portfolio/models/trade.dart';
import 'package:crypto_portfolio/models/wallet_balance.dart';
import 'package:crypto_portfolio/models/watched_address.dart';
import 'package:crypto_portfolio/services/binance_service.dart';
import 'package:crypto_portfolio/services/chain_balance_service.dart';
import 'package:crypto_portfolio/services/storage_service.dart';
import 'package:http/http.dart' as http;

class MemoryStorage extends StorageService {
  List<Holding> saved;
  List<WatchedAddress> watched;
  DisplayCurrency currency;
  List<Trade> trades = [];

  MemoryStorage([
    List<Holding>? initial,
    this.currency = DisplayCurrency.eur,
    List<WatchedAddress>? watchedAddresses,
  ]) : saved = List<Holding>.from(initial ?? const []),
       watched = List<WatchedAddress>.from(watchedAddresses ?? const []);

  @override
  Future<List<Holding>> loadHoldings() async => List<Holding>.from(saved);

  @override
  Future<void> saveHoldings(List<Holding> holdings) async {
    saved = List<Holding>.from(holdings);
  }

  @override
  Future<List<Trade>> loadTrades() async => List<Trade>.from(trades);

  @override
  Future<void> saveTrades(List<Trade> value) async {
    trades = List<Trade>.from(value);
  }

  @override
  Future<DisplayCurrency> loadCurrency() async => currency;

  @override
  Future<void> saveCurrency(DisplayCurrency value) async {
    currency = value;
  }

  @override
  Future<List<WatchedAddress>> loadWatched() async =>
      List<WatchedAddress>.from(watched);

  @override
  Future<void> saveWatched(List<WatchedAddress> value) async {
    watched = List<WatchedAddress>.from(value);
  }
}

class FakeChains extends ChainBalanceService {
  FakeChains(this.onFetch) : super(client: _Closed());

  final Future<List<WalletBalance>> Function(ChainKind chain, String address)
  onFetch;

  int calls = 0;

  @override
  Future<List<WalletBalance>> fetch(ChainKind chain, String address) {
    calls++;
    return onFetch(chain, address);
  }
}

class FakeApi extends BinanceService {
  FakeApi(this.onPrices, {this.onUsd, this.onHistory, this.usdPerEur})
    : super(client: _Closed());

  /// Rate returned for any trade time; null simulates a failed lookup.
  final double? usdPerEur;

  @override
  Future<double?> fetchUsdPerEurAt(DateTime time) async => usdPerEur;

  final Future<Map<String, double>> Function()? onPrices;
  final Future<Map<String, double>> Function()? onUsd;
  final Future<List<PortfolioPoint>> Function(
    DisplayCurrency currency,
    ChartRange range,
  )?
  onHistory;

  int priceCalls = 0;
  int historyCalls = 0;
  List<String> lastAssets = const [];

  @override
  Future<Map<String, double>> fetchPrices(List<String> assets) async {
    priceCalls++;
    lastAssets = List<String>.from(assets);
    final handler = onPrices;
    if (handler == null) return {};
    return handler();
  }

  @override
  Future<Map<String, AssetQuotes>> fetchQuotes(List<String> assets) async {
    final eur = await fetchPrices(assets);
    final usd = onUsd == null ? eur : await onUsd!();
    final keys = {...eur.keys, ...usd.keys};
    return {
      for (final key in keys) key: AssetQuotes(eur: eur[key], usd: usd[key]),
    };
  }

  @override
  Future<List<PortfolioPoint>> fetchPortfolioHistory({
    required List<({String symbol, double quantity})> holdings,
    required DisplayCurrency currency,
    required ChartRange range,
  }) async {
    historyCalls++;
    final handler = onHistory;
    if (handler == null) return const [];
    return handler(currency, range);
  }

  @override
  Future<List<Coin>> fetchMarkets() async => [];
}

class _Closed extends http.BaseClient {
  @override
  Future<http.StreamedResponse> send(http.BaseRequest request) {
    throw StateError('network disabled in tests');
  }
}
