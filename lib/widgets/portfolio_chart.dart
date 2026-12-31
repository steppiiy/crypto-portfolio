import 'package:fl_chart/fl_chart.dart';
import 'package:flutter/material.dart';
import 'package:intl/intl.dart';

import '../format/money.dart';
import '../models/chart_range.dart';
import '../models/display_currency.dart';
import '../models/holding.dart';
import '../models/portfolio_point.dart';

/// Line chart of portfolio value reconstructed from Binance klines.
///
/// A failed load shows a short message inside the card; it never replaces
/// the holdings list.
class PortfolioChart extends StatefulWidget {
  final DisplayCurrency currency;
  final List<Holding> holdings;
  final int reloadToken;
  final Future<List<PortfolioPoint>> Function(ChartRange range) load;
  final String title;
  final String subtitle;

  const PortfolioChart({
    super.key,
    required this.currency,
    required this.holdings,
    required this.reloadToken,
    required this.load,
    this.title = 'Andamento del valore',
    this.subtitle = 'Quantità attuali × chiusure Binance',
  });

  @override
  State<PortfolioChart> createState() => _PortfolioChartState();
}

class _PortfolioChartState extends State<PortfolioChart> {
  static const String _unavailable = 'Impossibile caricare il grafico.';
  static const String _insufficient =
      'Dati storici insufficienti per il grafico.';

  ChartRange _range = ChartRange.d7;
  List<PortfolioPoint> _points = const [];
  bool _loading = true;
  String? _error;
  int _request = 0;

  @override
  void initState() {
    super.initState();
    _load();
  }

  @override
  void didUpdateWidget(covariant PortfolioChart oldWidget) {
    super.didUpdateWidget(oldWidget);
    final holdingsChanged =
        _signature(oldWidget.holdings) != _signature(widget.holdings);
    if (oldWidget.currency != widget.currency ||
        oldWidget.reloadToken != widget.reloadToken ||
        holdingsChanged) {
      _load();
    }
  }

  String _signature(List<Holding> holdings) =>
      holdings.map((h) => '${h.symbol.toUpperCase()}:${h.quantity}').join('|');

  void _load() {
    final request = ++_request;
    WidgetsBinding.instance.addPostFrameCallback((_) async {
      if (!mounted || request != _request) return;
      setState(() {
        _loading = true;
        _error = null;
      });
      try {
        final points = await widget.load(_range);
        if (!mounted || request != _request) return;
        setState(() {
          _points = points;
          _loading = false;
          _error = points.length < 2 ? _insufficient : null;
        });
      } catch (_) {
        if (!mounted || request != _request) return;
        setState(() {
          _points = const [];
          _loading = false;
          _error = _unavailable;
        });
      }
    });
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Card(
      margin: const EdgeInsets.fromLTRB(12, 8, 12, 4),
      child: Padding(
        padding: const EdgeInsets.fromLTRB(12, 12, 12, 8),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              widget.title,
              style: theme.textTheme.titleMedium?.copyWith(
                fontWeight: FontWeight.w600,
              ),
            ),
            const SizedBox(height: 2),
            Text(
              widget.subtitle,
              style: theme.textTheme.bodySmall?.copyWith(
                color: theme.colorScheme.onSurfaceVariant,
              ),
            ),
            const SizedBox(height: 10),
            _RangeSelector(
              selected: _range,
              onChanged: (next) {
                if (next == _range) return;
                setState(() => _range = next);
                _load();
              },
            ),
            const SizedBox(height: 8),
            SizedBox(height: 210, width: double.infinity, child: _body(theme)),
          ],
        ),
      ),
    );
  }

  Widget _body(ThemeData theme) {
    if (_loading) {
      return const Center(child: CircularProgressIndicator());
    }
    if (_error != null) {
      return Center(
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 12),
          child: Text(
            _error!,
            textAlign: TextAlign.center,
            style: theme.textTheme.bodyMedium?.copyWith(
              color: theme.colorScheme.onSurfaceVariant,
            ),
          ),
        ),
      );
    }
    return _line(theme);
  }

  Widget _line(ThemeData theme) {
    final points = _points;
    final spots = <FlSpot>[
      for (var i = 0; i < points.length; i++)
        FlSpot(i.toDouble(), points[i].value),
    ];
    var minY = spots.first.y;
    var maxY = spots.first.y;
    for (final spot in spots) {
      if (spot.y < minY) minY = spot.y;
      if (spot.y > maxY) maxY = spot.y;
    }
    final span = (maxY - minY).abs();
    final pad = span == 0 ? (maxY.abs() * 0.05 + 1) : span * 0.2;
    final color = theme.colorScheme.primary;
    final axisStyle = theme.textTheme.labelSmall?.copyWith(
      color: theme.colorScheme.onSurfaceVariant,
      fontSize: 10,
    );
    final step = (points.length / 4).ceil().clamp(1, points.length);

    return LineChart(
      LineChartData(
        minX: 0,
        maxX: (spots.length - 1).toDouble(),
        minY: minY - pad,
        maxY: maxY + pad,
        gridData: FlGridData(
          show: true,
          drawVerticalLine: false,
          getDrawingHorizontalLine: (value) => FlLine(
            color: theme.colorScheme.outlineVariant.withValues(alpha: 0.6),
            strokeWidth: 1,
          ),
        ),
        borderData: FlBorderData(show: false),
        lineTouchData: LineTouchData(
          touchTooltipData: LineTouchTooltipData(
            fitInsideHorizontally: true,
            fitInsideVertically: true,
            getTooltipColor: (_) => theme.colorScheme.inverseSurface,
            getTooltipItems: (touched) {
              return [
                for (final spot in touched)
                  LineTooltipItem(
                    '${_formatWhen(points[spot.x.round().clamp(0, points.length - 1)].time)}\n'
                    '${formatMoney(points[spot.x.round().clamp(0, points.length - 1)].value, widget.currency)}',
                    TextStyle(
                      color: theme.colorScheme.onInverseSurface,
                      fontSize: 12,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
              ];
            },
          ),
        ),
        titlesData: FlTitlesData(
          topTitles: const AxisTitles(
            sideTitles: SideTitles(showTitles: false),
          ),
          rightTitles: const AxisTitles(
            sideTitles: SideTitles(showTitles: false),
          ),
          leftTitles: AxisTitles(
            axisNameWidget: Text(
              'Valore (${widget.currency.code})',
              style: axisStyle,
            ),
            axisNameSize: 18,
            sideTitles: SideTitles(
              showTitles: true,
              reservedSize: 56,
              getTitlesWidget: (value, meta) {
                if (value == meta.min || value == meta.max) {
                  return const SizedBox.shrink();
                }
                return Padding(
                  padding: const EdgeInsets.only(right: 4),
                  child: Text(
                    formatCompactMoney(value, widget.currency),
                    style: axisStyle,
                    textAlign: TextAlign.right,
                  ),
                );
              },
            ),
          ),
          bottomTitles: AxisTitles(
            axisNameWidget: Text(
              _range.showsHour ? 'Ora' : 'Data',
              style: axisStyle,
            ),
            axisNameSize: 18,
            sideTitles: SideTitles(
              showTitles: true,
              reservedSize: 28,
              interval: step.toDouble(),
              getTitlesWidget: (value, meta) {
                final index = value.round();
                if (index < 0 || index >= points.length) {
                  return const SizedBox.shrink();
                }
                if ((value - index).abs() > 0.01) {
                  return const SizedBox.shrink();
                }
                return Padding(
                  padding: const EdgeInsets.only(top: 4),
                  child: Text(
                    _formatAxis(points[index].time),
                    style: axisStyle,
                  ),
                );
              },
            ),
          ),
        ),
        lineBarsData: [
          LineChartBarData(
            spots: spots,
            isCurved: true,
            preventCurveOverShooting: true,
            color: color,
            barWidth: 2.5,
            dotData: const FlDotData(show: false),
            belowBarData: BarAreaData(
              show: true,
              color: color.withValues(alpha: 0.16),
            ),
          ),
        ],
      ),
      duration: const Duration(milliseconds: 250),
    );
  }

  String _formatAxis(DateTime time) {
    final local = time.toLocal();
    if (_range.showsHour) {
      return DateFormat('HH:mm').format(local);
    }
    if (_range.showsMonthYear) {
      return DateFormat('MM/yy').format(local);
    }
    return DateFormat('dd/MM').format(local);
  }

  String _formatWhen(DateTime time) {
    final local = time.toLocal();
    if (_range.showsMonthYear) {
      return DateFormat('dd/MM/yy').format(local);
    }
    return DateFormat('dd/MM HH:mm').format(local);
  }
}

/// Six ranges (24h … 1A) sharing the card width equally, so the selector
/// never overflows even on a 360 dp wide phone.
class _RangeSelector extends StatelessWidget {
  final ChartRange selected;
  final ValueChanged<ChartRange> onChanged;

  const _RangeSelector({required this.selected, required this.onChanged});

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return Container(
      decoration: BoxDecoration(
        border: Border.all(color: scheme.outline),
        borderRadius: BorderRadius.circular(20),
      ),
      clipBehavior: Clip.antiAlias,
      child: Row(
        children: [
          for (var i = 0; i < ChartRange.values.length; i++) ...[
            if (i > 0)
              Container(width: 1, height: 36, color: scheme.outlineVariant),
            Expanded(
              child: _RangeOption(
                range: ChartRange.values[i],
                selected: ChartRange.values[i] == selected,
                onTap: () => onChanged(ChartRange.values[i]),
              ),
            ),
          ],
        ],
      ),
    );
  }
}

class _RangeOption extends StatelessWidget {
  final ChartRange range;
  final bool selected;
  final VoidCallback onTap;

  const _RangeOption({
    required this.range,
    required this.selected,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return Semantics(
      button: true,
      selected: selected,
      child: Material(
        color: selected ? scheme.secondaryContainer : Colors.transparent,
        child: InkWell(
          onTap: onTap,
          child: SizedBox(
            height: 36,
            child: Center(
              child: FittedBox(
                fit: BoxFit.scaleDown,
                child: Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 2),
                  child: Text(
                    range.label,
                    maxLines: 1,
                    style: TextStyle(
                      fontSize: 13,
                      fontWeight: selected ? FontWeight.w700 : FontWeight.w500,
                      color: selected
                          ? scheme.onSecondaryContainer
                          : scheme.onSurface,
                    ),
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}
