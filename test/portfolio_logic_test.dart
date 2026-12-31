import 'package:crypto_portfolio/models/chain_kind.dart';
import 'package:crypto_portfolio/models/display_currency.dart';
import 'package:crypto_portfolio/models/holding.dart';
import 'package:crypto_portfolio/models/wallet_balance.dart';
import 'package:crypto_portfolio/models/watched_address.dart';
import 'package:crypto_portfolio/providers/portfolio_provider.dart';
import 'package:crypto_portfolio/services/asset_catalog.dart';
import 'package:crypto_portfolio/services/binance_service.dart';
import 'package:crypto_portfolio/services/chain_balance_service.dart';
import 'package:crypto_portfolio/services/storage_service.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'fakes.dart';

void main() {
  test('holding json keeps the last price', () {
    const holding = Holding(
      coinId: 'bitcoin',
      symbol: 'BTC',
      name: 'Bitcoin',
      quantity: 0.5,
      currentPriceEur: 123.45,
    );
    final again = Holding.fromJson(holding.toJson());
    expect(again.currentPriceEur, 123.45);
    expect(again.quantity, 0.5);
  });

  test('storage roundtrip keeps cached price', () async {
    SharedPreferences.setMockInitialValues({});
    final storage = StorageService();
    await storage.saveHoldings(const [
      Holding(
        coinId: 'ethereum',
        symbol: 'ETH',
        name: 'Ethereum',
        quantity: 2,
        currentPriceEur: 3000,
      ),
    ]);
    final loaded = await storage.loadHoldings();
    expect(loaded.single.currentPriceEur, 3000);
    expect(loaded.single.name, 'Ethereum');
  });

  test('bitcoin and ethereum names resolve to binance assets', () {
    expect(
      AssetCatalog.resolveBaseAsset(coinId: 'bitcoin', symbol: 'BITCOIN'),
      'BTC',
    );
    expect(
      AssetCatalog.resolveBaseAsset(coinId: 'bitcoin', symbol: 'BTC'),
      'BTC',
    );
    expect(
      AssetCatalog.resolveBaseAsset(coinId: 'ethereum', symbol: 'ETH'),
      'ETH',
    );
    expect(
      AssetCatalog.resolveBaseAsset(coinId: 'matic-network', symbol: 'MATIC'),
      'POL',
    );
    expect(AssetCatalog.resolveBaseAsset(coinId: 'sol', symbol: 'SOL'), 'SOL');
    expect(
      AssetCatalog.resolveBaseAsset(
        coinId: 'some-obscure-token',
        symbol: 'XYZ',
      ),
      'XYZ',
    );
    expect(AssetCatalog.resolveBaseAsset(coinId: '!!!', symbol: '!!!'), '');
  });

  test('legacy gecko ids merge onto one binance asset', () {
    final merged = AssetCatalog.migrateHoldings(const [
      Holding(
        coinId: 'bitcoin',
        symbol: 'BITCOIN',
        name: 'bitcoin',
        quantity: 1,
        currentPriceEur: 8,
      ),
      Holding(coinId: 'BTC', symbol: 'BTC', name: 'Bitcoin', quantity: 0.5),
    ]);
    expect(merged, hasLength(1));
    expect(merged.single.coinId, 'BTC');
    expect(merged.single.symbol, 'BTC');
    expect(merged.single.name, 'Bitcoin');
    expect(merged.single.quantity, 1.5);
    expect(merged.single.currentPriceEur, 8);
  });

  test('direct EUR pair wins over USDT conversion', () {
    final prices = BinanceService.eurPrices(
      {
        'BTCEUR': 100,
        'BTCUSDT': 999,
        'ETHEUR': 20,
        'EURUSDT': 2,
        'SOLUSDT': 10,
        'DOGEUSDT': 1,
      },
      ['BTC', 'ETH', 'SOL', 'USDT', 'DOGE', 'MISSING'],
    );
    expect(prices['BTC'], 100);
    expect(prices['ETH'], 20);
    expect(prices['SOL'], 5);
    expect(prices['DOGE'], 0.5);
    expect(prices['USDT'], 0.5);
    expect(prices.containsKey('MISSING'), isFalse);
  });

  test('usdt quote without EURUSDT has no invented price', () {
    final prices = BinanceService.eurPrices({'SOLUSDT': 10}, ['SOL', 'USDT']);
    expect(prices, isEmpty);
  });

  test('successful refresh caches a live EUR price', () async {
    final storage = MemoryStorage(const [
      Holding(coinId: 'bitcoin', symbol: 'BTC', name: 'Bitcoin', quantity: 2),
    ]);
    final api = FakeApi(() async => {'BTC': 10});
    final provider = PortfolioProvider(
      api: api,
      storage: storage,
      refreshDebounce: Duration.zero,
    );
    await provider.init();
    expect(api.lastAssets, ['BTC']);
    expect(provider.holdings.single.currentPriceEur, 10);
    expect(provider.totalValueEur, 20);
    expect(storage.saved.single.currentPriceEur, 10);
    expect(provider.error, isNull);
    provider.dispose();
  });

  test('gecko id is migrated then priced as BTC', () async {
    final storage = MemoryStorage(const [
      Holding(
        coinId: 'bitcoin',
        symbol: 'BITCOIN',
        name: 'bitcoin',
        quantity: 2,
      ),
      Holding(coinId: 'ethereum', symbol: 'ETH', name: 'Ethereum', quantity: 1),
    ]);
    final api = FakeApi(() async => {'BTC': 10, 'ETH': 4});
    final provider = PortfolioProvider(
      api: api,
      storage: storage,
      refreshDebounce: Duration.zero,
    );
    await provider.init();
    expect(provider.holdings.map((h) => h.symbol).toList(), ['BTC', 'ETH']);
    expect(provider.holdings.first.coinId, 'BTC');
    expect(provider.holdings.first.name, 'Bitcoin');
    expect(provider.holdings.first.currentPriceEur, 10);
    expect(provider.holdings[1].currentPriceEur, 4);
    expect(provider.totalValueEur, 24);
    expect(storage.saved.first.coinId, 'BTC');
    expect(api.lastAssets, ['BTC', 'ETH']);
    provider.dispose();
  });

  test('binance failure keeps holdings and cached price', () async {
    var calls = 0;
    final storage = MemoryStorage(const [
      Holding(
        coinId: 'bitcoin',
        symbol: 'BTC',
        name: 'Bitcoin',
        quantity: 1.5,
        currentPriceEur: 42,
      ),
    ]);
    final api = FakeApi(() async {
      calls++;
      throw BinanceException(
        BinanceException.rateLimitedMessage,
        statusCode: 429,
      );
    });
    final provider = PortfolioProvider(
      api: api,
      storage: storage,
      refreshDebounce: Duration.zero,
    );
    await provider.init();
    expect(provider.ready, isTrue);
    expect(provider.holdings, hasLength(1));
    expect(provider.holdings.single.name, 'Bitcoin');
    expect(provider.holdings.single.quantity, 1.5);
    expect(provider.holdings.single.currentPriceEur, 42);
    expect(provider.totalValueEur, 63);
    expect(provider.error, BinanceException.rateLimitedMessage);
    expect(calls, 1);

    await provider.refreshPrices(userInitiated: true);
    expect(calls, 2);
    expect(provider.holdings.single.currentPriceEur, 42);
    provider.dispose();
  });

  test('network error still exposes holdings without a price', () async {
    final storage = MemoryStorage(const [
      Holding(coinId: 'solana', symbol: 'SOL', name: 'Solana', quantity: 3),
    ]);
    final api = FakeApi(() async => throw Exception('socket'));
    final provider = PortfolioProvider(
      api: api,
      storage: storage,
      refreshDebounce: Duration.zero,
    );
    await provider.init();
    expect(provider.holdings.single.name, 'Solana');
    expect(provider.holdings.single.symbol, 'SOL');
    expect(provider.holdings.single.hasPrice, isFalse);
    expect(provider.totalValueEur, isNull);
    expect(provider.error, BinanceException.offlineMessage);
    provider.dispose();
  });

  test('empty portfolio does not call the price API', () async {
    final api = FakeApi(() async => {'BTC': 1});
    final provider = PortfolioProvider(
      api: api,
      storage: MemoryStorage(),
      refreshDebounce: Duration.zero,
    );
    await provider.init();
    expect(provider.holdings, isEmpty);
    expect(provider.ready, isTrue);
    expect(api.priceCalls, 0);
    expect(provider.totalValueEur, 0);
    provider.dispose();
  });

  test('debounce skips a second automatic refresh', () async {
    final api = FakeApi(() async => {'BTC': 5});
    final provider = PortfolioProvider(
      api: api,
      storage: MemoryStorage(const [
        Holding(coinId: 'bitcoin', symbol: 'BTC', name: 'Bitcoin', quantity: 1),
      ]),
      refreshDebounce: const Duration(minutes: 5),
    );
    await provider.init();
    expect(api.priceCalls, 1);
    await provider.refreshPrices();
    expect(api.priceCalls, 1);
    provider.dispose();
  });

  test('display currency is persisted and switches the total', () async {
    SharedPreferences.setMockInitialValues({});
    final storage = StorageService();
    expect(await storage.loadCurrency(), DisplayCurrency.eur);
    await storage.saveCurrency(DisplayCurrency.usd);
    expect(await storage.loadCurrency(), DisplayCurrency.usd);

    final memory = MemoryStorage(const [
      Holding(coinId: 'bitcoin', symbol: 'BTC', name: 'Bitcoin', quantity: 2),
    ], DisplayCurrency.eur);
    final api = FakeApi(() async => {'BTC': 10}, onUsd: () async => {'BTC': 4});
    final provider = PortfolioProvider(
      api: api,
      storage: memory,
      refreshDebounce: Duration.zero,
    );
    await provider.init();
    expect(provider.currency, DisplayCurrency.eur);
    expect(provider.totalValueEur, 20);
    expect(provider.totalValueUsd, 8);
    expect(provider.totalValue, 20);
    expect(provider.holdings.single.currentPriceUsd, 4);
    expect(api.priceCalls, 1);

    await provider.setCurrency(DisplayCurrency.usd);
    expect(provider.currency, DisplayCurrency.usd);
    expect(provider.totalValue, 8);
    expect(memory.currency, DisplayCurrency.usd);
    expect(api.priceCalls, 1);
    provider.dispose();
  });

  test('holding json keeps the usd price', () {
    const holding = Holding(
      coinId: 'BTC',
      symbol: 'BTC',
      name: 'Bitcoin',
      quantity: 1,
      currentPriceEur: 10,
      currentPriceUsd: 12,
    );
    final again = Holding.fromJson(holding.toJson());
    expect(again.currentPriceUsd, 12);
    expect(again.priceFor(DisplayCurrency.usd), 12);
    expect(again.valueFor(DisplayCurrency.usd), 12);
  });

  test('watched address roundtrip keeps cached balances', () async {
    SharedPreferences.setMockInitialValues({});
    final storage = StorageService();
    await storage.saveWatched([
      WatchedAddress(
        chain: ChainKind.ethereum,
        address: '0xd8da6bf26964af9d7eed9e03e53415d37aa96045',
        label: 'Vitalik',
        balances: const [
          WalletBalance(
            symbol: 'ETH',
            name: 'Ether',
            amount: 1.5,
            currentPriceEur: 2000,
            currentPriceUsd: 2200,
          ),
        ],
      ),
    ]);
    final loaded = await storage.loadWatched();
    expect(loaded.single.chain, ChainKind.ethereum);
    expect(loaded.single.label, 'Vitalik');
    expect(loaded.single.balances.single.amount, 1.5);
    expect(loaded.single.balances.single.currentPriceEur, 2000);
    final holdings = await storage.loadHoldings();
    expect(holdings, isEmpty);
  });

  test('stablecoin without a direct pair is one dollar', () {
    final quote = PortfolioProvider.quoteFor('USDC', const {
      'USDT': AssetQuotes(eur: 0.9, usd: 1),
    });
    expect(quote.usd, 1);
    expect(quote.eur, 0.9);
    expect(PortfolioProvider.quoteFor('BTC', const {}).eur, isNull);
  });

  test('failed chain RPC keeps cached balance and manual holding', () async {
    const eth = '0xd8da6bf26964af9d7eed9e03e53415d37aa96045';
    final storage = MemoryStorage(
      const [
        Holding(
          coinId: 'BTC',
          symbol: 'BTC',
          name: 'Bitcoin',
          quantity: 1,
          currentPriceEur: 10,
          currentPriceUsd: 12,
        ),
      ],
      DisplayCurrency.eur,
      [
        WatchedAddress(
          chain: ChainKind.ethereum,
          address: eth,
          balances: const [
            WalletBalance(
              symbol: 'ETH',
              name: 'Ether',
              amount: 2,
              currentPriceEur: 5,
              currentPriceUsd: 6,
            ),
          ],
        ),
      ],
    );
    final chains = FakeChains((chain, address) async {
      throw ChainBalanceException('down');
    });
    final api = FakeApi(
      () async => {'BTC': 10, 'ETH': 5},
      onUsd: () async => {'BTC': 12, 'ETH': 6},
    );
    final provider = PortfolioProvider(
      api: api,
      storage: storage,
      chains: chains,
      refreshDebounce: Duration.zero,
    );
    await provider.init();
    expect(chains.calls, 1);
    expect(provider.holdings.single.symbol, 'BTC');
    expect(provider.holdings.single.quantity, 1);
    expect(provider.watched.single.balances.single.amount, 2);
    expect(
      provider.watched.single.error,
      ChainKind.failureMessage(ChainKind.ethereum),
    );
    expect(provider.totalValueEur, 20);
    expect(provider.chainError, isNotNull);

    await provider.removeWatchedAddress(provider.watched.single.id);
    expect(provider.watched, isEmpty);
    expect(provider.holdings.single.symbol, 'BTC');
    expect(storage.watched, isEmpty);
    expect(storage.saved.single.symbol, 'BTC');
    provider.dispose();
  });

  test('wallet USDC is valued at one USD and converted with EURUSDT', () async {
    final storage = MemoryStorage(const [], DisplayCurrency.eur, [
      WatchedAddress(
        chain: ChainKind.arbitrum,
        address: '0xd8da6bf26964af9d7eed9e03e53415d37aa96045',
        balances: const [
          WalletBalance(symbol: 'USDC', name: 'USDC su Arbitrum', amount: 4),
        ],
      ),
    ]);
    final chains = FakeChains((chain, address) async {
      return const [
        WalletBalance(symbol: 'USDC', name: 'USDC su Arbitrum', amount: 4),
        WalletBalance(symbol: 'ETH', name: 'ETH su Arbitrum', amount: 0),
      ];
    });
    final api = FakeApi(() async => {'USDT': 0.8});
    final provider = PortfolioProvider(
      api: api,
      storage: storage,
      chains: chains,
      refreshDebounce: Duration.zero,
    );
    await provider.init();
    final usdc = provider.watched.single.balances.firstWhere(
      (b) => b.symbol == 'USDC',
    );
    expect(usdc.currentPriceUsd, 1);
    expect(usdc.currentPriceEur, 0.8);
    expect(provider.totalValueEur, closeTo(3.2, 0.0001));
    expect(provider.totalValueUsd, 4);
    expect(api.lastAssets, contains('USDT'));
    expect(provider.watched.single.error, isNull);
    expect(provider.holdings, isEmpty);
    provider.dispose();
  });

  test('duplicate address is rejected and does not touch holdings', () async {
    final storage = MemoryStorage(const [
      Holding(coinId: 'BTC', symbol: 'BTC', name: 'Bitcoin', quantity: 1),
    ]);
    final chains = FakeChains((chain, address) async => const []);
    final provider = PortfolioProvider(
      api: FakeApi(() async => {'BTC': 2}),
      storage: storage,
      chains: chains,
      refreshDebounce: Duration.zero,
    );
    await provider.init();
    final first = await provider.addWatchedAddress(
      chain: ChainKind.bitcoin,
      address: '1A1zP1eP5QGefi2DMPTfTL5SLmv7DivfNa',
      label: 'Satoshi',
    );
    expect(first, isNull);
    expect(provider.watched.single.label, 'Satoshi');
    final second = await provider.addWatchedAddress(
      chain: ChainKind.bitcoin,
      address: '1A1zP1eP5QGefi2DMPTfTL5SLmv7DivfNa',
    );
    expect(second, 'Questo indirizzo è già osservato');
    expect(provider.watched, hasLength(1));
    expect(provider.holdings.single.quantity, 1);
    final bad = await provider.addWatchedAddress(
      chain: ChainKind.ethereum,
      address: 'not-an-address',
    );
    expect(bad, contains('Ethereum'));
    expect(provider.watched, hasLength(1));
    provider.dispose();
  });
}
