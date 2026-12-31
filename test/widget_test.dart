import 'package:crypto_portfolio/main.dart';
import 'package:crypto_portfolio/models/chain_kind.dart';
import 'package:crypto_portfolio/models/display_currency.dart';
import 'package:crypto_portfolio/models/holding.dart';
import 'package:crypto_portfolio/models/portfolio_point.dart';
import 'package:crypto_portfolio/models/wallet_balance.dart';
import 'package:crypto_portfolio/models/watched_address.dart';
import 'package:crypto_portfolio/providers/portfolio_provider.dart';
import 'package:crypto_portfolio/screens/home_screen.dart';
import 'package:crypto_portfolio/services/binance_service.dart';
import 'package:crypto_portfolio/services/chain_balance_service.dart';
import 'package:fl_chart/fl_chart.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:provider/provider.dart';

import 'fakes.dart';

void main() {
  testWidgets('App si avvia con titolo portfolio', (tester) async {
    await tester.pumpWidget(const CryptoPortfolioApp());
    await tester.pump();
    await tester.pump();
    expect(find.text('Il mio Portfolio Crypto'), findsOneWidget);
  });

  testWidgets('portfolio vuoto mostra lo stato vuoto', (tester) async {
    final provider = PortfolioProvider(
      api: FakeApi(null),
      storage: MemoryStorage(),
      refreshDebounce: Duration.zero,
    );
    await tester.pumpWidget(
      ChangeNotifierProvider.value(
        value: provider,
        child: const MaterialApp(home: HomeScreen()),
      ),
    );
    await tester.pump();
    await tester.pump();
    expect(find.text('Nessun holding'), findsOneWidget);
    expect(find.text('Aggiungi'), findsOneWidget);
    expect(find.textContaining('Binance'), findsOneWidget);
    provider.dispose();
  });

  testWidgets('errore Binance mostra holding e prezzo mancante', (
    tester,
  ) async {
    final provider = PortfolioProvider(
      api: FakeApi(() async {
        throw BinanceException(
          BinanceException.rateLimitedMessage,
          statusCode: 429,
        );
      }),
      storage: MemoryStorage(const [
        Holding(
          coinId: 'bitcoin',
          symbol: 'BTC',
          name: 'Bitcoin',
          quantity: 0.25,
        ),
      ]),
      refreshDebounce: Duration.zero,
    );
    await tester.pumpWidget(
      ChangeNotifierProvider.value(
        value: provider,
        child: const MaterialApp(home: HomeScreen()),
      ),
    );
    await tester.pump();
    await tester.pump();
    await tester.pump();
    expect(find.text('—'), findsWidgets);
    expect(find.text(BinanceException.rateLimitedMessage), findsWidgets);
    await tester.scrollUntilVisible(find.text('Bitcoin'), 120);
    expect(find.text('Bitcoin'), findsOneWidget);
    expect(find.textContaining('prezzo non disponibile'), findsOneWidget);
    expect(find.textContaining('CoinGecko'), findsNothing);
    provider.dispose();
  });

  testWidgets('errore Binance con prezzo in cache mostra il valore', (
    tester,
  ) async {
    final provider = PortfolioProvider(
      api: FakeApi(() async {
        throw BinanceException(
          BinanceException.rateLimitedMessage,
          statusCode: 429,
        );
      }),
      storage: MemoryStorage(const [
        Holding(
          coinId: 'bitcoin',
          symbol: 'BTC',
          name: 'Bitcoin',
          quantity: 2,
          currentPriceEur: 50,
        ),
      ]),
      refreshDebounce: Duration.zero,
    );
    await tester.pumpWidget(
      ChangeNotifierProvider.value(
        value: provider,
        child: const MaterialApp(home: HomeScreen()),
      ),
    );
    await tester.pump();
    await tester.pump();
    await tester.pump();
    expect(find.text(BinanceException.rateLimitedMessage), findsWidgets);
    expect(find.textContaining('100'), findsWidgets);
    await tester.scrollUntilVisible(find.text('Bitcoin'), 120);
    expect(find.text('Bitcoin'), findsOneWidget);
    expect(find.textContaining('prezzo non disponibile'), findsNothing);
    expect(find.textContaining('CoinGecko'), findsNothing);
    provider.dispose();
  });

  testWidgets('grafico e valuta USD usano i prezzi scelti', (tester) async {
    final provider = PortfolioProvider(
      api: FakeApi(
        () async => {'BTC': 50},
        onUsd: () async => {'BTC': 60},
        onHistory: (currency, range) async => [
          PortfolioPoint(
            time: DateTime.utc(2026, 10, 1, 10),
            value: currency == DisplayCurrency.usd ? 120 : 100,
          ),
          PortfolioPoint(
            time: DateTime.utc(2026, 10, 2, 10),
            value: currency == DisplayCurrency.usd ? 180 : 150,
          ),
        ],
      ),
      storage: MemoryStorage(const [
        Holding(
          coinId: 'bitcoin',
          symbol: 'BTC',
          name: 'Bitcoin',
          quantity: 2,
          currentPriceEur: 50,
          currentPriceUsd: 60,
        ),
      ]),
      refreshDebounce: Duration.zero,
    );
    await tester.pumpWidget(
      ChangeNotifierProvider.value(
        value: provider,
        child: const MaterialApp(home: HomeScreen()),
      ),
    );
    await tester.pump();
    await tester.pump();
    await tester.pump();
    expect(find.text('Bitcoin'), findsOneWidget);
    expect(find.text('EUR'), findsWidgets);
    expect(find.text('USD'), findsWidgets);
    expect(find.text('7g'), findsOneWidget);
    expect(find.text('24h'), findsOneWidget);
    expect(find.text('30g'), findsOneWidget);
    expect(find.text('Data'), findsOneWidget);
    expect(find.text('Valore (EUR)'), findsOneWidget);
    expect(find.byType(LineChart), findsOneWidget);
    expect(find.textContaining('100'), findsWidgets);

    await tester.tap(find.text('USD'));
    await tester.pump();
    await tester.pump();
    expect(provider.currency, DisplayCurrency.usd);
    expect(find.text('Valore (USD)'), findsOneWidget);
    expect(find.textContaining('120'), findsWidgets);
    expect(find.text('Bitcoin'), findsOneWidget);
    provider.dispose();
  });

  testWidgets('klines falliti non nascondono la lista', (tester) async {
    final provider = PortfolioProvider(
      api: FakeApi(
        () async {
          throw BinanceException(BinanceException.offlineMessage);
        },
        onHistory: (currency, range) async {
          throw BinanceException('Grafico non disponibile.');
        },
      ),
      storage: MemoryStorage(const [
        Holding(
          coinId: 'bitcoin',
          symbol: 'BTC',
          name: 'Bitcoin',
          quantity: 1,
          currentPriceEur: 10,
        ),
      ]),
      refreshDebounce: Duration.zero,
    );
    await tester.pumpWidget(
      ChangeNotifierProvider.value(
        value: provider,
        child: const MaterialApp(home: HomeScreen()),
      ),
    );
    await tester.pump();
    await tester.pump();
    await tester.pump();
    expect(find.text('Impossibile caricare il grafico.'), findsOneWidget);
    expect(find.byType(LineChart), findsNothing);
    await tester.scrollUntilVisible(find.text('Bitcoin'), 120);
    expect(find.text('Bitcoin'), findsOneWidget);
    provider.dispose();
  });

  testWidgets('indirizzo osservato resta visibile se la chain non risponde', (
    tester,
  ) async {
    final provider = PortfolioProvider(
      api: FakeApi(() async {
        throw BinanceException(BinanceException.offlineMessage);
      }),
      chains: FakeChains((chain, address) async {
        throw ChainBalanceException('down');
      }),
      storage: MemoryStorage(
        const [
          Holding(
            coinId: 'BTC',
            symbol: 'BTC',
            name: 'Bitcoin',
            quantity: 1,
            currentPriceEur: 10,
          ),
        ],
        DisplayCurrency.eur,
        [
          WatchedAddress(
            chain: ChainKind.ethereum,
            address: '0xd8da6bf26964af9d7eed9e03e53415d37aa96045',
            label: 'Vitalik',
            balances: const [
              WalletBalance(
                symbol: 'ETH',
                name: 'Ether',
                amount: 2,
                currentPriceEur: 5,
              ),
            ],
          ),
        ],
      ),
      refreshDebounce: Duration.zero,
    );
    await tester.pumpWidget(
      ChangeNotifierProvider.value(
        value: provider,
        child: const MaterialApp(home: HomeScreen()),
      ),
    );
    await tester.pump();
    for (var i = 0; i < 12; i++) {
      await tester.pump(const Duration(milliseconds: 10));
    }
    expect(provider.chainError, ChainKind.failureMessage(ChainKind.ethereum));
    expect(provider.holdings.single.name, 'Bitcoin');
    await tester.scrollUntilVisible(find.text('Vitalik'), 200);
    await tester.pump();
    expect(find.text('Vitalik'), findsOneWidget);
    expect(find.text('Ethereum'), findsWidgets);
    expect(find.text('Ether'), findsOneWidget);
    expect(find.text('Bitcoin'), findsOneWidget);
    expect(
      find.text(ChainKind.failureMessage(ChainKind.ethereum)),
      findsWidgets,
    );
    provider.dispose();
  });
}
