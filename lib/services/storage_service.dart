import 'dart:convert';

import 'package:shared_preferences/shared_preferences.dart';

import '../models/display_currency.dart';
import '../models/holding.dart';
import '../models/trade.dart';
import '../models/watched_address.dart';

/// Persist holdings and watched public addresses as JSON in SharedPreferences.
///
/// Last known EUR and USD prices are stored so a failed refresh still has
/// numbers to show. The display currency is stored too.
class StorageService {
  static const String _keyHoldings = 'holdings_v1';
  static const String _keyCurrency = 'display_currency_v1';
  static const String _keyWatched = 'watched_addresses_v1';
  static const String _keyTrades = 'trades_v1';

  Future<List<Holding>> loadHoldings() async {
    final prefs = await SharedPreferences.getInstance();
    final raw = prefs.getString(_keyHoldings);
    if (raw == null || raw.isEmpty) return [];
    final list = jsonDecode(raw) as List<dynamic>;
    return list
        .map((e) => Holding.fromJson(e as Map<String, dynamic>))
        .toList();
  }

  Future<void> saveHoldings(List<Holding> holdings) async {
    final prefs = await SharedPreferences.getInstance();
    final encoded = jsonEncode(holdings.map((h) => h.toJson()).toList());
    await prefs.setString(_keyHoldings, encoded);
  }

  Future<List<WatchedAddress>> loadWatched() async {
    final prefs = await SharedPreferences.getInstance();
    final raw = prefs.getString(_keyWatched);
    if (raw == null || raw.isEmpty) return [];
    final list = jsonDecode(raw) as List<dynamic>;
    final out = <WatchedAddress>[];
    for (final item in list) {
      if (item is! Map) continue;
      try {
        out.add(WatchedAddress.fromJson(Map<String, dynamic>.from(item)));
      } catch (_) {
        // Skip a corrupt row instead of dropping every address.
      }
    }
    return out;
  }

  Future<void> saveWatched(List<WatchedAddress> watched) async {
    final prefs = await SharedPreferences.getInstance();
    final encoded = jsonEncode(watched.map((w) => w.toJson()).toList());
    await prefs.setString(_keyWatched, encoded);
  }

  Future<DisplayCurrency> loadCurrency() async {
    final prefs = await SharedPreferences.getInstance();
    return DisplayCurrency.fromCode(prefs.getString(_keyCurrency));
  }

  Future<void> saveCurrency(DisplayCurrency currency) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(_keyCurrency, currency.code);
  }

  Future<List<Trade>> loadTrades() async {
    final prefs = await SharedPreferences.getInstance();
    final raw = prefs.getString(_keyTrades);
    if (raw == null || raw.isEmpty) return [];
    final list = jsonDecode(raw) as List<dynamic>;
    final out = <Trade>[];
    for (final item in list) {
      if (item is! Map) continue;
      try {
        out.add(Trade.fromJson(Map<String, dynamic>.from(item)));
      } catch (_) {
        // Skip a corrupt row instead of dropping every trade.
      }
    }
    return out;
  }

  Future<void> saveTrades(List<Trade> trades) async {
    final prefs = await SharedPreferences.getInstance();
    final encoded = jsonEncode(trades.map((t) => t.toJson()).toList());
    await prefs.setString(_keyTrades, encoded);
  }
}
