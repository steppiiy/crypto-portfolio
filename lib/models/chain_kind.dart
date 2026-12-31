/// Public chain a watched address belongs to.
enum ChainKind {
  solana('Solana'),
  ethereum('Ethereum'),
  bitcoin('Bitcoin'),
  arbitrum('Arbitrum'),
  hyperliquid('Hyperliquid'),
  hyperevm('HyperEVM');

  const ChainKind(this.label);

  /// Italian UI label. These names are already the usual Italian form.
  final String label;

  static ChainKind? tryParse(String? raw) {
    final name = raw?.trim().toLowerCase();
    if (name == null || name.isEmpty) return null;
    for (final chain in ChainKind.values) {
      if (chain.name == name) return chain;
    }
    return null;
  }

  static final RegExp _eth = RegExp(r'^0x[0-9a-fA-F]{40}$');
  static final RegExp _solana = RegExp(r'^[1-9A-HJ-NP-Za-km-z]{32,44}$');
  static final RegExp _btcLegacy = RegExp(r'^[13][a-km-zA-HJ-NP-Z1-9]{25,34}$');
  static final RegExp _btcBech32 = RegExp(
    r'^bc1[02-9ac-hj-np-z]{11,87}$',
    caseSensitive: false,
  );

  /// Null when [input] is a plausible address for [chain].
  static String? validate(ChainKind chain, String input) {
    final address = input.trim();
    if (address.isEmpty) return 'Inserisci un indirizzo';
    final ok = switch (chain) {
      ChainKind.solana => _solana.hasMatch(address),
      ChainKind.ethereum ||
      ChainKind.arbitrum ||
      ChainKind.hyperliquid ||
      ChainKind.hyperevm => _eth.hasMatch(address),
      ChainKind.bitcoin =>
        _btcLegacy.hasMatch(address) || _btcBech32.hasMatch(address),
    };
    if (ok) return null;
    return switch (chain) {
      ChainKind.solana => 'Indirizzo Solana non valido',
      ChainKind.ethereum =>
        'Indirizzo Ethereum non valido (0x e 40 caratteri esadecimali)',
      ChainKind.arbitrum =>
        'Indirizzo Arbitrum non valido (0x e 40 caratteri esadecimali)',
      ChainKind.hyperliquid =>
        'Indirizzo Hyperliquid non valido (0x e 40 caratteri esadecimali)',
      ChainKind.hyperevm =>
        'Indirizzo HyperEVM non valido (0x e 40 caratteri esadecimali)',
      ChainKind.bitcoin => 'Indirizzo Bitcoin non valido (bech32 o legacy)',
    };
  }

  /// Stable form used as the storage identity. Solana stays case-sensitive.
  static String canonical(ChainKind chain, String input) {
    final address = input.trim();
    return switch (chain) {
      ChainKind.solana => address,
      ChainKind.ethereum ||
      ChainKind.arbitrum ||
      ChainKind.hyperliquid ||
      ChainKind.hyperevm => address.toLowerCase(),
      ChainKind.bitcoin =>
        address.toLowerCase().startsWith('bc1')
            ? address.toLowerCase()
            : address,
    };
  }

  static String failureMessage(ChainKind chain) {
    return switch (chain) {
      ChainKind.solana =>
        'Solana non risponde. Mostro l\'ultimo saldo salvato.',
      ChainKind.ethereum =>
        'Ethereum non risponde. Mostro l\'ultimo saldo salvato.',
      ChainKind.bitcoin =>
        'Bitcoin non risponde. Mostro l\'ultimo saldo salvato.',
      ChainKind.arbitrum =>
        'Arbitrum non risponde. Mostro l\'ultimo saldo salvato.',
      ChainKind.hyperliquid =>
        'Hyperliquid non risponde. Mostro l\'ultimo saldo salvato.',
      ChainKind.hyperevm =>
        'HyperEVM non risponde. Mostro l\'ultimo saldo salvato.',
    };
  }
}
