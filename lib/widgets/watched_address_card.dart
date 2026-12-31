import 'package:flutter/material.dart';
import 'package:intl/intl.dart';

import '../format/money.dart';
import '../models/chain_kind.dart';
import '../models/display_currency.dart';
import '../models/ethereum_token_display.dart';
import '../models/wallet_balance.dart';
import '../models/watched_address.dart';

final _qty = NumberFormat('#,##0.########', 'it_IT');

String _formatQty(double value) {
  try {
    return _qty.format(value);
  } catch (_) {
    return value.toString();
  }
}

class WatchedAddressCard extends StatelessWidget {
  final WatchedAddress address;
  final DisplayCurrency currency;
  final VoidCallback onDelete;
  final VoidCallback? onConvertToManual;

  const WatchedAddressCard({
    super.key,
    required this.address,
    required this.currency,
    required this.onDelete,
    this.onConvertToManual,
  });

  @override
  Widget build(BuildContext context) {
    return Card(
      margin: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
      child: Padding(
        padding: const EdgeInsets.fromLTRB(16, 12, 8, 12),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            WatchedAddressHeader(
              address: address,
              onDelete: onDelete,
              onConvertToManual: onConvertToManual,
            ),
            ..._balanceChildren(context),
          ],
        ),
      ),
    );
  }

  List<Widget> _balanceChildren(BuildContext context) {
    final ethereum = address.chain == ChainKind.ethereum;
    final shown = ethereum
        ? EthereumTokenDisplay.shown(address.balances)
        : address.balances;
    final hidden = ethereum
        ? EthereumTokenDisplay.hiddenUnpriced(address.balances)
        : 0;
    if (shown.isEmpty && hidden == 0) {
      return [
        Padding(
          padding: const EdgeInsets.only(top: 8, bottom: 4),
          child: Text(
            address.error == null ? 'Nessun saldo' : 'Nessun saldo aggiornato',
            style: Theme.of(context).textTheme.bodyMedium?.copyWith(
              color: Theme.of(context).colorScheme.onSurfaceVariant,
            ),
          ),
        ),
      ];
    }
    return [
      for (final balance in shown)
        WatchedBalanceTile(balance: balance, currency: currency),
      if (hidden > 0)
        Padding(
          padding: const EdgeInsets.only(top: 8, bottom: 4),
          child: Text(
            EthereumTokenDisplay.hiddenLabel(hidden),
            style: Theme.of(context).textTheme.bodySmall?.copyWith(
              color: Theme.of(context).colorScheme.onSurfaceVariant,
            ),
          ),
        ),
    ];
  }
}

/// Header only, so a long token list can be built lazily outside the card.
class WatchedAddressHeader extends StatelessWidget {
  final WatchedAddress address;
  final VoidCallback onDelete;
  final VoidCallback? onConvertToManual;

  const WatchedAddressHeader({
    super.key,
    required this.address,
    required this.onDelete,
    this.onConvertToManual,
  });

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          children: [
            Chip(
              visualDensity: VisualDensity.compact,
              label: Text(address.chain.label),
              avatar: const Icon(Icons.link, size: 16),
            ),
            const SizedBox(width: 8),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    address.displayTitle,
                    style: theme.textTheme.titleMedium?.copyWith(
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                  Text(
                    address.shortAddress,
                    style: theme.textTheme.bodySmall?.copyWith(
                      color: scheme.onSurfaceVariant,
                    ),
                  ),
                ],
              ),
            ),
            PopupMenuButton<String>(
              key: ValueKey('watched-menu-${address.id}'),
              tooltip: 'Azioni indirizzo',
              onSelected: (value) {
                if (value == 'convert') onConvertToManual?.call();
                if (value == 'delete') onDelete();
              },
              itemBuilder: (context) => [
                if (onConvertToManual != null)
                  const PopupMenuItem(
                    value: 'convert',
                    child: Text('Converti in manuale'),
                  ),
                const PopupMenuItem(
                  value: 'delete',
                  child: Text('Elimina indirizzo'),
                ),
              ],
            ),
          ],
        ),
        if (address.error != null) ...[
          const SizedBox(height: 4),
          Text(
            address.error!,
            style: theme.textTheme.bodySmall?.copyWith(color: scheme.error),
          ),
        ],
        if (address.updatedAt != null)
          Padding(
            padding: const EdgeInsets.only(top: 4),
            child: Text(
              'Saldo letto alle ${formatTimeHm(address.updatedAt!)}',
              style: theme.textTheme.bodySmall?.copyWith(
                color: scheme.onSurfaceVariant,
              ),
            ),
          ),
      ],
    );
  }
}

class WatchedBalanceTile extends StatelessWidget {
  final WalletBalance balance;
  final DisplayCurrency currency;

  /// Opens the chart of this balance. Null leaves the row not tappable.
  final VoidCallback? onTap;

  const WatchedBalanceTile({
    super.key,
    required this.balance,
    required this.currency,
    this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final price = balance.priceFor(currency);
    final value = balance.valueFor(currency);
    final priceText = price == null
        ? 'prezzo non disponibile'
        : formatMoney(price, currency);
    final valueText = value == null ? '—' : formatMoney(value, currency);
    final badge = balance.badge;
    final content = Padding(
      padding: const EdgeInsets.only(top: 8, right: 8, bottom: 4),
      child: Row(
        children: [
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Wrap(
                  spacing: 6,
                  runSpacing: 4,
                  crossAxisAlignment: WrapCrossAlignment.center,
                  children: [
                    Text(
                      balance.name,
                      style: theme.textTheme.bodyLarge?.copyWith(
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                    if (badge != null && badge.isNotEmpty) _Badge(label: badge),
                  ],
                ),
                Text(
                  '${balance.symbol} · ${_formatQty(balance.amount)} · $priceText',
                  style: theme.textTheme.bodySmall,
                ),
              ],
            ),
          ),
          const SizedBox(width: 8),
          Text(
            valueText,
            style: theme.textTheme.titleMedium?.copyWith(
              fontWeight: FontWeight.bold,
              color: theme.colorScheme.primary,
            ),
          ),
        ],
      ),
    );
    if (onTap == null) return content;
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(8),
      child: content,
    );
  }
}

class _Badge extends StatelessWidget {
  final String label;

  const _Badge({required this.label});

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
      decoration: BoxDecoration(
        color: scheme.secondaryContainer,
        borderRadius: BorderRadius.circular(8),
      ),
      child: Text(
        label,
        style: Theme.of(context).textTheme.labelSmall?.copyWith(
          color: scheme.onSecondaryContainer,
          fontWeight: FontWeight.w600,
        ),
      ),
    );
  }
}
