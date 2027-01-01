import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:subie/data/receipt.dart';
import 'package:subie/data/subscription.dart';
import 'package:subie/ui/currency_controls.dart';

DateTime d(int y, int m, [int day = 5]) => DateTime(y, m, day);

Subscription paid(DateTime first, Map<DateTime, double> marks) => marks.entries.fold(
  Subscription(id: 'a', name: 'a', icon: 'netflix', amount: 1, first: first),
  (s, e) => Subscription.fromJson({...s.toJson(), 'amount': e.value}).pay(e.key),
);

Subscription movedTo(Subscription s, DateTime first, DateTime today) =>
    Subscription.fromJson({...s.toJson(), 'first': first.toIso8601String()}).rescheduled(today, billing: false, corrected: true, was: s.first);

void main() {
  test('a date corrected by whole months keeps the amounts on those charges', () {
    final s = paid(d(2026, 9), {d(2026, 9): 1000, d(2026, 10): 1000, d(2026, 11): 1500, d(2026, 12): 1700});
    expect(movedTo(s, d(2026, 11), d(2026, 12, 20)).payments.map((p) => p.amount), [1500, 1700]);
  });

  test('paid up to is never behind the last recorded charge', () {
    final s = paid(d(2026, 9, 1), {for (final m in [9, 10, 11, 12]) d(2026, m, 1): 1});
    final after = movedTo(s, d(2026, 10, 16), d(2026, 12, 20));
    expect(after.paidTo, after.payments.last.charge);
  });

  test('undoing two marks, earlier first, leaves both off', () {
    final s = paid(d(2027, 1), {d(2027, 1): 1, d(2027, 2): 1, d(2027, 3): 1});
    final after = s.unpay(d(2027, 2), d(2027, 1)).unpay(d(2027, 3), d(2027, 2));
    expect(after.paidTo, d(2027, 1));
  });

  test('a pasted 1,499 is a thousand and more in thousandths too', () {
    final out = milsInput.formatEditUpdate(const TextEditingValue(text: '4.525', selection: TextSelection(baseOffset: 0, extentOffset: 5)), const TextEditingValue(text: '1,499'));
    expect(out.text, '1499');
    expect(milsInput.formatEditUpdate(const TextEditingValue(text: '4.52'), const TextEditingValue(text: '4.525')).text, '4.525');
  });

  test('a heading about the payment is not taken for the name', () {
    Seen line(String text, double top, double height) => (text: text, left: 0, top: top, right: 400, bottom: top + height);
    for (final heading in ['Order #GPA.3344-AB', 'Invoice INV-2231', 'Your receipt from Apple', 'Amount debited from your account', 'Payment made']) {
      final got = readReceipt([line(heading, 0, 30), line('Netflix', 80, 30), line('Rs 1,500', 160, 60)], rates: const {}, today: DateTime(2027, 1, 7));
      expect(got?.name, 'Netflix', reason: heading);
    }
  });
}
