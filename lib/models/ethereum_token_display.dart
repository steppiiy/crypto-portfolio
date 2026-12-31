import 'wallet_balance.dart';

/// Which Ethereum ERC-20 rows are worth rendering.
///
/// Airdrop spam stays in the cache but is not drawn. Native ETH, anything
/// Binance already priced, and a short set of named holdings always stay.
class EthereumTokenDisplay {
  static const Set<String> alwaysShown = {
    'PEPE',
    'USDC',
    'USDT',
    'MYSTERY',
    'TOKI',
    'HOODRAT',
    'HYPE',
  };

  static bool isNativeEth(WalletBalance balance) =>
      balance.symbol.toUpperCase() == 'ETH' && balance.name == 'Ether';

  static bool visible(WalletBalance balance) {
    if (isNativeEth(balance)) return true;
    if (alwaysShown.contains(balance.symbol.trim().toUpperCase())) return true;
    return balance.currentPriceEur != null || balance.currentPriceUsd != null;
  }

  static List<WalletBalance> shown(List<WalletBalance> balances) => [
    for (final balance in balances)
      if (visible(balance)) balance,
  ];

  static int hiddenUnpriced(List<WalletBalance> balances) {
    var hidden = 0;
    for (final balance in balances) {
      if (!visible(balance)) hidden++;
    }
    return hidden;
  }

  static String hiddenLabel(int count) => 'Nascosti $count token senza prezzo.';
}
