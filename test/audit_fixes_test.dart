import 'package:exchange_app/models.dart';
import 'package:exchange_app/quote_controller.dart';
import 'package:exchange_app/utils.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  group('number input', () {
    test('parseAmount ignores commas/₹ and treats negatives and junk as 0', () {
      expect(parseAmount('1,000'), 1000);
      expect(parseAmount('₹ 2,50,000.5'), 250000.5);
      expect(parseAmount('-5'), 0);
      expect(parseAmount('abc'), 0);
      expect(parseAmount(''), 0);
    });

    test('DecimalInputFormatter cleans pasted amounts and blocks minus/letters', () {
      final f = DecimalInputFormatter();
      TextEditingValue run(String old, String typed) =>
          f.formatEditUpdate(TextEditingValue(text: old), TextEditingValue(text: typed));
      expect(run('', '1,000').text, '1000');
      expect(run('12', '12.5').text, '12.5');
      expect(run('12.5', '12.5.').text, '12.5');
      expect(run('5', '-5').text, '5');
      expect(run('5', '5a').text, '5');
    });

    test('Indian grouping for display, plain for fields', () {
      expect(formatMoney(124982), '1,24,982');
      expect(formatMoneyPlain(124982), '124982');
      expect(formatMoney2(8000), '8,000.00');
      expect(formatQtyGrouped(6660000), '66,60,000');
      expect(formatQtyGrouped(539.567568), '539.567568');
    });
  });

  group('quote controller', () {
    test('No Charges survives save -> load (it used to switch back on charges)', () {
      final c = QuoteController();
      c.rows[0].name.text = 'USD';
      c.rows[0].qty.text = '100';
      c.rows[0].rate.text = '90';
      c.serviceCtrl.text = '200';
      c.setNoCharges(true);
      final saved = c.buildExchangeForSave();
      expect(saved.noCharges, isTrue);
      expect(saved.grandTotal, 9000);

      final restored = Exchange.fromMap(saved.toMap(), items: saved.items);
      c.clear();
      c.loadExchange(restored);
      expect(c.noCharges, isTrue);
      expect(c.totals.grand, 9000);
    });

    test('empty quote cannot be saved; blank lines are not stored', () {
      final c = QuoteController();
      expect(c.saveProblem, isNotNull);
      expect(c.totals.grand, 0);
      c.rows[0].name.text = 'USD';
      c.rows[0].qty.text = '10';
      c.rows[0].rate.text = '90';
      c.addRow(); // left blank
      expect(c.saveProblem, isNull);
      expect(c.buildExchangeForSave().items.length, 1);
    });

    test('the same quote is only saved once', () {
      final c = QuoteController();
      c.rows[0].qty.text = '10';
      c.rows[0].rate.text = '90';
      expect(c.isAlreadySaved, isFalse);
      c.markSaved(7);
      expect(c.isAlreadySaved, isTrue);
      c.setDealType('purchase');
      expect(c.isAlreadySaved, isFalse);
    });

    test('tapping in and out of the total without changing it leaves qty alone', () {
      final c = QuoteController();
      c.rows[0].qty.text = '1000';
      c.rows[0].rate.text = '92.5';
      c.beginGrandEdit();
      c.endGrandEdit();
      expect(c.rows[0].qty.text, '1000');
    });
  });

  group('saved quotes', () {
    Exchange quote({int id = 3, String deal = 'sale', double grand = 71347}) => Exchange(
          id: id,
          createdAt: DateTime(2026, 12, 26),
          dealType: deal,
          cnTotal: 71042,
          service: 150,
          gstExchange: 127.9,
          gstService: 27,
          grandTotal: grand,
          items: const [ExchangeItem(name: 'VND CARD', qty: 6660000, rate: 0.0037)],
        );

    test('search matches currency, total, quote number and deal type', () {
      final e = quote();
      expect(e.matches('vnd'), isTrue);
      expect(e.matches('71,347'), isTrue);
      expect(e.matches('#3'), isTrue);
      expect(e.matches('sale'), isTrue);
      expect(e.matches('purchase'), isFalse);
      expect(e.matches('usd'), isFalse);
    });

    test('older records without no_charges are read correctly', () {
      final withCharges = quote().toMap()..remove('no_charges');
      expect(Exchange.fromMap(withCharges).noCharges, isFalse);
      final noCharges = {...withCharges, 'gst_exchange': 0, 'gst_service': 0, 'service': 0};
      expect(Exchange.fromMap(noCharges).noCharges, isTrue);
    });
  });
}
