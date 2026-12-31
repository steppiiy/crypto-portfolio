import 'package:crypto_portfolio/format/numbers.dart';
import 'package:crypto_portfolio/models/chain_kind.dart';
import 'package:crypto_portfolio/models/display_currency.dart';
import 'package:crypto_portfolio/models/holding.dart';
import 'package:crypto_portfolio/models/price_simulation.dart';
import 'package:crypto_portfolio/models/wallet_balance.dart';
import 'package:crypto_portfolio/models/watched_address.dart';
import 'package:crypto_portfolio/providers/portfolio_provider.dart';
import 'package:flutter_test/flutter_test.dart';

import 'fakes.dart';

void main() {
  test('0,002 BTC from 45 000 to 200 000 USD is a 400 USD position', () {
    const simulation = PriceSimulation(
      quantity: 0.002,
      currentPrice: 45000,
      targetPrice: 200000,
      currentPortfolioTotal: 180, // 90 of other assets + 90 current position
    );
    expect(simulation.currentPositionValue, 90);
    expect(simulation.targetPositionValue, 400);
    expect(simulation.newPortfolioTotal, 490);
    expect(simulation.portfolioDelta, 310);
    expect(simulation.portfolioDeltaPercent, closeTo(310 / 180 * 100, 1e-9));
    expect(simulation.multiplier, closeTo(200000 / 45000, 1e-12));
  });

  test('unpriced asset still gets a target value and no multiplier', () {
    const simulation = PriceSimulation(
      quantity: 12,
      currentPrice: null,
      targetPrice: 0.5,
      currentPortfolioTotal: 80,
    );
    expect(simulation.currentPositionValue, isNull);
    expect(simulation.targetPositionValue, 6);
    expect(simulation.newPortfolioTotal, 86);
    expect(simulation.portfolioDelta, 6);
    expect(simulation.multiplier, isNull);
  });

  test('Italian target price parses memecoin decimals', () {
    expect(parseDecimal('200000'), 200000);
    expect(parseDecimal('200.000,50'), 200000.50);
    expect(parseDecimal('0,0000041'), 0.0000041);
  });

  test('heldAssets merges manual and displayed wallet balances, skips spam', () async {
    const eth = '0xd8da6bf26964af9d7eed9e03e53415d37aa96045';
    final storage = MemoryStorage(
      const [
        Holding(
          coinId: 'BTC',
          symbol: 'BTC',
          name: 'Bitcoin',
          quantity: 0.001,
          currentPriceUsd: 45000,
          currentPriceEur: 40000,
        ),
        Holding(coinId: 'ETH', symbol: 'ETH', name: 'Ethereum', quantity: 0.25),
      ],
      DisplayCurrency.usd,
      [
        WatchedAddress(
          chain: ChainKind.ethereum,
          address: eth,
          balances: const [
            WalletBalance(
              symbol: 'ETH',
              name: 'Ether',
              amount: 0.75,
              currentPriceUsd: 2000,
              currentPriceEur: 1800,
            ),
            WalletBalance(symbol: 'MYSTERY', name: 'Mystery', amount: 10),
            WalletBalance(
              symbol: 'SPAMCOIN',
              name: 'Airdrop junk',
              amount: 500,
            ),
          ],
        ),
      ],
    );
    final chains = FakeChains((chain, address) async {
      return storage.watched.single.balances;
    });
    final provider = PortfolioProvider(
      api: FakeApi(
        () async => {'BTC': 40000, 'ETH': 1800},
        onUsd: () async => {'BTC': 45000, 'ETH': 2000},
      ),
      storage: storage,
      chains: chains,
      refreshDebounce: Duration.zero,
    );
    await provider.init();
    final held = {for (final a in provider.heldAssets) a.symbol: a};
    expect(held['BTC']!.quantity, 0.001);
    expect(held['ETH']!.quantity, closeTo(1.0, 1e-12));
    expect(held['MYSTERY']!.quantity, 10);
    expect(held.containsKey('SPAMCOIN'), isFalse);
    provider.dispose();
  });

  test('formatMultiplier uses Italian decimals', () {
    expect(formatMultiplier(200000 / 45000), '× 4,4444');
  });
}
