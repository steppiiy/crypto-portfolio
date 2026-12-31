import 'dart:convert';

import 'package:http/http.dart' as http;

import '../models/chain_kind.dart';
import '../models/wallet_balance.dart';

/// Reads public balances. No API key and no private key.
///
/// Endpoints below are the ones that returned JSON from this machine.
/// Requested hosts that did not: eth.llamarpc.com (HTTP 525),
/// cloudflare-eth.com (internal error), rpc.ankr.com/eth (API key required),
/// api.mainnet-beta.solana.com (HTTP-level JSON-RPC 429). Solana still tries
/// the official RPC first, then the hosts that answered.
class ChainBalanceService {
  static const List<String> ethRpcUrls = [
    'https://ethereum.publicnode.com',
    'https://eth.drpc.org',
    'https://rpc.flashbots.net',
  ];

  static const List<String> arbitrumRpcUrls = [
    'https://arb1.arbitrum.io/rpc',
    'https://arbitrum.publicnode.com',
  ];

  static const List<String> solanaRpcUrls = [
    'https://api.mainnet-beta.solana.com',
    'https://public.rpc.solanavibestation.com',
    'https://solana-rpc.publicnode.com',
  ];

  static const List<String> bitcoinUrls = [
    'https://mempool.space/api/address/',
    'https://mempool.emzy.de/api/address/',
    'https://btcscan.org/api/address/',
  ];

  static const String hyperliquidInfoUrl = 'https://api.hyperliquid.xyz/info';

  /// HyperEVM (chain id 999). Native gas token is HYPE, not ETH.
  static const String hyperEvmRpc = 'https://rpc.hyperliquid.xyz/evm';
  static const int hyperEvmChainId = 999;

  /// Public indexers tried in order. The first JSON body wins.
  static List<String> ethTokenIndexerUrls(String address) {
    final encoded = Uri.encodeComponent(address);
    return [
      'https://eth.blockscout.com/api/v2/addresses/$encoded/token-balances',
      'https://api.ethplorer.io/getAddressInfo/$encoded?apiKey=freekey',
    ];
  }

  static const String arbUsdc = '0xaf88d065e77c8cC2239327C5EDb3A432268e5831';
  static const String arbUsdcBridged =
      '0xFF970A61A04b1cA14834A43f5dE4533eBDDB5CC8';
  static const String arbUsdt = '0xFd086bC7CD5C481DCC9C85ebE478A1C0b69FCbb9';

  static const String splTokenProgram =
      'TokenkegQfeZyiNwAJbNbGKPFXCWuBvf9Ss623VQ5DA';
  static const String token2022Program =
      'TokenzQdBNbLqP5VEhdkAS6EPFLC1PHnBqCXEpPxuEb';

  /// Mints we know how to price. Unknown accounts are kept only when the
  /// parsed payload itself carries a symbol and the amount is not dust.
  static const Map<String, String> splMints = {
    'EPjFWdd5AufqSSqeM2qN1xzybapC8G4wEGGkZwyTDt1v': 'USDC',
    'Es9vMFrzaCERmJfrF4H2FYD4KCoNkY11McCe8BenwNYB': 'USDT',
    'So11111111111111111111111111111111111111112': 'SOL',
    'DezXAZ8z7PnrnRJjz3wXBoRgixCa6xjnB7YaB1pPB263': 'BONK',
    'JUPyiwrYJFskUPiHa7hkeR8VUtAeFoSYbKedZNsDvCN': 'JUP',
    'EKpQGSJtjMFqKZ9KQanSqYXRcF8fBopzLHYxdM65zcjm': 'WIF',
    '4k3Dyjzvzp8eMZWUXbBCjEvwSkkk59S5iCNLY3QrkX6R': 'RAY',
    'jtojtomepa8beP8AuQc6eXt5FriJwfFMwQx2v2f9mCL': 'JTO',
    'HZ1JovNiVvGrGNiiYvEozEVgZ58xaU3RKwX8eACQBCt3': 'PYTH',
  };

  static const double dust = 0.000001;

  final http.Client _client;

  ChainBalanceService({http.Client? client})
    : _client = client ?? http.Client();

  Future<List<WalletBalance>> fetch(ChainKind chain, String address) {
    return switch (chain) {
      ChainKind.solana => _solana(address),
      ChainKind.ethereum => _ethereum(address),
      ChainKind.arbitrum => _evm(
        address,
        urls: arbitrumRpcUrls,
        nativeName: 'ETH su Arbitrum',
        nativeBadge: 'Arbitrum',
        tokens: const [
          _Erc20(arbUsdc, 'USDC', 'USDC su Arbitrum', 6),
          _Erc20(arbUsdcBridged, 'USDC', 'USDC su Arbitrum', 6),
          _Erc20(arbUsdt, 'USDT', 'USDT su Arbitrum', 6),
        ],
      ),
      ChainKind.bitcoin => _bitcoin(address),
      ChainKind.hyperliquid => _hyperliquid(address),
      ChainKind.hyperevm => _hyperevm(address),
    };
  }

  /// Native ETH from a public RPC, plus every fungible token the indexer lists.
  Future<List<WalletBalance>> _ethereum(String address) async {
    final native = await _ethNative(address);
    final tokens = await _ethTokens(address);
    return [native, ...tokens];
  }

  Future<WalletBalance> _ethNative(String address) {
    return _first(ethRpcUrls, (url) async {
      final decoded = await _postJson(url, {
        'jsonrpc': '2.0',
        'id': 1,
        'method': 'eth_getBalance',
        'params': [address, 'latest'],
      });
      if (decoded is! Map || decoded['result'] is! String) {
        throw ChainBalanceException('Risposta RPC non valida.');
      }
      if (decoded['error'] != null) {
        throw ChainBalanceException('Risposta RPC non valida.');
      }
      return WalletBalance(
        symbol: 'ETH',
        name: 'Ether',
        amount: fromBaseUnits(parseHexAmount(decoded['result'] as String), 18),
      );
    });
  }

  Future<List<WalletBalance>> _ethTokens(String address) {
    return _first(ethTokenIndexerUrls(address), (url) async {
      final decoded = await _getJson(url);
      return erc20FromIndexer(decoded);
    });
  }

  /// Native balance on HyperEVM is HYPE. Reject a node that is not chain 999.
  Future<List<WalletBalance>> _hyperevm(String address) async {
    final decoded = await _postJson(hyperEvmRpc, [
      {'jsonrpc': '2.0', 'id': 1, 'method': 'eth_chainId', 'params': []},
      {
        'jsonrpc': '2.0',
        'id': 2,
        'method': 'eth_getBalance',
        'params': [address, 'latest'],
      },
    ]);
    if (decoded is! List) {
      throw ChainBalanceException('Risposta HyperEVM non valida.');
    }
    final byId = <int, String>{};
    for (final item in decoded) {
      if (item is! Map || item['error'] != null) {
        throw ChainBalanceException('Risposta HyperEVM non valida.');
      }
      final id = item['id'];
      final result = item['result'];
      if (id is! num || result is! String) {
        throw ChainBalanceException('Risposta HyperEVM non valida.');
      }
      byId[id.toInt()] = result;
    }
    final chainHex = byId[1];
    final balanceHex = byId[2];
    if (chainHex == null || balanceHex == null) {
      throw ChainBalanceException('Risposta HyperEVM non valida.');
    }
    if (parseChainId(chainHex) != hyperEvmChainId) {
      throw ChainBalanceException('Risposta HyperEVM non valida.');
    }
    return [
      WalletBalance(
        symbol: 'HYPE',
        name: 'HYPE',
        amount: fromBaseUnits(parseHexAmount(balanceHex), 18),
        badge: 'HyperEVM',
      ),
    ];
  }

  Future<List<WalletBalance>> _evm(
    String address, {
    required List<String> urls,
    required String nativeName,
    required List<_Erc20> tokens,
    String? nativeBadge,
  }) {
    return _first(urls, (url) async {
      final data = balanceOfData(address);
      final batch = <Map<String, Object>>[
        {
          'jsonrpc': '2.0',
          'id': 1,
          'method': 'eth_getBalance',
          'params': [address, 'latest'],
        },
        for (var i = 0; i < tokens.length; i++)
          {
            'jsonrpc': '2.0',
            'id': i + 2,
            'method': 'eth_call',
            'params': [
              {'to': tokens[i].contract, 'data': data},
              'latest',
            ],
          },
      ];
      final decoded = await _postJson(url, batch);
      if (decoded is! List) {
        throw ChainBalanceException('Risposta RPC non valida.');
      }
      final byId = <int, String>{};
      for (final item in decoded) {
        if (item is! Map) continue;
        if (item['error'] != null) {
          throw ChainBalanceException('Risposta RPC non valida.');
        }
        final id = item['id'];
        final result = item['result'];
        if (id is! num || result is! String) {
          throw ChainBalanceException('Risposta RPC non valida.');
        }
        byId[id.toInt()] = result;
      }
      final native = byId[1];
      if (native == null) {
        throw ChainBalanceException('Risposta RPC non valida.');
      }
      final tokenHex = <String>[];
      for (var i = 0; i < tokens.length; i++) {
        final hex = byId[i + 2];
        if (hex == null) {
          throw ChainBalanceException('Risposta RPC non valida.');
        }
        tokenHex.add(hex);
      }
      return evmBalances(
        nativeHex: native,
        nativeName: nativeName,
        nativeBadge: nativeBadge,
        tokens: [
          for (var i = 0; i < tokens.length; i++)
            (
              symbol: tokens[i].symbol,
              name: tokens[i].name,
              decimals: tokens[i].decimals,
              hex: tokenHex[i],
            ),
        ],
      );
    });
  }

  Future<List<WalletBalance>> _solana(String address) {
    return _first(solanaRpcUrls, (url) async {
      final balanceBody = await _postJson(url, {
        'jsonrpc': '2.0',
        'id': 1,
        'method': 'getBalance',
        'params': [address],
      });
      final lamports = solanaLamports(balanceBody);
      List<dynamic> accounts;
      try {
        accounts = await _solanaTokenAccounts(url, address, splTokenProgram);
        try {
          accounts.addAll(
            await _solanaTokenAccounts(url, address, token2022Program),
          );
        } catch (_) {
          // Token-2022 is optional. Classic SPL is enough for USDC and USDT.
        }
      } catch (_) {
        accounts = [];
        var anyOk = false;
        for (final mint in const [
          'EPjFWdd5AufqSSqeM2qN1xzybapC8G4wEGGkZwyTDt1v',
          'Es9vMFrzaCERmJfrF4H2FYD4KCoNkY11McCe8BenwNYB',
        ]) {
          try {
            accounts.addAll(
              await _solanaTokenAccounts(url, address, null, mint),
            );
            anyOk = true;
          } catch (_) {}
        }
        if (!anyOk) {
          throw ChainBalanceException(
            ChainKind.failureMessage(ChainKind.solana),
          );
        }
      }
      return solanaBalances(lamports: lamports, tokenAccounts: accounts);
    });
  }

  Future<List<dynamic>> _solanaTokenAccounts(
    String url,
    String address,
    String? programId, [
    String? mint,
  ]) async {
    final filter = mint != null ? {'mint': mint} : {'programId': programId};
    final decoded = await _postJson(url, {
      'jsonrpc': '2.0',
      'id': 1,
      'method': 'getTokenAccountsByOwner',
      'params': [
        address,
        filter,
        {'encoding': 'jsonParsed'},
      ],
    });
    return solanaAccountList(decoded);
  }

  Future<List<WalletBalance>> _bitcoin(String address) {
    final encoded = Uri.encodeComponent(address);
    return _first(bitcoinUrls, (base) async {
      final response = await _send(
        () => _client.get(Uri.parse('$base$encoded'), headers: _headers),
      );
      final decoded = _decodeBody(response);
      return [bitcoinBalance(decoded)];
    });
  }

  Future<List<WalletBalance>> _hyperliquid(String address) async {
    final perps = await _postJson(hyperliquidInfoUrl, {
      'type': 'clearinghouseState',
      'user': address,
    });
    final spot = await _postJson(hyperliquidInfoUrl, {
      'type': 'spotClearinghouseState',
      'user': address,
    });
    return hyperliquidBalances(perps: perps, spot: spot);
  }

  Future<T> _first<T>(
    List<String> urls,
    Future<T> Function(String url) run,
  ) async {
    Object? last;
    for (final url in urls) {
      try {
        return await run(url);
      } catch (e) {
        last = e;
      }
    }
    if (last is ChainBalanceException) throw last;
    throw ChainBalanceException('Nodo pubblico non disponibile.');
  }

  Future<Object?> _postJson(String url, Object body) async {
    final response = await _send(
      () => _client.post(
        Uri.parse(url),
        headers: _headers,
        body: jsonEncode(body),
      ),
    );
    return _decodeBody(response);
  }

  Future<Object?> _getJson(String url) async {
    final response = await _send(
      () => _client.get(Uri.parse(url), headers: _headers),
      timeout: const Duration(seconds: 30),
    );
    return _decodeBody(response);
  }

  Future<http.Response> _send(
    Future<http.Response> Function() send, {
    Duration timeout = const Duration(seconds: 15),
  }) async {
    http.Response response;
    try {
      response = await send().timeout(timeout);
    } catch (_) {
      throw ChainBalanceException('Nodo pubblico non disponibile.');
    }
    if (response.statusCode != 200) {
      throw ChainBalanceException('Nodo pubblico non disponibile.');
    }
    return response;
  }

  Object? _decodeBody(http.Response response) {
    Object? decoded;
    try {
      decoded = jsonDecode(response.body);
    } catch (_) {
      throw ChainBalanceException('Risposta non valida.');
    }
    if (decoded is Map && decoded['error'] != null) {
      throw ChainBalanceException('Nodo pubblico non disponibile.');
    }
    return decoded;
  }

  static Map<String, String> get _headers => const {
    'Accept': 'application/json',
    'Content-Type': 'application/json',
    'User-Agent': 'crypto-portfolio',
  };

  /// `balanceOf(address)` calldata.
  static String balanceOfData(String address) {
    final hex = address.trim().toLowerCase().replaceFirst('0x', '');
    return '0x70a08231${hex.padLeft(64, '0')}';
  }

  static double fromBaseUnits(BigInt raw, int decimals) {
    if (decimals <= 0) return raw.toDouble();
    final negative = raw.isNegative;
    final value = raw.abs();
    final base = BigInt.from(10).pow(decimals);
    final whole = (value ~/ base).toString();
    final fraction = (value % base).toString().padLeft(decimals, '0');
    final parsed = double.tryParse('$whole.$fraction') ?? 0;
    return negative ? -parsed : parsed;
  }

  static BigInt parseHexAmount(String hex) {
    var text = hex.trim().toLowerCase();
    if (text.startsWith('0x')) text = text.substring(2);
    if (text.isEmpty) return BigInt.zero;
    return BigInt.tryParse(text, radix: 16) ?? BigInt.zero;
  }

  static int? parseChainId(String hex) {
    var text = hex.trim().toLowerCase();
    if (text.startsWith('0x')) text = text.substring(2);
    if (text.isEmpty) return null;
    return int.tryParse(text, radix: 16);
  }

  static List<WalletBalance> evmBalances({
    required String nativeHex,
    required String nativeName,
    required List<({String symbol, String name, int decimals, String hex})>
    tokens,
    String? nativeBadge,
  }) {
    final out = <WalletBalance>[
      WalletBalance(
        symbol: 'ETH',
        name: nativeName,
        amount: fromBaseUnits(parseHexAmount(nativeHex), 18),
        badge: nativeBadge,
      ),
    ];
    final summed = <String, WalletBalance>{};
    for (final token in tokens) {
      final amount = fromBaseUnits(parseHexAmount(token.hex), token.decimals);
      if (amount <= dust) continue;
      final key = '${token.symbol}|${token.name}';
      final existing = summed[key];
      if (existing == null) {
        summed[key] = WalletBalance(
          symbol: token.symbol,
          name: token.name,
          amount: amount,
        );
      } else {
        summed[key] = existing.copyWith(amount: existing.amount + amount);
      }
    }
    out.addAll(summed.values);
    return out;
  }

  static int solanaLamports(Object? decoded) {
    if (decoded is! Map) {
      throw ChainBalanceException('Risposta Solana non valida.');
    }
    final result = decoded['result'];
    if (result is! Map || result['value'] is! num) {
      throw ChainBalanceException('Risposta Solana non valida.');
    }
    return (result['value'] as num).toInt();
  }

  static List<dynamic> solanaAccountList(Object? decoded) {
    if (decoded is! Map) {
      throw ChainBalanceException('Risposta Solana non valida.');
    }
    final result = decoded['result'];
    if (result is! Map || result['value'] is! List) {
      throw ChainBalanceException('Risposta Solana non valida.');
    }
    return result['value'] as List;
  }

  static List<WalletBalance> solanaBalances({
    required int lamports,
    required List<dynamic> tokenAccounts,
  }) {
    final totals = <String, _Agg>{};
    for (final item in tokenAccounts) {
      final parsed = _parsedInfo(item);
      if (parsed == null) continue;
      final mint = parsed['mint']?.toString() ?? '';
      final tokenAmount = parsed['tokenAmount'];
      if (tokenAmount is! Map) continue;
      final amount = _uiAmount(Map<String, dynamic>.from(tokenAmount));
      if (amount == null || amount <= dust) continue;
      final known = splMints[mint];
      final embedded = _embeddedSymbol(parsed);
      final String symbol;
      final String name;
      if (known != null) {
        symbol = known;
        name = known == 'SOL' ? 'Wrapped SOL' : known;
      } else if (embedded != null) {
        symbol = embedded;
        name = embedded;
      } else {
        continue;
      }
      final key = '$symbol|$name';
      final agg = totals[key];
      if (agg == null) {
        totals[key] = _Agg(symbol, name, amount);
      } else {
        agg.amount += amount;
      }
    }
    final out = <WalletBalance>[
      WalletBalance(
        symbol: 'SOL',
        name: 'Solana',
        amount: lamports / 1000000000,
      ),
    ];
    final rows = totals.values.toList()
      ..sort((a, b) => a.symbol.compareTo(b.symbol));
    for (final row in rows) {
      out.add(
        WalletBalance(symbol: row.symbol, name: row.name, amount: row.amount),
      );
    }
    return out;
  }

  static Map<String, dynamic>? _parsedInfo(Object? item) {
    if (item is! Map) return null;
    final account = item['account'];
    if (account is! Map) return null;
    final data = account['data'];
    if (data is! Map) return null;
    final parsed = data['parsed'];
    if (parsed is! Map) return null;
    final info = parsed['info'];
    if (info is! Map) return null;
    return Map<String, dynamic>.from(info);
  }

  static String? _embeddedSymbol(Map<String, dynamic> info) {
    final direct = info['symbol'];
    final fromDirect = _cleanSymbol(direct?.toString());
    if (fromDirect != null) return fromDirect;
    final extensions = info['extensions'];
    if (extensions is! List) return null;
    for (final extension in extensions) {
      if (extension is! Map) continue;
      final state = extension['state'];
      if (state is Map) {
        final symbol = _cleanSymbol(state['symbol']?.toString());
        if (symbol != null) return symbol;
      }
    }
    return null;
  }

  static String? _cleanSymbol(String? raw) {
    if (raw == null) return null;
    final symbol = raw.trim().toUpperCase();
    if (!RegExp(r'^[A-Z0-9]{2,15}$').hasMatch(symbol)) return null;
    return symbol;
  }

  static double? _uiAmount(Map<String, dynamic> tokenAmount) {
    final ui = tokenAmount['uiAmount'];
    if (ui is num) return ui.toDouble();
    final text = tokenAmount['uiAmountString']?.toString();
    if (text != null) {
      final parsed = double.tryParse(text);
      if (parsed != null) return parsed;
    }
    final raw = tokenAmount['amount']?.toString();
    final decimals = tokenAmount['decimals'];
    if (raw == null || decimals is! num) return null;
    final units = BigInt.tryParse(raw);
    if (units == null) return null;
    return fromBaseUnits(units, decimals.toInt());
  }

  static WalletBalance bitcoinBalance(Object? decoded) {
    if (decoded is! Map) {
      throw ChainBalanceException('Risposta Bitcoin non valida.');
    }
    final stats = decoded['chain_stats'];
    if (stats is! Map) {
      throw ChainBalanceException('Risposta Bitcoin non valida.');
    }
    final funded = stats['funded_txo_sum'];
    final spent = stats['spent_txo_sum'];
    if (funded is! num || spent is! num) {
      throw ChainBalanceException('Risposta Bitcoin non valida.');
    }
    final sats = funded - spent;
    final amount = (sats <= 0 ? 0 : sats) / 100000000;
    return WalletBalance(symbol: 'BTC', name: 'Bitcoin', amount: amount);
  }

  static List<WalletBalance> hyperliquidBalances({
    required Object? perps,
    required Object? spot,
  }) {
    if (perps is! Map) {
      throw ChainBalanceException('Risposta Hyperliquid non valida.');
    }
    final margin = perps['marginSummary'];
    if (margin is! Map) {
      throw ChainBalanceException('Risposta Hyperliquid non valida.');
    }
    final accountValue = double.tryParse(
      margin['accountValue']?.toString() ?? '',
    );
    if (accountValue == null) {
      throw ChainBalanceException('Risposta Hyperliquid non valida.');
    }
    final out = <WalletBalance>[
      WalletBalance(
        symbol: 'USDC',
        name: 'Hyperliquid perps',
        amount: accountValue < 0 ? 0 : accountValue,
        badge: 'Hyperliquid',
      ),
    ];
    if (spot is! Map || spot['balances'] is! List) {
      throw ChainBalanceException('Risposta Hyperliquid non valida.');
    }
    final rows = <WalletBalance>[];
    for (final item in spot['balances'] as List) {
      if (item is! Map) continue;
      final coin = _cleanSymbol(item['coin']?.toString());
      final total = double.tryParse(item['total']?.toString() ?? '');
      if (coin == null || total == null || total <= 0) continue;
      final holdText = item['hold']?.toString();
      if (holdText != null && holdText.isNotEmpty) {
        final hold = double.tryParse(holdText);
        if (hold == null || !hold.isFinite) continue;
      }
      rows.add(
        WalletBalance(
          symbol: coin,
          name: coin,
          amount: total,
          badge: 'Hyperliquid',
        ),
      );
    }
    rows.sort((a, b) => a.symbol.compareTo(b.symbol));
    out.addAll(rows);
    return out;
  }

  /// Blockscout token-balances array, or an Ethplorer getAddressInfo object.
  static List<WalletBalance> erc20FromIndexer(Object? decoded) {
    if (decoded is List) return _fromBlockscout(decoded);
    if (decoded is Map &&
        (decoded.containsKey('tokens') || decoded.containsKey('ETH'))) {
      return _fromEthplorer(decoded);
    }
    throw ChainBalanceException('Risposta token non valida.');
  }

  static const double unpricedDust = 0.0001;

  static List<WalletBalance> _fromBlockscout(List<dynamic> items) {
    final found = <_Found>[];
    for (final item in items) {
      if (item is! Map) continue;
      final tokenId = item['token_id'];
      if (tokenId != null && tokenId.toString().isNotEmpty) continue;
      final token = item['token'];
      if (token is! Map) continue;
      final type = token['type']?.toString() ?? '';
      if (type != 'ERC-20') continue;
      final symbol = indexerSymbol(token['symbol']?.toString());
      if (symbol == null) continue;
      final decimals = int.tryParse(token['decimals']?.toString() ?? '');
      if (decimals == null || decimals < 0 || decimals > 36) continue;
      final raw = BigInt.tryParse(item['value']?.toString() ?? '');
      if (raw == null || raw <= BigInt.zero) continue;
      final amount = fromBaseUnits(raw, decimals);
      if (amount <= 0) continue;
      final hasRate = _positiveRate(token['exchange_rate']);
      if (amount < unpricedDust && !hasRate) continue;
      final holders =
          int.tryParse(token['holders_count']?.toString() ?? '') ?? 0;
      found.add(
        _Found(
          symbol,
          indexerName(token['name']?.toString(), symbol),
          amount,
          holders,
          hasRate,
        ),
      );
    }
    return _finalizeTokens(found);
  }

  static List<WalletBalance> _fromEthplorer(Map<dynamic, dynamic> decoded) {
    final tokens = decoded['tokens'];
    final found = <_Found>[];
    if (tokens is List) {
      for (final item in tokens) {
        if (item is! Map) continue;
        final info = item['tokenInfo'];
        if (info is! Map) continue;
        final symbol = indexerSymbol(info['symbol']?.toString());
        if (symbol == null) continue;
        final decimals = int.tryParse(info['decimals']?.toString() ?? '');
        if (decimals == null || decimals < 0 || decimals > 36) continue;
        final rawText =
            item['rawBalance']?.toString() ?? item['balance']?.toString();
        if (rawText == null || rawText.isEmpty) continue;
        final whole = rawText.split('.').first;
        final raw = BigInt.tryParse(whole);
        if (raw == null || raw <= BigInt.zero) continue;
        final amount = fromBaseUnits(raw, decimals);
        if (amount <= 0) continue;
        final hasRate = _positiveRate(info['price']);
        if (amount < unpricedDust && !hasRate) continue;
        final holders =
            int.tryParse(
              info['holdersCount']?.toString() ??
                  item['holdersCount']?.toString() ??
                  '',
            ) ??
            0;
        found.add(
          _Found(
            symbol,
            indexerName(info['name']?.toString(), symbol),
            amount,
            holders,
            hasRate,
          ),
        );
      }
    } else if (!decoded.containsKey('ETH')) {
      throw ChainBalanceException('Risposta token non valida.');
    }
    return _finalizeTokens(found);
  }

  static List<WalletBalance> _finalizeTokens(List<_Found> found) {
    final best = <String, int>{};
    for (var i = 0; i < found.length; i++) {
      final prev = best[found[i].symbol];
      if (prev == null || _beats(found[i], found[prev])) {
        best[found[i].symbol] = i;
      }
    }
    final priceable = <int>{};
    for (final index in best.values) {
      final row = found[index];
      final trusted =
          (row.hasRate || row.holders >= 100) && row.amount >= unpricedDust;
      if (trusted) priceable.add(index);
    }
    final order = List<int>.generate(found.length, (i) => i);
    order.sort((a, b) {
      final rank = _tokenRank(
        found[a].symbol,
      ).compareTo(_tokenRank(found[b].symbol));
      if (rank != 0) return rank;
      final symbol = found[a].symbol.compareTo(found[b].symbol);
      if (symbol != 0) return symbol;
      return found[a].name.compareTo(found[b].name);
    });
    return [
      for (final index in order)
        WalletBalance(
          symbol: found[index].symbol,
          name: found[index].name,
          amount: found[index].amount,
          priceable: priceable.contains(index),
        ),
    ];
  }

  /// Named holdings stay near the top. Everything else is still included.
  static int _tokenRank(String symbol) {
    const ranked = ['USDC', 'USDT', 'PEPE', 'MYSTERY', 'TOKI', 'HOODRAT'];
    final index = ranked.indexOf(symbol);
    return index < 0 ? ranked.length : index;
  }

  static bool _beats(_Found row, _Found other) {
    if (row.holders != other.holders) return row.holders > other.holders;
    if (row.hasRate != other.hasRate) return row.hasRate;
    return row.amount > other.amount;
  }

  static bool _positiveRate(Object? value) {
    if (value is Map) return _positiveRate(value['rate']);
    if (value is bool || value == null) return false;
    final rate = value is num
        ? value.toDouble()
        : double.tryParse(value.toString());
    return rate != null && rate > 0 && rate.isFinite;
  }

  static String? indexerSymbol(String? raw) {
    if (raw == null) return null;
    var symbol = raw.trim().toUpperCase();
    if (symbol.startsWith(r'$')) symbol = symbol.substring(1);
    symbol = symbol.replaceAll(' ', '');
    if (!RegExp(r'^[A-Z0-9]{2,20}$').hasMatch(symbol)) return null;
    return symbol;
  }

  static String indexerName(String? raw, String symbol) {
    final name = raw?.trim() ?? '';
    if (name.isEmpty) return symbol;
    if (name.length <= 64) return name;
    return '${name.substring(0, 61)}...';
  }

  void dispose() {
    _client.close();
  }
}

class _Erc20 {
  final String contract;
  final String symbol;
  final String name;
  final int decimals;

  const _Erc20(this.contract, this.symbol, this.name, this.decimals);
}

class _Found {
  final String symbol;
  final String name;
  final double amount;
  final int holders;
  final bool hasRate;

  _Found(this.symbol, this.name, this.amount, this.holders, this.hasRate);
}

class _Agg {
  final String symbol;
  final String name;
  double amount;

  _Agg(this.symbol, this.name, this.amount);
}

class ChainBalanceException implements Exception {
  final String message;

  ChainBalanceException(this.message);

  @override
  String toString() => message;
}
