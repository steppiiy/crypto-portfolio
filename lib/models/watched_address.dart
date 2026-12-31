import 'chain_kind.dart';
import 'ethereum_token_display.dart';
import 'wallet_balance.dart';

/// A public address whose balances are refreshed locally. No keys are stored.
class WatchedAddress {
  final ChainKind chain;
  final String address;
  final String? label;
  final List<WalletBalance> balances;
  final String? error;
  final DateTime? updatedAt;

  const WatchedAddress({
    required this.chain,
    required this.address,
    this.label,
    this.balances = const [],
    this.error,
    this.updatedAt,
  });

  String get id => idFor(chain, address);

  static String idFor(ChainKind chain, String canonicalAddress) =>
      '${chain.name}:$canonicalAddress';

  String get displayTitle {
    final text = label?.trim();
    if (text != null && text.isNotEmpty) return text;
    return shortAddress;
  }

  String get shortAddress {
    if (address.length <= 14) return address;
    return '${address.substring(0, 6)}…${address.substring(address.length - 4)}';
  }

  /// Tokens the UI actually shows, excluding Ethereum airdrop spam and
  /// zero amounts. These are the balances that can be copied to manual holdings.
  List<WalletBalance> get displayedBalances {
    final rows = chain == ChainKind.ethereum
        ? EthereumTokenDisplay.shown(balances)
        : balances;
    return [for (final balance in rows) if (balance.amount > 0) balance];
  }

  static const Object _unset = Object();

  WatchedAddress copyWith({
    String? label,
    List<WalletBalance>? balances,
    Object? error = _unset,
    DateTime? updatedAt,
  }) {
    return WatchedAddress(
      chain: chain,
      address: address,
      label: label ?? this.label,
      balances: balances ?? this.balances,
      error: identical(error, _unset) ? this.error : error as String?,
      updatedAt: updatedAt ?? this.updatedAt,
    );
  }

  factory WatchedAddress.fromJson(Map<String, dynamic> json) {
    final chain = ChainKind.tryParse(json['chain'] as String?);
    if (chain == null) {
      throw const FormatException('Catena sconosciuta');
    }
    final address = json['address'] as String;
    final rawBalances = json['balances'];
    final balances = <WalletBalance>[];
    if (rawBalances is List) {
      for (final item in rawBalances) {
        if (item is Map) {
          balances.add(WalletBalance.fromJson(Map<String, dynamic>.from(item)));
        }
      }
    }
    DateTime? updatedAt;
    final rawTime = json['updatedAt'];
    if (rawTime is String && rawTime.isNotEmpty) {
      updatedAt = DateTime.tryParse(rawTime);
    }
    final label = json['label'] as String?;
    return WatchedAddress(
      chain: chain,
      address: address,
      label: label == null || label.trim().isEmpty ? null : label,
      balances: balances,
      error: json['error'] as String?,
      updatedAt: updatedAt,
    );
  }

  Map<String, dynamic> toJson() => {
    'chain': chain.name,
    'address': address,
    'label': label,
    'balances': balances.map((b) => b.toJson()).toList(),
    'error': error,
    'updatedAt': updatedAt?.toUtc().toIso8601String(),
  };
}
