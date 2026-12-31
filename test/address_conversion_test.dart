import 'package:crypto_portfolio/models/chain_kind.dart';
import 'package:crypto_portfolio/models/display_currency.dart';
import 'package:crypto_portfolio/models/holding.dart';
import 'package:crypto_portfolio/models/wallet_balance.dart';
import 'package:crypto_portfolio/models/watched_address.dart';
import 'package:crypto_portfolio/providers/portfolio_provider.dart';
import 'package:crypto_portfolio/services/chain_balance_service.dart';
import 'package:flutter_test/flutter_test.dart';

import 'fakes.dart';

const _eth = '0xd8da6bf26964af9d7eed9e03e53415d37aa96045';
const _eth2 = '0x0000000000000000000000000000000000000001';
const _btc = '1A1zP1eP5QGefi2DMPTfTL5SLmv7DivfNa';

void main() {
  test('converts displayed balances and merges with a manual holding', () async {
    final storage = MemoryStorage(
      const [
        Holding(
          coinId: 'PEPE',
          symbol: 'PEPE',
          name: 'Pepe',
          quantity: 100,
          currentPriceEur: 0.00001,
        ),
      ],
      DisplayCurrency.eur,
      [
        WatchedAddress(
          chain: ChainKind.ethereum,
          address: _eth,
          label: 'Wallet ETH',
        ),
      ],
    );
    final pepe = 1500000000.123456;
    var live = <WalletBalance>[
      const WalletBalance(symbol: 'ETH', name: 'Ether', amount: 0.5),
      WalletBalance(symbol: 'PEPE', name: 'Pepe', amount: pepe),
      const WalletBalance(
        symbol: 'USDC',
        name: 'USD Coin',
        amount: 40,
        currentPriceEur: 0.9,
        currentPriceUsd: 1,
      ),
      const WalletBalance(symbol: 'MYSTERY', name: 'Mystery', amount: 12),
      const WalletBalance(symbol: 'TOKI', name: 'Toki', amount: 3),
      const WalletBalance(symbol: 'HOODRAT', name: 'Hoodrat', amount: 8),
      const WalletBalance(
        symbol: 'SPAMCOIN',
        name: 'Airdrop junk',
        amount: 999999,
      ),
      const WalletBalance(symbol: 'ETH', name: 'Ether', amount: 0),
    ];
    final chains = FakeChains((chain, address) async => live);
    final api = FakeApi(
      () async => {'PEPE': 0.00001, 'ETH': 2000, 'USDT': 0.9},
      onUsd: () async => {'PEPE': 0.000011, 'ETH': 2200, 'USDT': 1},
    );
    final provider = PortfolioProvider(
      api: api,
      storage: storage,
      chains: chains,
      refreshDebounce: Duration.zero,
    );
    await provider.init();
    expect(chains.calls, 1);

    final plan = await provider.prepareConversion(
      addressId: provider.watched.single.id,
    );
    expect(chains.calls, 2);
    final symbols = plan.allRows.map((r) => r.symbol).toList();
    expect(symbols, containsAll(['ETH', 'PEPE', 'USDC', 'MYSTERY', 'TOKI', 'HOODRAT']));
    expect(symbols, isNot(contains('SPAMCOIN')));
    expect(
      plan.allRows.firstWhere((r) => r.symbol == 'PEPE').quantity,
      pepe,
    );
    expect(plan.unpricedSymbols, containsAll(['MYSTERY', 'TOKI', 'HOODRAT']));

    await provider.applyConversion(plan);
    expect(provider.watched, isEmpty);
    expect(storage.watched, isEmpty);

    Map<String, Holding> bySymbol() => {
      for (final h in provider.holdings) h.symbol: h,
    };
    final holdings = bySymbol();
    expect(holdings['PEPE']!.quantity, 100 + pepe);
    expect(holdings['ETH']!.quantity, 0.5);
    expect(holdings['USDC']!.quantity, 40);
    expect(holdings['MYSTERY']!.quantity, 12);
    expect(holdings['TOKI']!.quantity, 3);
    expect(holdings['HOODRAT']!.quantity, 8);
    expect(holdings.containsKey('SPAMCOIN'), isFalse);

    final after = chains.calls;
    await provider.refreshPrices(userInitiated: true);
    expect(chains.calls, after, reason: 'no chain requests when no addresses remain');
    expect(api.priceCalls, greaterThan(0));
    expect(api.lastAssets, isNot(contains('SPAMCOIN')));
    expect(provider.watched, isEmpty);
    provider.dispose();
  });

  test('refuses conversion when the address cannot be fetched', () async {
    final storage = MemoryStorage(const [], DisplayCurrency.eur, [
      WatchedAddress(
        chain: ChainKind.ethereum,
        address: _eth,
        label: 'Wallet ETH',
        balances: const [
          WalletBalance(symbol: 'ETH', name: 'Ether', amount: 2),
        ],
      ),
    ]);
    final chains = FakeChains((chain, address) async {
      throw ChainBalanceException('down');
    });
    final provider = PortfolioProvider(
      api: FakeApi(() async => {'ETH': 10}),
      storage: storage,
      chains: chains,
      refreshDebounce: Duration.zero,
    );
    await provider.init();
    expect(provider.watched.single.balances.single.amount, 2);

    await expectLater(
      provider.prepareConversion(addressId: provider.watched.single.id),
      throwsA(
        isA<dynamic>().having(
          (e) => e.toString(),
          'message',
          contains('Impossibile aggiornare i saldi di Wallet ETH'),
        ),
      ),
    );
    expect(provider.holdings, isEmpty);
    expect(provider.watched, hasLength(1));
    expect(provider.watched.single.balances.single.amount, 2);
    expect(storage.saved, isEmpty);
    expect(storage.watched, hasLength(1));
    provider.dispose();
  });

  test('convert all merges the same asset from two addresses', () async {
    final storage = MemoryStorage(const [], DisplayCurrency.eur, [
      WatchedAddress(chain: ChainKind.ethereum, address: _eth, label: 'A'),
      WatchedAddress(chain: ChainKind.arbitrum, address: _eth2, label: 'B'),
      WatchedAddress(chain: ChainKind.bitcoin, address: _btc, label: 'C'),
    ]);
    final chains = FakeChains((chain, address) async {
      if (chain == ChainKind.bitcoin) {
        return const [WalletBalance(symbol: 'BTC', name: 'Bitcoin', amount: 0.002)];
      }
      if (chain == ChainKind.arbitrum) {
        return const [
          WalletBalance(symbol: 'ETH', name: 'ETH su Arbitrum', amount: 1.25),
        ];
      }
      return const [WalletBalance(symbol: 'ETH', name: 'Ether', amount: 0.75)];
    });
    final provider = PortfolioProvider(
      api: FakeApi(() async => {'ETH': 2000, 'BTC': 40000}),
      storage: storage,
      chains: chains,
      refreshDebounce: Duration.zero,
    );
    await provider.init();
    final plan = await provider.prepareConversion();
    expect(plan.addresses, hasLength(3));
    await provider.applyConversion(plan);
    expect(provider.watched, isEmpty);
    final eth = provider.holdings.firstWhere((h) => h.symbol == 'ETH');
    final btc = provider.holdings.firstWhere((h) => h.symbol == 'BTC');
    expect(eth.quantity, closeTo(2.0, 1e-12));
    expect(btc.quantity, 0.002);
    final after = chains.calls;
    await provider.refreshPrices(userInitiated: true);
    expect(chains.calls, after);
    provider.dispose();
  });

  test('convert all stops if one address fails to fetch', () async {
    final storage = MemoryStorage(const [], DisplayCurrency.eur, [
      WatchedAddress(chain: ChainKind.ethereum, address: _eth, label: 'A'),
      WatchedAddress(chain: ChainKind.bitcoin, address: _btc, label: 'C'),
    ]);
    final chains = FakeChains((chain, address) async {
      if (chain == ChainKind.bitcoin) {
        throw ChainBalanceException('down');
      }
      return const [WalletBalance(symbol: 'ETH', name: 'Ether', amount: 1)];
    });
    final provider = PortfolioProvider(
      api: FakeApi(() async => {'ETH': 10, 'BTC': 10}),
      storage: storage,
      chains: chains,
      refreshDebounce: Duration.zero,
    );
    await provider.init();
    await expectLater(
      provider.prepareConversion(),
      throwsA(
        isA<dynamic>().having(
          (e) => e.toString(),
          'message',
          allOf(contains('Impossibile aggiornare'), contains('C')),
        ),
      ),
    );
    expect(provider.holdings, isEmpty);
    expect(provider.watched, hasLength(2));
    provider.dispose();
  });
}
