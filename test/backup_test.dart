import 'package:crypto_portfolio/models/chain_kind.dart';
import 'package:crypto_portfolio/models/display_currency.dart';
import 'package:crypto_portfolio/models/holding.dart';
import 'package:crypto_portfolio/models/trade.dart';
import 'package:crypto_portfolio/models/wallet_balance.dart';
import 'package:crypto_portfolio/models/watched_address.dart';
import 'package:crypto_portfolio/providers/portfolio_provider.dart';
import 'package:crypto_portfolio/services/backup_service.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:provider/provider.dart';

import 'package:crypto_portfolio/screens/home_screen.dart';
import 'package:crypto_portfolio/services/backup_io.dart';

import 'fakes.dart';

class FakeBackupIo implements BackupIo {
  String? savedName;
  String? savedContents;
  String? pickContents;
  bool saveCancelled = false;
  bool pickCancelled = false;

  @override
  Future<bool> saveFile({
    required String fileName,
    required String contents,
  }) async {
    if (saveCancelled) return false;
    savedName = fileName;
    savedContents = contents;
    return true;
  }

  @override
  Future<String?> pickFile() async {
    if (pickCancelled) return null;
    return pickContents;
  }
}

void main() {
  final holding = Holding(
    coinId: 'PEPE',
    symbol: 'PEPE',
    name: 'Pepe',
    quantity: 1500000000,
    currentPriceEur: 0.000004123456,
    currentPriceUsd: 0.0000045,
  );
  final address = WatchedAddress(
    chain: ChainKind.ethereum,
    address: '0xd8da6bf26964af9d7eed9e03e53415d37aa96045',
    label: 'Main',
    balances: const [
      WalletBalance(
        symbol: 'PEPE',
        name: 'Pepe',
        amount: 1500000000,
        currentPriceEur: 0.000004123456,
      ),
    ],
  );
  final trade = Trade(
    id: 't1',
    date: DateTime.utc(2026, 11, 1, 12),
    symbol: 'PEPE',
    side: TradeSide.buy,
    quantity: 1500000000,
    price: 0.0000035,
    currency: DisplayCurrency.eur,
    usdPerEur: 1.08,
    createdAt: 1,
  );

  test('encode e decode conservano holdings, indirizzi, trade e tassi', () {
    final backup = PortfolioBackup.create(
      displayCurrency: DisplayCurrency.usd,
      holdings: [holding],
      watchedAddresses: [address],
      trades: [trade],
      now: DateTime.utc(2026, 12, 5, 11, 0),
    );
    final json = backup.encode();
    expect(json, contains('"schemaVersion": 1'));
    expect(json, contains('"exportedAt": "2026-12-05T11:00:00.000Z"'));
    expect(json, contains('"displayCurrency": "USD"'));
    final back = PortfolioBackup.decode(json);
    expect(back.schemaVersion, 1);
    expect(back.displayCurrency, DisplayCurrency.usd);
    expect(back.holdings.single.quantity, 1500000000);
    expect(back.holdings.single.currentPriceEur, 0.000004123456);
    expect(back.watchedAddresses.single.chain, ChainKind.ethereum);
    expect(back.watchedAddresses.single.label, 'Main');
    expect(back.trades.single.price, 0.0000035);
    expect(back.trades.single.usdPerEur, 1.08);
  });

  test('fileName usa la data locale', () {
    expect(
      PortfolioBackup.fileName(DateTime(2026, 12, 5)),
      'crypto_portfolio_backup_2026-12-05.json',
    );
  });

  test('decode rifiuta JSON senza schema o versione sbagliata', () {
    expect(
      () => PortfolioBackup.decode('[]'),
      throwsA(isA<FormatException>()),
    );
    expect(
      () => PortfolioBackup.decode('{"schemaVersion":2,"exportedAt":"2026-12-05T00:00:00Z"}'),
      throwsA(isA<FormatException>()),
    );
    expect(
      () => PortfolioBackup.decode('{"exportedAt":"2026-12-05T00:00:00Z"}'),
      throwsA(isA<FormatException>()),
    );
  });

  test('provider esporta e ripristina sostituendo i dati', () async {
    final storage = MemoryStorage(const [
      Holding(coinId: 'BTC', symbol: 'BTC', name: 'Bitcoin', quantity: 1),
    ]);
    final provider = PortfolioProvider(
      api: FakeApi(() async => {'PEPE': 0.0000041, 'USDT': 0.9}),
      storage: storage,
      refreshDebounce: Duration.zero,
    );
    await provider.init();
    expect(provider.holdings.single.symbol, 'BTC');

    final snapshot = PortfolioBackup.create(
      displayCurrency: DisplayCurrency.usd,
      holdings: [holding],
      watchedAddresses: [address],
      trades: [trade],
      now: DateTime.utc(2026, 12, 5),
    );
    await provider.restoreBackup(snapshot);
    expect(provider.currency, DisplayCurrency.usd);
    expect(provider.holdings.single.symbol, 'PEPE');
    expect(provider.holdings.single.quantity, 1500000000);
    expect(provider.watched.single.label, 'Main');
    expect(provider.trades.single.usdPerEur, 1.08);
    expect(storage.saved.single.symbol, 'PEPE');
    expect(storage.watched, hasLength(1));
    expect(storage.trades, hasLength(1));
    expect(storage.currency, DisplayCurrency.usd);

    final exported = PortfolioBackup.decode(provider.exportBackupJson());
    expect(exported.holdings.single.symbol, 'PEPE');
    expect(exported.trades.single.id, 't1');
    provider.dispose();
  });

  testWidgets('menu home esporta e chiede conferma prima del ripristino', (
    tester,
  ) async {
    final io = FakeBackupIo();
    final storage = MemoryStorage([holding]);
    storage.trades = [trade];
    final provider = PortfolioProvider(
      api: FakeApi(() async => {'PEPE': 0.0000041, 'BTC': 80000.0, 'USDT': 0.9}),
      storage: storage,
      refreshDebounce: Duration.zero,
    );
    await tester.pumpWidget(
      ChangeNotifierProvider.value(
        value: provider,
        child: MaterialApp(home: HomeScreen(backupIo: io)),
      ),
    );
    await tester.pump();
    await tester.pump();

    await tester.tap(find.byTooltip('Altro'));
    await tester.pumpAndSettle();
    expect(find.text('Esporta backup'), findsOneWidget);
    expect(find.text('Ripristina backup'), findsOneWidget);

    await tester.tap(find.text('Esporta backup'));
    await tester.pumpAndSettle();
    expect(io.savedName, startsWith('crypto_portfolio_backup_'));
    expect(io.savedName, endsWith('.json'));
    expect(io.savedContents, contains('"schemaVersion": 1'));
    expect(io.savedContents, contains('"PEPE"'));
    expect(find.text('Backup salvato.'), findsOneWidget);

    io.pickContents = PortfolioBackup.create(
      displayCurrency: DisplayCurrency.eur,
      holdings: const [
        Holding(coinId: 'BTC', symbol: 'BTC', name: 'Bitcoin', quantity: 2),
      ],
      watchedAddresses: const [],
      trades: const [],
      now: DateTime.utc(2026, 12, 1),
    ).encode();

    await tester.tap(find.byTooltip('Altro'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Ripristina backup'));
    await tester.pumpAndSettle();
    expect(find.text('Sostituire i dati attuali?'), findsOneWidget);
    await tester.tap(find.text('Annulla'));
    await tester.pumpAndSettle();
    expect(provider.holdings.single.symbol, 'PEPE');

    await tester.tap(find.byTooltip('Altro'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Ripristina backup'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Ripristina'));
    await tester.pump();
    await tester.pump();
    expect(provider.holdings.single.symbol, 'BTC');
    expect(provider.holdings.single.quantity, 2);
    expect(provider.trades, isEmpty);
    provider.dispose();
  });

  testWidgets('file di backup non valido non chiede conferma', (tester) async {
    final io = FakeBackupIo()..pickContents = '{"hello":1}';
    final provider = PortfolioProvider(
      api: FakeApi(null),
      storage: MemoryStorage(),
      refreshDebounce: Duration.zero,
    );
    await tester.pumpWidget(
      ChangeNotifierProvider.value(
        value: provider,
        child: MaterialApp(home: HomeScreen(backupIo: io)),
      ),
    );
    await tester.pump();
    await tester.tap(find.byTooltip('Altro'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Ripristina backup'));
    await tester.pumpAndSettle();
    expect(find.text('Sostituire i dati attuali?'), findsNothing);
    expect(find.text('Versione del backup non supportata.'), findsOneWidget);
    provider.dispose();
  });
}
