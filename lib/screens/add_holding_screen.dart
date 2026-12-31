import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:provider/provider.dart';

import '../format/money.dart';
import '../models/coin.dart';
import '../models/display_currency.dart';
import '../providers/portfolio_provider.dart';
import '../services/asset_catalog.dart';

class AddHoldingScreen extends StatefulWidget {
  const AddHoldingScreen({super.key});

  @override
  State<AddHoldingScreen> createState() => _AddHoldingScreenState();
}

class _AddHoldingScreenState extends State<AddHoldingScreen> {
  final _qtyController = TextEditingController();
  final _searchController = TextEditingController();
  final _manualIdController = TextEditingController();
  Coin? _selected;
  String _query = '';
  bool _manualMode = false;
  bool _saving = false;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      context.read<PortfolioProvider>().loadMarkets();
    });
  }

  @override
  void dispose() {
    _qtyController.dispose();
    _searchController.dispose();
    _manualIdController.dispose();
    super.dispose();
  }

  List<Coin> _filtered(List<Coin> markets) {
    if (_query.trim().isEmpty) return markets;
    final q = _query.trim().toLowerCase();
    return markets
        .where(
          (c) =>
              c.name.toLowerCase().contains(q) ||
              c.symbol.toLowerCase().contains(q) ||
              c.id.toLowerCase().contains(q),
        )
        .toList();
  }

  String _coinSubtitle(Coin coin, PortfolioProvider portfolio) {
    final price = portfolio.currency == DisplayCurrency.usd
        ? coin.currentPriceUsd
        : coin.currentPriceEur;
    if (price == null) return coin.symbol;
    return '${coin.symbol} · ${formatMoney(price, portfolio.currency)}';
  }

  Widget? _coinPrice(Coin coin, PortfolioProvider portfolio) {
    final price = portfolio.currency == DisplayCurrency.usd
        ? coin.currentPriceUsd
        : coin.currentPriceEur;
    if (price == null) return null;
    return Text(formatMoney(price, portfolio.currency));
  }

  Future<void> _save() async {
    final qty = double.tryParse(
      _qtyController.text.trim().replaceAll(',', '.'),
    );
    if (qty == null || qty <= 0) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Inserisci una quantità valida')),
      );
      return;
    }

    setState(() => _saving = true);
    final portfolio = context.read<PortfolioProvider>();

    try {
      if (_manualMode) {
        final raw = _manualIdController.text.trim();
        final asset = AssetCatalog.resolveBaseAsset(coinId: raw, symbol: raw);
        if (asset.isEmpty) {
          ScaffoldMessenger.of(context).showSnackBar(
            const SnackBar(
              content: Text(
                'Inserisci un simbolo o un nome (es. BTC, bitcoin)',
              ),
            ),
          );
          setState(() => _saving = false);
          return;
        }
        await portfolio.addHolding(
          coinId: asset,
          symbol: asset,
          name: AssetCatalog.nameFor(asset) ?? asset,
          quantity: qty,
        );
      } else {
        if (_selected == null) {
          ScaffoldMessenger.of(context).showSnackBar(
            const SnackBar(content: Text('Seleziona una criptovaluta')),
          );
          setState(() => _saving = false);
          return;
        }
        final c = _selected!;
        await portfolio.addHolding(
          coinId: c.id,
          symbol: c.symbol,
          name: c.name,
          quantity: qty,
          imageUrl: c.imageUrl,
          currentPriceEur: c.currentPriceEur,
          currentPriceUsd: c.currentPriceUsd,
        );
      }
      if (mounted) {
        Navigator.pop(context);
        ScaffoldMessenger.of(
          context,
        ).showSnackBar(const SnackBar(content: Text('Holding aggiunto')));
      }
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(
          context,
        ).showSnackBar(SnackBar(content: Text('Errore: $e')));
      }
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('Aggiungi holding')),
      body: Consumer<PortfolioProvider>(
        builder: (context, portfolio, _) {
          final coins = _filtered(portfolio.markets);
          return Column(
            children: [
              Padding(
                padding: const EdgeInsets.fromLTRB(16, 12, 16, 0),
                child: SegmentedButton<bool>(
                  segments: const [
                    ButtonSegment(
                      value: false,
                      label: Text('Cerca'),
                      icon: Icon(Icons.search),
                    ),
                    ButtonSegment(
                      value: true,
                      label: Text('Manuale'),
                      icon: Icon(Icons.edit),
                    ),
                  ],
                  selected: {_manualMode},
                  onSelectionChanged: (s) {
                    setState(() {
                      _manualMode = s.first;
                      _selected = null;
                    });
                  },
                ),
              ),
              if (!_manualMode) ...[
                Padding(
                  padding: const EdgeInsets.all(16),
                  child: TextField(
                    controller: _searchController,
                    decoration: InputDecoration(
                      labelText: 'Cerca moneta',
                      hintText: 'Nome o simbolo…',
                      prefixIcon: const Icon(Icons.search),
                      border: const OutlineInputBorder(),
                      suffixIcon: portfolio.marketsLoading
                          ? const Padding(
                              padding: EdgeInsets.all(12),
                              child: SizedBox(
                                width: 20,
                                height: 20,
                                child: CircularProgressIndicator(
                                  strokeWidth: 2,
                                ),
                              ),
                            )
                          : IconButton(
                              tooltip: 'Ricarica lista',
                              icon: const Icon(Icons.refresh),
                              onPressed: () => portfolio.forceReloadMarkets(),
                            ),
                    ),
                    onChanged: (v) => setState(() => _query = v),
                  ),
                ),
                if (_selected != null)
                  ListTile(
                    leading: const Icon(
                      Icons.check_circle,
                      color: Colors.green,
                    ),
                    title: Text(_selected!.name),
                    subtitle: Text(_coinSubtitle(_selected!, portfolio)),
                    trailing: IconButton(
                      icon: const Icon(Icons.clear),
                      onPressed: () => setState(() => _selected = null),
                    ),
                  ),
                Expanded(
                  child: portfolio.marketsLoading && portfolio.markets.isEmpty
                      ? const Center(child: CircularProgressIndicator())
                      : portfolio.markets.isEmpty &&
                            portfolio.marketsError != null
                      ? Center(
                          child: Padding(
                            padding: const EdgeInsets.all(24),
                            child: Text(
                              portfolio.marketsError!,
                              textAlign: TextAlign.center,
                            ),
                          ),
                        )
                      : ListView.builder(
                          itemCount: coins.length,
                          itemBuilder: (context, index) {
                            final c = coins[index];
                            final selected = _selected?.id == c.id;
                            return ListTile(
                              selected: selected,
                              leading: c.imageUrl != null
                                  ? CircleAvatar(
                                      backgroundImage: NetworkImage(
                                        c.imageUrl!,
                                      ),
                                      backgroundColor: Colors.transparent,
                                    )
                                  : CircleAvatar(child: Text(c.symbol[0])),
                              title: Text(c.name),
                              subtitle: Text(c.symbol),
                              trailing: _coinPrice(c, portfolio),
                              onTap: () => setState(() => _selected = c),
                            );
                          },
                        ),
                ),
              ] else ...[
                Padding(
                  padding: const EdgeInsets.all(16),
                  child: TextField(
                    controller: _manualIdController,
                    decoration: const InputDecoration(
                      labelText: 'Simbolo o nome',
                      hintText: 'es. BTC, bitcoin, ETH',
                      helperText:
                          'Simbolo Binance oppure un nome comune (bitcoin, ethereum…)',
                      border: OutlineInputBorder(),
                    ),
                    textInputAction: TextInputAction.next,
                  ),
                ),
                const Spacer(),
              ],
              Padding(
                padding: const EdgeInsets.fromLTRB(16, 8, 16, 24),
                child: Column(
                  children: [
                    TextField(
                      controller: _qtyController,
                      decoration: const InputDecoration(
                        labelText: 'Quantità',
                        hintText: 'es. 0.5',
                        border: OutlineInputBorder(),
                      ),
                      keyboardType: const TextInputType.numberWithOptions(
                        decimal: true,
                      ),
                      inputFormatters: [
                        FilteringTextInputFormatter.allow(RegExp(r'[0-9.,]')),
                      ],
                    ),
                    const SizedBox(height: 16),
                    SizedBox(
                      width: double.infinity,
                      child: FilledButton.icon(
                        onPressed: _saving ? null : _save,
                        icon: _saving
                            ? const SizedBox(
                                width: 18,
                                height: 18,
                                child: CircularProgressIndicator(
                                  strokeWidth: 2,
                                  color: Colors.white,
                                ),
                              )
                            : const Icon(Icons.save),
                        label: Text(_saving ? 'Salvataggio…' : 'Salva'),
                      ),
                    ),
                  ],
                ),
              ),
            ],
          );
        },
      ),
    );
  }
}
