import 'dart:convert';

import 'package:crypto_portfolio/models/display_currency.dart';
import 'package:crypto_portfolio/providers/portfolio_provider.dart';
import 'package:crypto_portfolio/screens/home_screen.dart';
import 'package:crypto_portfolio/services/backup_io.dart';
import 'package:crypto_portfolio/services/storage_service.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'fakes.dart';

// Synthetic data exported by the backup encoder of version 1.3.0.
const previousBackup = r'''{
  "schemaVersion": 1,
  "exportedAt": "2026-12-05T11:00:00.000Z",
  "displayCurrency": "USD",
  "holdings": [
    {
      "coinId": "PEPE",
      "symbol": "PEPE",
      "name": "Pepe",
      "quantity": 1500000000.0,
      "imageUrl": null,
      "currentPriceEur": 0.000004123456,
      "currentPriceUsd": 0.0000045
    },
    {
      "coinId": "BTC",
      "symbol": "BTC",
      "name": "Bitcoin",
      "quantity": 2.0,
      "imageUrl": null,
      "currentPriceEur": null,
      "currentPriceUsd": null
    }
  ],
  "watchedAddresses": [
    {
      "chain": "ethereum",
      "address": "0xd8da6bf26964af9d7eed9e03e53415d37aa96045",
      "label": "Main",
      "balances": [
        {
          "symbol": "PEPE",
          "name": "Pepe",
          "amount": 1500000000.0,
          "currentPriceEur": 0.000004123456,
          "currentPriceUsd": null,
          "badge": null,
          "priceable": true
        }
      ],
      "error": null,
      "updatedAt": null
    }
  ],
  "trades": [
    {
      "id": "t1",
      "date": 1793534400000,
      "symbol": "PEPE",
      "side": "buy",
      "quantity": 1500000000.0,
      "price": 0.0000035,
      "currency": "EUR",
      "fee": 0.0,
      "note": null,
      "network": null,
      "usdPerEur": 1.08,
      "createdAt": 1
    }
  ]
}''';

class FixedBackupIo extends BackupIo {
  const FixedBackupIo();

  @override
  Future<String?> pickFile() async => previousBackup;
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  testWidgets(
    'imports a backup exported by the previous app into a new install',
    (tester) async {
      SharedPreferences.setMockInitialValues({});
      final expected = jsonDecode(previousBackup) as Map<String, dynamic>;
      // Simulate offline balance lookup: the cached balances must be retained.
      final chains = FakeChains((_, _) async => throw Exception('offline'));

      PortfolioProvider create() => PortfolioProvider(
        api: FakeApi(() async => throw Exception('offline')),
        storage: StorageService(),
        chains: chains,
        refreshDebounce: Duration.zero,
      );

      final provider = create();
      await provider.init();
      expect(provider.holdings, isEmpty);
      expect(provider.watched, isEmpty);
      expect(provider.trades, isEmpty);

      await tester.pumpWidget(
        ChangeNotifierProvider.value(
          value: provider,
          child: const MaterialApp(home: HomeScreen(backupIo: FixedBackupIo())),
        ),
      );
      await tester.pump();
      await tester.tap(find.byTooltip('Altro'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Ripristina backup'));
      await tester.pumpAndSettle();
      expect(find.text('Sostituire i dati attuali?'), findsOneWidget);
      await tester.tap(find.text('Ripristina'));
      await tester.pump();
      await tester.pump();
      expect(find.text('Backup ripristinato.'), findsOneWidget);

      final saved = StorageService();
      final holdings = await saved.loadHoldings();
      final watched = await saved.loadWatched();
      final trades = await saved.loadTrades();
      expect(holdings.map((h) => [h.symbol, h.quantity]).toList(), [
        ['PEPE', 1500000000.0],
        ['BTC', 2.0],
      ]);
      expect(watched, hasLength(1));
      expect(
        watched.single.address,
        expected['watchedAddresses'][0]['address'],
      );
      expect(watched.single.chain.name, 'ethereum');
      expect(watched.single.label, 'Main');
      expect(watched.single.balances.single.amount, 1500000000.0);
      expect(trades.map((t) => t.toJson()).toList(), expected['trades']);
      expect(await saved.loadCurrency(), DisplayCurrency.usd);

      final exported =
          jsonDecode(provider.exportBackupJson()) as Map<String, dynamic>;
      expect(exported.keys.toList(), expected.keys.toList());
      expect(exported['schemaVersion'], 1);
      expect(exported['trades'], expected['trades']);

      await tester.pumpWidget(const SizedBox.shrink());
      provider.dispose();

      final reopened = create();
      await reopened.init();
      expect(reopened.holdings.map((h) => h.symbol).toList(), ['PEPE', 'BTC']);
      expect(reopened.watched.single.label, 'Main');
      expect(reopened.trades.single.id, 't1');
      expect(reopened.currency, DisplayCurrency.usd);
      reopened.dispose();
    },
  );
}
