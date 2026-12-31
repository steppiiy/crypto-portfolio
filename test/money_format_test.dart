import 'package:crypto_portfolio/format/money.dart';
import 'package:crypto_portfolio/format/numbers.dart';
import 'package:crypto_portfolio/models/display_currency.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  group('formatMoneyAmount', () {
    test('grandi totali con 2 decimali e migliaia italiane', () {
      expect(formatMoneyAmount(1234.5), '1.234,50');
      expect(formatMoneyAmount(5000), '5.000,00');
      expect(formatMoneyAmount(0), '0,00');
      expect(formatMoneyAmount(-1234.5), '-1.234,50');
      expect(formatMoneyAmount(1000000.1), '1.000.000,10');
    });

    test('prezzi piccoli mostrano 4 cifre significative', () {
      expect(formatMoneyAmount(0.000004123456), '0,000004123');
      expect(formatMoneyAmount(0.00000000123), '0,000000001230');
      expect(formatMoneyAmount(0.000008), '0,000008000');
      expect(formatMoneyAmount(0.1), '0,1000');
      expect(formatMoneyAmount(0.00123), '0,001230');
    });

    test('nessuna notazione scientifica', () {
      expect(formatMoneyAmount(0.00000000123).contains('e'), isFalse);
      expect(formatMoneyAmount(0.00000000123).contains('E'), isFalse);
    });
  });

  test('formatMoney aggiunge il simbolo della valuta', () {
    expect(formatMoney(0.000004123456, DisplayCurrency.eur), '0,000004123 €');
    expect(formatMoney(1234.5, DisplayCurrency.usd), '1.234,50 USD');
  });

  test('editableNumber e parseDecimal conservano la precisione', () {
    expect(editableNumber(0.000004123456), '0,000004123456');
    expect(editableNumber(0.000008), '0,000008');
    expect(editableNumber(2000.5), '2000,5');
    expect(parseDecimal('0,000004123456'), 0.000004123456);
    expect(parseDecimal(editableNumber(0.00000000123)), closeTo(0.00000000123, 1e-20));
  });
}
