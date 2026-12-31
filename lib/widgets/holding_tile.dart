import 'package:flutter/material.dart';
import 'package:intl/intl.dart';

import '../format/money.dart';
import '../models/display_currency.dart';
import '../models/holding.dart';

final _qty = NumberFormat('#,##0.########', 'it_IT');

String _formatQty(double value) {
  try {
    return _qty.format(value);
  } catch (_) {
    return value.toString();
  }
}

class HoldingTile extends StatelessWidget {
  final Holding holding;
  final DisplayCurrency currency;
  final VoidCallback onTap;
  final VoidCallback onDelete;

  const HoldingTile({
    super.key,
    required this.holding,
    required this.currency,
    required this.onTap,
    required this.onDelete,
  });

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final price = holding.priceFor(currency);
    final value = holding.valueFor(currency);
    final priceText = price == null
        ? 'prezzo non disponibile'
        : formatMoney(price, currency);
    final valueText = value == null ? '—' : formatMoney(value, currency);

    return Card(
      margin: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
      child: ListTile(
        contentPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
        leading: _CoinAvatar(
          imageUrl: holding.imageUrl,
          symbol: holding.symbol,
        ),
        title: Text(
          holding.name,
          style: theme.textTheme.titleMedium?.copyWith(
            fontWeight: FontWeight.w600,
          ),
        ),
        subtitle: Text(
          '${holding.symbol} · ${_formatQty(holding.quantity)} · $priceText',
          style: theme.textTheme.bodySmall,
        ),
        trailing: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Text(
              valueText,
              style: theme.textTheme.titleMedium?.copyWith(
                fontWeight: FontWeight.bold,
                color: theme.colorScheme.primary,
              ),
            ),
            IconButton(
              tooltip: 'Elimina',
              icon: Icon(Icons.delete_outline, color: theme.colorScheme.error),
              onPressed: onDelete,
            ),
          ],
        ),
        onTap: onTap,
      ),
    );
  }
}

class _CoinAvatar extends StatelessWidget {
  final String? imageUrl;
  final String symbol;

  const _CoinAvatar({required this.imageUrl, required this.symbol});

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
