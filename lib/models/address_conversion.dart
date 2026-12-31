import 'watched_address.dart';

/// One token that will be copied into a manual holding.
class AddressConversionRow {
  final String symbol;
  final String name;
  final double quantity;
  final double? currentPriceEur;
  final double? currentPriceUsd;

  const AddressConversionRow({
    required this.symbol,
    required this.name,
    required this.quantity,
    this.currentPriceEur,
    this.currentPriceUsd,
  });

  bool get hasPrice => currentPriceEur != null || currentPriceUsd != null;
}

/// Tokens of one address in a conversion plan.
class AddressConversionGroup {
  final String addressId;
  final String title;
  final String chainLabel;
  final List<AddressConversionRow> rows;

  const AddressConversionGroup({
    required this.addressId,
    required this.title,
    required this.chainLabel,
    required this.rows,
  });
}

/// Freshly fetched balances ready to copy into manual holdings.
class AddressConversionPlan {
  final List<WatchedAddress> addresses;
  final List<AddressConversionGroup> groups;

  const AddressConversionPlan({
    required this.addresses,
    required this.groups,
  });

  List<String> get addressIds => [for (final a in addresses) a.id];

  List<AddressConversionRow> get allRows => [
    for (final group in groups) ...group.rows,
  ];

  List<String> get unpricedSymbols {
    final seen = <String>{};
    final out = <String>[];
    for (final row in allRows) {
      if (row.hasPrice) continue;
      if (seen.add(row.symbol)) out.add(row.symbol);
    }
    return out;
  }
}

class AddressConversionException implements Exception {
  final String message;

  const AddressConversionException(this.message);

  @override
  String toString() => message;
}
