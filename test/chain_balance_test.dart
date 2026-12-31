import 'dart:convert';

import 'package:crypto_portfolio/models/chain_kind.dart';
import 'package:crypto_portfolio/models/ethereum_token_display.dart';
import 'package:crypto_portfolio/models/wallet_balance.dart';
import 'package:crypto_portfolio/services/chain_balance_service.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';

void main() {
  test('address format is checked per chain', () {
    expect(
      ChainKind.validate(
        ChainKind.ethereum,
        '0xd8dA6BF26964aF9D7eEd9e03E53415D37aA96045',
      ),
      isNull,
    );
    expect(
      ChainKind.canonical(
        ChainKind.ethereum,
        '0xd8dA6BF26964aF9D7eEd9e03E53415D37aA96045',
      ),
      '0xd8da6bf26964af9d7eed9e03e53415d37aa96045',
    );
    expect(ChainKind.validate(ChainKind.ethereum, '0x1234'), isNotNull);
    expect(ChainKind.validate(ChainKind.arbitrum, '0x1234'), isNotNull);
    expect(ChainKind.validate(ChainKind.hyperliquid, '0x1234'), isNotNull);
    expect(ChainKind.validate(ChainKind.hyperevm, '0x1234'), isNotNull);
    expect(
      ChainKind.validate(
        ChainKind.hyperevm,
        '0xd8dA6BF26964aF9D7eEd9e03E53415D37aA96045',
      ),
      isNull,
    );
    expect(
      ChainKind.validate(
        ChainKind.solana,
        'vines1vzrYbzLMRdu58ou5XTby4qAqVRLmqo36NKPTg',
      ),
      isNull,
    );
    expect(ChainKind.validate(ChainKind.solana, '0xnotsolana'), isNotNull);
    expect(
      ChainKind.validate(
        ChainKind.bitcoin,
        '1A1zP1eP5QGefi2DMPTfTL5SLmv7DivfNa',
      ),
      isNull,
    );
    expect(
      ChainKind.validate(
        ChainKind.bitcoin,
        'bc1qw508d6qejxtdg4y5r3zarvary0c5xw7kv8f3t4',
      ),
      isNull,
    );
    expect(
      ChainKind.validate(ChainKind.bitcoin, 'tb1qqqqqqqqqqqqqqqqqq'),
      isNotNull,
    );
    expect(ChainKind.validate(ChainKind.solana, ''), 'Inserisci un indirizzo');
  });

  test('evm balances keep arbitrum ETH separate from token dust', () {
    final rows = ChainBalanceService.evmBalances(
      nativeHex: '0xde0b6b3a7640000',
      nativeName: 'ETH su Arbitrum',
      tokens: const [
        (symbol: 'USDC', name: 'USDC su Arbitrum', decimals: 6, hex: '0xf4240'),
        (symbol: 'USDC', name: 'USDC su Arbitrum', decimals: 6, hex: '0xf4240'),
        (symbol: 'USDT', name: 'USDT su Arbitrum', decimals: 6, hex: '0x0'),
      ],
    );
    expect(rows.first.name, 'ETH su Arbitrum');
    expect(rows.first.symbol, 'ETH');
    expect(rows.first.amount, closeTo(1, 1e-9));
    expect(rows[1].symbol, 'USDC');
    expect(rows[1].amount, closeTo(2, 1e-6));
    expect(rows.any((row) => row.symbol == 'USDT'), isFalse);
  });

  test('solana parser maps known mints and skips unknown dust', () {
    final rows = ChainBalanceService.solanaBalances(
      lamports: 1500000000,
      tokenAccounts: [
        _token('EPjFWdd5AufqSSqeM2qN1xzybapC8G4wEGGkZwyTDt1v', '2500000', 6),
        _token('UnknownMint11111111111111111111111111111111', '1', 0),
        _token(
          'AnotherMint111111111111111111111111111111111',
          '5000000',
          6,
          symbol: 'BONK',
        ),
      ],
    );
    expect(rows.first.symbol, 'SOL');
    expect(rows.first.name, 'Solana');
    expect(rows.first.amount, closeTo(1.5, 1e-9));
    expect(rows.map((row) => row.symbol).toList(), ['SOL', 'BONK', 'USDC']);
    expect(rows[2].amount, closeTo(2.5, 1e-6));
    expect(rows[1].amount, closeTo(5, 1e-6));
  });

  test('bitcoin uses funded minus spent satoshis', () {
    final row = ChainBalanceService.bitcoinBalance({
      'chain_stats': {'funded_txo_sum': 250000000, 'spent_txo_sum': 100000000},
    });
    expect(row.symbol, 'BTC');
    expect(row.amount, closeTo(1.5, 1e-9));
  });

  test('hyperliquid labels perps account value and spot totals', () {
    final rows = ChainBalanceService.hyperliquidBalances(
      perps: {
        'marginSummary': {'accountValue': '2.0'},
      },
      spot: {
        'balances': [
          {'coin': 'USDC', 'total': '7.5'},
          {'coin': 'HYPE', 'total': '0.00857537'},
          {'coin': 'OMNIX', 'total': '0'},
        ],
      },
    );
    expect(rows.first.name, 'Hyperliquid perps');
    expect(rows.first.symbol, 'USDC');
    expect(rows.first.amount, 2);
    expect(rows.map((row) => row.name).toList(), [
      'Hyperliquid perps',
      'HYPE',
      'USDC',
    ]);
    expect(rows[1].symbol, 'HYPE');
    expect(rows[1].badge, 'Hyperliquid');
    expect(rows[1].amount, closeTo(0.00857537, 1e-12));
    expect(rows[2].symbol, 'USDC');
    expect(rows[2].badge, 'Hyperliquid');
    expect(rows[2].amount, 7.5);
    expect(rows.first.amount, isNot(rows[2].amount));
  });

  test('hyperliquid keeps total and still reads hold', () {
    final rows = ChainBalanceService.hyperliquidBalances(
      perps: {
        'marginSummary': {'accountValue': '2.0'},
      },
      spot: {
        'balances': [
          {'coin': 'HYPE', 'total': '3', 'hold': '1.5'},
          {'coin': 'USDC', 'total': '0', 'hold': '1'},
          {'coin': 'BAD', 'total': '4', 'hold': 'nope'},
        ],
      },
    );
    expect(rows.map((row) => row.symbol).toList(), ['USDC', 'HYPE']);
    expect(rows[1].amount, 3);
    expect(rows[1].name, 'HYPE');
  });

  test('indexer keeps memecoins and skips nfts and unpriced dust', () {
    final rows = ChainBalanceService.erc20FromIndexer([
      {
        'token': {
          'type': 'ERC-20',
          'symbol': 'USDC',
          'name': 'USDC',
          'decimals': '6',
          'exchange_rate': '1',
          'holders_count': '1000',
        },
        'token_id': null,
        'value': '37192124',
      },
      {
        'token': {
          'type': 'ERC-20',
          'symbol': 'PEPE',
          'name': 'Pepe',
          'decimals': '18',
          'exchange_rate': null,
          'holders_count': '200',
        },
        'value': '1000000000000000000',
      },
      {
        'token': {
          'type': 'ERC-20',
          'symbol': 'MYSTERY',
          'name': 'Mystery',
          'decimals': '18',
          'exchange_rate': null,
          'holders_count': '30',
        },
        'value': '5000000000000000000',
      },
      {
        'token': {
          'type': 'ERC-20',
          'symbol': 'TOKI',
          'name': 'Toki',
          'decimals': '9',
          'holders_count': '10',
        },
        'value': '2500000000',
      },
      {
        'token': {
          'type': 'ERC-20',
          'symbol': 'HOODRAT',
          'name': 'Hoodrat',
          'decimals': '9',
          'holders_count': '31',
        },
        'value': '30000000000000000',
      },
      {
        'token': {
          'type': 'ERC-20',
          'symbol': 'DUST',
          'name': 'Dust',
          'decimals': '18',
          'holders_count': '5',
        },
        'value': '1',
      },
      {
        'token': {
          'type': 'ERC-721',
          'symbol': 'NFT',
          'name': 'Nft',
          'decimals': '0',
        },
        'token_id': '1',
        'value': '1',
      },
      {
        'token': {
          'type': 'ERC-20',
          'symbol': 'ZERO',
          'name': 'Zero',
          'decimals': '18',
        },
        'value': '0',
      },
    ]);
    final symbols = rows.map((row) => row.symbol).toList();
    expect(
      symbols,
      containsAll(['USDC', 'PEPE', 'MYSTERY', 'TOKI', 'HOODRAT']),
    );
    expect(symbols, isNot(contains('DUST')));
    expect(symbols, isNot(contains('NFT')));
    expect(symbols, isNot(contains('ZERO')));
    expect(rows.first.symbol, 'USDC');
    expect(rows.first.amount, closeTo(37.192124, 1e-6));
    expect(rows.first.priceable, isTrue);
    final hood = rows.singleWhere((row) => row.symbol == 'HOODRAT');
    expect(hood.amount, closeTo(30000000, 1e-6));
    expect(hood.priceable, isFalse);
    final pepe = rows.singleWhere((row) => row.symbol == 'PEPE');
    expect(pepe.name, 'Pepe');
    expect(pepe.amount, closeTo(1, 1e-9));
    expect(pepe.priceable, isTrue);
  });

  test('ethereum uses the next public RPC and the next indexer', () async {
    final client = MockClient((request) async {
      if (request.url.host == 'ethereum.publicnode.com') {
        return http.Response('no', 500);
      }
      if (request.url.host == 'eth.blockscout.com') {
        return http.Response('no', 500);
      }
      if (request.url.host == 'eth.drpc.org') {
        final body = jsonDecode(request.body) as Map;
        expect(body['method'], 'eth_getBalance');
        return http.Response(
          jsonEncode({
            'jsonrpc': '2.0',
            'id': 1,
            'result': '0xde0b6b3a7640000',
          }),
          200,
        );
      }
      expect(request.url.host, 'api.ethplorer.io');
      return http.Response(
        jsonEncode({
          'ETH': {'balance': 1},
          'tokens': [
            {
              'tokenInfo': {
                'symbol': 'USDC',
                'name': 'USDC',
                'decimals': '6',
                'price': {'rate': 1},
                'holdersCount': 1000,
              },
              'rawBalance': '1000000',
            },
            {
              'tokenInfo': {
                'symbol': 'HOODRAT',
                'name': 'Hoodrat',
                'decimals': '9',
                'price': false,
              },
              'rawBalance': '30000000000000000',
            },
          ],
        }),
        200,
      );
    });
    final api = ChainBalanceService(client: client);
    final rows = await api.fetch(
      ChainKind.ethereum,
      '0xd8da6bf26964af9d7eed9e03e53415d37aa96045',
    );
    expect(rows.first.symbol, 'ETH');
    expect(rows.first.name, 'Ether');
    expect(rows.first.amount, closeTo(1, 1e-9));
    expect(rows.map((row) => row.symbol), containsAll(['USDC', 'HOODRAT']));
    expect(
      rows.firstWhere((row) => row.symbol == 'USDC').amount,
      closeTo(1, 1e-6),
    );
    api.dispose();
  });

  test('hyperevm native balance is HYPE on chain 999', () async {
    final client = MockClient((request) async {
      expect(request.url.host, 'rpc.hyperliquid.xyz');
      final body = jsonDecode(request.body) as List;
      expect(body[0]['method'], 'eth_chainId');
      expect(body[1]['method'], 'eth_getBalance');
      return http.Response(
        jsonEncode([
          {'jsonrpc': '2.0', 'id': 1, 'result': '0x3e7'},
          {'jsonrpc': '2.0', 'id': 2, 'result': '0x1732efba54c910'},
        ]),
        200,
      );
    });
    final api = ChainBalanceService(client: client);
    final rows = await api.fetch(
      ChainKind.hyperevm,
      '0xd8da6bf26964af9d7eed9e03e53415d37aa96045',
    );
    expect(rows, hasLength(1));
    expect(rows.single.symbol, 'HYPE');
    expect(rows.single.name, 'HYPE');
    expect(rows.single.badge, 'HyperEVM');
    expect(rows.single.amount, closeTo(0.006529929669036304, 1e-12));
    api.dispose();
  });

  test('ethereum display keeps priced and named tokens only', () {
    final rows = [
      const WalletBalance(symbol: 'ETH', name: 'Ether', amount: 1),
      const WalletBalance(
        symbol: 'LINK',
        name: 'Chainlink',
        amount: 2,
        currentPriceEur: 10,
      ),
      const WalletBalance(symbol: 'PEPE', name: 'Pepe', amount: 5),
      const WalletBalance(symbol: 'hoodrat', name: 'Hoodrat', amount: 3),
      const WalletBalance(symbol: 'MYSTERY', name: 'Mystery', amount: 9),
      const WalletBalance(symbol: 'TOKI', name: 'Toki', amount: 1),
      const WalletBalance(symbol: 'HYPE', name: 'Hype', amount: 1),
      const WalletBalance(symbol: 'USDC', name: 'USDC', amount: 4),
      const WalletBalance(symbol: 'USDT', name: 'Tether', amount: 8),
      const WalletBalance(symbol: 'SPAM', name: 'Airdrop', amount: 1000000),
      const WalletBalance(symbol: 'DUST', name: 'Dust coin', amount: 7),
    ];
    final shown = EthereumTokenDisplay.shown(rows);
    expect(shown.map((row) => row.symbol.toUpperCase()).toList(), [
      'ETH',
      'LINK',
      'PEPE',
      'HOODRAT',
      'MYSTERY',
      'TOKI',
      'HYPE',
      'USDC',
      'USDT',
    ]);
    expect(EthereumTokenDisplay.hiddenUnpriced(rows), 2);
    expect(
      EthereumTokenDisplay.hiddenLabel(2),
      'Nascosti 2 token senza prezzo.',
    );
    expect(EthereumTokenDisplay.visible(rows[1]), isTrue);
    expect(EthereumTokenDisplay.visible(rows.last), isFalse);
  });
}

Map<String, Object> _token(
  String mint,
  String amount,
  int decimals, {
  String? symbol,
}) {
  final info = <String, Object>{
    'mint': mint,
    'tokenAmount': {
      'amount': amount,
      'decimals': decimals,
      'uiAmountString': (BigInt.parse(amount) / BigInt.from(10).pow(decimals))
          .toString(),
    },
  };
  if (symbol != null) info['symbol'] = symbol;
  return {
    'account': {
      'data': {
        'parsed': {'info': info},
      },
    },
  };
}
