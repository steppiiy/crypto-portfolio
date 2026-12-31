import 'package:crypto_portfolio/models/chain_kind.dart';
import 'package:crypto_portfolio/models/display_currency.dart';
import 'package:crypto_portfolio/models/holding.dart';
import 'package:crypto_portfolio/models/wallet_balance.dart';
import 'package:crypto_portfolio/models/watched_address.dart';
import 'package:crypto_portfolio/providers/portfolio_provider.dart';
import 'package:crypto_portfolio/screens/home_screen.dart';
import 'package:crypto_portfolio/screens/price_simulation_screen.dart';
import 'package:crypto_portfolio/services/backup_io.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:provider/provider.dart';

import 'fakes.dart';

class _NoopBackupIo implements BackupIo {
  @override
  Future<bool> saveFile({required String fileName, required String contents}) async =>
      false;

  @override
  Future<String?> pickFile() async => null;
}

const _btc = Holding(
  coinId: 'BTC',
  symbol: 'BTC',
  name: 'Bitcoin',
  quantity: 0.002,
  currentPriceEur: 40000,
  currentPriceUsd: 45000,
);

void main() {
  testWidgets('il menu offre simulazione e conversione degli indirizzi', (
    tester,
  ) async {
    final storage = MemoryStorage(
      [_btc],
      DisplayCurrency.usd,
      [
        WatchedAddress(
          chain: ChainKind.bitcoin,
          address: '1A1zP1eP5QGefi2DMPTfTL5SLmv7DivfNa',
          label: 'Satoshi',
          balances: const [
            WalletBalance(symbol: 'BTC', name: 'Bitcoin', amount: 0.001),
          ],
        ),
      ],
    );
    final provider = PortfolioProvider(
      api: FakeApi(
        () async => {'BTC': 40000},
        onUsd: () async => {'BTC': 45000},
      ),
      storage: storage,
      chains: FakeChains(
        (chain, address) async => const [
          WalletBalance(symbol: 'BTC', name: 'Bitcoin', amount: 0.001),
        ],
      ),
      refreshDebounce: Duration.zero,
    );
    await tester.pumpWidget(
      ChangeNotifierProvider.value(
        value: provider,
        child: MaterialApp(home: HomeScreen(backupIo: _NoopBackupIo())),
      ),
    );
    await tester.pump();
    await tester.pump();

    await tester.tap(find.byTooltip('Altro'));
    await tester.pumpAndSettle();
    expect(find.text('Simulazione prezzo'), findsOneWidget);
    expect(find.text('Converti tutti gli indirizzi in manuale'), findsOneWidget);
    expect(find.text('Esporta backup'), findsOneWidget);
    provider.dispose();
  });

  testWidgets('simulazione di 0,002 BTC a 200 000 USD vale 400 USD', (
    tester,
  ) async {
    final storage = MemoryStorage([_btc], DisplayCurrency.usd);
    final provider = PortfolioProvider(
      api: FakeApi(
        () async => {'BTC': 40000},
        onUsd: () async => {'BTC': 45000},
      ),
      storage: storage,
      refreshDebounce: Duration.zero,
    );
    await provider.init();
    await tester.pumpWidget(
      ChangeNotifierProvider.value(
        value: provider,
        child: const MaterialApp(home: PriceSimulationScreen()),
      ),
    );
    await tester.pump();
    await tester.pump();

    expect(find.text('Quantità detenuta'), findsOneWidget);
    expect(find.textContaining('0,002'), findsWidgets);
    expect(find.text('45.000,00 USD'), findsOneWidget);

    await tester.enterText(find.byType(TextField), '200000');
    await tester.pump();
    expect(find.text('400,00 USD'), findsAtLeastNWidgets(1));
    expect(find.text('90,00 USD'), findsOneWidget);
    expect(
      find.text('× 4,4444', skipOffstage: false),
      findsOneWidget,
    );
        provider.dispose();
  });
}
