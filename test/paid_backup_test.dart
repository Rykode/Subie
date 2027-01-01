import 'dart:convert';
import 'dart:typed_data';

import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:subie/data/backup.dart';
import 'package:subie/data/store.dart';
import 'package:subie/data/subscription.dart';

Subscription sub(DateTime first) => Subscription(id: 'a', name: 'a', icon: 'netflix', amount: 100, first: first);

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  group('paid means marked', () {
    final jan = DateTime(2027, 1, 5), feb = DateTime(2027, 2, 5), mar = DateTime(2027, 3, 5);

    test('a later mark leaves the ones before it unpaid', () {
      final s = sub(jan).pay(mar);
      expect([s.isPaid(jan), s.isPaid(feb), s.isPaid(mar)], [false, false, true]);
      expect(s.pay(jan).isPaid(jan), isTrue);
      expect(s.pay(jan).isPaid(feb), isFalse);
      expect(s.unpay(mar).paidTo, isNull);
      expect(Subscription.fromJson(s.toJson()).isPaid(feb), isFalse);
    });

    test('a skipped charge put back has not been paid', () {
      final s = sub(jan).skip(jan).pay(feb).unskip(jan);
      expect([s.isPaid(jan), s.isPaid(feb)], [false, true]);
    });

    test('taking off an earlier mark leaves the later one', () {
      final s = sub(jan).pay(feb).pay(jan).unpay(jan);
      expect([s.isPaid(jan), s.isPaid(feb)], [false, true]);
      expect(s.payments.single.charge, feb);
    });

    test('cancelled, what was gone past is not owed', () async {
      SharedPreferences.setMockInitialValues({});
      final store = Store(await SharedPreferences.getInstance(), clock: () => DateTime(2027, 1, 2));
      await store.save(Subscription.fromJson({...sub(jan).pay(feb).toJson(), 'cancelled': DateTime(2027, 1, 2).toIso8601String()}));
      expect(store.leftToPay(DateTime(2027, 1)), 0);
    });

    test('what was saved before still counts as it did', () {
      final old = Subscription.fromJson({...sub(jan).toJson(), 'paidTo': mar.toIso8601String()});
      expect([old.isPaid(jan), old.isPaid(feb), old.isPaid(mar)], [true, true, true]);
    });

    test('what was gone past is still left to pay', () async {
      SharedPreferences.setMockInitialValues({});
      final store = Store(await SharedPreferences.getInstance(), clock: () => DateTime(2027, 1, 2));
      await store.save(Subscription(id: 'a', name: 'a', icon: 'netflix', amount: 100, first: DateTime(2027, 1, 3), cycle: Cycle.custom, everyDays: 7));
      await store.markPaid('a', DateTime(2027, 1, 10));
      expect(store.leftToPay(DateTime(2027, 1)), 400);
    });
  });

  test('receipt pictures go into a backup and come back', () async {
    final files = <String, Uint8List>{'one.jpg': Uint8List.fromList([0xFF, 0xD8, 3])};
    TestWidgetsFlutterBinding.instance.defaultBinaryMessenger.setMockMethodCallHandler(const MethodChannel('subie/files'), (call) async {
      final args = call.arguments as Map?;
      if (call.method == 'receipt') return files[args!['name']];
      if (call.method == 'putReceipt') {
        files[args!['name'] as String] = args['bytes'] as Uint8List;
        return true;
      }
      return null;
    });
    SharedPreferences.setMockInitialValues({});
    final store = Store(await SharedPreferences.getInstance(), clock: () => DateTime(2027, 1, 7));
    final day = DateTime(2027, 1, 5);
    await store.save(sub(day).pay(day));
    await store.setReceipt('a', day, 'one.jpg');
    final text = await store.backupText();
    expect(readBackup(text).items, hasLength(1));
    expect(backupReceipts(text).single.jpg, [0xFF, 0xD8, 3]);

    await store.setReceipt('a', day, null);
    await store.restoreReceipts(backupReceipts(text));
    expect(files[store.receiptFor('a', day)], [0xFF, 0xD8, 3]);

    await store.setReceiptsInBackup(false);
    expect(jsonDecode(await store.backupText()), isNot(contains('receipts')));
  });
}
