import 'dart:async';
import 'dart:convert';

import 'package:flutter/services.dart';
import 'package:flutter_local_notifications/flutter_local_notifications.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:subie/data/import.dart';
import 'package:subie/data/reminders.dart';
import 'package:subie/data/store.dart';
import 'package:subie/data/subscription.dart';

Subscription sub(String id, DateTime first) => Subscription(id: id, name: id, icon: 'netflix', amount: 100, first: first);

Subscription movedTo(Subscription s, DateTime first, DateTime today) =>
    Subscription.fromJson({...s.toJson(), 'first': first.toIso8601String()}).rescheduled(today, billing: false, corrected: true);

Future<Store> storeAt(DateTime now) async => Store(await SharedPreferences.getInstance(), clock: () => now);

/// A reload puts back what was saved when it began, as the real one can.
class SlowReload implements SharedPreferences {
  SlowReload(this.real);
  final SharedPreferences real;
  final gate = Completer<void>();

  @override
  Future<void> reload() async {
    final was = {for (final k in real.getKeys()) k: real.get(k)};
    await gate.future;
    for (final k in real.getKeys().toList()) {
      if (!was.containsKey(k)) await real.remove(k);
    }
    for (final e in was.entries) {
      if (e.value case final bool v) await real.setBool(e.key, v);
    }
  }

  @override
  bool? getBool(String key) => real.getBool(key);
  @override
  String? getString(String key) => real.getString(key);
  @override
  List<String>? getStringList(String key) => real.getStringList(key);
  @override
  Object? get(String key) => real.get(key);
  @override
  int? getInt(String key) => real.getInt(key);
  @override
  double? getDouble(String key) => real.getDouble(key);
  @override
  Future<bool> setBool(String key, bool value) => real.setBool(key, value);

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  setUp(() => SharedPreferences.setMockInitialValues({}));

  test('1: a date put right by two weeks keeps every month paid', () {
    var s = sub('a', DateTime(2027, 1, 5));
    for (var m = 1; m <= 3; m++) {
      s = s.pay(DateTime(2027, m, 5));
    }
    final later = movedTo(s, DateTime(2027, 1, 20), DateTime(2027, 3, 25));
    expect(later.payments.map((p) => p.charge), [DateTime(2027, 1, 20), DateTime(2027, 2, 20), DateTime(2027, 3, 20)]);
    expect(later.paidTo, DateTime(2027, 3, 20));

    // Further than half a month, which only the date as it was can tell.
    final paid = sub('c', DateTime(2027, 1, 20)).pay(DateTime(2027, 1, 20)).pay(DateTime(2027, 2, 20));
    final far = Subscription.fromJson({...paid.toJson(), 'first': DateTime(2027, 1, 1).toIso8601String()})
        .rescheduled(DateTime(2027, 3, 5), billing: false, corrected: true, was: paid.first);
    expect(far.payments.map((p) => p.charge), [DateTime(2027, 1, 1), DateTime(2027, 2, 1)]);

    final two = sub('b', DateTime(2027, 1, 16)).pay(DateTime(2027, 1, 16)).pay(DateTime(2027, 2, 16));
    final earlier = movedTo(two, DateTime(2027, 1, 1), DateTime(2027, 3, 5));
    expect(earlier.payments.map((p) => p.charge), [DateTime(2027, 1, 1), DateTime(2027, 2, 1)]);
    expect(earlier.isPaid(DateTime(2027, 3, 1)), isFalse);
  });

  test('3: a notification leaves a recorded payment alone', () async {
    final store = await storeAt(DateTime(2027, 1, 12));
    await store.save(sub('a', DateTime(2027, 1, 12)).pay(DateTime(2027, 1, 12), (amount: 123, currency: 'PKR')));
    await (await SharedPreferences.getInstance()).setStringList('actions', ['paid|a|${DateTime(2027, 1, 12).toIso8601String()}']);
    await store.takeActions();
    expect(store.items.single.payments.single.amount, 123);
  });

  test('4: an old notification marks nothing once the date has moved', () async {
    final store = await storeAt(DateTime(2027, 1, 12));
    await store.save(sub('a', DateTime(2027, 1, 20)));
    await (await SharedPreferences.getInstance()).setStringList('actions', ['paid|a|${DateTime(2027, 1, 12).toIso8601String()}']);
    await store.takeActions();
    expect(store.items.single.paidTo, isNull);
    expect(store.items.single.payments, isEmpty);
  });

  test('8: bank charges that are no number are refused', () {
    for (final tax in ['NaN', 'Infinity', '-Infinity']) {
      final got = readCsv('Name,Price,Bank charges %\nA,10,$tax', today: DateTime(2027, 1, 1), icon: (_) => 'other', have: const []);
      expect(got.items, isEmpty, reason: tax);
      expect(got.skipped, hasLength(1), reason: tax);
    }
  });

  test('13: a lock switched on during a reload stays on', () async {
    final prefs = SlowReload(await SharedPreferences.getInstance());
    final store = Store(prefs);
    final taking = store.takeActions();
    await pumpEventQueue();
    final locking = store.setLock(true);
    await pumpEventQueue();
    prefs.gate.complete();
    await Future.wait([taking, locking]);
    expect(store.lockOn, isTrue);
  });

  test('14: a new backup folder is written to as new, even mid-backup', () async {
    final writes = <(String, bool)>[];
    final messenger = TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
    messenger.setMockMethodCallHandler(const MethodChannel('subie/files'), (call) async {
      if (call.method == 'keep') {
        final args = call.arguments as Map;
        writes.add((args['folder'] as String, args['fresh'] as bool));
      }
      return null;
    });
    addTearDown(() => messenger.setMockMethodCallHandler(const MethodChannel('subie/files'), null));
    final store = await storeAt(DateTime(2027, 1, 12));
    await store.setAutoFolder('one');
    await store.save(sub('a', DateTime(2027, 1, 12)));
    await store.autoBackup();
    await pumpEventQueue();
    writes.clear();
    final moving = store.setAutoFolder('two');
    final backing = store.autoBackup(again: true);
    await Future.wait([moving, backing]);
    await store.autoBackup();
    expect(writes.firstWhere((w) => w.$1 == 'two'), ('two', true));
  });

  test('15: a save made during a restore is kept', () async {
    final store = await storeAt(DateTime(2027, 1, 12));
    final restoring = store.restore((items: [sub('a', DateTime(2027, 1, 3))], settings: const {}), replace: false);
    final saving = store.save(sub('b', DateTime(2027, 1, 4)));
    await Future.wait([restoring, saving]);
    expect(store.items.map((s) => s.id), unorderedEquals(['a', 'b']));
    expect(Store(await SharedPreferences.getInstance()).items.map((s) => s.id), unorderedEquals(['a', 'b']));
  });

  test('16: a rate too small to turn over is ignored', () async {
    SharedPreferences.setMockInitialValues({'ownRates': jsonEncode({'PKR/USD': 1e-310, 'EUR': 1e-310})});
    final store = await storeAt(DateTime(2027, 1, 12));
    expect(store.rates, isEmpty);
    await store.restore((items: <Subscription>[], settings: {'currency': 'USD', 'ownRates': {'PKR/USD': 1e-310}}), replace: true);
    expect(store.rates.values.every((v) => v.isFinite), isTrue);
    expect(store.ownRates, isEmpty);
  });

  test('18: the currency picked last wins', () async {
    final store = await storeAt(DateTime(2027, 1, 12));
    final fetched = Completer<Rates>();
    store.onRates = () => fetched.future;
    final euro = store.setHome('EUR');
    await store.setHome('PKR');
    fetched.complete({'EUR': 300, 'USD': 280});
    await euro;
    expect(home, 'PKR');
    expect((await SharedPreferences.getInstance()).getString('currency'), isNot('EUR'));
  });

  test('19: undoing paid goes back to how far it was paid', () async {
    final store = await storeAt(DateTime(2027, 3, 5));
    // Marked before payments were written down.
    await store.save(Subscription.fromJson({...sub('a', DateTime(2027, 1, 5)).toJson(), 'paidTo': '2027-02-05'}));
    await store.markPaid('a', DateTime(2027, 3, 5));
    await store.markUnpaid('a', DateTime(2027, 3, 5));
    expect(store.items.single.paidTo, DateTime(2027, 2, 5));
  });

  test('30: the open app hears of a button', () async {
    var heard = 0;
    listenForActions(() => heard++);
    final charge = DateTime(2027, 1, 12).toIso8601String();
    await reminderAction(NotificationResponse(notificationResponseType: NotificationResponseType.selectedNotificationAction, actionId: 'paid', payload: 'a|$charge|$charge'));
    await pumpEventQueue();
    expect(heard, 1);
  });
}
