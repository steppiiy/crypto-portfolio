import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../format/money.dart';
import '../format/numbers.dart';
import '../models/display_currency.dart';
import '../models/trade.dart';
import '../providers/portfolio_provider.dart';
import '../services/trade_ledger.dart';

/// Add or edit one buy/sell. Past dates are allowed for old trades.
class EditTradeScreen extends StatefulWidget {
  final Trade? trade;
  final String? initialSymbol;

  const EditTradeScreen({super.key, this.trade, this.initialSymbol});

  @override
  State<EditTradeScreen> createState() => _EditTradeScreenState();
}

class _EditTradeScreenState extends State<EditTradeScreen> {
  final _formKey = GlobalKey<FormState>();
  late final TextEditingController _symbol;
  late final TextEditingController _quantity;
  late final TextEditingController _price;
  late final TextEditingController _fee;
  late final TextEditingController _network;
  late final TextEditingController _note;
  late DateTime _date;
  late TradeSide _side;
  late DisplayCurrency _currency;
  bool _saving = false;

  bool get _editing => widget.trade != null;

  @override
  void initState() {
    super.initState();
    final trade = widget.trade;
    final portfolio = context.read<PortfolioProvider>();
    _symbol = TextEditingController(
      text: trade?.symbol ?? widget.initialSymbol ?? '',
    );
    _quantity = TextEditingController(
      text: trade == null ? '' : editableNumber(trade.quantity),
    );
    _price = TextEditingController(
      text: trade == null ? '' : editableNumber(trade.price),
    );
    _fee = TextEditingController(
      text: trade == null || trade.fee == 0 ? '' : editableNumber(trade.fee),
    );
    _network = TextEditingController(text: trade?.network ?? '');
    _note = TextEditingController(text: trade?.note ?? '');
    _date = trade?.date ?? DateTime.now();
    _side = trade?.side ?? TradeSide.buy;
    _currency = trade?.currency ?? portfolio.currency;
    for (final c in [_symbol, _quantity, _price, _fee]) {
      c.addListener(_changed);
    }
  }

  void _changed() {
    if (mounted) setState(() {});
  }

  @override
  void dispose() {
    for (final c in [_symbol, _quantity, _price, _fee, _network, _note]) {
      c.dispose();
    }
    super.dispose();
  }

  Future<void> _pickDate() async {
    final now = DateTime.now();
    final day = await showDatePicker(
      context: context,
      initialDate: _date.isAfter(now) ? now : _date,
      firstDate: DateTime(2009),
      lastDate: now.add(const Duration(days: 1)),
      helpText: 'Data della compravendita',
    );
    if (day == null || !mounted) return;
    final time = await showTimePicker(
      context: context,
      initialTime: TimeOfDay.fromDateTime(_date),
      helpText: 'Ora della compravendita',
    );
    if (!mounted) return;
    final picked = time ?? TimeOfDay.fromDateTime(_date);
    setState(() {
      _date = DateTime(
        day.year,
        day.month,
        day.day,
        picked.hour,
        picked.minute,
      );
    });
  }

  String? _required(String? value, {bool allowZero = false}) {
    final number = parseDecimal(value ?? '');
    if (number == null) return 'Inserisci un numero valido';
    if (number < 0 || (!allowZero && number == 0)) {
      return 'Deve essere maggiore di zero';
    }
    return null;
  }

  Future<void> _save() async {
    if (_saving) return;
    if (!(_formKey.currentState?.validate() ?? false)) return;
    final portfolio = context.read<PortfolioProvider>();
    final navigator = Navigator.of(context);
    setState(() => _saving = true);
    await portfolio.saveTrade(
      id: widget.trade?.id,
      date: _date,
      symbol: _symbol.text,
      side: _side,
      quantity: parseDecimal(_quantity.text)!,
      price: parseDecimal(_price.text)!,
      currency: _currency,
      fee: parseDecimal(_fee.text) ?? 0,
      note: _note.text,
      network: _network.text,
    );
    if (!mounted) return;
    navigator.pop();
  }

  Future<void> _delete() async {
    final trade = widget.trade;
    if (trade == null) return;
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Elimina compravendita'),
        content: Text(
          'Vuoi eliminare ${trade.side.label.toLowerCase()} di '
          '${formatQty(trade.quantity)} ${trade.symbol}?',
        ),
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
    if (ok != true || !mounted) return;
    final navigator = Navigator.of(context);
    await context.read<PortfolioProvider>().deleteTrade(trade.id);
    if (mounted) navigator.pop();
  }

  @override
  Widget build(BuildContext context) {
    final portfolio = context.watch<PortfolioProvider>();
    final theme = Theme.of(context);
    final symbol = Trade.normalizeSymbol(_symbol.text);
    final suggestions = portfolio.tradeAssetSuggestions;
    final qty = parseDecimal(_quantity.text);
    final price = parseDecimal(_price.text);
    final fee = parseDecimal(_fee.text) ?? 0;
    final livePrice = symbol.isEmpty
        ? null
        : portfolio.livePrice(symbol, _currency);

    String? sellWarning;
    if (_side == TradeSide.sell && symbol.isNotEmpty && qty != null) {
      final held = TradeLedger.heldQuantity(
        portfolio.trades,
        symbol,
        excludeId: widget.trade?.id,
      );
      if (qty > held + 1e-12) {
        sellWarning =
            'Nei trade registrati hai ${formatQty(held)} $symbol. '
            'Puoi salvare lo stesso: la parte senza acquisto non entra nel '
            'profitto realizzato.';
      }
    }

    String? totalText;
    if (qty != null && price != null) {
      final total = _side == TradeSide.buy
          ? qty * price + fee
          : qty * price - fee;
      totalText =
          '${_side == TradeSide.buy ? 'Totale pagato' : 'Totale incassato'}: '
          '${formatMoney(total, _currency)}';
    }

    return Scaffold(
      appBar: AppBar(
        title: Text(
          _editing ? 'Modifica compravendita' : 'Nuova compravendita',
        ),
        actions: [
          if (_editing)
            IconButton(
              tooltip: 'Elimina',
              icon: const Icon(Icons.delete_outline),
              onPressed: _delete,
            ),
        ],
      ),
      body: Form(
        key: _formKey,
        child: ListView(
          padding: const EdgeInsets.fromLTRB(16, 12, 16, 32),
          children: [
            SegmentedButton<TradeSide>(
              segments: const [
                ButtonSegment(
                  value: TradeSide.buy,
                  label: Text('Acquisto'),
                  icon: Icon(Icons.south_west),
                ),
                ButtonSegment(
                  value: TradeSide.sell,
                  label: Text('Vendita'),
                  icon: Icon(Icons.north_east),
                ),
              ],
              selected: {_side},
              onSelectionChanged: (value) =>
                  setState(() => _side = value.first),
            ),
            const SizedBox(height: 16),
            TextFormField(
              key: const Key('trade-symbol'),
              controller: _symbol,
              textCapitalization: TextCapitalization.characters,
              decoration: const InputDecoration(
                labelText: 'Moneta (ticker)',
                hintText: 'es. BTC, ETH, PEPE',
                border: OutlineInputBorder(),
              ),
              validator: (value) => Trade.normalizeSymbol(value ?? '').isEmpty
                  ? 'Scegli o scrivi una moneta'
                  : null,
            ),
            if (suggestions.isNotEmpty) ...[
              const SizedBox(height: 8),
              Wrap(
                spacing: 6,
                runSpacing: 4,
                children: [
                  for (final item in suggestions)
                    ChoiceChip(
                      label: Text(item),
                      selected: item == symbol,
                      onSelected: (_) => _symbol.text = item,
                    ),
                ],
              ),
            ],
            const SizedBox(height: 16),
            ListTile(
              contentPadding: EdgeInsets.zero,
              leading: const Icon(Icons.event),
              title: const Text('Data e ora'),
              subtitle: Text(formatDateTime(_date)),
              trailing: TextButton(
                onPressed: _pickDate,
                child: const Text('Cambia'),
              ),
              onTap: _pickDate,
            ),
            const SizedBox(height: 8),
            TextFormField(
              key: const Key('trade-quantity'),
              controller: _quantity,
              keyboardType: const TextInputType.numberWithOptions(
                decimal: true,
              ),
              decoration: const InputDecoration(
                labelText: 'Quantità',
                border: OutlineInputBorder(),
              ),
              validator: (value) => _required(value),
            ),
            const SizedBox(height: 16),
            Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Expanded(
                  child: TextFormField(
                    key: const Key('trade-price'),
                    controller: _price,
                    keyboardType: const TextInputType.numberWithOptions(
                      decimal: true,
                    ),
                    decoration: InputDecoration(
                      labelText: 'Prezzo per unità (${_currency.code})',
                      border: const OutlineInputBorder(),
                    ),
                    validator: (value) => _required(value),
                  ),
                ),
                const SizedBox(width: 8),
                SegmentedButton<DisplayCurrency>(
                  segments: const [
                    ButtonSegment(value: DisplayCurrency.eur, label: Text('€')),
                    ButtonSegment(
                      value: DisplayCurrency.usd,
                      label: Text('USD'),
                    ),
                  ],
                  selected: {_currency},
                  showSelectedIcon: false,
                  onSelectionChanged: (value) =>
                      setState(() => _currency = value.first),
                ),
              ],
            ),
            if (livePrice != null)
              Align(
                alignment: Alignment.centerLeft,
                child: TextButton.icon(
                  onPressed: () => _price.text = editableNumber(livePrice),
                  icon: const Icon(Icons.bolt, size: 18),
                  label: Text(
                    'Usa prezzo attuale (${formatMoney(livePrice, _currency)})',
                  ),
                ),
              ),
            const SizedBox(height: 12),
            TextFormField(
              key: const Key('trade-fee'),
              controller: _fee,
              keyboardType: const TextInputType.numberWithOptions(
                decimal: true,
              ),
              decoration: InputDecoration(
                labelText: 'Commissione (${_currency.code}, facoltativa)',
                border: const OutlineInputBorder(),
              ),
              validator: (value) => (value ?? '').trim().isEmpty
                  ? null
                  : _required(value, allowZero: true),
            ),
            const SizedBox(height: 16),
            TextFormField(
              controller: _network,
              decoration: const InputDecoration(
                labelText: 'Rete o exchange (facoltativo)',
                hintText: 'es. Ethereum, Binance, Hyperliquid',
                border: OutlineInputBorder(),
              ),
            ),
            const SizedBox(height: 16),
            TextFormField(
              controller: _note,
              maxLines: 2,
              decoration: const InputDecoration(
                labelText: 'Nota (facoltativa)',
                border: OutlineInputBorder(),
              ),
            ),
            if (totalText != null) ...[
              const SizedBox(height: 16),
              Text(totalText, style: theme.textTheme.titleMedium),
            ],
            if (sellWarning != null) ...[
              const SizedBox(height: 12),
              Card(
                color: theme.colorScheme.tertiaryContainer,
                child: Padding(
                  padding: const EdgeInsets.all(12),
                  child: Text(
                    sellWarning,
                    style: TextStyle(
                      color: theme.colorScheme.onTertiaryContainer,
                    ),
                  ),
                ),
              ),
            ],
            const SizedBox(height: 12),
            Text(
              'Le compravendite non cambiano le quantità di holdings e wallet.',
              style: theme.textTheme.bodySmall?.copyWith(
                color: theme.colorScheme.onSurfaceVariant,
              ),
            ),
            const SizedBox(height: 16),
            FilledButton.icon(
              key: const Key('trade-save'),
              onPressed: _saving ? null : _save,
              icon: const Icon(Icons.check),
              label: Text(_editing ? 'Salva modifiche' : 'Salva'),
            ),
          ],
        ),
      ),
    );
  }
}
