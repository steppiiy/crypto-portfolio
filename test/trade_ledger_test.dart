import 'package:crypto_portfolio/format/numbers.dart';
import 'package:crypto_portfolio/models/display_currency.dart';
import 'package:crypto_portfolio/models/trade.dart';
import 'package:crypto_portfolio/services/trade_ledger.dart';
import 'package:flutter_test/flutter_test.dart';

Trade t(
  String id,
  TradeSide side,
  double qty,
  double price, {
  String symbol = 'BTC',
  DisplayCurrency currency = DisplayCurrency.eur,
  double fee = 0,
  double? usdPerEur,
  DateTime? date,
}) {
  return Trade(
    id: id,
    date: date ?? DateTime(2026, 11, 1).add(Duration(hours: int.parse(id))),
    symbol: symbol,
    side: side,
    quantity: qty,
    price: price,
    currency: currency,
    fee: fee,
    usdPerEur: usdPerEur,
  );
}

void main() {
  group('costo medio', () {
    test('due acquisti fanno la media ponderata, commissioni incluse', () {
      final result = TradeLedger.compute(
        trades: [
          t('1', TradeSide.buy, 1, 60000, fee: 10),
          t('2', TradeSide.buy, 1, 70000, fee: 10),
        ],
        currency: DisplayCurrency.eur,
        priceOf: (_) => 80000,
      );
      final btc = result.asset('BTC')!;
      expect(btc.quantity, 2);
      expect(btc.costBasis, closeTo(130020, 1e-6));
      expect(btc.averageCost, closeTo(65010, 1e-6));
      expect(btc.unrealized, closeTo(160000 - 130020, 1e-6));
      expect(result.totals.invested, closeTo(130020, 1e-6));
    });

    test('vendita: realizzato = incasso - commissione - costo medio', () {
      final result = TradeLedger.compute(
        trades: [
          t('1', TradeSide.buy, 2, 100),
          t('2', TradeSide.buy, 2, 200),
          t('3', TradeSide.sell, 1, 300, fee: 5),
        ],
        currency: DisplayCurrency.eur,
        priceOf: (_) => 250,
      );
      final btc = result.asset('BTC')!;
      // costo medio 150; realizzato (300 - 5) - 150 = 145
      expect(result.realizedByTrade['3'], closeTo(145, 1e-9));
      expect(btc.realized, closeTo(145, 1e-9));
      expect(btc.quantity, 3);
      expect(btc.averageCost, closeTo(150, 1e-9));
      expect(btc.costBasis, closeTo(450, 1e-9));
      expect(btc.unrealized, closeTo(3 * 250 - 450, 1e-9));
      final totals = result.totals;
      expect(totals.invested, closeTo(600, 1e-9));
      expect(totals.realized, closeTo(145, 1e-9));
      expect(totals.unrealized, closeTo(300, 1e-9));
      expect(totals.overall, closeTo(445, 1e-9));
      expect(totals.overallPercent, closeTo(445 / 600 * 100, 1e-9));
    });

    test('vendita in perdita e vendita totale azzerano il costo', () {
      final result = TradeLedger.compute(
        trades: [t('1', TradeSide.buy, 10, 10), t('2', TradeSide.sell, 10, 8)],
        currency: DisplayCurrency.eur,
        priceOf: (_) => null,
      );
      final btc = result.asset('BTC')!;
      expect(btc.realized, closeTo(-20, 1e-9));
      expect(btc.quantity, 0);
      expect(btc.costBasis, 0);
      expect(btc.unrealized, 0);
      expect(result.totals.unrealizedIncomplete, isFalse);
    });

    test('ordine cronologico anche se inseriti alla rinfusa', () {
      final result = TradeLedger.compute(
        trades: [
          t('3', TradeSide.sell, 1, 300),
          t('1', TradeSide.buy, 1, 100),
          t('2', TradeSide.buy, 1, 200),
        ],
        currency: DisplayCurrency.eur,
      );
      expect(result.realizedByTrade['3'], closeTo(150, 1e-9));
    });

    test('vendita oltre il registrato: eccedenza esclusa dal realizzato', () {
      final result = TradeLedger.compute(
        trades: [t('1', TradeSide.buy, 1, 100), t('2', TradeSide.sell, 3, 150)],
        currency: DisplayCurrency.eur,
      );
      final btc = result.asset('BTC')!;
      // solo 1 su 3 ha un costo: 150 - 100 = 50
      expect(btc.realized, closeTo(50, 1e-9));
      expect(btc.unmatchedSellQuantity, closeTo(2, 1e-9));
      expect(btc.quantity, 0);
    });
  });

  group('EUR e USD', () {
    test('trade misti usano il cambio del giorno del trade', () {
      final trades = [
        // 1 ETH a 2000 € quando 1 EUR = 1,10 USD
        t('1', TradeSide.buy, 1, 2000, symbol: 'ETH', usdPerEur: 1.10),
        // 1 ETH a 2310 USD quando 1 EUR = 1,05 USD  -> 2200 €
        t(
          '2',
          TradeSide.buy,
          1,
          2310,
          symbol: 'ETH',
          currency: DisplayCurrency.usd,
          usdPerEur: 1.05,
        ),
        // vendo 1 ETH a 2640 USD con 1 EUR = 1,20 USD -> 2200 €
        t(
          '3',
          TradeSide.sell,
          1,
          2640,
          symbol: 'ETH',
          currency: DisplayCurrency.usd,
          usdPerEur: 1.20,
        ),
      ];
      final eur = TradeLedger.compute(
        trades: trades,
        currency: DisplayCurrency.eur,
        currentUsdPerEur: 1.15,
        priceOf: (_) => 2500,
      );
      final ethEur = eur.asset('ETH')!;
      expect(ethEur.invested, closeTo(4200, 1e-6));
      expect(eur.realizedByTrade['3'], closeTo(2200 - 2100, 1e-6));
      expect(ethEur.averageCost, closeTo(2100, 1e-6));
      expect(ethEur.unrealized, closeTo(400, 1e-6));

      final usd = TradeLedger.compute(
        trades: trades,
        currency: DisplayCurrency.usd,
        currentUsdPerEur: 1.15,
        priceOf: (_) => 2900,
      );
      final ethUsd = usd.asset('ETH')!;
      // 2000 € × 1,10 = 2200 USD; + 2310 USD = 4510 USD, media 2255
      expect(ethUsd.invested, closeTo(4510, 1e-6));
      expect(usd.realizedByTrade['3'], closeTo(2640 - 2255, 1e-6));
      expect(ethUsd.unrealized, closeTo(2900 - 2255, 1e-6));
    });

    test('il cambio attuale non riscrive il trade nella sua valuta', () {
      final trade = t('1', TradeSide.buy, 1, 100, usdPerEur: 1.1);
      for (final rate in [0.9, 1.3]) {
        final result = TradeLedger.compute(
          trades: [trade],
          currency: DisplayCurrency.eur,
          currentUsdPerEur: rate,
        );
        expect(result.asset('BTC')!.costBasis, 100);
        final usd = TradeLedger.compute(
          trades: [trade],
          currency: DisplayCurrency.usd,
          currentUsdPerEur: rate,
        );
        expect(usd.asset('BTC')!.costBasis, closeTo(110, 1e-9));
      }
    });

    test(
      'senza cambio storico usa quello attuale, senza nessuno lo esclude',
      () {
        final trade = t(
          '1',
          TradeSide.buy,
          1,
          100,
          currency: DisplayCurrency.usd,
        );
        final withCurrent = TradeLedger.compute(
          trades: [trade],
          currency: DisplayCurrency.eur,
          currentUsdPerEur: 1.25,
        );
        expect(withCurrent.asset('BTC')!.costBasis, closeTo(80, 1e-9));
        final none = TradeLedger.compute(
          trades: [trade],
          currency: DisplayCurrency.eur,
        );
        expect(none.totals.skippedTrades, 1);
        expect(none.asset('BTC')!.quantity, 0);
      },
    );
  });

  test('acquisto storico di un mese fa più acquisto di oggi', () {
    final now = DateTime(2026, 12, 1, 10);
    final monthAgo = now.subtract(const Duration(days: 30));
    final result = TradeLedger.compute(
      trades: [
        t('2', TradeSide.buy, 1000000000, 0.000008, symbol: 'PEPE', date: now),
        t(
          '1',
          TradeSide.buy,
          2000000000,
          0.000005,
          symbol: 'PEPE',
          date: monthAgo,
        ),
        t(
          '3',
          TradeSide.sell,
          1500000000,
          0.00001,
          symbol: 'PEPE',
          date: now.add(const Duration(minutes: 5)),
        ),
      ],
      currency: DisplayCurrency.eur,
      priceOf: (_) => 0.000009,
      currentQuantityOf: (_) => 3000000000,
    );
    final pepe = result.asset('PEPE')!;
    // costo 10.000 + 8.000 = 18.000 € per 3 mld, media 0,000006
    expect(pepe.averageCost, closeTo(0.000006, 1e-12));
    expect(result.realizedByTrade['3'], closeTo(15000 - 9000, 1e-6));
    expect(pepe.quantity, closeTo(1500000000, 1e-3));
    expect(pepe.unrealized, closeTo(13500 - 9000, 1e-6));
    // il saldo attuale (3 mld) non coincide: va mostrata la nota
    expect(pepe.quantityMismatch, isTrue);
  });

  test('nessuna nota se trade e saldo coincidono', () {
    final result = TradeLedger.compute(
      trades: [t('1', TradeSide.buy, 0.5, 100)],
      currency: DisplayCurrency.eur,
      currentQuantityOf: (_) => 0.5,
    );
    expect(result.asset('BTC')!.quantityMismatch, isFalse);
  });

  test('heldQuantity esclude il trade in modifica', () {
    final trades = [
      t('1', TradeSide.buy, 2, 100),
      t('2', TradeSide.sell, 1, 100),
    ];
    expect(TradeLedger.heldQuantity(trades, 'btc'), 1);
    expect(TradeLedger.heldQuantity(trades, 'BTC', excludeId: '2'), 2);
  });

  test('Trade JSON round-trip', () {
    final trade = t(
      '7',
      TradeSide.sell,
      1.5,
      2.25,
      currency: DisplayCurrency.usd,
      fee: 0.1,
      usdPerEur: 1.08,
    );
    final back = Trade.fromJson(trade.toJson());
    expect(back.side, TradeSide.sell);
    expect(back.currency, DisplayCurrency.usd);
    expect(back.usdPerEur, 1.08);
    expect(back.date, trade.date);
    expect(back.fee, 0.1);
  });

  test('parseDecimal legge il formato italiano', () {
    expect(parseDecimal('1.234,56'), 1234.56);
    expect(parseDecimal('0,000008'), 0.000008);
    expect(parseDecimal('1234.5'), 1234.5);
    expect(parseDecimal('1,234.5'), 1234.5);
    expect(parseDecimal('1.000.000'), 1000000);
    expect(parseDecimal('abc'), isNull);
    expect(editableNumber(0.000008), '0,000008');
  });
}
