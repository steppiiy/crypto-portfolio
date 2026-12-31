import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../format/money.dart';
import '../format/numbers.dart';
import '../models/display_currency.dart';
import '../models/trade.dart';
import '../providers/portfolio_provider.dart';
import '../services/trade_ledger.dart';
import 'edit_trade_screen.dart';

Color pnlColor(BuildContext context, double? value) {
  final dark = Theme.of(context).brightness == Brightness.dark;
  if (value == null || value.abs() < 0.005) {
    return Theme.of(context).colorScheme.onSurfaceVariant;
  }
  if (value > 0) {
    return dark ? Colors.green.shade300 : Colors.green.shade700;
  }
  return dark ? Colors.red.shade300 : Colors.red.shade700;
}

String signedMoney(double value, DisplayCurrency currency) {
  final text = formatMoney(value, currency);
  return value > 0.004 ? '+$text' : text;
}

/// Compravendite: recorded buys and sells, average cost and profit.
class TradesScreen extends StatelessWidget {
  const TradesScreen({super.key});

  void _openEditor(BuildContext context, {Trade? trade, String? symbol}) {
    Navigator.push(
      context,
      MaterialPageRoute(
        builder: (_) => EditTradeScreen(trade: trade, initialSymbol: symbol),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text('Compravendite'),
        centerTitle: true,
        actions: [
          IconButton(
            tooltip: 'Aggiorna prezzi',
            icon: const Icon(Icons.refresh),
            onPressed: () => context.read<PortfolioProvider>().refreshPrices(
              userInitiated: true,
            ),
          ),
        ],
      ),
      floatingActionButton: FloatingActionButton.extended(
        onPressed: () => _openEditor(context),
        icon: const Icon(Icons.add),
        label: const Text('Nuova'),
      ),
      body: Consumer<PortfolioProvider>(
        builder: (context, portfolio, _) {
          final trades = portfolio.trades;
          final currency = portfolio.currency;
          TradeLedgerResult? ledger;
          String? ledgerError;
          try {
            ledger = portfolio.tradeLedger;
          } catch (_) {
            ledgerError = 'Impossibile calcolare i profitti.';
          }
          final sorted = TradeLedger.chronological(trades).reversed.toList();
          final children = <Widget>[
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 12, 16, 4),
              child: Center(
                child: SegmentedButton<DisplayCurrency>(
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
                  showSelectedIcon: false,
                  onSelectionChanged: (value) =>
                      portfolio.setCurrency(value.first),
                ),
              ),
            ),
            if (!portfolio.ready)
              const Padding(
                padding: EdgeInsets.symmetric(vertical: 48),
                child: Center(child: CircularProgressIndicator()),
              )
            else if (trades.isEmpty)
              _EmptyTrades(onAdd: () => _openEditor(context))
            else ...[
              if (ledgerError != null)
                Padding(
                  padding: const EdgeInsets.all(16),
                  child: Text(ledgerError),
                ),
              if (ledger != null) _TotalsCard(ledger.totals, currency),
              if (ledger != null && ledger.assets.isNotEmpty) ...[
                const _Title('Per moneta'),
                for (final asset in ledger.assets)
                  _AssetCard(
                    asset: asset,
                    currency: currency,
                    onAdd: () => _openEditor(context, symbol: asset.symbol),
                  ),
              ],
              const _Title('Storico'),
              for (final trade in sorted)
                _TradeTile(
                  trade: trade,
                  currency: currency,
                  realized: ledger?.realizedByTrade[trade.id],
                  onTap: () => _openEditor(context, trade: trade),
                ),
            ],
          ];
          return RefreshIndicator(
            onRefresh: () => portfolio.refreshPrices(userInitiated: true),
            child: ListView(
              physics: const AlwaysScrollableScrollPhysics(),
              padding: const EdgeInsets.only(bottom: 96),
              children: children,
            ),
          );
        },
      ),
    );
  }
}

class _EmptyTrades extends StatelessWidget {
  final VoidCallback onAdd;
  const _EmptyTrades({required this.onAdd});

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Padding(
      padding: const EdgeInsets.fromLTRB(32, 48, 32, 24),
      child: Column(
        children: [
          Icon(
            Icons.receipt_long_outlined,
            size: 56,
            color: theme.colorScheme.primary,
          ),
          const SizedBox(height: 16),
          Text('Nessuna compravendita', style: theme.textTheme.titleMedium),
          const SizedBox(height: 8),
          Text(
            'Registra acquisti e vendite, anche quelli passati, con il prezzo '
            'pagato. L’app calcola costo medio e profitti. Holdings e wallet '
            'non vengono modificati.',
            textAlign: TextAlign.center,
            style: theme.textTheme.bodyMedium?.copyWith(
              color: theme.colorScheme.onSurfaceVariant,
            ),
          ),
          const SizedBox(height: 20),
          FilledButton.icon(
            onPressed: onAdd,
            icon: const Icon(Icons.add),
            label: const Text('Aggiungi compravendita'),
          ),
        ],
      ),
    );
  }
}

class _Title extends StatelessWidget {
  final String text;
  const _Title(this.text);

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Padding(
      padding: const EdgeInsets.fromLTRB(20, 16, 20, 4),
      child: Text(
        text,
        style: theme.textTheme.titleSmall?.copyWith(
          color: theme.colorScheme.primary,
          fontWeight: FontWeight.w600,
        ),
      ),
    );
  }
}

class _TotalsCard extends StatelessWidget {
  final TradeTotals totals;
  final DisplayCurrency currency;
  const _TotalsCard(this.totals, this.currency);

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final pct = totals.overallPercent;
    return Card(
      margin: const EdgeInsets.fromLTRB(12, 8, 12, 4),
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              'Profitto / perdita totale',
              style: theme.textTheme.labelLarge,
            ),
            const SizedBox(height: 4),
            Text(
              signedMoney(totals.overall, currency),
              style: theme.textTheme.headlineSmall?.copyWith(
                fontWeight: FontWeight.w700,
                color: pnlColor(context, totals.overall),
              ),
            ),
            if (pct != null)
              Text(
                formatPercent(pct),
                style: theme.textTheme.titleSmall?.copyWith(
                  color: pnlColor(context, totals.overall),
                ),
              ),
            const Divider(height: 24),
            _Line('Investito totale', formatMoney(totals.invested, currency)),
            _Line('Costo residuo', formatMoney(totals.costBasis, currency)),
            _Line(
              'Realizzato',
              signedMoney(totals.realized, currency),
              color: pnlColor(context, totals.realized),
            ),
            _Line(
              'Non realizzato',
              signedMoney(totals.unrealized, currency),
              color: pnlColor(context, totals.unrealized),
            ),
            if (totals.unrealizedIncomplete)
              _Note(
                'Alcune monete non hanno un prezzo attuale: il non '
                'realizzato è parziale.',
              ),
            if (totals.skippedTrades > 0)
              _Note(
                '${totals.skippedTrades} compravendite escluse: manca il '
                'cambio EUR/USD. Aggiorna quando sei online.',
              ),
          ],
        ),
      ),
    );
  }
}

class _AssetCard extends StatelessWidget {
  final AssetTradeSummary asset;
  final DisplayCurrency currency;
  final VoidCallback onAdd;
  const _AssetCard({
    required this.asset,
    required this.currency,
    required this.onAdd,
  });

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final avg = asset.averageCost;
    final price = asset.currentPrice;
    final unrealized = asset.unrealized;
    return Card(
      margin: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
      child: Padding(
        padding: const EdgeInsets.fromLTRB(16, 12, 8, 12),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Expanded(
                  child: Text(
                    asset.symbol,
                    style: theme.textTheme.titleMedium?.copyWith(
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                ),
                Text(
                  '${asset.tradeCount} trade',
                  style: theme.textTheme.bodySmall,
                ),
                IconButton(
                  tooltip: 'Aggiungi compravendita ${asset.symbol}',
                  icon: const Icon(Icons.add_circle_outline),
                  onPressed: onAdd,
                ),
              ],
            ),
            Padding(
              padding: const EdgeInsets.only(right: 8),
              child: Column(
                children: [
                  _Line('Quantità dai trade', formatQty(asset.quantity)),
                  _Line(
                    'Costo medio',
                    avg == null ? '—' : formatMoney(avg, currency),
                  ),
                  _Line(
                    'Prezzo attuale',
                    price == null ? '—' : formatMoney(price, currency),
                  ),
                  if (asset.quantity > 0)
                    _Line(
                      'Non realizzato',
                      unrealized == null
                          ? '—'
                          : signedMoney(unrealized, currency),
                      color: pnlColor(context, unrealized),
                    ),
                  _Line(
                    'Realizzato',
                    signedMoney(asset.realized, currency),
                    color: pnlColor(context, asset.realized),
                  ),
                  if (asset.quantityMismatch)
                    _Note(
                      'La quantità dai trade non coincide con il saldo attuale'
                      ' (${formatQty(asset.currentHoldingQuantity ?? 0)}). '
                      'Puoi aggiungere le compravendite mancanti.',
                    ),
                  if (asset.unmatchedSellQuantity > 0)
                    _Note(
                      'Vendute ${formatQty(asset.unmatchedSellQuantity)} '
                      'senza un acquisto registrato: escluse dal realizzato.',
                    ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _TradeTile extends StatelessWidget {
  final Trade trade;
  final DisplayCurrency currency;
  final double? realized;
  final VoidCallback onTap;
  const _TradeTile({
    required this.trade,
    required this.currency,
    required this.realized,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final buy = trade.isBuy;
    final color = buy
        ? (theme.brightness == Brightness.dark
              ? Colors.green.shade300
              : Colors.green.shade700)
        : (theme.brightness == Brightness.dark
              ? Colors.red.shade300
              : Colors.red.shade700);
    final details = <String>[
      formatDateTime(trade.date),
      '${formatMoney(trade.price, trade.currency)} cad.',
      if (trade.fee > 0) 'comm. ${formatMoney(trade.fee, trade.currency)}',
      if (trade.network != null) trade.network!,
    ];
    final total = buy ? trade.gross + trade.fee : trade.gross - trade.fee;
    return Card(
      margin: const EdgeInsets.symmetric(horizontal: 12, vertical: 4),
      child: ListTile(
        onTap: onTap,
        leading: CircleAvatar(
          backgroundColor: color.withValues(alpha: 0.15),
          child: Icon(
            buy ? Icons.south_west : Icons.north_east,
            color: color,
            size: 20,
          ),
        ),
        title: Text(
          '${trade.side.label} ${formatQty(trade.quantity)} '
          '${trade.symbol}',
        ),
        subtitle: Text(
          [details.join(' · '), if (trade.note != null) trade.note!].join('\n'),
          style: theme.textTheme.bodySmall,
        ),
        isThreeLine: trade.note != null,
        trailing: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          crossAxisAlignment: CrossAxisAlignment.end,
          children: [
            Text(
              formatMoney(total, trade.currency),
              style: theme.textTheme.bodyMedium?.copyWith(
                fontWeight: FontWeight.w600,
              ),
            ),
            if (!buy && realized != null)
              Text(
                signedMoney(realized!, currency),
                style: theme.textTheme.bodySmall?.copyWith(
                  color: pnlColor(context, realized),
                ),
              ),
          ],
        ),
      ),
    );
  }
}

class _Line extends StatelessWidget {
  final String label;
  final String value;
  final Color? color;
  const _Line(this.label, this.value, {this.color});

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 2),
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
          Flexible(
            child: Text(
              value,
              textAlign: TextAlign.end,
              style: theme.textTheme.bodyMedium?.copyWith(
                fontWeight: FontWeight.w600,
                color: color,
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _Note extends StatelessWidget {
  final String text;
  const _Note(this.text);

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Padding(
      padding: const EdgeInsets.only(top: 8),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Icon(Icons.info_outline, size: 16, color: theme.colorScheme.tertiary),
          const SizedBox(width: 6),
          Expanded(
            child: Text(
              text,
              style: theme.textTheme.bodySmall?.copyWith(
                color: theme.colorScheme.onSurfaceVariant,
              ),
            ),
          ),
        ],
      ),
    );
  }
}
