/// Window reconstructed from Binance klines (not stored portfolio snapshots).
enum ChartRange {
  h24('24h', '15m', 96),
  d7('7g', '1h', 168),
  d30('30g', '4h', 180),
  m3('3M', '1d', 90),
  m6('6M', '1d', 180),
  y1('1A', '1d', 365);

  const ChartRange(this.label, this.interval, this.limit);

  final String label;
  final String interval;
  final int limit;

  bool get showsHour => this == ChartRange.h24;

  /// Daily candles over half a year or more: month/year labels stay readable.
  bool get showsMonthYear => this == ChartRange.m6 || this == ChartRange.y1;
}
