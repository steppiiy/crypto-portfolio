import 'dart:convert';

import 'package:http/http.dart' as http;

import '../models/chart_range.dart';
import '../models/coin.dart';
import '../models/display_currency.dart';
import '../models/portfolio_point.dart';
import 'asset_catalog.dart';

/// Spot quote in EUR and in USD (USDT treated as USD) for one base asset.
class AssetQuotes {
  final double? eur;
  final double? usd;

  const AssetQuotes({this.eur, this.usd});
}

/// One Binance kline reduced to open time and close.
class KlineCandle {
  final int openTime;
  final double close;

  const KlineCandle(this.openTime, this.close);
}

/// Public Binance spot prices. No API key.
///
/// `api.binance.com` returns HTTP 451 from this network (restricted location),
/// so requests go to the public market-data host that actually returns JSON.
class BinanceService {
  static const String baseUrl = 'https://data-api.binance.vision';

  final http.Client _client;

  BinanceService({http.Client? client}) : _client = client ?? http.Client();

  /// EUR price for each Binance base asset (BTC, ETH, …).
  ///
  /// One call loads every ticker. A direct `BASEEUR` pair is preferred.
  /// Otherwise `priceEur = BASEUSDT / EURUSDT`: EURUSDT is how many USDT
  /// one euro buys, so dividing a USDT price by it yields euros.
  Future<Map<String, double>> fetchPrices(List<String> baseAssets) async {
    final quotes = await fetchQuotes(baseAssets);
    return {
      for (final entry in quotes.entries)
        if (entry.value.eur != null) entry.key: entry.value.eur!,
    };
  }

  /// EUR and USD prices from a single ticker snapshot.
  ///
  /// USD prefers `BASEUSDT` (labeled USD by the UI; USDT ≈ USD). If that
  /// pair is missing, `BASEUSD` is used, then `BASEEUR * EURUSDT`.
  Future<Map<String, AssetQuotes>> fetchQuotes(List<String> baseAssets) async {
    if (baseAssets.isEmpty) return {};
    final response = await _get(Uri.parse('$baseUrl/api/v3/ticker/price'));
    final tickers = parseTickers(response.body);
    final eur = eurPrices(tickers, baseAssets);
    final usd = usdPrices(tickers, baseAssets);
    final keys = {...eur.keys, ...usd.keys};
    return {
      for (final key in keys) key: AssetQuotes(eur: eur[key], usd: usd[key]),
    };
  }

  /// Spot bases that trade against EUR or USDT (`exchangeInfo`, status TRADING).
  Future<List<Coin>> fetchMarkets() async {
    final response = await _get(
      Uri.parse(
        '$baseUrl/api/v3/exchangeInfo?symbolStatus=TRADING&showPermissionSets=false',
      ),
    );
    final bases = parseTradableBases(response.body);
    var eur = const <String, double>{};
    var usd = const <String, double>{};
    try {
      final ticker = await _get(Uri.parse('$baseUrl/api/v3/ticker/price'));
      final tickers = parseTickers(ticker.body);
      eur = eurPrices(tickers, bases);
      usd = usdPrices(tickers, bases);
    } on BinanceException {
      eur = const {};
      usd = const {};
    } catch (_) {
      eur = const {};
      usd = const {};
    }
    final coins = <Coin>[
      for (final base in bases)
        Coin(
          id: base,
          symbol: base,
          name: AssetCatalog.nameFor(base) ?? base,
          currentPriceEur: eur[base],
          currentPriceUsd: usd[base],
        ),
    ];
    coins.sort((a, b) {
      final byName = a.name.toLowerCase().compareTo(b.name.toLowerCase());
      if (byName != 0) return byName;
      return a.symbol.compareTo(b.symbol);
    });
    return coins;
  }

  /// Portfolio value over time: current quantity × historical close.
  ///
  /// EUR uses `BASEEUR` klines, or `BASEUSDT / EURUSDT` when there is no
  /// direct euro pair. USD uses `BASEUSDT` (treated as USD) or `BASEUSD`.
  ///
  /// A holding that has no Binance ticker or klines (e.g. a memecoin traded
  /// only on a DEX) is left out of the chart instead of blanking it. When no
  /// holding has history at all, the result is empty.
  Future<List<PortfolioPoint>> fetchPortfolioHistory({
    required List<({String symbol, double quantity})> holdings,
    required DisplayCurrency currency,
    required ChartRange range,
  }) async {
    if (holdings.isEmpty) return [];
    final ticker = await _get(Uri.parse('$baseUrl/api/v3/ticker/price'));
    final tickers = parseTickers(ticker.body);
    final series = <String, Map<int, double>>{};
    final flat = <String>[];
    final skipped = <String>{};
    Future<Map<int, double>>? eurUsdtFuture;

    Future<Map<int, double>> eurUsdtCloses() {
      return eurUsdtFuture ??= _closeMap('EURUSDT', range);
    }

    for (final holding in holdings) {
      final base = holding.symbol.trim().toUpperCase();
      if (base.isEmpty) continue;
      if (_isFlat(base, currency)) {
        flat.add(base);
        continue;
      }
      if (series.containsKey(base) || skipped.contains(base)) continue;
      Map<int, double>? closes;
      try {
        closes = await _unitCloses(
          base: base,
          currency: currency,
          range: range,
          tickers: tickers,
          eurUsdtCloses: eurUsdtCloses,
        );
      } on BinanceException catch (e) {
        // No usable candles for this coin (delisted pair, empty answer):
        // skip the coin. Network, rate-limit and server errors still fail.
        final status = e.statusCode;
        final noData =
            e.message == BinanceException.invalidMessage ||
            (status != null && status >= 400 && status < 500 && status != 429);
        if (!noData) rethrow;
        closes = null;
      }
      if (closes == null || closes.isEmpty) {
        skipped.add(base);
        continue;
      }
      series[base] = closes;
    }

    if (flat.isNotEmpty) {
      final Map<int, double> clock;
      if (series.isNotEmpty) {
        var longest = series.values.first;
        for (final candidate in series.values) {
          if (candidate.length > longest.length) longest = candidate;
        }
        clock = {for (final time in longest.keys) time: 1.0};
      } else {
        try {
          clock = {
            for (final candle in await _klines('BTCUSDT', range))
              candle.openTime: 1.0,
          };
        } on BinanceException {
          if (skipped.isEmpty) rethrow;
          return [];
        }
      }
      for (final base in flat) {
        series[base] = clock;
      }
    }

    if (series.isEmpty) return [];
    final included = [
      for (final holding in holdings)
        if (series.containsKey(holding.symbol.trim().toUpperCase())) holding,
    ];
    return combineHistory(included, series);
  }

  static bool _isFlat(String base, DisplayCurrency currency) {
    if (currency == DisplayCurrency.eur) return base == 'EUR';
    return base == 'USD' || base == 'USDT';
  }

  Future<Map<int, double>?> _unitCloses({
    required String base,
    required DisplayCurrency currency,
    required ChartRange range,
    required Map<String, double> tickers,
    required Future<Map<int, double>> Function() eurUsdtCloses,
  }) async {
    if (currency == DisplayCurrency.eur) {
      if (tickers.containsKey('${base}EUR')) {
        return _closeMap('${base}EUR', range);
      }
      if (base == 'USDT' || tickers.containsKey('${base}USDT')) {
        final fx = await eurUsdtCloses();
        if (base == 'USDT') {
          return {
            for (final entry in fx.entries)
              if (entry.value > 0) entry.key: 1 / entry.value,
          };
        }
        final usdt = await _closeMap('${base}USDT', range);
        return _divide(usdt, fx);
      }
      return null;
    }

    if (tickers.containsKey('${base}USDT')) {
      return _closeMap('${base}USDT', range);
    }
    if (tickers.containsKey('${base}USD')) {
      return _closeMap('${base}USD', range);
    }
    if (base == 'EUR' || tickers.containsKey('${base}EUR')) {
      final fx = await eurUsdtCloses();
      if (base == 'EUR') return fx;
      final eur = await _closeMap('${base}EUR', range);
      return _multiply(eur, fx);
    }
    return null;
  }

  Future<Map<int, double>> _closeMap(String symbol, ChartRange range) async {
    final candles = await _klines(symbol, range);
    return {for (final candle in candles) candle.openTime: candle.close};
  }

  static Map<int, double> _divide(
    Map<int, double> numerator,
    Map<int, double> denominator,
  ) {
    final out = <int, double>{};
    for (final entry in numerator.entries) {
      final rate = denominator[entry.key];
      if (rate != null && rate > 0) out[entry.key] = entry.value / rate;
    }
    return out;
  }

  static Map<int, double> _multiply(
    Map<int, double> left,
    Map<int, double> right,
  ) {
    final out = <int, double>{};
    for (final entry in left.entries) {
      final rate = right[entry.key];
      if (rate != null && rate > 0) out[entry.key] = entry.value * rate;
    }
    return out;
  }

  /// Aligns closes on every timestamp seen and sums quantity × close.
  ///
  /// Holdings without a usable series are left out. The timestamps are the
  /// union of the included coins, so a newer coin with a shorter history
  /// (e.g. HYPE) does not cut the portfolio chart down to its own period.
  /// Before a coin's first candle that coin simply adds nothing; inside its
  /// history a missing candle (gap, or a missing EURUSDT rate) reuses its
  /// last known close so the line does not dip.
  /// Returns an empty list when nothing can be drawn.
  static List<PortfolioPoint> combineHistory(
    List<({String symbol, double quantity})> holdings,
    Map<String, Map<int, double>> closeBySymbol,
  ) {
    final included = <({String symbol, double quantity})>[];
    final times = <int>{};
    for (final holding in holdings) {
      final base = holding.symbol.trim().toUpperCase();
      final series = closeBySymbol[base];
      if (base.isEmpty || series == null || series.isEmpty) continue;
      included.add((symbol: base, quantity: holding.quantity));
      times.addAll(series.keys);
    }
    if (included.isEmpty || times.isEmpty) return [];
    final sorted = times.toList()..sort();
    final cursors = <String, _SeriesCursor>{};
    // One cursor per symbol; duplicate entries of a symbol are each summed.
    for (final holding in included) {
      cursors.putIfAbsent(
        holding.symbol,
        () => _SeriesCursor(closeBySymbol[holding.symbol]!),
      );
    }
    return [
      for (final time in sorted)
        PortfolioPoint(
          time: DateTime.fromMillisecondsSinceEpoch(time, isUtc: true),
          value: included.fold<double>(0, (sum, holding) {
            final price = cursors[holding.symbol]!.at(time);
            if (price == null) return sum;
            return sum + price * holding.quantity;
          }),
        ),
    ];
  }

  /// EURUSDT (USD per 1 EUR) at [time]: the hourly close around that moment,
  /// or the live ticker for a time in the last hour or in the future.
  Future<double?> fetchUsdPerEurAt(DateTime time) async {
    final now = DateTime.now();
    if (now.difference(time) < const Duration(hours: 1)) {
      final uri = Uri.parse(
        '$baseUrl/api/v3/ticker/price',
      ).replace(queryParameters: {'symbol': 'EURUSDT'});
      final response = await _get(uri);
      final decoded = jsonDecode(response.body);
      if (decoded is Map) return asDouble(decoded['price']);
      return null;
    }
    final start = time.toUtc().millisecondsSinceEpoch - 3600 * 1000;
    final uri = Uri.parse('$baseUrl/api/v3/klines').replace(
      queryParameters: {
        'symbol': 'EURUSDT',
        'interval': '1h',
        'startTime': '$start',
        'limit': '2',
      },
    );
    final response = await _get(uri);
    final candles = parseKlines(response.body);
    final target = time.toUtc().millisecondsSinceEpoch;
    KlineCandle? best;
    for (final candle in candles) {
      if (candle.openTime <= target) best = candle;
    }
    return (best ?? candles.first).close;
  }

  Future<List<KlineCandle>> _klines(String symbol, ChartRange range) async {
    final uri = Uri.parse('$baseUrl/api/v3/klines').replace(
      queryParameters: {
        'symbol': symbol,
        'interval': range.interval,
        'limit': '${range.limit}',
      },
    );
    final response = await _get(uri);
    return parseKlines(response.body);
  }

  static List<KlineCandle> parseKlines(String body) {
    final decoded = jsonDecode(body);
    if (decoded is! List) {
      throw BinanceException(BinanceException.invalidMessage);
    }
    final out = <KlineCandle>[];
    for (final item in decoded) {
      if (item is! List || item.length < 5) continue;
      final openRaw = item[0];
      final openTime = openRaw is num
          ? openRaw.toInt()
          : int.tryParse(openRaw.toString());
      final close = asDouble(item[4]);
      if (openTime == null || close == null || close <= 0) continue;
      out.add(KlineCandle(openTime, close));
    }
    if (out.isEmpty) {
      throw BinanceException(BinanceException.invalidMessage);
    }
    return out;
  }

  static Map<String, double> parseTickers(String body) {
    final decoded = jsonDecode(body);
    if (decoded is Map) {
      throw BinanceException(BinanceException.invalidMessage);
    }
    if (decoded is! List) {
      throw BinanceException(BinanceException.invalidMessage);
    }
    final out = <String, double>{};
    for (final item in decoded) {
      if (item is! Map) continue;
      final symbol = item['symbol']?.toString().toUpperCase();
      final price = asDouble(item['price']);
      if (symbol == null || symbol.isEmpty || price == null || price <= 0) {
        continue;
      }
      out[symbol] = price;
    }
    if (out.isEmpty) {
      throw BinanceException(BinanceException.invalidMessage);
    }
    return out;
  }

  static Map<String, double> eurPrices(
    Map<String, double> tickers,
    Iterable<String> baseAssets,
  ) {
    final eurUsdt = tickers['EURUSDT'];
    final result = <String, double>{};
    for (final raw in baseAssets) {
      final base = raw.trim().toUpperCase();
      if (base.isEmpty) continue;
      final price = priceEur(base, tickers, eurUsdt);
      if (price != null && price > 0 && price.isFinite) {
        result[base] = price;
      }
    }
    return result;
  }

  /// Prefer `BASEUSDT` (USDT ≈ USD). Else `BASEUSD`. Else `BASEEUR * EURUSDT`.
  static Map<String, double> usdPrices(
    Map<String, double> tickers,
    Iterable<String> baseAssets,
  ) {
    final result = <String, double>{};
    for (final raw in baseAssets) {
      final base = raw.trim().toUpperCase();
      if (base.isEmpty) continue;
      final price = priceUsd(base, tickers);
      if (price != null && price > 0 && price.isFinite) {
        result[base] = price;
      }
    }
    return result;
  }

  /// Prefer `BASEEUR`. Else `BASEUSDT / EURUSDT`. USDT is `1 / EURUSDT`.
  static double? priceEur(
    String base,
    Map<String, double> tickers,
    double? eurUsdt,
  ) {
    if (base == 'EUR') return 1;
    final direct = tickers['${base}EUR'];
    if (direct != null && direct > 0) return direct;
    if (base == 'USDT') {
      if (eurUsdt != null && eurUsdt > 0) return 1 / eurUsdt;
      return null;
    }
    final usdt = tickers['${base}USDT'];
    if (usdt != null && usdt > 0 && eurUsdt != null && eurUsdt > 0) {
      return usdt / eurUsdt;
    }
    return null;
  }

  static double? priceUsd(String base, Map<String, double> tickers) {
    if (base == 'USDT' || base == 'USD') return 1;
    final usdt = tickers['${base}USDT'];
    if (usdt != null && usdt > 0) return usdt;
    final usd = tickers['${base}USD'];
    if (usd != null && usd > 0) return usd;
    final eur = tickers['${base}EUR'];
    final eurUsdt = tickers['EURUSDT'];
    if (eur != null && eur > 0 && eurUsdt != null && eurUsdt > 0) {
      return eur * eurUsdt;
    }
    return null;
  }

  static List<String> parseTradableBases(String body) {
    final decoded = jsonDecode(body);
    if (decoded is! Map || decoded['symbols'] is! List) {
      throw BinanceException('Elenco Binance non valido.');
    }
    final bases = <String>{};
    for (final item in decoded['symbols'] as List) {
      if (item is! Map) continue;
      if (item['status']?.toString() != 'TRADING') continue;
      if (!_isSpot(item)) continue;
      final quote = item['quoteAsset']?.toString().toUpperCase();
      if (quote != 'EUR' && quote != 'USDT') continue;
      final base = item['baseAsset']?.toString().toUpperCase() ?? '';
      if (base.isEmpty) continue;
      bases.add(base);
    }
    return bases.toList()..sort();
  }

  static bool _isSpot(Map<dynamic, dynamic> item) {
    final flag = item['isSpotTradingAllowed'];
    if (flag is bool) return flag;
    final perms = item['permissions'];
    if (perms is List && perms.map((e) => e.toString()).contains('SPOT')) {
      return true;
    }
    return false;
  }

  static double? asDouble(Object? value) {
    if (value is num) return value.toDouble();
    if (value is String) return double.tryParse(value);
    return null;
  }

  Future<http.Response> _get(Uri uri) async {
    try {
      return await _send(uri);
    } on BinanceException catch (e) {
      if (e.statusCode != null && e.statusCode! < 500) rethrow;
      await Future<void>.delayed(const Duration(milliseconds: 350));
      return _send(uri);
    } catch (_) {
      await Future<void>.delayed(const Duration(milliseconds: 350));
      try {
        return await _send(uri);
      } on BinanceException {
        rethrow;
      } catch (_) {
        throw BinanceException(BinanceException.offlineMessage);
      }
    }
  }

  Future<http.Response> _send(Uri uri) async {
    final response = await _client
        .get(
          uri,
          headers: const {
            'Accept': 'application/json',
            'User-Agent': 'crypto-portfolio',
          },
        )
        .timeout(const Duration(seconds: 25));
    if (response.statusCode == 429) {
      throw BinanceException(
        BinanceException.rateLimitedMessage,
        statusCode: 429,
      );
    }
    if (response.statusCode != 200) {
      throw BinanceException(
        'Impossibile aggiornare i dati da Binance (HTTP ${response.statusCode}). Mostro gli ultimi dati salvati.',
        statusCode: response.statusCode,
      );
    }
    return response;
  }

  void dispose() {
    _client.close();
  }
}

/// Walks a close series in ascending time order, carrying the last close.
class _SeriesCursor {
  _SeriesCursor(Map<int, double> series)
    : _times = (series.keys.toList()..sort()),
      _series = series;

  final List<int> _times;
  final Map<int, double> _series;
  int _index = 0;
  double? _last;

  /// Close at [time], the previous close if [time] is a gap after the first
  /// candle, or null before the first candle.
  double? at(int time) {
    while (_index < _times.length && _times[_index] <= time) {
      _last = _series[_times[_index]];
      _index++;
    }
    return _last;
  }
}

class BinanceException implements Exception {
  static const String offlineMessage =
      'Connessione non disponibile. Mostro gli ultimi dati salvati.';
  static const String invalidMessage =
      'Risposta Binance non valida. Mostro gli ultimi dati salvati.';
  static const String rateLimitedMessage =
      'Binance ha limitato le richieste (429). Mostro gli ultimi dati salvati.';
  static const String marketsMessage =
      'Impossibile caricare l\'elenco delle monete da Binance.';
  static const String noPriceMessage =
      'Nessun prezzo trovato su Binance. Mostro gli ultimi dati salvati.';

  final String message;
  final int? statusCode;

  BinanceException(this.message, {this.statusCode});

  @override
  String toString() => message;
}
