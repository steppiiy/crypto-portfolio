import 'package:crypto_portfolio/models/chain_kind.dart';
import 'package:crypto_portfolio/models/chart_range.dart';
import 'package:crypto_portfolio/models/display_currency.dart';
import 'package:crypto_portfolio/models/holding.dart';
import 'package:crypto_portfolio/models/portfolio_point.dart';
import 'package:crypto_portfolio/models/wallet_balance.dart';
import 'package:crypto_portfolio/models/watched_address.dart';
import 'package:crypto_portfolio/providers/portfolio_provider.dart';
import 'package:crypto_portfolio/screens/edit_holding_screen.dart';
import 'package:crypto_portfolio/screens/holding_detail_screen.dart';
import 'package:crypto_portfolio/screens/home_screen.dart';
import 'package:crypto_portfolio/services/binance_service.dart';
import 'package:fl_chart/fl_chart.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:provider/provider.dart';

import 'fakes.dart';

typedef Req = ({String symbol, double quantity});

class RecordingHistoryApi extends BinanceService {
  RecordingHistoryApi() : super(client: _NoNet());

  final List<({List<Req> holdings, DisplayCurrency currency, ChartRange range})>
  requests = [];

  @override
  Future<Map<String, AssetQuotes>> fetchQuotes(List<String> assets) async => {
    'BTC': const AssetQuotes(eur: 40000, usd: 44000),
    'PEPE': const AssetQuotes(eur: 0.000004123, usd: 0.0000045),
    'ETH': const AssetQuotes(eur: 2000, usd: 2200),
  };

  @override
  Future<List<PortfolioPoint>> fetchPortfolioHistory({
    required List<Req> holdings,
    required DisplayCurrency currency,
    required ChartRange range,
  }) async {
    requests.add((
      holdings: List<Req>.from(holdings),
      currency: currency,
      range: range,
    ));
    // MYSTERY has no Binance history.
    if (holdings.every((h) => h.symbol == 'MYSTERY')) return const [];
    final qty = holdings.fold<double>(0, (s, h) => s + h.quantity);
    final n = range.limit;
    return [
      for (var i = 0; i < n; i++)
        PortfolioPoint(
          time: DateTime.utc(2026, 1, 1).add(Duration(days: i)),
          value: qty * (100 + i),
        ),
    ];
  }
}

class _NoNet extends http.BaseClient {
  @override
  Future<http.StreamedResponse> send(http.BaseRequest request) {
    throw StateError('network disabled in tests');
  }
}

const btc = Holding(
  coinId: 'BTC',
  symbol: 'BTC',
  name: 'Bitcoin',
  quantity: 0.002,
  currentPriceEur: 40000,
  currentPriceUsd: 44000,
);
const pepe = Holding(
  coinId: 'PEPE',
  symbol: 'PEPE',
  name: 'Pepe',
  quantity: 2000000000,
  currentPriceEur: 0.000004123,
  currentPriceUsd: 0.0000045,
);
const mystery = Holding(
  coinId: 'MYSTERY',
  symbol: 'MYSTERY',
  name: 'Mystery',
  quantity: 5000,
);

Future<void> settle(WidgetTester tester) async {
  for (var i = 0; i < 8; i++) {
    await tester.pump(const Duration(milliseconds: 50));
  }
}

Future<void> pumpHome(
  WidgetTester tester,
  PortfolioProvider provider, {
  Size size = const Size(360, 800),
}) async {
  tester.view.physicalSize = size;
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  await tester.pumpWidget(
    ChangeNotifierProvider.value(
      value: provider,
      child: const MaterialApp(home: HomeScreen()),
    ),
  );
  await settle(tester);
}

void main() {
  testWidgets('all six ranges fit on a 360 dp phone and load 1A', (
    tester,
  ) async {
    final api = RecordingHistoryApi();
    final provider = PortfolioProvider(
      api: api,
      storage: MemoryStorage(const [btc, pepe, mystery]),
      refreshDebounce: Duration.zero,
    );
    await pumpHome(tester, provider);
    for (final label in ['24h', '7g', '30g', '3M', '6M', '1A']) {
      expect(find.text(label), findsOneWidget);
      final rect = tester.getRect(find.text(label));
      expect(rect.left, greaterThanOrEqualTo(0));
      expect(rect.right, lessThanOrEqualTo(360));
    }
    expect(tester.takeException(), isNull);

    await tester.tap(find.text('1A'));
    await settle(tester);
    expect(api.requests.last.range, ChartRange.y1);
    expect(find.byType(LineChart), findsOneWidget);
    expect(find.text('Data'), findsOneWidget);

    await tester.tap(find.text('3M'));
    await settle(tester);
    expect(api.requests.last.range, ChartRange.m3);
    await tester.tap(find.text('6M'));
    await settle(tester);
    expect(api.requests.last.range, ChartRange.m6);
    expect(tester.takeException(), isNull);
    provider.dispose();
  });

  testWidgets('tapping a manual holding opens its own chart', (tester) async {
    final api = RecordingHistoryApi();
    final provider = PortfolioProvider(
      api: api,
      storage: MemoryStorage(const [btc, pepe, mystery]),
      refreshDebounce: Duration.zero,
    );
    await pumpHome(tester, provider);
    await tester.scrollUntilVisible(find.text('Pepe'), 200);
    await tester.tap(find.text('Pepe'));
    await settle(tester);

    expect(find.byType(HoldingDetailScreen), findsOneWidget);
    expect(find.text('Andamento di PEPE'), findsOneWidget);
    expect(find.text('PEPE · inserito a mano'), findsOneWidget);
    // Memecoin unit price keeps significant digits.
    expect(find.text('0,000004123 €'), findsOneWidget);
    expect(find.textContaining('2.000.000.000 PEPE'), findsOneWidget);
    // 2e9 × 0,000004123 = 8.246 €.
    expect(find.text('8.246,00 €'), findsOneWidget);
    final last = api.requests.last;
    expect(last.holdings, [(symbol: 'PEPE', quantity: 2000000000.0)]);
    expect(find.byType(LineChart), findsOneWidget);

    // Delete icon stays on the list row; edit/delete are on the detail.
    expect(find.byTooltip('Modifica quantità'), findsOneWidget);
    expect(find.byTooltip('Elimina'), findsOneWidget);

    // Edit quantity from the detail: detail and chart update live.
    await tester.tap(find.byTooltip('Modifica quantità'));
    await settle(tester);
    expect(find.byType(EditHoldingScreen), findsOneWidget);
    await tester.enterText(find.byType(TextField), '1000000000');
    await tester.tap(find.text('Salva modifiche'));
    await settle(tester);
    expect(find.byType(HoldingDetailScreen), findsOneWidget);
    expect(find.textContaining('1.000.000.000 PEPE'), findsOneWidget);
    expect(find.text('4.123,00 €'), findsOneWidget);
    expect(
      api.requests.any(
        (r) =>
            r.holdings.length == 1 &&
            r.holdings.single == (symbol: 'PEPE', quantity: 1000000000.0),
      ),
      isTrue,
    );

    // Switch to USD from the detail.
    await tester.tap(find.text('USD'));
    await settle(tester);
    expect(provider.currency, DisplayCurrency.usd);
    expect(api.requests.last.currency, DisplayCurrency.usd);
    expect(find.text('Valore (USD)'), findsOneWidget);
    provider.dispose();
  });

  testWidgets('delete from the detail removes the manual holding', (
    tester,
  ) async {
    final provider = PortfolioProvider(
      api: RecordingHistoryApi(),
      storage: MemoryStorage(const [btc, pepe]),
      refreshDebounce: Duration.zero,
    );
    await pumpHome(tester, provider);
    await tester.scrollUntilVisible(find.text('Bitcoin'), 200);
    await tester.tap(find.text('Bitcoin'));
    await settle(tester);
    expect(find.text('Andamento di BTC'), findsOneWidget);
    await tester.tap(find.byTooltip('Elimina'));
    await settle(tester);
    await tester.tap(find.widgetWithText(FilledButton, 'Elimina'));
    await settle(tester);
    expect(provider.holdings.map((h) => h.symbol), ['PEPE']);
    expect(find.byType(HoldingDetailScreen), findsNothing);
    expect(find.text('Bitcoin'), findsNothing);
    provider.dispose();
  });

  testWidgets('coin without Binance history shows the message and info', (
    tester,
  ) async {
    final provider = PortfolioProvider(
      api: RecordingHistoryApi(),
      storage: MemoryStorage(const [btc, mystery]),
      refreshDebounce: Duration.zero,
    );
    await pumpHome(tester, provider);
    await tester.scrollUntilVisible(find.text('Mystery'), 200);
    await tester.tap(find.text('Mystery'));
    await settle(tester);
    expect(find.text('Andamento di MYSTERY'), findsOneWidget);
    expect(
      find.text('Dati storici insufficienti per il grafico.'),
      findsOneWidget,
    );
    expect(find.textContaining('5.000 MYSTERY'), findsOneWidget);
    expect(find.text('non disponibile'), findsOneWidget);
    expect(find.byType(LineChart), findsNothing);
    provider.dispose();
  });

  testWidgets('tapping a watched-address balance opens its chart', (
    tester,
  ) async {
    final api = RecordingHistoryApi();
    final provider = PortfolioProvider(
      api: api,
      chains: FakeChains(
        (chain, address) async => const [
          WalletBalance(
            symbol: 'ETH',
            name: 'Ether',
            amount: 1.5,
          ),
        ],
      ),
      storage: MemoryStorage(const [btc], DisplayCurrency.eur, [
        WatchedAddress(
          chain: ChainKind.arbitrum,
          address: '0xd8da6bf26964af9d7eed9e03e53415d37aa96045',
          label: 'Arb',
          balances: const [
            WalletBalance(
              symbol: 'ETH',
              name: 'Ether',
              amount: 1.5,
              currentPriceEur: 2000,
            ),
          ],
        ),
      ]),
      refreshDebounce: Duration.zero,
    );
    await pumpHome(tester, provider, size: const Size(360, 1400));
    await tester.scrollUntilVisible(find.text('Ether'), 200);
    await tester.tap(find.text('Ether'));
    await settle(tester);
    expect(find.byType(HoldingDetailScreen), findsOneWidget);
    expect(find.text('Andamento di ETH'), findsOneWidget);
    expect(find.text('ETH · indirizzo Arb'), findsOneWidget);
    expect(find.textContaining('1,5 ETH'), findsOneWidget);
    expect(api.requests.last.holdings, [(symbol: 'ETH', quantity: 1.5)]);
    // Watched balances are read-only here.
    expect(find.byTooltip('Modifica quantità'), findsNothing);
    expect(find.text('Elimina'), findsNothing);
    provider.dispose();
  });
}
