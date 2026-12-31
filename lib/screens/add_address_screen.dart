import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../models/chain_kind.dart';
import '../providers/portfolio_provider.dart';

class AddAddressScreen extends StatefulWidget {
  const AddAddressScreen({super.key});

  @override
  State<AddAddressScreen> createState() => _AddAddressScreenState();
}

class _AddAddressScreenState extends State<AddAddressScreen> {
  final _addressController = TextEditingController();
  final _labelController = TextEditingController();
  ChainKind _chain = ChainKind.ethereum;
  bool _saving = false;

  @override
  void dispose() {
    _addressController.dispose();
    _labelController.dispose();
    super.dispose();
  }

  String get _hint => switch (_chain) {
    ChainKind.solana => 'Indirizzo base58',
    ChainKind.bitcoin => 'bc1… oppure indirizzo legacy',
    ChainKind.ethereum ||
    ChainKind.arbitrum ||
    ChainKind.hyperliquid ||
    ChainKind.hyperevm => '0x e 40 caratteri esadecimali',
  };

  Future<void> _save() async {
    setState(() => _saving = true);
    final error = await context.read<PortfolioProvider>().addWatchedAddress(
      chain: _chain,
      address: _addressController.text,
      label: _labelController.text,
    );
    if (!mounted) return;
    setState(() => _saving = false);
    if (error != null) {
      ScaffoldMessenger.of(
        context,
      ).showSnackBar(SnackBar(content: Text(error)));
      return;
    }
    Navigator.pop(context);
    ScaffoldMessenger.of(
      context,
    ).showSnackBar(const SnackBar(content: Text('Indirizzo aggiunto')));
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('Aggiungi indirizzo')),
      body: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          Text(
            'Solo indirizzi pubblici. L\'app legge i saldi, non chiede chiavi.',
            style: Theme.of(context).textTheme.bodyMedium,
          ),
          const SizedBox(height: 16),
          DropdownButtonFormField<ChainKind>(
            initialValue: _chain,
            decoration: const InputDecoration(
              labelText: 'Catena',
              border: OutlineInputBorder(),
            ),
            items: [
              for (final chain in ChainKind.values)
                DropdownMenuItem(value: chain, child: Text(chain.label)),
            ],
            onChanged: _saving
                ? null
                : (value) {
                    if (value == null) return;
                    setState(() => _chain = value);
                  },
          ),
          const SizedBox(height: 16),
          TextField(
            controller: _addressController,
            decoration: InputDecoration(
              labelText: 'Indirizzo pubblico',
              hintText: _hint,
              border: const OutlineInputBorder(),
            ),
            autocorrect: false,
            enableSuggestions: false,
            minLines: 1,
            maxLines: 3,
          ),
          const SizedBox(height: 16),
          TextField(
            controller: _labelController,
            decoration: const InputDecoration(
              labelText: 'Etichetta (facoltativa)',
              hintText: 'es. Wallet principale',
              border: OutlineInputBorder(),
            ),
            textCapitalization: TextCapitalization.sentences,
          ),
          const SizedBox(height: 24),
          FilledButton.icon(
            onPressed: _saving ? null : _save,
            icon: _saving
                ? const SizedBox(
                    width: 18,
                    height: 18,
                    child: CircularProgressIndicator(strokeWidth: 2),
                  )
                : const Icon(Icons.visibility),
            label: Text(_saving ? 'Lettura saldi…' : 'Osserva indirizzo'),
          ),
        ],
      ),
    );
  }
}
