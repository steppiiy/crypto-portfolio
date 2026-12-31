import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../format/money.dart';
import '../format/numbers.dart';
import '../models/display_currency.dart';
import '../models/price_simulation.dart';
import '../providers/portfolio_provider.dart';

/// Local what-if: one held asset at a typed target price.
class PriceSimulationScreen extends StatefulWidget {
  const PriceSimulationScreen({super.key});

  @override
  State<PriceSimulationScreen> createState() => _PriceSimulationScreenState();
}

class _PriceSimulationScreenState extends State<PriceSimulationScreen> {
  final _priceController = TextEditingController();
  String? _symbol;
  DisplayCurrency? _currency;
  String _rawTarget = '';

  @override
  void dispose() {
    _priceController.dispose();
    super.dispose();
  }

  void _ensureSelection(List<HeldAsset> assets, DisplayCurrency currency) {
    _currency ??= currency;
    if (assets.isEmpty) {
      _symbol = null;
      return;
    }
    if (_symbol == null || !assets.any((a) => a.symbol == _symbol)) {
      _symbol = assets.first.symbol;
    }
  }

  @override
  Widget build(BuildContext context) {
    return Consumer<PortfolioProvider>(
      builder: (context, portfolio, _) {
        final assets = portfolio.heldAssets;
        _ensureSelection(assets, portfolio.currency);
        final currency = _currency ?? portfolio.currency;
        HeldAsset? selected;
        for (final asset in assets) {
          if (asset.symbol == _symbol) {
            selected = asset;
            break;
          }
        }
        final target = parseDecimal(_rawTarget);
        final simulation = selected != null && target != null && target > 0
            ? PriceSimulation(
                quantity: selected.quantity,
                currentPrice: selected.priceFor(currency),
                targetPrice: target,
                currentPortfolioTotal: _portfolioTotal(portfolio, currency),
              )
            : null;

        return Scaffold(
          appBar: AppBar(
            title: const Text('Simulazione prezzo'),
            centerTitle: true,
          ),
          body: assets.isEmpty
              ? const _EmptyHoldings()
              : ListView(
                  padding: const EdgeInsets.fromLTRB(16, 12, 16, 32),
                  children: [
                    Text(
                      'Calcola quanto varrebbe una tua posizione, e il portafoglio, '
                      'se quella criptovaluta raggiungesse un certo prezzo. '
                      'Il calcolo è solo locale: i saldi e i prezzi attuali non cambiano.',
                      style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                        color: Theme.of(context).colorScheme.onSurfaceVariant,
                      ),
                    ),
                    const SizedBox(height: 16),
                    Center(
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
                        onSelectionChanged: (value) {
                          setState(() => _currency = value.first);
                        },
                      ),
                    ),
                    const SizedBox(height: 20),
                    DropdownButtonFormField<String>(
                      // ignore: deprecated_member_use
                      value: _symbol,
                      decoration: const InputDecoration(
                        labelText: 'Criptovaluta',
                        border: OutlineInputBorder(),
                      ),
                      items: [
                        for (final asset in assets)
                          DropdownMenuItem(
                            value: asset.symbol,
                            child: Text('${asset.symbol} · ${asset.name}'),
                          ),
                      ],
                      onChanged: (value) => setState(() => _symbol = value),
                    ),
                    if (selected != null) ...[
                      const SizedBox(height: 16),
                      _Fact(
                        label: 'Quantità detenuta',
                        value:
                            '${formatQtyPrecise(selected.quantity)} ${selected.symbol}',
                      ),
                      const SizedBox(height: 8),
                      _Fact(
                        label: 'Prezzo attuale',
                        value: selected.priceFor(currency) == null
                            ? 'prezzo non disponibile'
                            : formatMoney(
                                selected.priceFor(currency)!,
                                currency,
                              ),
                      ),
                      if (selected.priceFor(currency) != null) ...[
                        const SizedBox(height: 8),
                        _Fact(
                          label: 'Valore attuale della posizione',
                          value: formatMoney(
                            selected.quantity * selected.priceFor(currency)!,
                            currency,
                          ),
                        ),
                      ],
                    ],
                    const SizedBox(height: 20),
                    TextField(
                      controller: _priceController,
                      keyboardType: const TextInputType.numberWithOptions(
                        decimal: true,
                      ),
                      decoration: InputDecoration(
                        labelText: 'Prezzo obiettivo',
                        hintText: currency == DisplayCurrency.usd
                            ? 'es. 200000 oppure 0,0000041'
                            : 'es. 180000 oppure 0,0000041',
                        suffixText: currency.symbol,
                        border: const OutlineInputBorder(),
                      ),
                      onChanged: (value) => setState(() => _rawTarget = value),
                    ),
                    if (_rawTarget.trim().isNotEmpty &&
                        (target == null || target <= 0))
                      Padding(
                        padding: const EdgeInsets.only(top: 8),
                        child: Text(
                          'Inserisci un prezzo valido, anche con la virgola.',
                          style: TextStyle(
                            color: Theme.of(context).colorScheme.error,
                          ),
                        ),
                      ),
                    if (simulation != null) ...[
                      const SizedBox(height: 24),
                      Text(
                        'Risultato',
                        style: Theme.of(context).textTheme.titleMedium
                            ?.copyWith(fontWeight: FontWeight.w600),
                      ),
                      const SizedBox(height: 12),
                      _Fact(
                        label: 'Valore della posizione al prezzo obiettivo',
                        value: formatMoney(
                          simulation.targetPositionValue,
                          currency,
                        ),
                        emphasize: true,
                      ),
                      const SizedBox(height: 8),
                      _Fact(
                        label: 'Nuovo totale del portafoglio',
                        value: formatMoney(
                          simulation.newPortfolioTotal,
                          currency,
                        ),
                      ),
                      const SizedBox(height: 8),
                      _Fact(
                        label: 'Differenza rispetto a ora',
                        value: _deltaText(simulation, currency),
                      ),
                      const SizedBox(height: 8),
                      _Fact(
                        label: 'Moltiplicatore',
                        value: simulation.multiplier == null
                            ? '—'
                            : formatMultiplier(simulation.multiplier!),
                      ),
                    ],
                  ],
                ),
        );
      },
    );
  }

  double? _portfolioTotal(
    PortfolioProvider portfolio,
    DisplayCurrency currency,
  ) {
    return currency == DisplayCurrency.usd
        ? portfolio.totalValueUsd
        : portfolio.totalValueEur;
  }

  String _deltaText(PriceSimulation simulation, DisplayCurrency currency) {
    final delta = simulation.portfolioDelta;
    final signed = delta > 0.004
        ? '+${formatMoney(delta, currency)}'
        : formatMoney(delta, currency);
    final percent = simulation.portfolioDeltaPercent;
    if (percent == null) return signed;
    return '$signed (${formatPercent(percent)})';
  }
}

class _Fact extends StatelessWidget {
  final String label;
  final String value;
  final bool emphasize;

  const _Fact({
    required this.label,
    required this.value,
    this.emphasize = false,
  });

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Expanded(
          child: Text(
            label,
            style: theme.textTheme.bodyMedium?.copyWith(
              color: theme.colorScheme.onSurfaceVariant,
            ),
          ),
        ),
        const SizedBox(width: 12),
        Flexible(
          child: Text(
            value,
            textAlign: TextAlign.end,
            style: (emphasize
                    ? theme.textTheme.titleMedium
                    : theme.textTheme.bodyLarge)
                ?.copyWith(
                  fontWeight: FontWeight.w600,
                  color: emphasize ? theme.colorScheme.primary : null,
                ),
          ),
        ),
      ],
    );
  }
}

class _EmptyHoldings extends StatelessWidget {
  const _EmptyHoldings();

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Padding(
      padding: const EdgeInsets.fromLTRB(32, 48, 32, 32),
      child: Column(
        children: [
          Icon(
            Icons.query_stats_outlined,
            size: 72,
            color: theme.colorScheme.outline,
          ),
          const SizedBox(height: 16),
          Text('Nessun holding', style: theme.textTheme.titleLarge),
          const SizedBox(height: 8),
          Text(
            'Aggiungi una criptovaluta o un indirizzo per simulare un prezzo obiettivo.',
            textAlign: TextAlign.center,
            style: theme.textTheme.bodyMedium?.copyWith(
              color: theme.colorScheme.onSurfaceVariant,
            ),
          ),
        ],
      ),
    );
  }
}
