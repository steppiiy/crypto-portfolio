import 'dart:convert';

import 'package:crypto_portfolio/models/chart_range.dart';
import 'package:crypto_portfolio/models/display_currency.dart';
import 'package:crypto_portfolio/models/holding.dart';
import 'package:crypto_portfolio/models/portfolio_point.dart';
import 'package:crypto_portfolio/providers/portfolio_provider.dart';
import 'package:crypto_portfolio/services/binance_service.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';

import 'fakes.dart';

List<Object> candle(int time, String close) => [
  time,
  '0',
  '0',
  '0',
  close,
  '0',
];

/// Binance mock: only BTC, ETH, USDC are listed. MYSTERY/TOKI/HOODRAT are not.
MockClient binanceMock({int mysteryKlinesStatus = 400}) {
  return MockClient((request) async {
    if (request.url.path.endsWith('/ticker/price')) {
      return http.Response(
        jsonEncode([
          {'symbol': 'BTCEUR', 'price': '40000'},
          {'symbol': 'BTCUSDT', 'price': '44000'},
          {'symbol': 'ETHEUR', 'price': '2000'},
          {'symbol': 'ETHUSDT', 'price': '2200'},
          {'symbol': 'USDCUSDT', 'price': '1'},
          {'symbol': 'EURUSDT', 'price': '1.1'},
        ]),
        200,
      );
    }
    final symbol = request.url.queryParameters['symbol'];
    final rows = switch (symbol) {
      'BTCEUR' => [
        candle(1000, '100'),
        candle(2000, '120'),
        candle(3000, '110'),
      ],
      'BTCUSDT' => [
        candle(1000, '110'),
        candle(2000, '130'),
        candle(3000, '120'),
      ],
      'ETHEUR' => [candle(1000, '10'), candle(2000, '12'), candle(3000, '11')],
      'ETHUSDT' => [candle(1000, '11'), candle(2000, '13'), candle(3000, '12')],
      // Newer listing: no candle at 1000.
      'USDCUSDT' => [candle(2000, '1'), candle(3000, '1')],
      'EURUSDT' => [candle(1000, '2'), candle(2000, '2'), candle(3000, '2')],
      _ => null,
    };
    if (rows == null) {
      return http.Response(
        '{"code":-1121,"msg":"Invalid symbol."}',
        mysteryKlinesStatus,
      );
    }
    return http.Response(jsonEncode(rows), 200);
  });
}

void main() {
  const samplePortfolio = [
    (symbol: 'BTC', quantity: 0.01),
    (symbol: 'ETH', quantity: 2.0),
    (symbol: 'MYSTERY', quantity: 300.0),
    (symbol: 'TOKI', quantity: 30.0),
    (symbol: 'HOODRAT', quantity: 40.0),
  ];

  test(
    'listed + unlisted manual holdings still chart the listed ones',
    () async {
      final api = BinanceService(client: binanceMock());
      final eur = await api.fetchPortfolioHistory(
        holdings: samplePortfolio,
        currency: DisplayCurrency.eur,
        range: ChartRange.d7,
      );
      // 0.01 BTC + 2 ETH at each close.
      expect(eur.map((p) => p.value).toList(), [
        closeTo(21.0, 1e-9),
        closeTo(25.2, 1e-9),
        closeTo(23.1, 1e-9),
      ]);
      final usd = await api.fetchPortfolioHistory(
        holdings: samplePortfolio,
        currency: DisplayCurrency.usd,
        range: ChartRange.d7,
      );
      expect(usd.map((p) => p.value).toList(), [
        closeTo(23.1, 1e-9),
        closeTo(27.3, 1e-9),
        closeTo(25.2, 1e-9),
      ]);
      api.dispose();
    },
  );

  test(
    'all-unlisted holdings return an empty chart without throwing',
    () async {
      final api = BinanceService(client: binanceMock());
      final points = await api.fetchPortfolioHistory(
        holdings: const [
          (symbol: 'MYSTERY', quantity: 300.0),
          (symbol: 'TOKI', quantity: 30.0),
          (symbol: 'HOODRAT', quantity: 40.0),
        ],
        currency: DisplayCurrency.eur,
        range: ChartRange.d7,
      );
      expect(points, isEmpty);
      api.dispose();
    },
  );

  test('a listed coin whose klines fail with 400 is skipped', () async {
    final client = MockClient((request) async {
      if (request.url.path.endsWith('/ticker/price')) {
        return http.Response(
          jsonEncode([
            {'symbol': 'BTCEUR', 'price': '40000'},
            {'symbol': 'OLDEUR', 'price': '1'},
          ]),
          200,
        );
      }
      if (request.url.queryParameters['symbol'] == 'BTCEUR') {
        return http.Response(
          jsonEncode([candle(1000, '100'), candle(2000, '120')]),
          200,
        );
      }
      return http.Response('{"code":-1121,"msg":"Invalid symbol."}', 400);
    });
    final api = BinanceService(client: client);
    final points = await api.fetchPortfolioHistory(
      holdings: const [
        (symbol: 'BTC', quantity: 1.0),
        (symbol: 'OLD', quantity: 3.0),
      ],
      currency: DisplayCurrency.eur,
      range: ChartRange.d7,
    );
    expect(points.map((p) => p.value).toList(), [100, 120]);
    api.dispose();
  });

  test('network/server errors still fail the chart', () async {
    final client = MockClient((request) async {
      if (request.url.path.endsWith('/ticker/price')) {
        return http.Response(
          jsonEncode([
            {'symbol': 'BTCEUR', 'price': '40000'},
          ]),
          200,
        );
      }
      return http.Response('boom', 503);
    });
    final api = BinanceService(client: client);
    await expectLater(
      api.fetchPortfolioHistory(
        holdings: const [(symbol: 'BTC', quantity: 1.0)],
        currency: DisplayCurrency.eur,
        range: ChartRange.d7,
      ),
      throwsA(isA<BinanceException>()),
    );
    api.dispose();
  });

  test('combineHistory skips missing series and uses every timestamp', () {
    final points = BinanceService.combineHistory(
      const [
        (symbol: 'BTC', quantity: 2.0),
        (symbol: 'MYSTERY', quantity: 9.0),
        (symbol: 'USDC', quantity: 5.0),
      ],
      {
        'BTC': {1000: 100, 2000: 120, 3000: 110},
        'USDC': {2000: 1, 3000: 1},
      },
    );
    // Union: at 1000 USDC has no candle yet, so only BTC counts.
    expect(points.map((p) => p.value).toList(), [200, 245, 225]);
    expect(points.first.time.millisecondsSinceEpoch, 1000);
    expect(
      BinanceService.combineHistory(const [
        (symbol: 'MYSTERY', quantity: 9.0),
      ], const {}),
      isEmpty,
    );
  });

  test('a 365-day coin plus an 85-day coin keeps a full 365-day chart', () {
    const day = 86400000;
    final btc = {for (var i = 0; i < 365; i++) i * day: 100.0 + i};
    final hype = {for (var i = 280; i < 365; i++) i * day: 10.0};
    final points = BinanceService.combineHistory(
      const [(symbol: 'BTC', quantity: 2.0), (symbol: 'HYPE', quantity: 3.0)],
      {'BTC': btc, 'HYPE': hype},
    );
    expect(points.length, 365);
    // Before HYPE existed only BTC counts: 2 × 100.
    expect(points.first.value, closeTo(200, 1e-9));
    expect(points[279].value, closeTo(2 * (100 + 279), 1e-9));
    // From HYPE's first candle both count: 2 × price + 3 × 10.
    expect(points[280].value, closeTo(2 * (100 + 280) + 30, 1e-9));
    expect(points.last.value, closeTo(2 * (100 + 364) + 30, 1e-9));
    for (var i = 1; i < points.length; i++) {
      expect(points[i].time.isAfter(points[i - 1].time), isTrue);
    }
  });

  test('a gap inside a coin history reuses its last close', () {
    final points = BinanceService.combineHistory(
      const [(symbol: 'BTC', quantity: 1.0), (symbol: 'ETH', quantity: 1.0)],
      {
        'BTC': {1000: 100, 2000: 110, 3000: 120},
        'ETH': {1000: 10, 3000: 12},
      },
    );
    expect(points.map((p) => p.value).toList(), [110, 120, 132]);
  });

  test('duplicate symbol entries are each summed', () {
    final points = BinanceService.combineHistory(
      const [(symbol: 'ETH', quantity: 1.0), (symbol: 'eth', quantity: 2.0)],
      {
        'ETH': {1000: 10, 2000: 20},
      },
    );
    expect(points.map((p) => p.value).toList(), [30, 60]);
  });

  test('3M, 6M and 1A use daily candles with the right limits', () {
    expect(ChartRange.values.map((r) => r.label).toList(), [
      '24h',
      '7g',
      '30g',
      '3M',
      '6M',
      '1A',
    ]);
    expect(ChartRange.m3.interval, '1d');
    expect(ChartRange.m3.limit, 90);
    expect(ChartRange.m6.interval, '1d');
    expect(ChartRange.m6.limit, 180);
    expect(ChartRange.y1.interval, '1d');
    expect(ChartRange.y1.limit, 365);
    expect(ChartRange.y1.showsMonthYear, isTrue);
    expect(ChartRange.m3.showsMonthYear, isFalse);
  });

  test('1A requests 365 daily candles and keeps the long history', () async {
    const day = 86400000;
    final requested = <String, Map<String, String>>{};
    final client = MockClient((request) async {
      if (request.url.path.endsWith('/ticker/price')) {
        return http.Response(
          jsonEncode([
            {'symbol': 'BTCUSDT', 'price': '44000'},
            {'symbol': 'HYPEUSDT', 'price': '30'},
          ]),
          200,
        );
      }
      final q = request.url.queryParameters;
      requested[q['symbol']!] = q;
      final symbol = q['symbol'];
      final rows = switch (symbol) {
        'BTCUSDT' => [for (var i = 0; i < 365; i++) candle(i * day, '100')],
        // Newer listing: only 85 daily candles.
        'HYPEUSDT' => [for (var i = 280; i < 365; i++) candle(i * day, '10')],
        _ => null,
      };
      if (rows == null) {
        return http.Response('{"code":-1121,"msg":"Invalid symbol."}', 400);
      }
      return http.Response(jsonEncode(rows), 200);
    });
    final api = BinanceService(client: client);
    final points = await api.fetchPortfolioHistory(
      holdings: const [
        (symbol: 'HYPE', quantity: 3.0),
        (symbol: 'BTC', quantity: 2.0),
      ],
      currency: DisplayCurrency.usd,
      range: ChartRange.y1,
    );
    expect(requested['BTCUSDT']!['interval'], '1d');
    expect(requested['BTCUSDT']!['limit'], '365');
    expect(points.length, 365);
    expect(points.first.value, closeTo(200, 1e-9));
    expect(points.last.value, closeTo(230, 1e-9));

    final onlyHype = await api.fetchPortfolioHistory(
      holdings: const [(symbol: 'HYPE', quantity: 3.0)],
      currency: DisplayCurrency.usd,
      range: ChartRange.y1,
    );
    expect(onlyHype.length, 85);
    expect(onlyHype.first.value, closeTo(30, 1e-9));
    api.dispose();
  });

  test('provider sends manual holdings before prices load', () async {
    List<({String symbol, double quantity})>? sent;
    final api = _RecordingApi((holdings) => sent = holdings);
    final storage = MemoryStorage(const [
      Holding(coinId: 'BTC', symbol: 'BTC', name: 'Bitcoin', quantity: 0.002),
      Holding(
        coinId: 'MYSTERY',
        symbol: 'MYSTERY',
        name: 'Mystery',
        quantity: 5,
      ),
      Holding(
        coinId: 'HOODRAT',
        symbol: 'HOODRAT',
        name: 'Hoodrat',
        quantity: 7,
      ),
    ]);
    final provider = PortfolioProvider(
      api: api,
      storage: storage,
      chains: FakeChains((chain, address) async => []),
    );
    await provider.init();
    await provider.loadHistory(ChartRange.d7);
    expect(sent!.map((h) => h.symbol).toSet(), {'BTC', 'MYSTERY', 'HOODRAT'});
  });
}

class _RecordingApi extends BinanceService {
  _RecordingApi(this.onSent) : super(client: _NoNet());

  final void Function(List<({String symbol, double quantity})>) onSent;

  @override
  Future<Map<String, AssetQuotes>> fetchQuotes(List<String> assets) async => {};

  @override
  Future<List<PortfolioPoint>> fetchPortfolioHistory({
    required List<({String symbol, double quantity})> holdings,
    required DisplayCurrency currency,
    required ChartRange range,
  }) async {
    onSent(holdings);
    return const [];
  }
}

class _NoNet extends http.BaseClient {
  @override
  Future<http.StreamedResponse> send(http.BaseRequest request) {
    throw StateError('network disabled in tests');
  }
}
