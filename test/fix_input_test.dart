import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:subie/data/receipt.dart';
import 'package:subie/data/subscription.dart';
import 'package:subie/ui/currency_controls.dart';

/// Lines one under another; "label|value" stands side by side.
List<Seen> picture(List<(String, double)> rows) {
  var y = 0.0;
  final out = <Seen>[];
  for (final (text, size) in rows) {
    final height = 24 * size;
    for (final (i, part) in text.split('|').indexed) {
      out.add((text: part, left: i * 400, top: y, right: i * 400 + 200, bottom: y + height));
    }
    y += height + 30;
  }
  return out;
}

Receipt? read(List<(String, double)> rows) => readReceipt(picture(rows), rates: const {}, today: DateTime(2027, 1, 7));

/// [put] in place of the whole of [old], as a paste over a selection does.
String over(TextInputFormatter f, String old, String put) => f
    .formatEditUpdate(
      TextEditingValue(text: old, selection: TextSelection(baseOffset: 0, extentOffset: old.length)),
      TextEditingValue(text: put, selection: TextSelection.collapsed(offset: put.length)),
    )
    .text;

/// [next] after [old], with the cursor at the end.
String typed(TextInputFormatter f, String old, String next) => f
    .formatEditUpdate(
      TextEditingValue(text: old, selection: TextSelection.collapsed(offset: old.length)),
      TextEditingValue(text: next, selection: TextSelection.collapsed(offset: next.length)),
    )
    .text;

void main() {
  tearDown(() => home = 'PKR');

  test('a paste over a number keeps its thousands', () {
    for (final f in [rateInput, decimalInput]) {
      expect(over(f, '1500', '1,499'), '1499');
      expect(over(f, '275.5', '1,499'), '1499');
      expect(typed(f, '1', '1,'), '1.');
      expect(over(f, '1500', ','), '.');
    }
  });

  test('points between thousands in a whole amount', () {
    for (final (put, means) in [('54.990', '54990'), ('1.250.000', '1250000'), ('54.990,00', '54990'), ('1,499.00', '1499'), ('12.5', '13')]) {
      expect(over(wholeInput, '100', put), means, reason: put);
    }
    expect(typed(wholeInput, '54', '54.'), '54');
  });

  test('a date is not a rate, and a code still is', () {
    for (final month in ['Jan', 'Feb', 'Mar', 'Apr', 'May', 'Jun', 'Jul', 'Aug', 'Sep', 'Oct', 'Nov', 'Dec']) {
      expect(read([('Netflix', 1.3), ('1 $month 2027|Rs 1,500', 2)])?.amount, 1500, reason: month);
      expect(read([('1 $month 2027', 1), ('Rs 1,500', 2)])?.amount, 1500, reason: month);
    }
    expect(read([('1 USD|PKR 280.00', 1)]), isNull);
  });

  test('a total that includes a tax is still the total', () {
    for (final label in ['Total (incl. GST)', 'Total (incl. VAT)', 'Total including tax', 'Total inclusive of all taxes', 'Total (inc. GST)', 'Total (VAT included)', 'Grand Total (GST incl.)']) {
      expect(read([('$label|\$11.00', 1)])?.amount, 11, reason: label);
    }
    for (final label in ['GST', 'Incl. GST', 'Total GST included', 'Total includes GST of']) {
      expect(read([('$label|\$1.00', 1)]), isNull, reason: label);
    }
  });

  test('a paid receipt may speak of refunds', () {
    for (final said in ['View our refund policy', 'To request a refund, contact us', 'Refund policy']) {
      expect(read([('Rs 500', 3), (said, 1)])?.amount, 500, reason: said);
    }
    for (final said in ['Refund', 'Refund|View our refund policy', 'Refund of Rs 500', 'Refund request approved']) {
      expect(() => read([(said, 1), ('Rs 500', 3)]), throwsFormatException, reason: said);
    }
  });

  test('a name holding a generic word is still a name', () {
    for (final name in ['Nintendo Switch Online', 'Credit Karma', 'Borderlands']) {
      expect(read([(name, 1.3), ('Rs 500', 3)])!.name, name);
    }
    for (final line in [
      'Transaction ID', 'Your payment was successful', 'Thank you for your purchase', 'Order Number', 'Subtotal',
      'Debited', 'Payment Received', 'Payment Approved', 'Amount Due', 'Order Placed', 'Transaction History', 'Bill Payment', 'E-Receipt', 'Payment Details', 'Online Transaction', 'Transaction Successfully Completed!', 'Money Transferred',
    ]) {
      expect(read([(line, 1.3), ('Rs 500', 3)])!.name, '', reason: line);
    }
  });
}
