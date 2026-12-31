import 'package:flutter/material.dart';

import '../format/money.dart';
import '../models/display_currency.dart';

class PortfolioHeader extends StatelessWidget {
  final double? total;
  final DisplayCurrency currency;
  final DateTime? lastRefresh;
  final bool loading;
  final bool partialPrices;
  final ValueChanged<DisplayCurrency> onCurrencyChanged;

  const PortfolioHeader({
    super.key,
    required this.total,
    required this.currency,
    required this.onCurrencyChanged,
    this.lastRefresh,
    this.loading = false,
    this.partialPrices = false,
  });

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final value = total;
    return Container(
      width: double.infinity,
      margin: const EdgeInsets.fromLTRB(12, 12, 12, 4),
      padding: const EdgeInsets.all(20),
      decoration: BoxDecoration(
        gradient: LinearGradient(
          colors: [
            theme.colorScheme.primaryContainer,
            theme.colorScheme.secondaryContainer,
          ],
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
        ),
        borderRadius: BorderRadius.circular(16),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Expanded(
                child: Text(
                  'Valore totale',
                  style: theme.textTheme.titleSmall?.copyWith(
                    color: theme.colorScheme.onPrimaryContainer.withValues(
                      alpha: 0.8,
                    ),
                  ),
                ),
              ),
              SegmentedButton<DisplayCurrency>(
                style: SegmentedButton.styleFrom(
                  visualDensity: VisualDensity.compact,
                  tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                  backgroundColor: theme.colorScheme.surface.withValues(
                    alpha: 0.35,
                  ),
                ),
                segments: const [
                  ButtonSegment<DisplayCurrency>(
                    value: DisplayCurrency.eur,
                    label: Text('EUR'),
                    tooltip: 'Mostra i valori in euro',
                  ),
                  ButtonSegment<DisplayCurrency>(
                    value: DisplayCurrency.usd,
                    label: Text('USD'),
                    tooltip: 'Mostra i valori in dollari',
                  ),
                ],
                selected: {currency},
                showSelectedIcon: false,
                onSelectionChanged: (selected) {
                  onCurrencyChanged(selected.first);
                },
              ),
            ],
          ),
          const SizedBox(height: 4),
          Row(
            children: [
              Expanded(
                child: Text(
                  value == null ? '—' : formatMoney(value, currency),
                  style: theme.textTheme.headlineMedium?.copyWith(
                    fontWeight: FontWeight.bold,
                    color: theme.colorScheme.onPrimaryContainer,
                  ),
                ),
              ),
              if (loading)
                const SizedBox(
                  width: 20,
                  height: 20,
                  child: CircularProgressIndicator(strokeWidth: 2),
                ),
            ],
          ),
          if (lastRefresh != null) ...[
            const SizedBox(height: 8),
            Text(
              'Aggiornato alle ${formatTimeHm(lastRefresh!)}',
              style: theme.textTheme.bodySmall?.copyWith(
                color: theme.colorScheme.onPrimaryContainer.withValues(
                  alpha: 0.7,
                ),
              ),
            ),
          ],
          if (partialPrices) ...[
            const SizedBox(height: 4),
            Text(
              'Alcuni prezzi non sono disponibili',
              style: theme.textTheme.bodySmall?.copyWith(
                color: theme.colorScheme.onPrimaryContainer.withValues(
                  alpha: 0.7,
                ),
              ),
            ),
          ],
        ],
      ),
    );
  }
}
