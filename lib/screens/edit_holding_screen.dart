import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:provider/provider.dart';

import '../format/money.dart';
import '../models/holding.dart';
import '../providers/portfolio_provider.dart';

class EditHoldingScreen extends StatefulWidget {
  final Holding holding;

  const EditHoldingScreen({super.key, required this.holding});

  @override
  State<EditHoldingScreen> createState() => _EditHoldingScreenState();
}

class _EditHoldingScreenState extends State<EditHoldingScreen> {
  late final TextEditingController _qtyController;
  bool _saving = false;

  @override
  void initState() {
    super.initState();
    _qtyController = TextEditingController(
      text: widget.holding.quantity.toString(),
    );
  }

  @override
  void dispose() {
    _qtyController.dispose();
    super.dispose();
  }

  Future<void> _save() async {
    final qty = double.tryParse(
      _qtyController.text.trim().replaceAll(',', '.'),
    );
    if (qty == null || qty < 0) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Inserisci una quantità valida')),
      );
      return;
    }
    setState(() => _saving = true);
    await context.read<PortfolioProvider>().updateQuantity(
      widget.holding.coinId,
      qty,
    );
    if (mounted) {
      Navigator.pop(context);
      ScaffoldMessenger.of(
        context,
      ).showSnackBar(const SnackBar(content: Text('Quantità aggiornata')));
    }
  }

  Future<void> _delete() async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Elimina holding'),
        content: Text('Vuoi eliminare ${widget.holding.name} dal portfolio?'),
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
    if (ok == true && mounted) {
      await context.read<PortfolioProvider>().removeHolding(
        widget.holding.coinId,
      );
      if (mounted) {
        Navigator.pop(context);
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('${widget.holding.name} eliminato')),
        );
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final h = widget.holding;
    final theme = Theme.of(context);
    final portfolio = context.watch<PortfolioProvider>();
    final price = h.priceFor(portfolio.currency);

    return Scaffold(
      appBar: AppBar(
        title: Text(h.name),
        actions: [
          IconButton(
            tooltip: 'Elimina',
            icon: Icon(Icons.delete_outline, color: theme.colorScheme.error),
            onPressed: _delete,
          ),
        ],
      ),
      body: Padding(
        padding: const EdgeInsets.all(20),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            ListTile(
              contentPadding: EdgeInsets.zero,
              leading: h.imageUrl != null
                  ? CircleAvatar(
                      backgroundImage: NetworkImage(h.imageUrl!),
                      backgroundColor: Colors.transparent,
                    )
                  : CircleAvatar(child: Text(h.symbol[0])),
              title: Text(h.name, style: theme.textTheme.titleLarge),
              subtitle: Text(h.symbol),
            ),
            const SizedBox(height: 8),
            Text(
              price == null
                  ? 'Prezzo attuale: non disponibile'
                  : 'Prezzo attuale: ${formatMoney(price, portfolio.currency)}',
              style: theme.textTheme.bodyLarge,
            ),
            const SizedBox(height: 24),
            TextField(
              controller: _qtyController,
              decoration: const InputDecoration(
                labelText: 'Quantità',
                border: OutlineInputBorder(),
              ),
              keyboardType: const TextInputType.numberWithOptions(
                decimal: true,
              ),
              inputFormatters: [
                FilteringTextInputFormatter.allow(RegExp(r'[0-9.,]')),
              ],
              autofocus: true,
            ),
            const SizedBox(height: 24),
            FilledButton.icon(
              onPressed: _saving ? null : _save,
              icon: const Icon(Icons.save),
              label: Text(_saving ? 'Salvataggio…' : 'Salva modifiche'),
            ),
            const SizedBox(height: 12),
            OutlinedButton.icon(
              onPressed: _delete,
              icon: const Icon(Icons.delete_outline),
              label: const Text('Elimina holding'),
            ),
          ],
        ),
      ),
    );
  }
}
