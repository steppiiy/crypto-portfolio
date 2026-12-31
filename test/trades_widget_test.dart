import 'package:crypto_portfolio/models/display_currency.dart';
import 'package:crypto_portfolio/models/holding.dart';
import 'package:crypto_portfolio/models/trade.dart';
import 'package:crypto_portfolio/providers/portfolio_provider.dart';
import 'package:crypto_portfolio/screens/home_screen.dart';
import 'package:crypto_portfolio/screens/trades_screen.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:provider/provider.dart';

import 'fakes.dart';

PortfolioProvider _provider(MemoryStorage storage) => PortfolioProvider(
  api: FakeApi(
    () async => {'BTC': 80000.0, 'USDT': 0.9},
    onUsd: () async => {'BTC': 88000.0, 'USDT': 1.0},
    usdPerEur: 1.1,
  ),
  storage: storage,
  refreshDebounce: Duration.zero,
);

void _tallView(WidgetTester tester) {
  tester.view.physicalSize = const Size(1080, 4000);
  tester.view.devicePixelRatio = 1.0;
  addTearDown(tester.view.reset);
}

Widget _app(PortfolioProvider provider, Widget home) =>
    ChangeNotifierProvider.value(
      value: provider,
      child: MaterialApp(home: home),
    );

void main() {
  testWidgets('home apre Compravendite e mostra lo stato vuoto', (
    tester,
  ) async {
    final provider = _provider(MemoryStorage());
    await tester.pumpWidget(_app(provider, const HomeScreen()));
    await tester.pump();
    await tester.tap(find.byTooltip('Compravendite'));
    await tester.pumpAndSettle();
    expect(find.text('Compravendite'), findsOneWidget);
    expect(find.text('Nessuna compravendita'), findsOneWidget);
    provider.dispose();
  });

  testWidgets('trade salvato: riepilogo, nota saldo, holding invariato', (
    tester,
  ) async {
    final storage = MemoryStorage(const [
      Holding(coinId: 'BTC', symbol: 'BTC', name: 'Bitcoin', quantity: 0.5),
    ]);
    final provider = _provider(storage);
    await provider.init();
    await provider.saveTrade(
      date: DateTime.now().subtract(const Duration(days: 30)),
      symbol: 'btc',
      side: TradeSide.buy,
      quantity: 0.25,
      price: 60000,
      currency: DisplayCurrency.eur,
    );
    expect(storage.trades, hasLength(1));
    expect(storage.trades.single.usdPerEur, 1.1);
    expect(provider.holdings.single.quantity, 0.5);

    _tallView(tester);
    await tester.pumpWidget(_app(provider, const TradesScreen()));
    await tester.pump();
    expect(find.text('Per moneta'), findsOneWidget);
    expect(find.text('Storico'), findsOneWidget);
    // 0,25 × 80.000 − 15.000 = 5.000 € non realizzati
    expect(find.textContaining('5.000,00'), findsWidgets);
    expect(
      find.textContaining(
        'La quantità dai trade non coincide con il saldo attuale',
      ),
      findsOneWidget,
    );
    provider.dispose();
  });

  testWidgets('form nuova compravendita salva un acquisto', (tester) async {
    final storage = MemoryStorage();
    final provider = _provider(storage);
    await provider.init();
    _tallView(tester);
    await tester.pumpWidget(_app(provider, const TradesScreen()));
    await tester.pump();
    await tester.tap(find.text('Nuova'));
    await tester.pumpAndSettle();
    await tester.enterText(find.byKey(const Key('trade-symbol')), 'eth');
    await tester.enterText(find.byKey(const Key('trade-quantity')), '1,5');
    await tester.enterText(find.byKey(const Key('trade-price')), '2.000,50');
    await tester.tap(find.byKey(const Key('trade-save')));
    await tester.pumpAndSettle();
    expect(storage.trades, hasLength(1));
    final trade = storage.trades.single;
    expect(trade.symbol, 'ETH');
    expect(trade.quantity, 1.5);
    expect(trade.price, 2000.5);
    expect(find.text('Acquisto 1,5 ETH'), findsOneWidget);
    provider.dispose();
  });
}
