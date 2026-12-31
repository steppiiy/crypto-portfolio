import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../format/money.dart';
import '../format/numbers.dart';
import '../models/display_currency.dart';
import '../models/holding.dart';
import '../models/wallet_balance.dart';
import '../providers/portfolio_provider.dart';
import '../widgets/portfolio_chart.dart';
import 'edit_holding_screen.dart';

/// Chart and details of one single position.
///
/// A manual holding is followed by its [coinId], so editing its quantity
/// updates this screen and its chart live. A watched-address balance is
/// followed by address id + symbol and is read-only here.
class HoldingDetailScreen extends StatelessWidget {
  final String? coinId;
  final String? addressId;
  final String? watchedSymbol;

  const HoldingDetailScreen.manual({super.key, required String this.coinId})
    : addressId = null,
      watchedSymbol = null;

  const HoldingDetailScreen.watched({
    super.key,
    required String this.addressId,
    required String symbol,
  }) : coinId = null,
       watchedSymbol = symbol;

  bool get _isManual => coinId != null;

  @override
  Widget build(BuildContext context) {
    final portfolio = context.watch<PortfolioProvider>();
    final position = _resolve(portfolio);
    final theme = Theme.of(context);

    if (position == null) {
      return Scaffold(
        appBar: AppBar(title: const Text('Dettaglio')),
        body: Center(
          child: Padding(
            padding: const EdgeInsets.all(24),
            child: Text(
              'Questo holding non è più nel portfolio.',
              textAlign: TextAlign.center,
              style: theme.textTheme.bodyLarge,
            ),
          ),
        ),
      );
    }

    final currency = portfolio.currency;
    final price = position.price;
    final value = price == null ? null : price * position.quantity;

    return Scaffold(
      appBar: AppBar(
        title: Text(position.symbol),
        actions: [
          if (_isManual) ...[
            IconButton(
              tooltip: 'Modifica quantità',
              icon: const Icon(Icons.edit_outlined),
              onPressed: () => _edit(context, position.holding!),
            ),
            IconButton(
              tooltip: 'Elimina',
              icon: Icon(Icons.delete_outline, color: theme.colorScheme.error),
              onPressed: () => _delete(context, position),
            ),
          ],
        ],
      ),
      body: ListView(
        padding: const EdgeInsets.only(bottom: 24),
        children: [
          Card(
            margin: const EdgeInsets.fromLTRB(12, 12, 12, 4),
            child: Padding(
              padding: const EdgeInsets.all(16),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      _Avatar(
                        imageUrl: position.imageUrl,
                        symbol: position.symbol,
                      ),
                      const SizedBox(width: 12),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              position.name,
                              style: theme.textTheme.titleLarge?.copyWith(
                                fontWeight: FontWeight.w600,
                              ),
                            ),
                            Text(
                              '${position.symbol} · ${position.source}',
                              style: theme.textTheme.bodySmall?.copyWith(
                                color: theme.colorScheme.onSurfaceVariant,
                              ),
                            ),
                          ],
                        ),
                      ),
                      const SizedBox(width: 8),
                      SegmentedButton<DisplayCurrency>(
                        style: SegmentedButton.styleFrom(
                          visualDensity: VisualDensity.compact,
                          padding: const EdgeInsets.symmetric(horizontal: 8),
                        ),
                        showSelectedIcon: false,
                        segments: const [
                          ButtonSegment(
                            value: DisplayCurrency.eur,
                            label: Text('EUR'),
                          ),
                          ButtonSegment(
                            value: DisplayCurrency.usd,
                            label: Text('USD'),
                          ),
                        ],
                        selected: {currency},
                        onSelectionChanged: (selected) =>
                            portfolio.setCurrency(selected.first),
                      ),
                    ],
                  ),
                  const SizedBox(height: 16),
                  Text(
                    value == null ? '—' : formatMoney(value, currency),
                    style: theme.textTheme.headlineMedium?.copyWith(
                      fontWeight: FontWeight.bold,
                      color: theme.colorScheme.primary,
                    ),
                  ),
                  const SizedBox(height: 8),
                  _InfoLine(
                    label: 'Quantità',
                    value:
                        '${formatQtyPrecise(position.quantity)} ${position.symbol}',
                  ),
                  _InfoLine(
                    label: 'Prezzo unitario',
                    value: price == null
                        ? 'non disponibile'
                        : formatMoney(price, currency),
                  ),
                ],
              ),
            ),
          ),
          PortfolioChart(
            currency: currency,
            holdings: [
              Holding(
                coinId: position.symbol,
                symbol: position.symbol,
                name: position.name,
                quantity: position.quantity,
              ),
            ],
            reloadToken: portfolio.historyToken,
            title: 'Andamento di ${position.symbol}',
            subtitle: 'La tua quantità × chiusure Binance',
            load: (range) => portfolio.loadHoldingHistory(
              symbol: position.symbol,
              quantity: position.quantity,
              range: range,
            ),
          ),
          if (_isManual)
            Padding(
              padding: const EdgeInsets.fromLTRB(12, 12, 12, 0),
              child: Row(
                children: [
                  Expanded(
                    child: FilledButton.tonalIcon(
                      onPressed: () => _edit(context, position.holding!),
                      icon: const Icon(Icons.edit_outlined),
                      label: const Text('Modifica quantità'),
                    ),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: OutlinedButton.icon(
                      onPressed: () => _delete(context, position),
                      icon: const Icon(Icons.delete_outline),
                      label: const Text('Elimina'),
                    ),
                  ),
                ],
              ),
            ),
        ],
      ),
    );
  }

  _Position? _resolve(PortfolioProvider portfolio) {
    if (_isManual) {
      for (final holding in portfolio.holdings) {
        if (holding.coinId == coinId) {
          return _Position(
            symbol: holding.symbol.toUpperCase(),
            name: holding.name,
            quantity: holding.quantity,
            price: holding.priceFor(portfolio.currency),
            imageUrl: holding.imageUrl,
            source: 'inserito a mano',
            holding: holding,
          );
        }
      }
      return null;
    }
    for (final address in portfolio.watched) {
      if (address.id != addressId) continue;
      for (final WalletBalance balance in address.balances) {
        if (balance.symbol.toUpperCase() != watchedSymbol!.toUpperCase()) {
          continue;
        }
        return _Position(
          symbol: balance.symbol.toUpperCase(),
          name: balance.name,
          quantity: balance.amount,
          price: balance.priceable
              ? balance.priceFor(portfolio.currency)
              : null,
          imageUrl: null,
          source: 'indirizzo ${address.displayTitle}',
        );
      }
    }
    return null;
  }

  void _edit(BuildContext context, Holding holding) {
    Navigator.push(
      context,
      MaterialPageRoute(builder: (_) => EditHoldingScreen(holding: holding)),
    );
  }

  Future<void> _delete(BuildContext context, _Position position) async {
    final holding = position.holding;
    if (holding == null) return;
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Elimina holding'),
        content: Text('Vuoi eliminare ${holding.name} dal portfolio?'),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: const Text('Annulla'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(ctx, true),
            child: const Text('Elimina'),
          ),
        ],
      ),
    );
    if (ok != true || !context.mounted) return;
    final navigator = Navigator.of(context);
    final messenger = ScaffoldMessenger.of(context);
    await context.read<PortfolioProvider>().removeHolding(holding.coinId);
    navigator.pop();
    messenger.showSnackBar(SnackBar(content: Text('${holding.name} eliminato')));
  }
}

class _Position {
  final String symbol;
  final String name;
  final double quantity;
  final double? price;
  final String? imageUrl;
  final String source;
  final Holding? holding;

  const _Position({
    required this.symbol,
    required this.name,
    required this.quantity,
    required this.price,
    required this.imageUrl,
    required this.source,
    this.holding,
  });
}

class _InfoLine extends StatelessWidget {
  final String label;
  final String value;

  const _InfoLine({required this.label, required this.value});

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 3),
      child: Row(
        children: [
          Expanded(
            child: Text(
              label,
              style: theme.textTheme.bodyMedium?.copyWith(
                color: theme.colorScheme.onSurfaceVariant,
              ),
            ),
          ),
          const SizedBox(width: 8),
          Flexible(
            child: Text(
              value,
              textAlign: TextAlign.right,
              style: theme.textTheme.bodyLarge?.copyWith(
                fontWeight: FontWeight.w600,
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _Avatar extends StatelessWidget {
  final String? imageUrl;
  final String symbol;

  const _Avatar({required this.imageUrl, required this.symbol});

  @override
  Widget build(BuildContext context) {
    if (imageUrl != null && imageUrl!.isNotEmpty) {
      return CircleAvatar(
        backgroundColor: Colors.transparent,
        backgroundImage: NetworkImage(imageUrl!),
        onBackgroundImageError: (_, _) {},
      );
    }
    final label = symbol.isEmpty
        ? '?'
        : (symbol.length > 2 ? symbol.substring(0, 2) : symbol);
    return CircleAvatar(
      child: Text(
        label,
        style: const TextStyle(fontSize: 12, fontWeight: FontWeight.bold),
      ),
    );
  }
}
