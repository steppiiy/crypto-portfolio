import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../format/numbers.dart';
import '../models/address_conversion.dart';
import '../models/chain_kind.dart';
import '../models/ethereum_token_display.dart';
import '../models/holding.dart';
import '../models/wallet_balance.dart';
import '../models/watched_address.dart';
import '../providers/portfolio_provider.dart';
import '../services/backup_io.dart';
import '../services/backup_service.dart';
import '../widgets/holding_tile.dart';
import '../widgets/portfolio_chart.dart';
import '../widgets/portfolio_header.dart';
import '../widgets/watched_address_card.dart';
import 'add_address_screen.dart';
import 'add_holding_screen.dart';
import 'holding_detail_screen.dart';
import 'price_simulation_screen.dart';
import 'trades_screen.dart';

class HomeScreen extends StatefulWidget {
  final BackupIo backupIo;

  const HomeScreen({super.key, this.backupIo = const BackupIo()});

  @override
  State<HomeScreen> createState() => _HomeScreenState();
}

class _HomeScreenState extends State<HomeScreen> {
  String? _lastSnack;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      context.read<PortfolioProvider>().init();
    });
  }

  void _maybeSnack(PortfolioProvider portfolio) {
    final err = portfolio.error;
    if (err == null) {
      _lastSnack = null;
      return;
    }
    if (err == _lastSnack) return;
    _lastSnack = err;
    final messenger = ScaffoldMessenger.of(context);
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      messenger.showSnackBar(SnackBar(content: Text(err)));
    });
  }

  Future<void> _confirmDelete(
    BuildContext context,
    String coinId,
    String name,
  ) async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Elimina holding'),
        content: Text('Vuoi eliminare $name dal portfolio?'),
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
    if (ok == true && context.mounted) {
      await context.read<PortfolioProvider>().removeHolding(coinId);
      if (context.mounted) {
        ScaffoldMessenger.of(
          context,
        ).showSnackBar(SnackBar(content: Text('$name eliminato')));
      }
    }
  }

  Future<void> _confirmDeleteAddress(
    BuildContext context,
    WatchedAddress address,
  ) async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Elimina indirizzo'),
        content: Text(
          'Vuoi smettere di osservare ${address.displayTitle}? '
          'Gli holding inseriti a mano restano.',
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
    if (ok == true && context.mounted) {
      await context.read<PortfolioProvider>().removeWatchedAddress(address.id);
      if (context.mounted) {
        ScaffoldMessenger.of(
          context,
        ).showSnackBar(const SnackBar(content: Text('Indirizzo rimosso')));
      }
    }
  }



  Future<void> _convertAddresses({String? addressId}) async {
    final portfolio = context.read<PortfolioProvider>();
    showDialog<void>(
      context: context,
      barrierDismissible: false,
      builder: (ctx) => const PopScope(
        canPop: false,
        child: Center(
          child: Card(
            child: Padding(
              padding: EdgeInsets.all(24),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  CircularProgressIndicator(),
                  SizedBox(height: 16),
                  Text('Aggiornamento dei saldi…'),
                ],
              ),
            ),
          ),
        ),
      ),
    );
    AddressConversionPlan plan;
    try {
      plan = await portfolio.prepareConversion(addressId: addressId);
    } on AddressConversionException catch (e) {
      if (!mounted) return;
      Navigator.of(context, rootNavigator: true).pop();
      await _showMessage('Impossibile convertire', e.message);
      return;
    } catch (_) {
      if (!mounted) return;
      Navigator.of(context, rootNavigator: true).pop();
      await _showMessage(
        'Impossibile convertire',
        'Impossibile aggiornare i saldi. Controlla la connessione e riprova. '
        'Nessun dato è stato convertito.',
      );
      return;
    }
    if (!mounted) return;
    Navigator.of(context, rootNavigator: true).pop();
    final ok = await _confirmConversion(plan);
    if (ok != true || !mounted) return;
    try {
      await portfolio.applyConversion(plan);
    } catch (_) {
      if (!mounted) return;
      _snack('Impossibile salvare gli holding manuali.');
      return;
    }
    if (!mounted) return;
    final copied = plan.allRows.length;
    _snack(
      copied == 0
          ? 'Indirizzo rimosso. Nessun saldo da copiare.'
          : (copied == 1
                ? 'Saldo copiato tra gli holding inseriti a mano.'
                : 'Saldi copiati tra gli holding inseriti a mano.'),
    );
  }

  Future<void> _showMessage(String title, String message) {
    return showDialog<void>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text(title),
        content: Text(message),
        actions: [
          FilledButton(
            onPressed: () => Navigator.pop(ctx),
            child: const Text('OK'),
          ),
        ],
      ),
    );
  }

  Future<bool?> _confirmConversion(AddressConversionPlan plan) {
    final unpriced = plan.unpricedSymbols;
    return showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Converti in manuale'),
        content: SingleChildScrollView(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            mainAxisSize: MainAxisSize.min,
            children: [
              Text(
                plan.addresses.length == 1
                    ? 'I saldi seguenti verranno copiati tra gli holding '
                          'inseriti a mano e l\'indirizzo non verrà più interrogato.'
                    : 'I saldi seguenti verranno copiati tra gli holding '
                          'inseriti a mano e gli indirizzi non verranno più interrogati.',
              ),
              const SizedBox(height: 12),
              if (plan.allRows.isEmpty)
                const Text('Nessun saldo da copiare.')
              else
                for (final group in plan.groups) ...[
                  if (plan.groups.length > 1) ...[
                    Text(
                      '${group.title} · ${group.chainLabel}',
                      style: const TextStyle(fontWeight: FontWeight.w600),
                    ),
                    const SizedBox(height: 4),
                  ],
                  if (group.rows.isEmpty)
                    const Padding(
                      padding: EdgeInsets.only(bottom: 8),
                      child: Text('Nessun saldo da copiare.'),
                    )
                  else
                    for (final row in group.rows)
                      Padding(
                        padding: const EdgeInsets.only(bottom: 4),
                        child: Text(
                          '• ${row.symbol} — ${formatQtyPrecise(row.quantity)}',
                        ),
                      ),
                  if (plan.groups.length > 1) const SizedBox(height: 8),
                ],
              if (unpriced.isNotEmpty) ...[
                const SizedBox(height: 8),
                Text(
                  unpriced.length == 1
                      ? '${unpriced.single} resta tra gli holding anche se '
                            'Binance non ne ha il prezzo.'
                      : '${unpriced.join(', ')} restano tra gli holding anche se '
                            'Binance non ne ha il prezzo.',
                ),
              ],
              const SizedBox(height: 12),
              const Text(
                'Consiglio: esporta prima un backup dal menu ⋮, così puoi '
                'tornare indietro se serve.',
              ),
            ],
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: const Text('Annulla'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(ctx, true),
            child: const Text('Converti'),
          ),
        ],
      ),
    );
  }

  void _openSimulation() {
    Navigator.push(
      context,
      MaterialPageRoute(builder: (_) => const PriceSimulationScreen()),
    );
  }

  void _snack(String message) {
    final messenger = ScaffoldMessenger.of(context);
    messenger.clearSnackBars();
    messenger.showSnackBar(SnackBar(content: Text(message)));
  }

  Future<void> _exportBackup() async {
    final portfolio = context.read<PortfolioProvider>();
    final name = PortfolioBackup.fileName();
    try {
      final json = portfolio.exportBackupJson();
      final saved = await widget.backupIo.saveFile(
        fileName: name,
        contents: json,
      );
      if (!mounted) return;
      if (saved) {
        _snack('Backup salvato.');
      }
    } catch (_) {
      if (!mounted) return;
      _snack('Impossibile salvare il backup.');
    }
  }

  Future<void> _restoreBackup() async {
    final String? raw;
    try {
      raw = await widget.backupIo.pickFile();
    } catch (_) {
      if (!mounted) return;
      _snack('Impossibile leggere il file.');
      return;
    }
    if (raw == null) return;
    final PortfolioBackup backup;
    try {
      backup = PortfolioBackup.decode(raw);
    } on FormatException catch (e) {
      if (!mounted) return;
      final message = e.message.trim().isEmpty
          ? 'Backup non valido.'
          : e.message;
      _snack(message);
      return;
    } catch (_) {
      if (!mounted) return;
      _snack('Backup non valido.');
      return;
    }
    if (!mounted) return;
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Ripristina backup'),
        content: const Text('Sostituire i dati attuali?'),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: const Text('Annulla'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(ctx, true),
            child: const Text('Ripristina'),
          ),
        ],
      ),
    );
    if (ok != true || !mounted) return;
    try {
      await context.read<PortfolioProvider>().restoreBackup(backup);
      if (!mounted) return;
      _snack('Backup ripristinato.');
    } catch (_) {
      if (!mounted) return;
      _snack('Impossibile ripristinare il backup.');
    }
  }

  void _openAddMenu() {
    showModalBottomSheet<void>(
      context: context,
      showDragHandle: true,
      builder: (ctx) => SafeArea(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            ListTile(
              leading: const Icon(Icons.toll),
              title: const Text('Aggiungi holding'),
              subtitle: const Text('Quantità inserita a mano'),
              onTap: () {
                Navigator.pop(ctx);
                Navigator.push(
                  context,
                  MaterialPageRoute(builder: (_) => const AddHoldingScreen()),
                );
              },
            ),
            ListTile(
              leading: const Icon(Icons.account_balance_wallet_outlined),
              title: const Text('Aggiungi indirizzo'),
              subtitle: const Text(
                'Solana, Ethereum, Bitcoin, Arbitrum, Hyperliquid, HyperEVM',
              ),
              onTap: () {
                Navigator.pop(ctx);
                Navigator.push(
                  context,
                  MaterialPageRoute(builder: (_) => const AddAddressScreen()),
                );
              },
            ),
          ],
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text('Il mio Portfolio Crypto'),
        centerTitle: true,
        actions: [
          IconButton(
            tooltip: 'Compravendite',
            icon: const Icon(Icons.receipt_long_outlined),
            onPressed: () => Navigator.push(
              context,
              MaterialPageRoute(builder: (_) => const TradesScreen()),
            ),
          ),
          IconButton(
            tooltip: 'Aggiorna prezzi e saldi',
            icon: const Icon(Icons.refresh),
            onPressed: () => context.read<PortfolioProvider>().refreshPrices(
              userInitiated: true,
            ),
          ),
          PopupMenuButton<String>(
            tooltip: 'Altro',
            onSelected: (value) {
              if (value == 'simulate') _openSimulation();
              if (value == 'convert-all') _convertAddresses();
              if (value == 'export') _exportBackup();
              if (value == 'restore') _restoreBackup();
            },
            itemBuilder: (context) {
              final hasAddresses = context
                  .read<PortfolioProvider>()
                  .watched
                  .isNotEmpty;
              return [
                const PopupMenuItem(
                  value: 'simulate',
                  child: Text('Simulazione prezzo'),
                ),
                if (hasAddresses)
                  const PopupMenuItem(
                    value: 'convert-all',
                    child: Text('Converti tutti gli indirizzi in manuale'),
                  ),
                const PopupMenuItem(
                  value: 'export',
                  child: Text('Esporta backup'),
                ),
                const PopupMenuItem(
                  value: 'restore',
                  child: Text('Ripristina backup'),
                ),
              ];
            },
          ),
        ],
      ),
      body: Consumer<PortfolioProvider>(
        builder: (context, portfolio, _) {
          _maybeSnack(portfolio);
          final holdings = portfolio.holdings;
          final watched = portfolio.watched;
          final empty = holdings.isEmpty && watched.isEmpty;
          final rows = <_HomeRow>[
            const _OverviewRow(),
            if (portfolio.hasChart) const _ChartRow(),
            if (portfolio.error != null) _BannerRow(portfolio.error!),
            if (portfolio.chainError != null) _BannerRow(portfolio.chainError!),
            if (!portfolio.ready)
              const _StatusRow.loading()
            else if (empty)
              const _StatusRow.empty()
            else ...[
              if (holdings.isNotEmpty && watched.isNotEmpty)
                const _TitleRow('Inseriti a mano'),
              for (final holding in holdings) _HoldingRow(holding),
              if (watched.isNotEmpty) const _TitleRow('Indirizzi osservati'),
              for (final address in watched) ...[
                _AddressRow(address),
                ..._tokenRows(address),
              ],
            ],
          ];
          return RefreshIndicator(
            onRefresh: () => portfolio.refreshPrices(userInitiated: true),
            child: ListView.builder(
              physics: const AlwaysScrollableScrollPhysics(),
              padding: const EdgeInsets.only(bottom: 88),
              itemCount: rows.length,
              itemBuilder: (context, index) {
                final row = rows[index];
                return switch (row) {
                  _OverviewRow() => PortfolioHeader(
                    total: portfolio.totalValue,
                    currency: portfolio.currency,
                    lastRefresh: portfolio.lastRefresh,
                    loading: portfolio.loading,
                    partialPrices:
                        portfolio.pricesIncomplete &&
                        portfolio.totalValue != null,
                    onCurrencyChanged: portfolio.setCurrency,
                  ),
                  _ChartRow() => PortfolioChart(
                    currency: portfolio.currency,
                    holdings: holdings,
                    reloadToken: portfolio.historyToken,
                    load: portfolio.loadHistory,
                  ),
                  _BannerRow(:final message) => _ErrorBanner(
                    message: message,
                    onRetry: () => portfolio.refreshPrices(userInitiated: true),
                  ),
                  _StatusRow(:final loading) =>
                    loading
                        ? const Padding(
                            padding: EdgeInsets.symmetric(vertical: 48),
                            child: Center(child: CircularProgressIndicator()),
                          )
                        : const _EmptyState(),
                  _TitleRow(:final text) => _SectionTitle(text),
                  _HoldingRow(:final holding) => HoldingTile(
                    holding: holding,
                    currency: portfolio.currency,
                    onTap: () {
                      Navigator.push(
                        context,
                        MaterialPageRoute(
                          builder: (_) =>
                              HoldingDetailScreen.manual(coinId: holding.coinId),
                        ),
                      );
                    },
                    onDelete: () =>
                        _confirmDelete(context, holding.coinId, holding.name),
                  ),
                  _AddressRow(:final address) => Card(
                    margin: const EdgeInsets.symmetric(
                      horizontal: 12,
                      vertical: 6,
                    ),
                    child: Padding(
                      padding: const EdgeInsets.fromLTRB(16, 12, 8, 12),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          WatchedAddressHeader(
                            address: address,
                            onDelete: () =>
                                _confirmDeleteAddress(context, address),
                            onConvertToManual: () =>
                                _convertAddresses(addressId: address.id),
                          ),
                          if (address.balances.isEmpty)
                            Padding(
                              padding: const EdgeInsets.only(top: 8, bottom: 4),
                              child: Text(
                                address.error == null
                                    ? 'Nessun saldo'
                                    : 'Nessun saldo aggiornato',
                                style: Theme.of(context).textTheme.bodyMedium
                                    ?.copyWith(
                                      color: Theme.of(
                                        context,
                                      ).colorScheme.onSurfaceVariant,
                                    ),
                              ),
                            ),
                        ],
                      ),
                    ),
                  ),
                  _TokenRow(:final balance, :final addressId) => Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 16),
                    child: WatchedBalanceTile(
                      balance: balance,
                      currency: portfolio.currency,
                      onTap: () {
                        Navigator.push(
                          context,
                          MaterialPageRoute(
                            builder: (_) => HoldingDetailScreen.watched(
                              addressId: addressId,
                              symbol: balance.symbol,
                            ),
                          ),
                        );
                      },
                    ),
                  ),
                  _NoteRow(:final text) => Padding(
                    padding: const EdgeInsets.fromLTRB(16, 8, 16, 4),
                    child: Text(
                      text,
                      style: Theme.of(context).textTheme.bodySmall?.copyWith(
                        color: Theme.of(context).colorScheme.onSurfaceVariant,
                      ),
                    ),
                  ),
                };
              },
            ),
          );
        },
      ),
      floatingActionButton: FloatingActionButton.extended(
        onPressed: _openAddMenu,
        icon: const Icon(Icons.add),
        label: const Text('Aggiungi'),
      ),
    );
  }
}

class _SectionTitle extends StatelessWidget {
  final String text;

  const _SectionTitle(this.text);

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 12, 16, 4),
      child: Text(
        text,
        style: Theme.of(context).textTheme.titleSmall?.copyWith(
          color: Theme.of(context).colorScheme.onSurfaceVariant,
        ),
      ),
    );
  }
}

class _ErrorBanner extends StatelessWidget {
  final String message;
  final VoidCallback onRetry;

  const _ErrorBanner({required this.message, required this.onRetry});

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return Padding(
      padding: const EdgeInsets.fromLTRB(12, 8, 12, 4),
      child: Material(
        color: scheme.errorContainer,
        borderRadius: BorderRadius.circular(12),
        child: Padding(
          padding: const EdgeInsets.fromLTRB(12, 12, 8, 12),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Icon(Icons.wifi_off, color: scheme.onErrorContainer),
              const SizedBox(width: 12),
              Expanded(
                child: Text(
                  message,
                  style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                    color: scheme.onErrorContainer,
                  ),
                ),
              ),
              TextButton(onPressed: onRetry, child: const Text('Riprova')),
            ],
          ),
        ),
      ),
    );
  }
}

class _EmptyState extends StatelessWidget {
  const _EmptyState();

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Padding(
      padding: const EdgeInsets.fromLTRB(32, 48, 32, 32),
      child: Column(
        children: [
          Icon(
            Icons.account_balance_wallet_outlined,
            size: 72,
            color: theme.colorScheme.outline,
          ),
          const SizedBox(height: 16),
          Text('Nessun holding', style: theme.textTheme.titleLarge),
          const SizedBox(height: 8),
          Text(
            'Tocca «Aggiungi» per inserire le tue criptovalute\n'
            'o un indirizzo pubblico da osservare.\n'
            'I prezzi arrivano da Binance, in EUR o USD.',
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

List<_HomeRow> _tokenRows(WatchedAddress address) {
  final ethereum = address.chain == ChainKind.ethereum;
  final shown = ethereum
      ? EthereumTokenDisplay.shown(address.balances)
      : address.balances;
  final hidden = ethereum
      ? EthereumTokenDisplay.hiddenUnpriced(address.balances)
      : 0;
  return [
    for (final balance in shown) _TokenRow(balance, address.id),
    if (hidden > 0) _NoteRow(EthereumTokenDisplay.hiddenLabel(hidden)),
  ];
}

sealed class _HomeRow {
  const _HomeRow();
}

class _OverviewRow extends _HomeRow {
  const _OverviewRow();
}

class _ChartRow extends _HomeRow {
  const _ChartRow();
}

class _BannerRow extends _HomeRow {
  final String message;
  const _BannerRow(this.message);
}

class _StatusRow extends _HomeRow {
  final bool loading;
  const _StatusRow.loading() : loading = true;
  const _StatusRow.empty() : loading = false;
}

class _TitleRow extends _HomeRow {
  final String text;
  const _TitleRow(this.text);
}

class _HoldingRow extends _HomeRow {
  final Holding holding;
  const _HoldingRow(this.holding);
}

class _AddressRow extends _HomeRow {
  final WatchedAddress address;
  const _AddressRow(this.address);
}

class _TokenRow extends _HomeRow {
  final WalletBalance balance;
  final String addressId;
  const _TokenRow(this.balance, this.addressId);
}

class _NoteRow extends _HomeRow {
  final String text;
  const _NoteRow(this.text);
}
