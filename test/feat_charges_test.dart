import 'dart:convert';

import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:subie/data/backup.dart';
import 'package:subie/data/import.dart';
import 'package:subie/data/logos.dart';
import 'package:subie/data/reminders.dart';
import 'package:subie/data/store.dart';
import 'package:subie/data/subscription.dart';
import 'package:subie/main.dart';
import 'package:subie/ui/form_screen.dart';
import 'package:subie/ui/sheets.dart';

Subscription sub(String id, DateTime first, {Cycle cycle = Cycle.monthly, bool trial = false, String? name, String url = '', List<int> reminders = const [1]}) =>
    Subscription(id: id, name: name ?? id, icon: 'netflix', amount: 100, first: first, cycle: cycle, trial: trial, cancelUrl: url, reminders: reminders);

Future<Store> storeWith(List<Subscription> items, DateTime today, [Map<String, Object> prefs = const {}]) async {
  SharedPreferences.setMockInitialValues({'introSeen': true, ...prefs});
  final store = Store(await SharedPreferences.getInstance(), clock: () => today);
  for (final s in items) {
    await store.save(s);
  }
  return store;
}

void main() {
  setUp(() => findLogo = (_) async => null);

  group('skipping a charge', () {
    final today = DateTime(2027, 1, 10);

    test('it counts nowhere and can be undone', () async {
      final store = await storeWith([sub('a', DateTime(2026, 12, 15))], today);
      final s = store.items.single.skip(DateTime(2027, 1, 15));
      await store.save(s);
      expect(s.next(today), DateTime(2027, 2, 15));
      expect(store.monthTotal(DateTime(2027, 1)), 0);
      expect(store.leftToPay(DateTime(2027, 1)), 0);
      expect(store.chargeDays(DateTime(2027, 1)), isEmpty);
      expect(planReminders([s], today).first.charge, DateTime(2027, 2, 15));
      final row = s.history(today).first;
      expect((row.charge, row.paid, s.isSkipped(row.charge)), (DateTime(2027, 1, 15), false, true));
      expect(s.unskip(DateTime(2027, 1, 15)).next(today), DateTime(2027, 1, 15));
    });

    test('a long gap still finds the charge after', () {
      expect(sub('y', DateTime(2027, 2, 1), cycle: Cycle.yearly).skip(DateTime(2027, 2, 1)).next(today), DateTime(2028, 2, 1));
      expect(sub('o', DateTime(2027, 2, 1), cycle: Cycle.once).skip(DateTime(2027, 2, 1)).next(today), isNull);
    });

    test('it follows a date put right, and is forgotten when it no longer fits', () {
      final s = sub('a', DateTime(2027, 1, 15)).skip(DateTime(2027, 1, 15));
      final moved = Subscription.fromJson({...s.toJson(), 'first': DateTime(2027, 1, 18).toIso8601String()});
      expect(moved.rescheduled(today, billing: false, corrected: true, was: s.first).skipped, [DateTime(2027, 1, 18)]);
      expect(moved.rescheduled(today, billing: false, corrected: false, was: s.first).skipped, isEmpty);
    });

    test('it comes through a backup and the spreadsheet', () {
      final s = sub('a', DateTime(2027, 1, 15)).skip(DateTime(2027, 1, 15));
      final back = readBackup(writeBackup((items: [s], settings: {}))).items.single;
      expect(back.skipped, [DateTime(2027, 1, 15)]);
      final csv = writeCsv([s], const {}, today);
      expect(csv, contains('Skipped'));
      final got = readCsv(csv, have: const [], today: today, icon: (_) => 'other', lists: const ['Personal'], categories: const ['Entertainment']);
      expect(got.items.single.skipped, [DateTime(2027, 1, 15)]);
    });
  });

  group('reminders', () {
    final now = DateTime(2027, 1, 1);
    final trial = sub('t', DateTime(2027, 1, 20), trial: true, name: 'Netflix', reminders: const [1, 7]);

    test('a trial counts down in place of the usual ones on those days', () {
      final plan = planReminders([trial], now, countdown: true).where((p) => p.charge == trial.first).toList();
      expect([for (final p in plan) (p.at.day, p.countdown)], [(13, false), (17, true), (19, true)]);
      expect(plan[1].title, 'Netflix: 3 days left in your free trial');
      expect(plan[2].title, 'Netflix: 1 day left in your free trial');
      expect(plan[1].body, 'Then Rs 100 from 20 Jan. Tap to keep or cancel.');
      expect(planReminders([trial], now).where((p) => p.countdown), isEmpty);
    });

    test('the price can be left out', () {
      final plan = planReminders([trial], now, countdown: true, showPrice: false);
      expect([for (final p in plan) p.body], isNot(contains(contains('Rs'))));
      final hidden = planReminders([trial], now, countdown: true, private: true);
      expect([for (final p in hidden) '${p.title} ${p.body}'], isNot(contains(contains('Netflix'))));
    });

    test('the choices are kept, backed up and checked on the way back', () async {
      final store = await storeWith([trial], now);
      expect((store.trialCountdown, store.priceInReminders, store.reminderSound), (true, true, 'default'));
      await store.setReminderWords(countdown: false, price: false, sound: 'silent');
      final saved = store.backup();
      final other = await storeWith([], now);
      await other.restore(saved, replace: true);
      expect((other.trialCountdown, other.priceInReminders, other.reminderSound), (false, false, 'silent'));
      await other.restore((items: saved.items, settings: {'reminderSound': 'trumpet', 'trialCountdown': 'yes'}), replace: true);
      expect((other.trialCountdown, other.reminderSound), (false, 'silent'));
    });
  });

  group('receipts', () {
    final swept = <List<Object?>>[];
    setUp(() {
      swept.clear();
      TestWidgetsFlutterBinding.ensureInitialized().defaultBinaryMessenger.setMockMethodCallHandler(const MethodChannel('subie/files'), (call) async {
        if (call.method == 'sweepReceipts') swept.add((call.arguments as Map)['keep'] as List<Object?>);
        return null;
      });
    });
    tearDown(() => TestWidgetsFlutterBinding.instance.defaultBinaryMessenger.setMockMethodCallHandler(const MethodChannel('subie/files'), null));

    test('a date and price put right leave each on its own payment', () async {
      final jan = DateTime(2027, 1, 5), feb = DateTime(2027, 2, 5);
      final store = await storeWith([sub('a', jan).pay(jan).pay(feb)], DateTime(2027, 3, 1));
      await store.setReceipt('a', jan, 'jan.jpg');
      await store.setReceipt('a', feb, 'feb.jpg');
      final s = store.items.single;
      final moved = Subscription.fromJson({...s.toJson(), 'first': DateTime(2027, 1, 25).toIso8601String(), 'amount': 120});
      await store.save(moved.rescheduled(store.today, billing: false, corrected: true, was: jan).repriced(s));
      expect((store.receiptFor('a', DateTime(2027, 1, 25)), store.receiptFor('a', DateTime(2027, 2, 25))), ('jan.jpg', 'feb.jpg'));
    });

    test('they follow their payment, stay out of backups and are swept once gone', () async {
      final day = DateTime(2027, 1, 5);
      final store = await storeWith([sub('a', day).pay(day)], DateTime(2027, 1, 10));
      await store.setReceipt('a', day, 'r1.jpg');
      expect(jsonEncode(store.backup().settings), isNot(contains('r1.jpg')));
      // The date was typed wrong by a day.
      final s = store.items.single;
      final moved = Subscription.fromJson({...s.toJson(), 'first': DateTime(2027, 1, 6).toIso8601String()});
      await store.save(moved.rescheduled(store.today, billing: false, corrected: true, was: day));
      expect(store.receiptFor('a', DateTime(2027, 1, 6)), 'r1.jpg');
      await store.sweepReceipts();
      expect(swept.last, ['r1.jpg']);
      await store.remove('a');
      await store.sweepReceipts();
      expect(swept.last, isEmpty);
      expect(store.receiptFor('a', DateTime(2027, 1, 6)), isNull);
    });
  });

  testWidgets('the drawer changes the price, skips and undoes', (tester) async {
    final store = await storeWith([sub('a', DateTime(2026, 12, 15), name: 'Netflix')], DateTime(2027, 1, 10));
    await tester.pumpWidget(SubieApp(store: store));
    await tester.pumpAndSettle();
    store.opening.value = 'a';
    await tester.pumpAndSettle();
    expect(find.byType(SubSheet), findsOneWidget);

    await tester.ensureVisible(find.text('Skip the 15 Jan charge'));
    await tester.tap(find.text('Skip the 15 Jan charge'));
    await tester.pumpAndSettle();
    expect(store.items.single.skipped, [DateTime(2027, 1, 15)]);
    expect(find.text('Skipped'), findsOneWidget);
    await tester.ensureVisible(find.text('Undo skip of 15 Jan'));
    await tester.tap(find.text('Undo skip of 15 Jan'));
    await tester.pumpAndSettle();
    expect(store.items.single.skipped, isEmpty);

    await tester.ensureVisible(find.bySemanticsLabel(RegExp('^Change price')));
    await tester.tap(find.bySemanticsLabel(RegExp('^Change price')));
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(EditableText).last, '150');
    await tester.tap(find.text('Save'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('It changed'));
    await tester.pumpAndSettle();
    final s = store.items.single;
    expect((s.amount, s.priceOn(DateTime(2026, 12, 15)).amount, s.priceOn(DateTime(2027, 1, 15)).amount), (150, 100, 150));
  });

  testWidgets('the add form says when one is already there', (tester) async {
    final store = await storeWith([sub('a', DateTime(2027, 1, 15), name: 'Netflix')], DateTime(2027, 1, 10));
    await tester.pumpWidget(SubieApp(store: store));
    await tester.pumpAndSettle();
    openForm(tester.element(find.text('Netflix').first), store);
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(EditableText).first, 'netflix premium');
    await tester.pumpAndSettle();
    expect(find.text('You already have Netflix. You can still add this one.'), findsOneWidget);
    await tester.enterText(find.byType(EditableText).first, 'Gym');
    await tester.pumpAndSettle();
    expect(find.textContaining('You already have'), findsNothing);
  });
}
