import 'dart:async';

import 'package:flutter/foundation.dart';

import '../models/address_conversion.dart';
import '../models/chain_kind.dart';
import '../models/chart_range.dart';
import '../models/coin.dart';
import '../models/display_currency.dart';
import '../models/holding.dart';
import '../models/portfolio_point.dart';
import '../models/price_simulation.dart';
import '../models/trade.dart';
import '../models/wallet_balance.dart';
import '../models/watched_address.dart';
import '../services/asset_catalog.dart';
import '../services/backup_service.dart';
import '../services/binance_service.dart';
import '../services/chain_balance_service.dart';
import '../services/storage_service.dart';
import '../services/trade_ledger.dart';

/// Portfolio state: manual holdings, watched public addresses, Binance prices.
///
/// A failed price refresh never clears holdings. A failed chain RPC keeps the
/// last cached balance for that address and surfaces a short error.
class PortfolioProvider extends ChangeNotifier {
  static const Set<String> stableSymbols = {
    'USDC',
    'USDT',
    'USDH',
    'USD',
    'DAI',
    'FDUSD',
    'USDE',
    'TUSD',
    'USDP',
    'PYUSD',
  };

  final BinanceService _api;
  final StorageService _storage;
  final ChainBalanceService _chains;
  final Duration refreshDebounce;

  List<Holding> _holdings = [];
  List<WatchedAddress> _watched = [];
  List<Coin> _markets = [];
  List<Trade> _trades = [];
  final Map<String, AssetQuotes> _tradeQuotes = {};
  double? _usdPerEur;
  DisplayCurrency _currency = DisplayCurrency.eur;
  bool _loading = false;
  bool _ready = false;
  bool _marketsLoading = false;
  String? _error;
  String? _marketsError;
  DateTime? _lastRefresh;
  DateTime? _lastFetchStarted;
  int _historyToken = 0;
  Future<void>? _initOnce;
  Future<void>? _ongoing;
  bool _queued = false;
  bool _disposed = false;

  PortfolioProvider({
    BinanceService? api,
    StorageService? storage,
    ChainBalanceService? chains,
    this.refreshDebounce = const Duration(seconds: 3),
  }) : _api = api ?? BinanceService(),
       _storage = storage ?? StorageService(),
       _chains = chains ?? ChainBalanceService();

  List<Holding> get holdings => List.unmodifiable(_holdings);
  List<WatchedAddress> get watched => List.unmodifiable(_watched);
  List<Coin> get markets => List.unmodifiable(_markets);
  List<Trade> get trades => List.unmodifiable(_trades);
  DisplayCurrency get currency => _currency;
  bool get loading => _loading;
  bool get ready => _ready;
  bool get marketsLoading => _marketsLoading;
  String? get error => _error;
  String? get marketsError => _marketsError;
  DateTime? get lastRefresh => _lastRefresh;

  /// Bumped on refresh so the chart reloads with pull-to-refresh and on open.
  int get historyToken => _historyToken;

  bool get pricesIncomplete {
    if (_holdings.any((h) => h.priceFor(_currency) == null)) return true;
    for (final address in _watched) {
      for (final balance in address.balances) {
        if (!balance.priceable) continue;
        if (balance.amount > 0 && balance.priceFor(_currency) == null) {
          return true;
        }
      }
    }
    return false;
  }

  /// Distinct chain errors, so a failed RPC does not wipe the price banner.
  String? get chainError {
    final messages = <String>[];
    for (final address in _watched) {
      final err = address.error;
      if (err == null || err.isEmpty || messages.contains(err)) continue;
      messages.add(err);
    }
    if (messages.isEmpty) return null;
    if (messages.length == 1) return messages.first;
    return 'Alcuni indirizzi non sono aggiornati. Mostro gli ultimi saldi salvati.';
  }

  bool get hasChart {
    if (_holdings.any((h) => h.quantity > 0)) return true;
    for (final address in _watched) {
      for (final balance in address.balances) {
        if (balance.amount > 0 && balance.priceFor(_currency) != null) {
          return true;
        }
      }
    }
    return false;
  }

  /// Sum of positions that have a price. Null when none do (UI shows a dash
  /// instead of a misleading zero). Empty portfolio is 0.
  double? get totalValueEur => _sum(DisplayCurrency.eur);

  double? get totalValueUsd => _sum(DisplayCurrency.usd);

  double? get totalValue =>
      _currency == DisplayCurrency.usd ? totalValueUsd : totalValueEur;

  double? _sum(DisplayCurrency currency) {
    final rows = <(double, double?)>[];
    for (final holding in _holdings) {
      rows.add((holding.quantity, holding.priceFor(currency)));
    }
    for (final address in _watched) {
      for (final balance in address.balances) {
        rows.add((balance.amount, balance.priceFor(currency)));
      }
    }
    if (rows.isEmpty) return 0;
    var any = false;
    var sum = 0.0;
    for (final row in rows) {
      final price = row.$2;
      if (price == null) continue;
      any = true;
      sum += price * row.$1;
    }
    return any ? sum : null;
  }

  Future<void> init() {
    return _initOnce ??= _doInit();
  }

  Future<void> _doInit() async {
    _loading = true;
    _notify();
    try {
      _currency = await _storage.loadCurrency();
    } catch (_) {
      _currency = DisplayCurrency.eur;
    }
    try {
      final loaded = await _storage.loadHoldings();
      final migrated = AssetCatalog.migrateHoldings(loaded);
      _holdings = migrated;
      if (!AssetCatalog.sameHoldings(loaded, migrated)) {
        try {
          await _storage.saveHoldings(migrated);
        } catch (_) {
          // Keep the migrated list in memory even if the rewrite fails.
        }
      }
    } catch (_) {
      _holdings = [];
      _error = 'Impossibile leggere il portfolio salvato.';
    }
    try {
      _watched = await _storage.loadWatched();
    } catch (_) {
      _watched = [];
      _error ??= 'Impossibile leggere gli indirizzi salvati.';
    }
    try {
      _trades = await _storage.loadTrades();
    } catch (_) {
      _trades = [];
      _error ??= 'Impossibile leggere le compravendite salvate.';
    }
    if (_disposed) return;
    _ready = true;
    _loading = false;
    _notify();
    if (_holdings.isNotEmpty || _watched.isNotEmpty || _trades.isNotEmpty) {
      await refreshPrices();
    }
  }

  Future<void> setCurrency(DisplayCurrency value) async {
    if (_currency == value) return;
    _currency = value;
    _notify();
    try {
      await _storage.saveCurrency(value);
    } catch (_) {
      // The in-memory choice still drives this session.
    }
    if (_missingPrice(value) && (_holdings.isNotEmpty || _watched.isNotEmpty)) {
      await refreshPrices(userInitiated: true);
    }
  }

  bool _missingPrice(DisplayCurrency value) {
    if (_holdings.any((h) => h.priceFor(value) == null)) return true;
    for (final address in _watched) {
      for (final balance in address.balances) {
        if (!balance.priceable) continue;
        if (balance.amount > 0 && balance.priceFor(value) == null) return true;
      }
    }
    return false;
  }

  Future<List<PortfolioPoint>> loadHistory(ChartRange range) {
    return _api.fetchPortfolioHistory(
      holdings: _historyQuantities(),
      currency: _currency,
      range: range,
    );
  }

  /// History of one position only: [quantity] of [symbol] × Binance closes,
  /// in the selected currency. Empty when the coin has no Binance history.
  Future<List<PortfolioPoint>> loadHoldingHistory({
    required String symbol,
    required double quantity,
    required ChartRange range,
  }) {
    return _api.fetchPortfolioHistory(
      holdings: [(symbol: symbol.trim().toUpperCase(), quantity: quantity)],
      currency: _currency,
      range: range,
    );
  }

  /// Manual quantities plus watched balances that can be priced on Binance.
  ///
  /// An unknown watched token without a price is left out so it does not cost
  /// a request. Manual holdings are all sent: [BinanceService] leaves out any
  /// coin without Binance klines, so a memecoin such as MYSTERY cannot blank
  /// the chart, and nothing is dropped on a cold start before prices load.
  List<({String symbol, double quantity})> _historyQuantities() {
    final totals = <String, double>{};
    void add(String symbol, double quantity) {
      if (quantity <= 0) return;
      final key = symbol.trim().toUpperCase();
      if (key.isEmpty) return;
      totals[key] = (totals[key] ?? 0) + quantity;
    }

    for (final holding in _holdings) {
      add(holding.symbol, holding.quantity);
    }
    final manual = _holdings.map((h) => h.symbol.toUpperCase()).toSet();
    final watchedRows = <({String symbol, double quantity, double weight})>[];
    for (final address in _watched) {
      for (final balance in address.balances) {
        if (!balance.priceable) continue;
        final symbol = balance.symbol.toUpperCase();
        final priced =
            balance.priceFor(_currency) != null ||
            stableSymbols.contains(symbol) ||
            manual.contains(symbol);
        if (!priced) continue;
        final price = balance.priceFor(_currency);
        final weight = price == null ? balance.amount : price * balance.amount;
        watchedRows.add((
          symbol: symbol,
          quantity: balance.amount,
          weight: weight,
        ));
      }
    }
    // A busy address can list hundreds of priced tickers. The chart only
    // needs the largest, otherwise one refresh fires a kline call per symbol.
    watchedRows.sort((a, b) => b.weight.compareTo(a.weight));
    final seen = <String>{};
    var kept = 0;
    for (final row in watchedRows) {
      final manualSymbol = manual.contains(row.symbol);
      if (!manualSymbol && !seen.contains(row.symbol)) {
        if (kept >= 20) continue;
        seen.add(row.symbol);
        kept++;
      }
      if (!manualSymbol && !seen.contains(row.symbol)) continue;
      add(row.symbol, row.quantity);
    }
    return [
      for (final entry in totals.entries)
        (symbol: entry.key, quantity: entry.value),
    ];
  }

  Future<void> refreshPrices({bool userInitiated = false}) async {
    if (_holdings.isEmpty && _watched.isEmpty) {
      if (_trades.isNotEmpty) await _refreshTradeExtras();
      _loading = false;
      _historyToken++;
      _notify();
      return;
    }
    if (_ongoing != null) {
      _queued = true;
      try {
        await _ongoing;
      } catch (_) {
        // The in-flight call records its own error.
      }
      return;
    }

    final now = DateTime.now();
    final missingPrice = _missingPrice(_currency);
    if (!userInitiated &&
        !missingPrice &&
        _lastFetchStarted != null &&
        now.difference(_lastFetchStarted!) < refreshDebounce) {
      return;
    }

    _lastFetchStarted = now;
    final future = _refreshBody();
    _ongoing = future;
    try {
      await future;
    } finally {
      if (identical(_ongoing, future)) _ongoing = null;
      if (_queued && !_disposed) {
        _queued = false;
        await refreshPrices(userInitiated: true);
      }
    }
  }

  Future<void> _refreshBody() async {
    _loading = true;
    _notify();
    try {
      await _refreshChains();
      if (_disposed) return;
      final assets = _assetsToPrice();
      if (assets.isEmpty) {
        _error = null;
        return;
      }
      try {
        final quotes = await _api.fetchQuotes(assets);
        if (_disposed) return;
        if (quotes.isEmpty) {
          _error = BinanceException.noPriceMessage;
        } else {
          _applyQuotes(quotes);
          _lastRefresh = DateTime.now();
          _error = null;
          try {
            await _storage.saveHoldings(_holdings);
          } catch (_) {
            // Keep the in-memory prices even if the cache write fails.
          }
          try {
            await _storage.saveWatched(_watched);
          } catch (_) {}
        }
      } on BinanceException catch (e) {
        _error = e.message;
      } catch (_) {
        _error = BinanceException.offlineMessage;
      }
      if (!_disposed) await _refreshTradeExtras();
    } finally {
      _loading = false;
      _historyToken++;
      _notify();
    }
  }

  Future<void> _refreshChains() async {
    if (_watched.isEmpty) return;
    final next = await Future.wait(
      _watched.map((address) async {
        try {
          final fresh = await _chains.fetch(address.chain, address.address);
          return address.copyWith(
            balances: _keepPrices(address.balances, fresh),
            error: null,
            updatedAt: DateTime.now(),
          );
        } catch (_) {
          return address.copyWith(
            error: ChainKind.failureMessage(address.chain),
          );
        }
      }),
    );
    if (_disposed) return;
    _watched = next;
    try {
      await _storage.saveWatched(_watched);
    } catch (_) {}
  }

  List<WalletBalance> _keepPrices(
    List<WalletBalance> previous,
    List<WalletBalance> fresh,
  ) {
    final prior = <String, WalletBalance>{
      for (final balance in previous) _balanceKey(balance): balance,
    };
    return [
      for (final balance in fresh)
        () {
          final old = prior[_balanceKey(balance)];
          if (old == null || !balance.priceable) return balance;
          return balance.copyWith(
            currentPriceEur: old.currentPriceEur,
            currentPriceUsd: old.currentPriceUsd,
          );
        }(),
    ];
  }

  String _balanceKey(WalletBalance balance) =>
      '${balance.symbol.toUpperCase()}|${balance.name}|${balance.badge ?? ''}';

  List<String> _assetsToPrice() {
    final assets = <String>{};
    for (final holding in _holdings) {
      final symbol = holding.symbol.trim().toUpperCase();
      if (symbol.isNotEmpty) assets.add(symbol);
    }
    for (final address in _watched) {
      for (final balance in address.balances) {
        if (!balance.priceable) continue;
        final symbol = balance.symbol.trim().toUpperCase();
        if (symbol.isNotEmpty) assets.add(symbol);
      }
    }
    if (assets.any(stableSymbols.contains)) assets.add('USDT');
    return assets.toList();
  }

  void _applyQuotes(Map<String, AssetQuotes> quotes) {
    if (quotes.isEmpty) return;
    _rememberFx(quotes);
    _holdings = _holdings.map((holding) {
      final quote = quoteFor(holding.symbol, quotes);
      if (quote.eur == null && quote.usd == null) return holding;
      return holding.copyWith(
        currentPriceEur: quote.eur ?? holding.currentPriceEur,
        currentPriceUsd: quote.usd ?? holding.currentPriceUsd,
      );
    }).toList();
    _watched = [
      for (final address in _watched)
        address.copyWith(
          balances: [
            for (final balance in address.balances)
              () {
                if (!balance.priceable) return balance;
                final quote = quoteFor(balance.symbol, quotes);
                if (quote.eur == null && quote.usd == null) return balance;
                return balance.copyWith(
                  currentPriceEur: quote.eur ?? balance.currentPriceEur,
                  currentPriceUsd: quote.usd ?? balance.currentPriceUsd,
                );
              }(),
          ],
        ),
    ];
  }

  /// Stablecoins without a direct pair are treated as 1 USD.
  /// EUR uses the USDT (or USDC) euro price, which is `1 / EURUSDT`.
  static AssetQuotes quoteFor(String symbol, Map<String, AssetQuotes> quotes) {
    final key = symbol.trim().toUpperCase();
    final direct = quotes[key];
    if (!stableSymbols.contains(key)) {
      return direct ?? const AssetQuotes();
    }
    final usd = direct?.usd ?? 1;
    var eur = direct?.eur;
    eur ??= quotes['USDT']?.eur ?? quotes['USDC']?.eur ?? quotes['DAI']?.eur;
    return AssetQuotes(eur: eur, usd: usd);
  }

  Future<void> loadMarkets() async {
    if (_markets.isNotEmpty || _marketsLoading) return;
    await _fetchMarkets();
  }

  Future<void> forceReloadMarkets() async {
    await _fetchMarkets();
  }

  Future<void> _fetchMarkets() async {
    _marketsLoading = true;
    _marketsError = null;
    _notify();
    try {
      _markets = await _api.fetchMarkets();
      _marketsError = null;
    } on BinanceException catch (e) {
      _marketsError = e.statusCode == 429
          ? BinanceException.rateLimitedMessage
          : BinanceException.marketsMessage;
    } catch (_) {
      _marketsError = BinanceException.marketsMessage;
    } finally {
      _marketsLoading = false;
      _notify();
    }
  }

  Future<void> addHolding({
    required String coinId,
    required String symbol,
    required String name,
    required double quantity,
    String? imageUrl,
    double? currentPriceEur,
    double? currentPriceUsd,
  }) async {
    _upsertHolding(
      coinId: coinId,
      symbol: symbol,
      name: name,
      quantity: quantity,
      imageUrl: imageUrl,
      currentPriceEur: currentPriceEur,
      currentPriceUsd: currentPriceUsd,
    );
    _ready = true;
    await _persist();
    _notify();
    await refreshPrices();
  }

  /// Adds [quantity] to an existing manual holding of the same asset, or
  /// creates one. [coinId] and [symbol] are resolved through [AssetCatalog]
  /// so Binance can still price the row.
  void _upsertHolding({
    required String coinId,
    required String symbol,
    required String name,
    required double quantity,
    String? imageUrl,
    double? currentPriceEur,
    double? currentPriceUsd,
  }) {
    if (quantity <= 0) return;
    final asset = AssetCatalog.resolveBaseAsset(coinId: coinId, symbol: symbol);
    final id = asset.isEmpty ? symbol.trim().toUpperCase() : asset;
    if (id.isEmpty) return;
    final resolvedName = AssetCatalog.displayName(
      asset: id,
      currentName: name,
      coinId: coinId,
    );
    final existingIndex = _holdings.indexWhere((h) => h.coinId == id);
    if (existingIndex >= 0) {
      final existing = _holdings[existingIndex];
      _holdings[existingIndex] = existing.copyWith(
        quantity: existing.quantity + quantity,
        currentPriceEur: currentPriceEur ?? existing.currentPriceEur,
        currentPriceUsd: currentPriceUsd ?? existing.currentPriceUsd,
        name: resolvedName,
        imageUrl: imageUrl ?? existing.imageUrl,
      );
    } else {
      _holdings = [
        ..._holdings,
        Holding(
          coinId: id,
          symbol: id,
          name: resolvedName,
          quantity: quantity,
          imageUrl: imageUrl,
          currentPriceEur: currentPriceEur,
          currentPriceUsd: currentPriceUsd,
        ),
      ];
    }
  }

  Future<void> updateQuantity(String coinId, double quantity) async {
    final index = _holdings.indexWhere((h) => h.coinId == coinId);
    if (index < 0) return;
    if (quantity <= 0) {
      await removeHolding(coinId);
      return;
    }
    _holdings[index] = _holdings[index].copyWith(quantity: quantity);
    await _persist();
    _notify();
  }

  Future<void> removeHolding(String coinId) async {
    _holdings = _holdings.where((h) => h.coinId != coinId).toList();
    await _persist();
    _notify();
  }

  /// Returns an Italian validation error, or null when the address was added.
  Future<String?> addWatchedAddress({
    required ChainKind chain,
    required String address,
    String? label,
  }) async {
    final validation = ChainKind.validate(chain, address);
    if (validation != null) return validation;
    final canonical = ChainKind.canonical(chain, address);
    final id = WatchedAddress.idFor(chain, canonical);
    if (_watched.any((item) => item.id == id)) {
      return 'Questo indirizzo è già osservato';
    }
    final trimmed = label?.trim();
    _watched = [
      ..._watched,
      WatchedAddress(
        chain: chain,
        address: canonical,
        label: trimmed == null || trimmed.isEmpty ? null : trimmed,
      ),
    ];
    _ready = true;
    try {
      await _storage.saveWatched(_watched);
    } catch (_) {
      // The in-memory address is still tracked for this session.
    }
    _notify();
    await refreshPrices(userInitiated: true);
    return null;
  }

  Future<void> removeWatchedAddress(String id) async {
    _watched = _watched.where((item) => item.id != id).toList();
    try {
      await _storage.saveWatched(_watched);
    } catch (_) {}
    _historyToken++;
    _notify();
  }

  /// Combined manual holdings plus displayed address balances, merged by symbol.
  List<HeldAsset> get heldAssets {
    final map = <String, HeldAsset>{};
    void add({
      required String coinId,
      required String symbol,
      required String name,
      required double quantity,
      double? currentPriceEur,
      double? currentPriceUsd,
    }) {
      if (quantity <= 0) return;
      final asset = AssetCatalog.resolveBaseAsset(
        coinId: coinId,
        symbol: symbol,
      );
      final key = asset.isEmpty ? symbol.trim().toUpperCase() : asset;
      if (key.isEmpty) return;
      final resolvedName = AssetCatalog.displayName(
        asset: key,
        currentName: name,
        coinId: coinId,
      );
      final prev = map[key];
      if (prev == null) {
        map[key] = HeldAsset(
          symbol: key,
          name: resolvedName,
          quantity: quantity,
          currentPriceEur: currentPriceEur,
          currentPriceUsd: currentPriceUsd,
        );
      } else {
        map[key] = prev.merged(
          quantity: quantity,
          currentPriceEur: currentPriceEur,
          currentPriceUsd: currentPriceUsd,
        );
      }
    }

    for (final holding in _holdings) {
      add(
        coinId: holding.coinId,
        symbol: holding.symbol,
        name: holding.name,
        quantity: holding.quantity,
        currentPriceEur: holding.currentPriceEur,
        currentPriceUsd: holding.currentPriceUsd,
      );
    }
    for (final address in _watched) {
      for (final balance in address.displayedBalances) {
        add(
          coinId: balance.symbol,
          symbol: balance.symbol,
          name: balance.name,
          quantity: balance.amount,
          currentPriceEur: balance.currentPriceEur,
          currentPriceUsd: balance.currentPriceUsd,
        );
      }
    }
    final list = map.values.toList()
      ..sort((a, b) => a.symbol.compareTo(b.symbol));
    return list;
  }

  /// Refetches the selected address (or every address) and returns the tokens
  /// that would be copied into manual holdings. Does not change holdings.
  ///
  /// Throws [AddressConversionException] if any target cannot be fetched, so
  /// stale or zero balances are never saved as if they were current.
  Future<AddressConversionPlan> prepareConversion({String? addressId}) async {
    final targets = addressId == null
        ? List<WatchedAddress>.from(_watched)
        : _watched.where((item) => item.id == addressId).toList();
    if (targets.isEmpty) {
      throw AddressConversionException(
        addressId == null
            ? 'Nessun indirizzo da convertire.'
            : 'Indirizzo non trovato.',
      );
    }

    final failed = <String>[];
    final fetched = await Future.wait(
      targets.map((address) async {
        try {
          final fresh = await _chains.fetch(address.chain, address.address);
          return address.copyWith(
            balances: _keepPrices(address.balances, fresh),
            error: null,
            updatedAt: DateTime.now(),
          );
        } catch (_) {
          failed.add(address.displayTitle);
          return address.copyWith(
            error: ChainKind.failureMessage(address.chain),
          );
        }
      }),
    );

    if (_disposed) {
      throw const AddressConversionException(
        'Operazione annullata.',
      );
    }

    final byId = {for (final address in fetched) address.id: address};
    _watched = [
      for (final address in _watched) byId[address.id] ?? address,
    ];
    try {
      await _storage.saveWatched(_watched);
    } catch (_) {}
    _notify();

    if (failed.isNotEmpty) {
      throw AddressConversionException(_conversionFetchError(failed));
    }

    final groups = <AddressConversionGroup>[
      for (final address in fetched)
        AddressConversionGroup(
          addressId: address.id,
          title: address.displayTitle,
          chainLabel: address.chain.label,
          rows: [
            for (final balance in address.displayedBalances)
              AddressConversionRow(
                symbol: balance.symbol,
                name: balance.name,
                quantity: balance.amount,
                currentPriceEur: balance.currentPriceEur,
                currentPriceUsd: balance.currentPriceUsd,
              ),
          ],
        ),
    ];
    return AddressConversionPlan(addresses: fetched, groups: groups);
  }

  static String _conversionFetchError(List<String> names) {
    if (names.length == 1) {
      return 'Impossibile aggiornare i saldi di ${names.single}. '
          'Controlla la connessione e riprova. Nessun dato è stato convertito.';
    }
    return 'Impossibile aggiornare i saldi di questi indirizzi: '
        '${names.join(', ')}. Controlla la connessione e riprova. '
        'Nessun dato è stato convertito.';
  }

  /// Copies the plan's displayed balances into manual holdings and removes
  /// those addresses so they are no longer queried.
  Future<void> applyConversion(AddressConversionPlan plan) async {
    if (plan.addresses.isEmpty) return;
    for (final row in plan.allRows) {
      _upsertHolding(
        coinId: row.symbol,
        symbol: row.symbol,
        name: row.name,
        quantity: row.quantity,
        currentPriceEur: row.currentPriceEur,
        currentPriceUsd: row.currentPriceUsd,
      );
    }
    final ids = plan.addressIds.toSet();
    _watched = _watched.where((item) => !ids.contains(item.id)).toList();
    _ready = true;
    try {
      await _persist();
    } catch (_) {}
    try {
      await _storage.saveWatched(_watched);
    } catch (_) {}
    _historyToken++;
    _notify();
    await refreshPrices(userInitiated: true);
  }

  // ---------------------------------------------------------------------------
  // Compravendite
  // ---------------------------------------------------------------------------

  /// USD per 1 EUR now: from the last Binance quotes, else from any cached
  /// price that has both currencies.
  double? get currentUsdPerEur {
    if (_usdPerEur != null) return _usdPerEur;
    for (final holding in _holdings) {
      final eur = holding.currentPriceEur;
      final usd = holding.currentPriceUsd;
      if (eur != null && usd != null && eur > 0 && usd > 0) return usd / eur;
    }
    for (final address in _watched) {
      for (final balance in address.balances) {
        final eur = balance.currentPriceEur;
        final usd = balance.currentPriceUsd;
        if (!balance.priceable) continue;
        if (eur != null && usd != null && eur > 0 && usd > 0) return usd / eur;
      }
    }
    return null;
  }

  void _rememberFx(Map<String, AssetQuotes> quotes) {
    final usdtEur = quoteFor('USDT', quotes).eur;
    if (usdtEur != null && usdtEur > 0) _usdPerEur = 1 / usdtEur;
  }

  /// Live price of [symbol] in [currency]: manual holdings, then wallets,
  /// then prices fetched only for trades.
  double? livePrice(String symbol, [DisplayCurrency? currency]) {
    final target = currency ?? _currency;
    final key = Trade.normalizeSymbol(symbol);
    for (final holding in _holdings) {
      if (holding.symbol.toUpperCase() != key) continue;
      final price = holding.priceFor(target);
      if (price != null) return price;
    }
    for (final address in _watched) {
      for (final balance in address.balances) {
        if (!balance.priceable || balance.symbol.toUpperCase() != key) continue;
        final price = balance.priceFor(target);
        if (price != null) return price;
      }
    }
    final quote = _tradeQuotes[key];
    final cached = target == DisplayCurrency.usd ? quote?.usd : quote?.eur;
    if (cached != null) return cached;
    if (stableSymbols.contains(key) && target == DisplayCurrency.usd) return 1;
    return null;
  }

  /// Current quantity of [symbol] from manual holdings plus wallets, or null
  /// when the asset is not held anywhere.
  double? currentQuantityOf(String symbol) {
    final key = Trade.normalizeSymbol(symbol);
    double? total;
    for (final holding in _holdings) {
      if (holding.symbol.toUpperCase() != key) continue;
      total = (total ?? 0) + holding.quantity;
    }
    for (final address in _watched) {
      for (final balance in address.balances) {
        if (!balance.priceable || balance.symbol.toUpperCase() != key) continue;
        total = (total ?? 0) + balance.amount;
      }
    }
    return total;
  }

  /// Symbols to suggest when adding a trade.
  List<String> get tradeAssetSuggestions {
    final out = <String>[];
    void add(String raw) {
      final key = Trade.normalizeSymbol(raw);
      if (key.isEmpty || out.contains(key)) return;
      out.add(key);
    }

    for (final holding in _holdings) {
      add(holding.symbol);
    }
    for (final address in _watched) {
      for (final balance in address.balances) {
        if (!balance.priceable || balance.amount <= 0) continue;
        final known =
            balance.currentPriceEur != null ||
            balance.currentPriceUsd != null ||
            stableSymbols.contains(balance.symbol.toUpperCase()) ||
            const {
              'PEPE',
              'MYSTERY',
              'TOKI',
              'HOODRAT',
              'HYPE',
            }.contains(balance.symbol.toUpperCase());
        if (known) add(balance.symbol);
      }
    }
    for (final trade in _trades) {
      add(trade.symbol);
    }
    return out;
  }

  TradeLedgerResult get tradeLedger => TradeLedger.compute(
    trades: _trades,
    currency: _currency,
    currentUsdPerEur: currentUsdPerEur,
    priceOf: livePrice,
    currentQuantityOf: currentQuantityOf,
  );

  /// Adds or replaces a trade. The EURUSDT rate of the trade time is looked
  /// up in the background; holdings and wallets are never changed.
  Future<void> saveTrade({
    String? id,
    required DateTime date,
    required String symbol,
    required TradeSide side,
    required double quantity,
    required double price,
    required DisplayCurrency currency,
    double fee = 0,
    String? note,
    String? network,
  }) async {
    String? clean(String? value) {
      final trimmed = value?.trim();
      return trimmed == null || trimmed.isEmpty ? null : trimmed;
    }

    final now = DateTime.now();
    final index = id == null ? -1 : _trades.indexWhere((t) => t.id == id);
    final previous = index >= 0 ? _trades[index] : null;
    final sameMoment =
        previous != null &&
        previous.date.millisecondsSinceEpoch == date.millisecondsSinceEpoch;
    final trade = Trade(
      id: previous?.id ?? '${now.microsecondsSinceEpoch}',
      date: date,
      symbol: Trade.normalizeSymbol(symbol),
      side: side,
      quantity: quantity,
      price: price,
      currency: currency,
      fee: fee < 0 ? 0 : fee,
      note: clean(note),
      network: clean(network),
      usdPerEur: sameMoment ? previous.usdPerEur : null,
      createdAt: previous?.createdAt ?? now.microsecondsSinceEpoch,
    );
    if (index >= 0) {
      _trades[index] = trade;
    } else {
      _trades = [..._trades, trade];
    }
    await _persistTrades();
    _notify();
    if (trade.usdPerEur == null) {
      await _fillFx(trade.id);
    }
    if (livePrice(trade.symbol) == null) {
      await _refreshTradeExtras();
      _notify();
    }
  }

  Future<void> deleteTrade(String id) async {
    _trades = _trades.where((t) => t.id != id).toList();
    await _persistTrades();
    _notify();
  }

  Future<void> _fillFx(String id) async {
    final index = _trades.indexWhere((t) => t.id == id);
    if (index < 0) return;
    try {
      final rate = await _api.fetchUsdPerEurAt(_trades[index].date);
      if (rate == null || rate <= 0 || _disposed) return;
      final again = _trades.indexWhere((t) => t.id == id);
      if (again < 0) return;
      _trades[again] = _trades[again].copyWith(usdPerEur: rate);
      await _persistTrades();
      _notify();
    } catch (_) {
      // Retried on the next refresh; meanwhile the current rate is used.
    }
  }

  /// Prices for traded assets that holdings and wallets do not price, plus
  /// the missing EURUSDT rates of past trades. Failures are silent.
  Future<void> _refreshTradeExtras() async {
    if (_trades.isEmpty) return;
    final needed = <String>{};
    for (final trade in _trades) {
      final key = trade.symbol;
      if (_pricedOutsideTrades(key)) continue;
      needed.add(key);
    }
    if (_usdPerEur == null) needed.add('USDT');
    if (needed.isNotEmpty) {
      try {
        if (needed.any(stableSymbols.contains)) needed.add('USDT');
        final quotes = await _api.fetchQuotes(needed.toList());
        if (_disposed) return;
        _rememberFx(quotes);
        for (final key in needed) {
          final quote = quoteFor(key, quotes);
          if (quote.eur == null && quote.usd == null) continue;
          _tradeQuotes[key] = quote;
        }
      } catch (_) {
        // Unrealized P/L shows a dash for these assets until the next refresh.
      }
    }
    final missingFx = _trades
        .where((t) => t.usdPerEur == null)
        .map((t) => t.id)
        .take(5)
        .toList();
    for (final id in missingFx) {
      if (_disposed) return;
      await _fillFx(id);
    }
  }

  bool _pricedOutsideTrades(String key) {
    for (final holding in _holdings) {
      if (holding.symbol.toUpperCase() == key) return true;
    }
    for (final address in _watched) {
      for (final balance in address.balances) {
        if (balance.priceable && balance.symbol.toUpperCase() == key) {
          return true;
        }
      }
    }
    return false;
  }


  /// Local JSON snapshot of holdings, addresses, trades and currency.
  String exportBackupJson({DateTime? now}) {
    return PortfolioBackup.create(
      displayCurrency: _currency,
      holdings: _holdings,
      watchedAddresses: _watched,
      trades: _trades,
      now: now,
    ).encode();
  }

  /// Replaces all stored data with [backup], then refreshes prices.
  Future<void> restoreBackup(PortfolioBackup backup) async {
    _holdings = AssetCatalog.migrateHoldings(backup.holdings);
    _watched = List<WatchedAddress>.from(backup.watchedAddresses);
    _trades = List<Trade>.from(backup.trades);
    _currency = backup.displayCurrency;
    _ready = true;
    _error = null;
    try {
      await _storage.saveHoldings(_holdings);
    } catch (_) {}
    try {
      await _storage.saveWatched(_watched);
    } catch (_) {}
    try {
      await _storage.saveTrades(_trades);
    } catch (_) {}
    try {
      await _storage.saveCurrency(_currency);
    } catch (_) {}
    _historyToken++;
    _notify();
    unawaited(refreshPrices(userInitiated: true));
  }

  Future<void> _persistTrades() async {
    try {
      await _storage.saveTrades(_trades);
    } catch (_) {
      // The in-memory trades still drive this session.
    }
  }

  Future<void> _persist() async {
    await _storage.saveHoldings(_holdings);
  }

  void _notify() {
    if (!_disposed) notifyListeners();
  }

  @override
  void dispose() {
    _disposed = true;
    _api.dispose();
    _chains.dispose();
    super.dispose();
  }
}
