import 'dart:convert';

import '../models/display_currency.dart';
import '../models/holding.dart';
import '../models/trade.dart';
import '../models/watched_address.dart';

/// A full local snapshot of the app data. Never uploaded.
class PortfolioBackup {
  static const int currentSchemaVersion = 1;

  final int schemaVersion;
  final DateTime exportedAt;
  final DisplayCurrency displayCurrency;
  final List<Holding> holdings;
  final List<WatchedAddress> watchedAddresses;
  final List<Trade> trades;

  const PortfolioBackup({
    required this.schemaVersion,
    required this.exportedAt,
    required this.displayCurrency,
    required this.holdings,
    required this.watchedAddresses,
    required this.trades,
  });

  factory PortfolioBackup.create({
    required DisplayCurrency displayCurrency,
    required List<Holding> holdings,
    required List<WatchedAddress> watchedAddresses,
    required List<Trade> trades,
    DateTime? now,
  }) {
    return PortfolioBackup(
      schemaVersion: currentSchemaVersion,
      exportedAt: (now ?? DateTime.now()).toUtc(),
      displayCurrency: displayCurrency,
      holdings: List<Holding>.from(holdings),
      watchedAddresses: List<WatchedAddress>.from(watchedAddresses),
      trades: List<Trade>.from(trades),
    );
  }

  /// `crypto_portfolio_backup_YYYY-MM-DD.json` in the user's local date.
  static String fileName([DateTime? localDate]) {
    final day = (localDate ?? DateTime.now()).toLocal();
    String two(int v) => v.toString().padLeft(2, '0');
    return 'crypto_portfolio_backup_'
        '${day.year}-${two(day.month)}-${two(day.day)}.json';
  }

  Map<String, dynamic> toJson() => {
    'schemaVersion': schemaVersion,
    'exportedAt': exportedAt.toUtc().toIso8601String(),
    'displayCurrency': displayCurrency.code,
    'holdings': holdings.map((h) => h.toJson()).toList(),
    'watchedAddresses': watchedAddresses.map((w) => w.toJson()).toList(),
    'trades': trades.map((t) => t.toJson()).toList(),
  };

  String encode() => const JsonEncoder.withIndent('  ').convert(toJson());

  /// Throws [FormatException] when the file is not a supported backup.
  static PortfolioBackup decode(String raw) {
    final Object? decoded;
    try {
      decoded = jsonDecode(raw);
    } on FormatException {
      throw const FormatException('Backup non valido.');
    }
    if (decoded is! Map) {
      throw const FormatException('Backup non valido.');
    }
    final json = Map<String, dynamic>.from(decoded);
    final version = json['schemaVersion'];
    if (version is! num || version.toInt() != currentSchemaVersion) {
      throw const FormatException('Versione del backup non supportata.');
    }
    if (json.containsKey('holdings') && json['holdings'] is! List) {
      throw const FormatException('Backup non valido.');
    }
    if (json.containsKey('watchedAddresses') &&
        json['watchedAddresses'] is! List) {
      throw const FormatException('Backup non valido.');
    }
    if (json.containsKey('trades') && json['trades'] is! List) {
      throw const FormatException('Backup non valido.');
    }

    DateTime exportedAt;
    final rawTime = json['exportedAt'];
    if (rawTime is String && rawTime.isNotEmpty) {
      final parsed = DateTime.tryParse(rawTime);
      if (parsed == null) {
        throw const FormatException('Backup non valido.');
      }
      exportedAt = parsed.toUtc();
    } else {
      throw const FormatException('Backup non valido.');
    }

    final holdings = <Holding>[];
    final rawHoldings = json['holdings'];
    if (rawHoldings is List) {
      for (final item in rawHoldings) {
        if (item is! Map) continue;
        try {
          holdings.add(Holding.fromJson(Map<String, dynamic>.from(item)));
        } catch (_) {
          // Skip a corrupt row instead of rejecting the whole backup.
        }
      }
    }

    final watched = <WatchedAddress>[];
    final rawWatched = json['watchedAddresses'];
    if (rawWatched is List) {
      for (final item in rawWatched) {
        if (item is! Map) continue;
        try {
          watched.add(
            WatchedAddress.fromJson(Map<String, dynamic>.from(item)),
          );
        } catch (_) {}
      }
    }

    final trades = <Trade>[];
    final rawTrades = json['trades'];
    if (rawTrades is List) {
      for (final item in rawTrades) {
        if (item is! Map) continue;
        try {
          trades.add(Trade.fromJson(Map<String, dynamic>.from(item)));
        } catch (_) {}
      }
    }

    return PortfolioBackup(
      schemaVersion: version.toInt(),
      exportedAt: exportedAt,
      displayCurrency: DisplayCurrency.fromCode(
        json['displayCurrency'] as String?,
      ),
      holdings: holdings,
      watchedAddresses: watched,
      trades: trades,
    );
  }
}
