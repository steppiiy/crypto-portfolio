import '../models/holding.dart';

/// Maps CoinGecko ids, common names, and tickers onto a Binance base asset.
class AssetCatalog {
  static const _ticker = r'^[A-Z0-9]{2,15}$';
  static final RegExp _tickerRe = RegExp(_ticker);

  static final List<_Coin> _coins = [
    _Coin('bitcoin', 'BTC', 'Bitcoin'),
    _Coin('ethereum', 'ETH', 'Ethereum', ['ether']),
    _Coin('tether', 'USDT', 'Tether'),
    _Coin('binancecoin', 'BNB', 'BNB', ['binance', 'binance coin']),
    _Coin('ripple', 'XRP', 'XRP'),
    _Coin('usd-coin', 'USDC', 'USD Coin', ['usd coin', 'usdcoin']),
    _Coin('solana', 'SOL', 'Solana'),
    _Coin('cardano', 'ADA', 'Cardano'),
    _Coin('dogecoin', 'DOGE', 'Dogecoin', ['doge']),
    _Coin('tron', 'TRX', 'TRON'),
    _Coin('avalanche-2', 'AVAX', 'Avalanche', ['avalanche']),
    _Coin('chainlink', 'LINK', 'Chainlink'),
    _Coin('shiba-inu', 'SHIB', 'Shiba Inu', ['shiba', 'shibainu', 'shiba inu']),
    _Coin('polkadot', 'DOT', 'Polkadot'),
    _Coin('bitcoin-cash', 'BCH', 'Bitcoin Cash', [
      'bitcoin cash',
      'bitcoincash',
    ]),
    _Coin('litecoin', 'LTC', 'Litecoin'),
    _Coin('uniswap', 'UNI', 'Uniswap'),
    _Coin('near', 'NEAR', 'NEAR Protocol', ['near protocol']),
    _Coin('matic-network', 'POL', 'Polygon', [
      'matic',
      'polygon',
      'polygon-ecosystem-token',
    ]),
    _Coin('internet-computer', 'ICP', 'Internet Computer', [
      'internet computer',
    ]),
    _Coin('ethereum-classic', 'ETC', 'Ethereum Classic', [
      'ethereum classic',
      'ethereumclassic',
    ]),
    _Coin('aptos', 'APT', 'Aptos'),
    _Coin('filecoin', 'FIL', 'Filecoin'),
    _Coin('stellar', 'XLM', 'Stellar'),
    _Coin('cosmos', 'ATOM', 'Cosmos'),
    _Coin('hedera-hashgraph', 'HBAR', 'Hedera', ['hedera']),
    _Coin('vechain', 'VET', 'VeChain', ['vechain']),
    _Coin('algorand', 'ALGO', 'Algorand'),
    _Coin('quant-network', 'QNT', 'Quant', ['quant']),
    _Coin('the-graph', 'GRT', 'The Graph', ['the graph', 'graph']),
    _Coin('aave', 'AAVE', 'Aave'),
    _Coin('maker', 'MKR', 'Maker'),
    _Coin('the-sandbox', 'SAND', 'The Sandbox', ['sandbox']),
    _Coin('decentraland', 'MANA', 'Decentraland'),
    _Coin('axie-infinity', 'AXS', 'Axie Infinity', ['axie', 'axie infinity']),
    _Coin('tezos', 'XTZ', 'Tezos'),
    _Coin('elrond-erd-2', 'EGLD', 'MultiversX', ['elrond', 'multiversx']),
    _Coin('iota', 'IOTA', 'IOTA'),
    _Coin('neo', 'NEO', 'NEO'),
    _Coin('pepe', 'PEPE', 'Pepe'),
    _Coin('render-token', 'RENDER', 'Render', ['render', 'rndr']),
    _Coin('injective-protocol', 'INJ', 'Injective', ['injective']),
    _Coin('sui', 'SUI', 'Sui'),
    _Coin('sei-network', 'SEI', 'Sei', ['sei']),
    _Coin('arbitrum', 'ARB', 'Arbitrum'),
    _Coin('optimism', 'OP', 'Optimism'),
    _Coin('immutable-x', 'IMX', 'Immutable', ['immutable']),
    _Coin('lido-dao', 'LDO', 'Lido DAO', ['lido']),
    _Coin('wrapped-bitcoin', 'WBTC', 'Wrapped Bitcoin', [
      'wbtc',
      'wrapped bitcoin',
    ]),
    _Coin('dai', 'DAI', 'Dai'),
    _Coin('leo-token', 'LEO', 'LEO Token', ['leo']),
    _Coin('kaspa', 'KAS', 'Kaspa'),
    _Coin('bonk', 'BONK', 'Bonk'),
    _Coin('floki', 'FLOKI', 'FLOKI'),
    _Coin('fetch-ai', 'FET', 'FET', ['fetch', 'fetch.ai']),
    _Coin('celestia', 'TIA', 'Celestia'),
    _Coin('worldcoin-wld', 'WLD', 'Worldcoin', ['worldcoin']),
    _Coin('jupiter-exchange-solana', 'JUP', 'Jupiter', ['jupiter']),
    _Coin('the-open-network', 'TON', 'Toncoin', ['toncoin', 'ton']),
    _Coin('ethena', 'ENA', 'Ethena'),
    _Coin('pendle', 'PENDLE', 'Pendle'),
    _Coin('pyth-network', 'PYTH', 'Pyth', ['pyth']),
    _Coin('starknet', 'STRK', 'Starknet'),
    _Coin('mantle', 'MNT', 'Mantle'),
    _Coin('jito-governance-token', 'JTO', 'Jito', ['jito']),
    _Coin('ondo-finance', 'ONDO', 'Ondo', ['ondo']),
    _Coin('notcoin', 'NOT', 'Notcoin'),
    _Coin('dogwifcoin', 'WIF', 'dogwifhat', ['dogwifhat', 'wif']),
    _Coin('bittensor', 'TAO', 'Bittensor'),
    _Coin('pancakeswap-token', 'CAKE', 'PancakeSwap', [
      'pancake',
      'pancakeswap',
    ]),
    _Coin('thorchain', 'RUNE', 'THORChain', ['thorchain']),
    _Coin('gala', 'GALA', 'Gala'),
    _Coin('curve-dao-token', 'CRV', 'Curve', ['curve']),
    _Coin('apecoin', 'APE', 'ApeCoin', ['ape', 'apecoin']),
    _Coin('cronos', 'CRO', 'Cronos'),
    _Coin('okb', 'OKB', 'OKB'),
    _Coin('monero', 'XMR', 'Monero'),
    _Coin('eos', 'EOS', 'EOS'),
    _Coin('flow', 'FLOW', 'Flow'),
    _Coin('theta-token', 'THETA', 'Theta', ['theta']),
    _Coin('blockstack', 'STX', 'Stacks', ['stacks']),
    _Coin('first-digital-usd', 'FDUSD', 'First Digital USD', ['fdusd']),
    _Coin('ethena-usde', 'USDE', 'USDe', ['usde']),
    _Coin('raydium', 'RAY', 'Raydium'),
    _Coin('ordi', 'ORDI', 'ORDI'),
    _Coin('blur', 'BLUR', 'Blur'),
    _Coin('ethereum-name-service', 'ENS', 'ENS', ['ens']),
    _Coin('1inch', '1INCH', '1inch'),
    _Coin('compound-governance-token', 'COMP', 'Compound', ['compound']),
    _Coin('sushi', 'SUSHI', 'SushiSwap', ['sushiswap']),
    _Coin('havven', 'SNX', 'Synthetix', ['synthetix']),
    _Coin('yearn-finance', 'YFI', 'yearn.finance', ['yearn']),
    _Coin('basic-attention-token', 'BAT', 'Basic Attention', [
      'basic attention token',
    ]),
    _Coin('0x', 'ZRX', '0x'),
    _Coin('chiliz', 'CHZ', 'Chiliz'),
    _Coin('mina-protocol', 'MINA', 'Mina', ['mina']),
    _Coin('conflux-token', 'CFX', 'Conflux', ['conflux']),
    _Coin('oasis-network', 'ROSE', 'Oasis Network', ['oasis']),
    _Coin('kava', 'KAVA', 'Kava'),
    _Coin('zcash', 'ZEC', 'Zcash'),
    _Coin('dash', 'DASH', 'Dash'),
    _Coin('hyperliquid', 'HYPE', 'Hyperliquid'),
    _Coin('pudgy-penguins', 'PENGU', 'Pudgy Penguins', [
      'pudgy penguins',
      'pudgy',
    ]),
    _Coin('official-trump', 'TRUMP', 'Official Trump'),
    _Coin('kucoin-shares', 'KCS', 'KuCoin Token', ['kucoin']),
  ];

  static final Map<String, String> _aliasToSymbol = {};
  static final Map<String, String> _names = {};
  static final Set<String> _symbols = {};
  static bool _ready = false;

  static void _ensure() {
    if (_ready) return;
    for (final coin in _coins) {
      _symbols.add(coin.symbol);
      _names[coin.symbol] = coin.name;
      _aliasToSymbol[coin.id.toLowerCase()] = coin.symbol;
      _aliasToSymbol[coin.symbol.toLowerCase()] = coin.symbol;
      _aliasToSymbol[coin.name.toLowerCase()] = coin.symbol;
      for (final alias in coin.aliases) {
        _aliasToSymbol[alias.toLowerCase()] = coin.symbol;
      }
    }
    _ready = true;
  }

  static String? nameFor(String symbol) {
    _ensure();
    return _names[symbol.trim().toUpperCase()];
  }

  static bool isKnownSymbol(String symbol) {
    _ensure();
    return _symbols.contains(symbol.trim().toUpperCase());
  }

  /// Binance base asset for a saved holding or a typed query.
  ///
  /// A real ticker already stored in [symbol] (BTC) wins. Otherwise CoinGecko
  /// ids and common names (bitcoin, ethereum) are mapped. Unknown tickers are
  /// kept as uppercase symbols so a manual entry still prices if Binance
  /// lists the pair.
  static String resolveBaseAsset({
    required String coinId,
    required String symbol,
  }) {
    _ensure();
    final symRaw = symbol.trim();
    final sym = symRaw.toUpperCase();
    if (_symbols.contains(sym)) return sym;

    final fromId = _lookupAlias(coinId);
    if (fromId != null) return fromId;

    final fromSymbol = _lookupAlias(symRaw);
    if (fromSymbol != null) return fromSymbol;

    if (_tickerRe.hasMatch(sym)) return sym;

    final id = coinId.trim();
    if (_tickerRe.hasMatch(id.toUpperCase()) &&
        !id.contains('-') &&
        !id.contains(' ')) {
      return id.toUpperCase();
    }
    return '';
  }

  static String? _lookupAlias(String input) {
    final lower = input.trim().toLowerCase();
    if (lower.isEmpty) return null;
    final direct = _aliasToSymbol[lower];
    if (direct != null) return direct;
    final squashed = lower.replaceAll(RegExp(r'[^a-z0-9]'), '');
    if (squashed.isEmpty || squashed == lower) return null;
    return _aliasToSymbol[squashed];
  }

  static String displayName({
    required String asset,
    required String currentName,
    required String coinId,
  }) {
    final known = nameFor(asset);
    final name = currentName.trim();
    if (known == null) return name.isEmpty ? asset : name;
    if (name.isEmpty) return known;
    final lower = name.toLowerCase();
    final generic =
        lower == coinId.trim().toLowerCase() ||
        lower == asset.toLowerCase() ||
        lower == known.toLowerCase() ||
        name.toUpperCase() == asset;
    return generic ? known : name;
  }

  static Holding migrateHolding(Holding holding) {
    final asset = resolveBaseAsset(
      coinId: holding.coinId,
      symbol: holding.symbol,
    );
    if (asset.isEmpty) return holding;
    final name = displayName(
      asset: asset,
      currentName: holding.name,
      coinId: holding.coinId,
    );
    if (holding.coinId == asset &&
        holding.symbol == asset &&
        holding.name == name) {
      return holding;
    }
    return holding.copyWith(coinId: asset, symbol: asset, name: name);
  }

  /// Rewrites legacy CoinGecko ids to Binance base assets and merges duplicates.
  static List<Holding> migrateHoldings(List<Holding> holdings) {
    final out = <Holding>[];
    final indexByAsset = <String, int>{};
    for (final raw in holdings) {
      final holding = migrateHolding(raw);
      final key = holding.coinId.toUpperCase();
      final existing = indexByAsset[key];
      if (existing == null) {
        indexByAsset[key] = out.length;
        out.add(holding);
        continue;
      }
      final prev = out[existing];
      out[existing] = prev.copyWith(
        quantity: prev.quantity + holding.quantity,
        currentPriceEur: holding.currentPriceEur ?? prev.currentPriceEur,
        currentPriceUsd: holding.currentPriceUsd ?? prev.currentPriceUsd,
        name: displayName(
          asset: key,
          currentName: prev.name,
          coinId: prev.coinId,
        ),
        imageUrl: prev.imageUrl ?? holding.imageUrl,
      );
    }
    return out;
  }

  static bool sameHoldings(List<Holding> a, List<Holding> b) {
    if (a.length != b.length) return false;
    for (var i = 0; i < a.length; i++) {
      final left = a[i];
      final right = b[i];
      if (left.coinId != right.coinId ||
          left.symbol != right.symbol ||
          left.name != right.name ||
          left.quantity != right.quantity ||
          left.currentPriceEur != right.currentPriceEur ||
          left.currentPriceUsd != right.currentPriceUsd ||
          left.imageUrl != right.imageUrl) {
        return false;
      }
    }
    return true;
  }
}

class _Coin {
  const _Coin(this.id, this.symbol, this.name, [this.aliases = const []]);

  final String id;
  final String symbol;
  final String name;
  final List<String> aliases;
}
