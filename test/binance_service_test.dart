import 'dart:convert';

import 'package:crypto_portfolio/models/chart_range.dart';
import 'package:crypto_portfolio/models/display_currency.dart';
import 'package:crypto_portfolio/services/binance_service.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';

void main() {
  test('ticker JSON prefers EUR and converts USDT quotes', () async {
    final client = MockClient((request) async {
      expect(request.url.host, 'data-api.binance.vision');
      expect(request.url.path, '/api/v3/ticker/price');
      return http.Response(
        jsonEncode([
          {'symbol': 'BTCEUR', 'price': '75516.79'},
          {'symbol': 'BTCUSDT', 'price': '84889.16'},
          {'symbol': 'ETHEUR', 'price': '2392.10'},
          {'symbol': 'EURUSDT', 'price': '1.124'},
          {'symbol': 'SOLUSDT', 'price': '120.03'},
        ]),
        200,
      );
    });
    final api = BinanceService(client: client);
    final prices = await api.fetchPrices(['btc', 'ETH', 'SOL', 'USDT']);
    expect(prices['BTC'], closeTo(75516.79, 0.001));
    expect(prices['ETH'], closeTo(2392.10, 0.001));
    expect(prices['SOL'], closeTo(120.03 / 1.124, 0.0001));
    expect(prices['USDT'], closeTo(1 / 1.124, 0.0001));
    expect(prices['BTC'], isNot(0));
    expect(prices['ETH'], isNot(0));
    api.dispose();
  });

  test('429 is surfaced once per call and can be retried', () async {
    var calls = 0;
    final client = MockClient((request) async {
      calls++;
      return http.Response('rate limited', 429);
    });
    final api = BinanceService(client: client);
    await expectLater(
      api.fetchPrices(['BTC']),
      throwsA(
        isA<BinanceException>()
            .having((e) => e.statusCode, 'statusCode', 429)
            .having(
              (e) => e.message,
              'message',
              BinanceException.rateLimitedMessage,
            ),
      ),
    );
    expect(calls, 1);
    await expectLater(
      api.fetchPrices(['ETH']),
      throwsA(
        isA<BinanceException>().having((e) => e.statusCode, 'statusCode', 429),
      ),
    );
    expect(calls, 2);
    api.dispose();
  });

  test('exchangeInfo keeps spot TRADING bases quoted in EUR or USDT', () async {
    final client = MockClient((request) async {
      if (request.url.path.endsWith('exchangeInfo')) {
        return http.Response(
          jsonEncode({
            'symbols': [
              {
                'symbol': 'BTCEUR',
                'status': 'TRADING',
                'baseAsset': 'BTC',
                'quoteAsset': 'EUR',
                'isSpotTradingAllowed': true,
              },
              {
                'symbol': 'SOLUSDT',
                'status': 'TRADING',
                'baseAsset': 'SOL',
                'quoteAsset': 'USDT',
                'isSpotTradingAllowed': true,
              },
              {
                'symbol': 'ETHBTC',
                'status': 'TRADING',
                'baseAsset': 'ETH',
                'quoteAsset': 'BTC',
                'isSpotTradingAllowed': true,
              },
              {
                'symbol': 'DOGEUSDT',
                'status': 'BREAK',
                'baseAsset': 'DOGE',
                'quoteAsset': 'USDT',
                'isSpotTradingAllowed': true,
              },
              {
                'symbol': 'XRPUSDT',
                'status': 'TRADING',
                'baseAsset': 'XRP',
                'quoteAsset': 'USDT',
                'isSpotTradingAllowed': false,
              },
            ],
          }),
          200,
        );
      }
      return http.Response('no', 503);
    });
    final api = BinanceService(client: client);
    final coins = await api.fetchMarkets();
    expect(coins.map((c) => c.symbol).toList(), ['BTC', 'SOL']);
    expect(coins.firstWhere((c) => c.symbol == 'BTC').name, 'Bitcoin');
    expect(coins.firstWhere((c) => c.symbol == 'SOL').name, 'Solana');
    expect(coins.every((c) => c.currentPriceEur == null), isTrue);
    api.dispose();
  });

  test('usd price prefers USDT, then USD, then EUR cross', () {
    final prices = BinanceService.usdPrices(
      {
        'BTCEUR': 100,
        'BTCUSDT': 110,
        'SOLUSD': 25,
        'ADAEUR': 0.4,
        'EURUSDT': 1.1,
      },
      ['BTC', 'SOL', 'ADA', 'USDT', 'USD', 'EUR', 'MISSING'],
    );
    expect(prices['BTC'], 110);
    expect(prices['SOL'], 25);
    expect(prices['ADA'], closeTo(0.44, 0.0001));
    expect(prices['USDT'], 1);
    expect(prices['USD'], 1);
    expect(prices['EUR'], 1.1);
    expect(prices.containsKey('MISSING'), isFalse);
  });

  test('klines reconstruct portfolio value in EUR and USD', () async {
    List<Object> candle(int time, String close) => [
      time,
      '0',
      '0',
      '0',
      close,
      '0',
    ];

    final client = MockClient((request) async {
      if (request.url.path.endsWith('/ticker/price')) {
        return http.Response(
          jsonEncode([
            {'symbol': 'BTCEUR', 'price': '100'},
            {'symbol': 'BTCUSDT', 'price': '110'},
            {'symbol': 'SOLUSDT', 'price': '20'},
            {'symbol': 'EURUSDT', 'price': '2'},
          ]),
          200,
        );
      }
      expect(request.url.path, '/api/v3/klines');
      expect(request.url.queryParameters['interval'], '1h');
      expect(request.url.queryParameters['limit'], '168');
      final symbol = request.url.queryParameters['symbol'];
      final rows = switch (symbol) {
        'BTCEUR' => [candle(1000, '100'), candle(2000, '120')],
        'BTCUSDT' => [candle(1000, '110'), candle(2000, '130')],
        'SOLUSDT' => [candle(1000, '20'), candle(2000, '30')],
        'EURUSDT' => [candle(1000, '2'), candle(2000, '2')],
        _ => null,
      };
      if (rows == null) return http.Response('no', 400);
      return http.Response(jsonEncode(rows), 200);
    });
    final api = BinanceService(client: client);
    const holdings = [
      (symbol: 'BTC', quantity: 2.0),
      (symbol: 'SOL', quantity: 1.0),
    ];

    final eur = await api.fetchPortfolioHistory(
      holdings: holdings,
      currency: DisplayCurrency.eur,
      range: ChartRange.d7,
    );
    expect(eur.map((point) => point.value).toList(), [210, 255]);
    expect(eur.first.time.isUtc, isTrue);

    final usd = await api.fetchPortfolioHistory(
      holdings: holdings,
      currency: DisplayCurrency.usd,
      range: ChartRange.d7,
    );
    expect(usd.map((point) => point.value).toList(), [240, 290]);
    api.dispose();
  });

  test('parseKlines reads close and open time', () {
    final candles = BinanceService.parseKlines(
      jsonEncode([
        [1700000000000, '1', '3', '0.5', '2.5', '10'],
      ]),
    );
    expect(candles.single.openTime, 1700000000000);
    expect(candles.single.close, 2.5);
  });
}
