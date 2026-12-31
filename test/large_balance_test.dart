import 'package:crypto_portfolio/models/display_currency.dart';
import 'package:crypto_portfolio/providers/portfolio_provider.dart';
import 'package:crypto_portfolio/services/binance_service.dart';
import 'package:crypto_portfolio/services/chain_balance_service.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  final scale = BigInt.from(10).pow(18);

  for (final tokens in [1500000000, 25000000000]) {
    test('PEPE wallet balance of $tokens tokens is priced in EUR', () {
      final raw = BigInt.from(tokens) * scale;
      expect(raw > BigInt.parse('9223372036854775807'), isTrue);
      expect(ChainBalanceService.fromBaseUnits(raw, 18), tokens.toDouble());
      final hex = '0x${raw.toRadixString(16)}';
      expect(
        ChainBalanceService.fromBaseUnits(
          ChainBalanceService.parseHexAmount(hex),
          18,
        ),
        tokens.toDouble(),
      );

      final rows = ChainBalanceService.erc20FromIndexer([
        {
          'token': {
            'type': 'ERC-20',
            'symbol': 'PEPE',
            'name': 'Pepe',
            'decimals': '18',
            'holders_count': '500000',
            'exchange_rate': '0.00001',
          },
          'value': raw.toString(),
        },
      ]);
      final pepe = rows.singleWhere((r) => r.symbol == 'PEPE');
      expect(pepe.amount, tokens.toDouble());
      expect(pepe.priceable, isTrue);

      final quote = PortfolioProvider.quoteFor('PEPE', const {
        'PEPE': AssetQuotes(eur: 0.000008, usd: 0.00001),
      });
      final priced = pepe.copyWith(
        currentPriceEur: quote.eur,
        currentPriceUsd: quote.usd,
      );
      final eur = priced.valueFor(DisplayCurrency.eur);
      expect(eur, isNotNull);
      expect(eur, closeTo(tokens * 0.000008, 1e-3));
    });
  }
}
