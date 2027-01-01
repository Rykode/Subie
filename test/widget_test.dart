import 'dart:convert';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:subie/data/receipt.dart';
import 'package:subie/data/import.dart';
import 'package:subie/puff/puff.dart';
import 'package:subie/ui/recap.dart';
import 'package:subie/ui/kit.dart';
import 'package:subie/ui/qol.dart';
import 'package:subie/data/backup.dart';
import 'package:subie/data/links.dart';
import 'package:subie/data/logos.dart';
import 'package:subie/data/rates.dart';
import 'package:subie/data/reminders.dart';
import 'package:subie/data/store.dart';
import 'package:subie/data/subscription.dart';
import 'package:subie/main.dart';
import 'package:subie/ui/lock.dart';
import 'package:subie/ui/sheets.dart';
import 'package:subie/ui/form_screen.dart';
import 'package:subie/ui/parts.dart';
import 'package:subie/ui/service_icon.dart';

Subscription sub(String id, DateTime first, {Cycle cycle = Cycle.monthly, bool trial = false, int amount = 100, String? name, String currency = 'PKR'}) =>
    Subscription(id: id, name: name ?? id, icon: 'netflix', amount: amount.toDouble(), currency: currency, first: first, cycle: cycle, trial: trial);

void main() {
  // No test goes online.
  setUp(() => findLogo = (_) async => null);

  test('monthly charges clamp to short months and keep their day', () {
    final s = sub('a', DateTime(2027, 1, 31));
    expect(
      s.chargesBetween(DateTime(2027, 1, 1), DateTime(2027, 4, 30)),
      [DateTime(2027, 1, 31), DateTime(2027, 2, 28), DateTime(2027, 3, 31), DateTime(2027, 4, 30)],
    );
    expect(s.next(DateTime(2027, 2, 1)), DateTime(2027, 2, 28));
  });

  test('yearly from 29 February, one-time, paused and trial', () {
    expect(sub('y', DateTime(2028, 2, 29), cycle: Cycle.yearly).next(DateTime(2028, 3, 1)), DateTime(2029, 2, 28));
    expect(sub('o', DateTime(2027, 1, 5), cycle: Cycle.once).next(DateTime(2027, 1, 6)), isNull);
    expect(sub('p', DateTime(2027, 1, 5)).setPaused(true, DateTime(2027, 1, 1)).next(DateTime(2027, 1, 1)), isNull);
    final trial = sub('t', DateTime(2027, 1, 24), trial: true);
    // Charged on the day it ends, then every month.
    expect(trial.totalBetween(DateTime(2027, 1, 1), DateTime(2027, 2, 28)), 200);
  });

  test('custom cycle counts days', () {
    final s = Subscription(id: 'c', name: 'c', icon: 'other', amount: 1, first: DateTime(2027, 1, 1), cycle: Cycle.custom, everyDays: 400);
    expect(s.next(DateTime(2027, 1, 2)), DateTime(2028, 2, 5));
  });

  test('saved subscriptions come back, unreadable data is kept', () async {
    SharedPreferences.setMockInitialValues({'introSeen': true});
    final prefs = await SharedPreferences.getInstance();
    final store = Store(prefs, clock: () => DateTime(2027, 1, 12));
    await store.save(sub('a', DateTime(2027, 1, 3)));
    expect(Store(prefs).items.single.name, 'a');
    expect(store.monthTotal(DateTime(2027, 1)), 100);
    expect(store.leftToPay(DateTime(2027, 1)), 0);

    await prefs.setString('subscriptions', 'not json');
    expect(Store(prefs).items, isEmpty);
    expect(prefs.getString('subscriptions.unreadable'), 'not json');
  });

  test('several reminders, a chosen time, and older saves still read', () {
    final s = Subscription.fromJson({...sub('a', DateTime(2027, 1, 12)).toJson(), 'reminders': [0, 3]});
    final plan = planReminders([s], DateTime(2027, 1, 1), minute: 20 * 60 + 30, limit: 2);
    expect(plan.map((p) => p.at), [DateTime(2027, 1, 9, 20, 30), DateTime(2027, 1, 12, 20, 30)]);
    final old = sub('b', DateTime(2027, 1, 12)).toJson()..remove('reminders');
    expect(Subscription.fromJson({...old, 'remindDays': 7}).reminders, [7]);
    expect(Subscription.fromJson({...old, 'remindDays': -1}).reminders, isEmpty);
  });

  testWidgets('the bell lists what is coming and switches it off', (tester) async {
    SharedPreferences.setMockInitialValues({'introSeen': true});
    final store = Store(await SharedPreferences.getInstance(), clock: () => DateTime(2027, 1, 1));
    await store.save(sub('a', DateTime(2027, 1, 12)));
    await tester.pumpWidget(SubieApp(store: store));
    await tester.pumpAndSettle();
    await tester.tap(find.bySemanticsLabel('Reminders'));
    await tester.pumpAndSettle();
    expect(find.textContaining('a charges 12 Jan'), findsWidgets);
    await tester.tap(find.byType(Toggle));
    await tester.pumpAndSettle();
    expect(find.text('Notifications are off'), findsOneWidget);
    expect(store.remindersOn, isFalse);
  });

  testWidgets('the first run shows the intro once', (tester) async {
    SharedPreferences.setMockInitialValues({});
    final store = Store(await SharedPreferences.getInstance());
    await tester.pumpWidget(SubieApp(store: store));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Next'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Next'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Get started'));
    await tester.pumpAndSettle();
    expect(find.text('Nothing added yet'), findsOneWidget);
    expect(store.needsIntro, isFalse);
  });

  testWidgets('settings set what a new subscription starts with', (tester) async {
    tester.view.physicalSize = const Size(360, 800);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    SharedPreferences.setMockInitialValues({'introSeen': true});
    final store = Store(await SharedPreferences.getInstance());
    await tester.pumpWidget(SubieApp(store: store));
    await tester.pumpAndSettle();
    await tester.tap(find.bySemanticsLabel('Settings'));
    await tester.pumpAndSettle();
    await tester.ensureVisible(find.text('3 days before'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('3 days before'));
    await tester.pumpAndSettle();
    expect(store.defaultReminders, [1, 3]);
    expect(tester.takeException(), isNull);
  });

  testWidgets('two reminders at one moment still list', (tester) async {
    SharedPreferences.setMockInitialValues({'introSeen': true});
    final store = Store(await SharedPreferences.getInstance(), clock: () => DateTime(2027, 1, 1));
    await store.save(Subscription.fromJson({...sub('a', DateTime(2027, 1, 5)).toJson(), 'cycle': 'custom', 'everyDays': 7, 'reminders': [0, 7]}));
    await tester.pumpWidget(SubieApp(store: store));
    await tester.pumpAndSettle();
    await tester.tap(find.bySemanticsLabel('Reminders'));
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);
  });

  test('a daily subscription does not crowd out a monthly one', () {
    final daily = Subscription.fromJson({...sub('d', DateTime(2027, 1, 2)).toJson(), 'cycle': 'custom', 'everyDays': 1, 'reminders': [0, 1, 3, 7]});
    final plan = planReminders([daily, sub('m', DateTime(2027, 1, 28))], DateTime(2027, 1, 1));
    expect(plan, hasLength(200));
    expect(plan.where((p) => p.sub.id == 'm').length, greaterThanOrEqualTo(3));
    expect([for (var i = 1; i < plan.length; i++) plan[i].at.isBefore(plan[i - 1].at)], everyElement(isFalse));
  });

  test('other currencies are counted in rupees at the latest or the typed rate', () async {
    SharedPreferences.setMockInitialValues({});
    final store = Store(await SharedPreferences.getInstance(), clock: () => DateTime(2027, 1, 1));
    var asked = 0;
    store.onRates = () async {
      asked++;
      return parseRates('{"date":"2027-01-01","usd":{"pkr":280,"eur":0.8,"usd":1}}');
    };
    await store.save(sub('a', DateTime(2027, 1, 12), amount: 900));
    expect(asked, 0, reason: 'rupees need no rate');
    final us = Subscription.fromJson({...sub('b', DateTime(2027, 1, 3)).toJson(), 'amount': 9.99, 'currency': 'USD'});
    await store.save(us);
    await store.refreshRates(ifStale: true);
    expect(asked, 1);
    expect(store.monthTotal(DateTime(2027, 1)), 900 + 2797);
    expect(store.rates['EUR'], 350);
    expect(priceText(us, store.rates), r'$9.99 (≈ Rs 2,797)');
    await store.setOwnRate('USD', 300);
    expect(store.monthTotal(DateTime(2027, 1)), 900 + 2997);
    expect(readBackup(writeBackup(store.backup())).items.last.currency, 'USD');
    await store.setOwnRate('USD', null);
    store.onRates = () async => throw Exception('offline');
    expect(await store.refreshRates(), isNotNull);
    expect(store.rates['USD'], 280, reason: 'the last rates are kept');
    expect(money(1234.5, 'AED'), 'AED 1,234.50');
  });

  testWidgets('a dollar subscription shows what it comes to', (tester) async {
    tester.view.physicalSize = const Size(360, 1200);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    SharedPreferences.setMockInitialValues({'introSeen': true, 'findLogos': false});
    final store = Store(await SharedPreferences.getInstance());
    store.onRates = () async => {'USD': 280};
    await tester.pumpWidget(SubieApp(store: store));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Add subscription'));
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(TextField).first, 'Claude');
    await tester.tap(find.bySemanticsLabel('Currency, PKR'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('USD  US dollar'));
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(TextField).at(1), '9,99');
    await tester.pumpAndSettle();
    expect(find.textContaining('≈ Rs 2,797'), findsOneWidget);
    await tester.tap(find.text('Save'));
    await tester.pumpAndSettle();
    expect(store.items.single.amount, 9.99);
    expect(find.text(r'$9.99'), findsOneWidget);
    expect(find.text('≈ Rs 2,797'), findsOneWidget);

    await tester.tap(find.bySemanticsLabel('Settings'));
    await tester.pumpAndSettle();
    await tester.scrollUntilVisible(find.bySemanticsLabel('Rate for USD, Rs 280'), 200, scrollable: find.byType(Scrollable).last);
    await tester.pumpAndSettle();
    await tester.tap(find.bySemanticsLabel('Rate for USD, Rs 280'));
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(TextField), '300');
    await tester.tap(find.descendant(of: find.byType(PuffDialog), matching: find.text('Save')));
    await tester.pumpAndSettle();
    expect(store.rates['USD'], 300);
    expect(tester.takeException(), isNull);
  });

  testWidgets('a missing rate is said, and large text still fits', (tester) async {
    tester.view.physicalSize = const Size(320, 700);
    tester.view.devicePixelRatio = 1;
    tester.platformDispatcher.textScaleFactorTestValue = 2;
    addTearDown(tester.view.reset);
    addTearDown(tester.platformDispatcher.clearAllTestValues);
    SharedPreferences.setMockInitialValues({'introSeen': true, 'ownRates': '{"EUR":1e308}'});
    final store = Store(await SharedPreferences.getInstance(), clock: () => DateTime(2027, 1, 12));
    await store.save(Subscription.fromJson({...sub('a', DateTime(2027, 1, 20)).toJson(), 'amount': 1234.56, 'currency': 'AED'}));
    expect(store.rates, isEmpty);
    await tester.pumpWidget(SubieApp(store: store));
    await tester.pumpAndSettle();
    expect(find.text('Rate missing'), findsOneWidget);
    expect(find.text('Nothing due'), findsNothing);
    await tester.drag(find.byType(Scrollable).first, const Offset(0, -600));
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);
  });

  testWidgets('a deleted subscription can be put back', (tester) async {
    tester.view.physicalSize = const Size(360, 1200);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    SharedPreferences.setMockInitialValues({'introSeen': true, 'findLogos': false});
    final store = Store(await SharedPreferences.getInstance(), clock: () => DateTime(2027, 1, 1));
    await store.save(sub('a', DateTime(2027, 1, 12)));
    await store.save(sub('b', DateTime(2027, 1, 20)));
    await tester.pumpWidget(SubieApp(store: store));
    await tester.pumpAndSettle();

    Future<void> delete(String name) async {
      await tester.tap(find.text(name).last);
      await tester.pumpAndSettle();
      await tester.tap(find.text('Edit'));
      await tester.pumpAndSettle();
      await tester.pumpAndSettle();
      await tester.scrollUntilVisible(find.text('Delete subscription'), 200, scrollable: find.byType(Scrollable).first);
      await tester.ensureVisible(find.text('Delete subscription'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Delete subscription'));
      await tester.pumpAndSettle();
    }

    await delete('a');
    expect(store.items.map((s) => s.id), ['b']);
    expect(find.text('a deleted'), findsOneWidget);
    await delete('b');
    expect(find.text('b deleted'), findsOneWidget);
    expect(store.items, isEmpty);

    // Out of the way, and not running out, while another screen is open.
    await tester.tap(find.bySemanticsLabel('Settings'));
    await tester.pumpAndSettle();
    expect(find.text('b deleted'), findsNothing);
    await tester.pump(const Duration(seconds: 10));
    await tester.tap(find.text('Back'));
    await tester.pumpAndSettle();
    expect(find.text('b deleted'), findsOneWidget);

    // The older one is still there to take back.
    await tester.tap(find.text('Undo').first);
    await tester.pumpAndSettle();
    expect(store.items.map((s) => s.id), ['a']);
    expect(find.text('a deleted'), findsNothing);

    await tester.pump(const Duration(seconds: 7));
    await tester.pumpAndSettle();
    expect(find.text('b deleted'), findsNothing);
    expect(store.items, hasLength(1));
    expect(tester.takeException(), isNull);
  });

  testWidgets('the next charge card keeps the week, and looks past a year', (tester) async {
    tester.view.physicalSize = const Size(360, 1200);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    SharedPreferences.setMockInitialValues({'introSeen': true, 'findLogos': false, 'askUse': false});
    final store = Store(await SharedPreferences.getInstance(), clock: () => DateTime(2027, 1, 28));
    await store.save(sub('a', DateTime(2027, 2, 2)));
    await store.save(sub('b', DateTime(2027, 2, 3)));
    await tester.pumpWidget(SubieApp(store: store));
    await tester.pumpAndSettle();
    // Nothing is due this month, so there is no row of figures to carry the week.
    expect(find.textContaining('in 7'), findsOneWidget);

    for (final s in [...store.items]) {
      await store.remove(s.id);
    }
    await store.save(Subscription(id: 'far', name: 'Domain', icon: 'other', amount: 100, first: DateTime(2028, 3, 1), cycle: Cycle.once));
    await tester.pumpAndSettle();
    expect(find.bySemanticsLabel(RegExp('^Next charge, Domain, ')), findsOneWidget);
  });

  test('nothing reminds of a charge paused that day', () {
    final held = sub('a', DateTime(2027, 5, 15)).setPaused(true, DateTime(2027, 6, 15));
    final s = Subscription.fromJson({...held.toJson(), 'reminders': [0]});
    expect([for (final p in planReminders([s], DateTime(2027, 6, 15, 8))) p.charge], isEmpty);
  });

  test('the charge on the day of cancelling is not still to come', () async {
    SharedPreferences.setMockInitialValues({'findLogos': false});
    final store = Store(await SharedPreferences.getInstance(), clock: () => DateTime(2027, 1, 15));
    await store.save(sub('a', DateTime(2026, 12, 15), amount: 500).cancel(DateTime(2027, 1, 15)));
    await store.save(sub('b', DateTime(2027, 1, 18), amount: 10));
    expect(store.dueSoon(), 10);
    expect(store.leftToPay(DateTime(2027, 1)), 10);
  });

  test('sharper logos bring nothing back and stop once they are sharp', () async {
    // A PNG header is enough to say how wide it is.
    String png(int width) => base64Encode([0x89, 0x50, 0x4E, 0x47, 13, 10, 26, 10, 0, 0, 0, 13, 73, 72, 68, 82, 0, 0, width >> 8, width & 255, 0, 0, width >> 8, width & 255, 0]);
    expect(logoWidth(png(256)), 256);
    SharedPreferences.setMockInitialValues({});
    final store = Store(await SharedPreferences.getInstance(), clock: () => DateTime(2027, 1, 12));
    await store.save(sub('a', DateTime(2027, 1, 12)).withLogo(png(100)));
    final real = findLogo;
    addTearDown(() => findLogo = real);
    var asked = 0;
    findLogo = (name) async {
      asked++;
      return png(256);
    };
    await store.sharpenLogos();
    await store.sharpenLogos();
    expect(asked, 1);
    expect(logoWidth(store.items.single.logo), 256);
  });

  testWidgets('a double tap on Paid pays one month', (tester) async {
    tester.view.physicalSize = const Size(360, 1200);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    SharedPreferences.setMockInitialValues({'introSeen': true, 'findLogos': false, 'askUse': false});
    final store = Store(await SharedPreferences.getInstance(), clock: () => DateTime(2027, 1, 12));
    await store.save(sub('a', DateTime(2027, 1, 12)));
    await tester.pumpWidget(SubieApp(store: store));
    await tester.pumpAndSettle();
    await tester.tap(find.bySemanticsLabel('Mark a paid'));
    await tester.pump(const Duration(milliseconds: 120));
    await tester.tap(find.bySemanticsLabel('Mark a paid'), warnIfMissed: false);
    await tester.pumpAndSettle();
    expect(store.items.single.paidTo, DateTime(2027, 1, 12));
  });

  testWidgets('a swipe on a row offers paid and delete', (tester) async {
    tester.view.physicalSize = const Size(360, 1200);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    SharedPreferences.setMockInitialValues({'introSeen': true, 'findLogos': false});
    final store = Store(await SharedPreferences.getInstance(), clock: () => DateTime(2027, 1, 1));
    await store.save(sub('a', DateTime(2027, 1, 12)));
    await store.save(sub('b', DateTime(2027, 1, 20)));
    await tester.pumpWidget(SubieApp(store: store));
    await tester.pumpAndSettle();
    expect(find.text('Delete'), findsNothing);

    Future<void> swipe(String name) async {
      await tester.drag(find.text(name).last, const Offset(-200, 0));
      await tester.pumpAndSettle();
    }

    await swipe('a');
    await swipe('b');
    expect(find.text('Delete'), findsOneWidget, reason: 'one row open at a time');

    // Tapping the open row only shuts it.
    // The name has slid off; tap what is left of the row.
    await tester.tapAt(Offset(60, tester.getCenter(find.text('b')).dy));
    await tester.pumpAndSettle();
    expect(find.text('Delete'), findsNothing);

    await swipe('a');
    await tester.tap(find.text('Paid').last);
    await tester.pumpAndSettle();
    final a = store.items.firstWhere((s) => s.id == 'a');
    expect(a.isPaid(DateTime(2027, 1, 12)), isTrue);
    await swipe('b');
    await tester.tap(find.text('Delete'));
    await tester.pumpAndSettle();
    expect([for (final s in store.items) s.id], ['a']);
    await tester.tap(find.text('Undo').last);
    await tester.pumpAndSettle();
    expect(store.items.length, 2);
    expect(tester.takeException(), isNull);
  });

  testWidgets('lists and categories can be added, renamed and deleted', (tester) async {
    tester.view.physicalSize = const Size(360, 2400);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    SharedPreferences.setMockInitialValues({'introSeen': true, 'findLogos': false});
    final store = Store(await SharedPreferences.getInstance());
    await store.save(sub('a', DateTime(2027, 1, 12)));
    await tester.pumpWidget(SubieApp(store: store));
    await tester.pumpAndSettle();
    await tester.tap(find.bySemanticsLabel('Settings'));
    await tester.pumpAndSettle();

    Future<void> name(String chip, String text) async {
      await tester.tap(find.bySemanticsLabel(chip));
      await tester.pumpAndSettle();
      await tester.enterText(find.byType(TextField), text);
      await tester.tap(find.descendant(of: find.byType(PuffDialog), matching: find.text('Save')));
      await tester.pumpAndSettle();
    }

    await name('New list', 'Family');
    expect(store.groups(Group.list), ['Personal', 'Work', 'Family']);
    await name('New list', 'family');
    expect(find.text('You already have that one.'), findsOneWidget);
    await tester.tap(find.descendant(of: find.byType(PuffDialog), matching: find.text('Cancel')));
    await tester.pumpAndSettle();

    await name('Edit list Personal', 'Home');
    expect(store.items.single.list, 'Home');
    await name('Edit category Entertainment', 'Fun');
    expect(store.items.single.category, 'Fun');

    await tester.tap(find.bySemanticsLabel('Edit list Home'));
    await tester.pumpAndSettle();
    expect(find.text('If deleted, its subscription moves to Work.'), findsOneWidget);
    await tester.tap(find.descendant(of: find.byType(PuffDialog), matching: find.text('Delete')));
    await tester.pumpAndSettle();
    expect(store.items.single.list, 'Work');
    expect(store.groups(Group.list), ['Work', 'Family']);

    final back = readBackup(writeBackup(store.backup()));
    await store.removeGroup(Group.list, 'Family');
    await store.restore(back, replace: true);
    expect(store.groups(Group.list), ['Work', 'Family']);

    // And from the add form.
    await tester.tap(find.text('Back'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Add subscription'));
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(TextField).at(0), 'Netflix');
    await tester.enterText(find.byType(TextField).at(1), '900');
    await tester.pumpAndSettle();
    await tester.tap(find.byType(MenuValue<String>).last);
    await tester.pumpAndSettle();
    await tester.tap(find.text('+ New').last);
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(TextField).last, 'Gym');
    await tester.tap(find.descendant(of: find.byType(PuffDialog), matching: find.text('Save')));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Save'));
    await tester.pumpAndSettle();
    final added = store.items.firstWhere((s) => s.name == 'Netflix');
    expect(added.list, 'Gym');
    expect(added.category, 'Fun', reason: 'Entertainment was renamed, so the first one');
    expect(tester.takeException(), isNull);
  });

  test('undo, restore and the filter keep up with your lists', () async {
    SharedPreferences.setMockInitialValues({});
    final store = Store(await SharedPreferences.getInstance());
    await store.save(sub('a', DateTime(2027, 1, 12)));
    final gone = store.items.single, mark = store.renameMark;
    await store.remove('a');
    await store.renameGroup(Group.list, 'Personal', 'Home');
    await store.putBack(gone, 0, since: mark);
    expect(store.items.single.list, 'Home');
    expect(store.groups(Group.list), ['Home', 'Work']);

    final gym = (items: [Subscription.fromJson({...gone.toJson(), 'id': 'g', 'list': 'Gym'})], settings: <String, Object?>{});
    await store.restore(gym, replace: false);
    store.list = 'Gym';
    await store.remove('g');
    expect(store.groups(Group.list), contains('Gym'), reason: 'the name outlives its subscription');
    await store.removeGroup(Group.list, 'Gym');
    expect(store.list, isNot('Gym'));

    await store.remove('a');
    await store.addGroup(Group.list, 'Family');
    await store.restore((items: <Subscription>[], settings: {'listNames': ['Personal', 'Work']}), replace: true);
    expect(store.groups(Group.list), containsAll(['Home', 'Family', 'Personal']));
  });

  test('past charges keep the price they had', () {
    final s = sub('a', DateTime(2027, 1, 10), amount: 900);
    final today = DateTime(2027, 3, 1);
    expect(s.chargedBefore(today), isTrue);
    final raised = Subscription.fromJson({...s.toJson(), 'amount': 1100, 'earlier': [[today.toIso8601String(), 900, 'PKR']]});
    expect(raised.priceOn(DateTime(2027, 2, 10)).amount, 900);
    expect(raised.priceOn(DateTime(2027, 3, 10)).amount, 1100);
    expect(raised.totalBetween(DateTime(2027), DateTime(2027, 3, 31)), 900 + 900 + 1100);
    expect(raised.pricesAfter(1200, 'PKR', today), raised.earlier, reason: 'one entry a day');
    expect(raised.pricesAfter(900, 'PKR', today), isEmpty, reason: 'put back the same day');
    final dollars = Subscription.fromJson({...raised.toJson(), 'currency': 'USD', 'amount': 5});
    expect(sumHome(dollars.totalsBetween(DateTime(2027), DateTime(2027, 3, 31)), {'USD': 280}), 900 + 900 + 1400);
    final file = writeBackup((items: [raised], settings: {}));
    expect(readBackup(file).items.single.earlier, raised.earlier);
    expect(() => readBackup(file.replaceFirst('"PKR"\n', '"XXX"\n')), throwsFormatException);
  });

  test('a change of billing leaves the past as it was', () {
    final s = sub('a', DateTime(2025, 1, 10), amount: 12000, cycle: Cycle.yearly);
    final today = DateTime(2027, 3, 1);
    final earlier = s.pricesAfter(1200, 'PKR', today, often: Cycle.monthly);
    final now = Subscription.fromJson({
      ...s.toJson(),
      'amount': 1200,
      'cycle': 'monthly',
      'earlier': [for (final p in earlier) [p.until.toIso8601String(), p.amount, p.currency, p.cycle!.name, p.everyDays]],
    });
    expect(now.spent(today), {'PKR': 36000.0});
    expect(now.chargesBetween(DateTime(2027, 3), DateTime(2027, 3, 31)), [DateTime(2027, 3, 10)]);
    expect(Subscription.fromJson(now.toJson()).earlier, now.earlier);
  });

  testWidgets('changing a price asks whether it really changed', (tester) async {
    tester.view.physicalSize = const Size(360, 1600);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    SharedPreferences.setMockInitialValues({'introSeen': true, 'findLogos': false});
    final store = Store(await SharedPreferences.getInstance(), clock: () => DateTime(2027, 3, 1));
    await store.save(sub('a', DateTime(2027, 1, 10), amount: 900));
    await tester.pumpWidget(SubieApp(store: store));
    await tester.pumpAndSettle();

    Future<void> price(String to, String answer) async {
      await tester.tap(find.text('a').last);
      await tester.pumpAndSettle();
      await tester.tap(find.text('Edit'));
      await tester.pumpAndSettle();
      await tester.enterText(find.byType(TextField).at(1), to);
      await tester.tap(find.text('Save'));
      await tester.pumpAndSettle();
      await tester.tap(find.descendant(of: find.byType(PuffDialog), matching: find.text(answer)));
      await tester.pumpAndSettle();
    }

    await price('1100', 'It changed');
    expect(store.items.single.amount, 1100);
    expect(store.items.single.earlier.single.amount, 900);
    expect(find.text('Rs 1,100 (up 22%)'), findsOneWidget);
    expect(find.text('Until 1 Mar 2027'), findsOneWidget);
    expect(find.text('Rs 1,800'), findsOneWidget, reason: 'two charges at the old price');

    // Saving an edit keeps what was marked paid.
    await store.save(Subscription.fromJson({...store.items.single.toJson(), 'paidTo': DateTime(2027, 3, 10).toIso8601String()}));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Edit'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Save'));
    await tester.pumpAndSettle();
    expect(store.items.single.paidTo, DateTime(2027, 3, 10));
    expect(tester.takeException(), isNull);
  });

  test('the buttons on a reminder mark it paid or bring it back', () async {
    SharedPreferences.setMockInitialValues({});
    final prefs = await SharedPreferences.getInstance();
    final now = DateTime(2027, 1, 9, 10);
    final store = Store(prefs, clock: () => now);
    await store.save(sub('a', DateTime(2027, 1, 12), amount: 900));
    final first = planReminders(store.items, now).first;
    final payload = 'a|${first.at.toIso8601String()}|${first.charge.toIso8601String()}';
    expect(queuedAction('later', 'a|x', now, 540), isNull);

    await prefs.setStringList('actions', [queuedAction('later', payload, now, 540)!]);
    await store.takeActions();
    final again = planReminders(store.items, now, snoozes: store.snoozes).first;
    expect(again.at, DateTime(2027, 1, 10, 9));
    expect(again.title, 'a charges on 12 Jan');

    expect(store.leftToPay(DateTime(2027, 1)), 900);
    await prefs.setStringList('actions', [queuedAction('paid', payload, now, 540)!]);
    await store.takeActions();
    expect(store.leftToPay(DateTime(2027, 1)), 0);
    expect(store.monthTotal(DateTime(2027, 1)), 900);
    final plan = planReminders(store.items, now, snoozes: store.snoozes);
    expect(plan.first.charge, DateTime(2027, 2, 12), reason: 'nothing more about the paid one');
    expect(prefs.getStringList('actions'), isNull);

    // Asked for again at the moment a reminder was due anyway: once is enough.
    final both = Subscription.fromJson({...store.items.single.toJson(), 'id': 'b', 'paidTo': null, 'reminders': [0, 1]});
    final doubled = planReminders([both], now, snoozes: [(id: 'b', charge: DateTime(2027, 1, 12), at: DateTime(2027, 1, 12, 9))]);
    expect(doubled.where((p) => p.at == DateTime(2027, 1, 12, 9)), hasLength(1));
    final moved = planReminders([both], now, snoozes: [(id: 'b', charge: DateTime(2027, 1, 20), at: DateTime(2027, 1, 10, 9))]);
    expect(moved.any((p) => p.charge == DateTime(2027, 1, 20)), isFalse);
    await store.markUnpaid('a', store.items.single.paidTo!);
    expect(store.leftToPay(DateTime(2027, 1)), 900);
  });

  testWidgets('the lock covers the app until the phone says yes', (tester) async {
    tester.view.physicalSize = const Size(360, 2800);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    var answer = 'no';
    tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(const MethodChannel('subie/files'), (call) async => call.method == 'unlock' ? answer : null);
    SharedPreferences.setMockInitialValues({'introSeen': true, 'lockOn': true});
    var clock = DateTime(2027, 1, 1, 9);
    final store = Store(await SharedPreferences.getInstance(), clock: () => clock);
    await tester.pumpWidget(SubieApp(store: store));
    await tester.pumpAndSettle();
    expect(find.text('Subie is locked'), findsOneWidget);
    await tester.tap(find.text('Add subscription'), warnIfMissed: false);
    await tester.pumpAndSettle();
    expect(find.text('New subscription'), findsNothing);
    answer = 'ok';
    await tester.tap(find.text('Unlock'));
    await tester.pumpAndSettle();
    expect(find.text('Subie is locked'), findsNothing);

    // Leaving locks it again, and it asks on the way back.
    void go(AppLifecycleState s) => tester.binding.handleAppLifecycleStateChanged(s);
    answer = 'no';
    go(AppLifecycleState.inactive);
    go(AppLifecycleState.hidden);
    go(AppLifecycleState.inactive);
    go(AppLifecycleState.resumed);
    await tester.pumpAndSettle();
    expect(find.text('Subie is locked'), findsOneWidget);
    answer = 'ok';
    await tester.tap(find.text('Unlock'));
    await tester.pumpAndSettle();

    // Back from a file picker: not asked, unless it was left for long.
    Future<void> picker(Duration away) async {
      steppingOut = true;
      go(AppLifecycleState.inactive);
      go(AppLifecycleState.hidden);
      go(AppLifecycleState.paused);
      clock = clock.add(away);
      steppingOut = false;
      go(AppLifecycleState.hidden);
      go(AppLifecycleState.inactive);
      go(AppLifecycleState.resumed);
      await tester.pumpAndSettle();
    }

    answer = 'no';
    await picker(const Duration(seconds: 20));
    expect(find.text('Subie is locked'), findsNothing);
    await picker(const Duration(minutes: 5));
    expect(find.text('Subie is locked'), findsOneWidget);
    answer = 'ok';
    await tester.tap(find.text('Unlock'));
    await tester.pumpAndSettle();

    await tester.tap(find.bySemanticsLabel('Settings'));
    await tester.pumpAndSettle();
    final toggle = find.ancestor(of: find.text('Lock with fingerprint'), matching: find.byType(MergeSemantics));
    final button = find.descendant(of: toggle.first, matching: find.byType(Toggle));
    answer = 'no';
    await tester.tap(button);
    await tester.pumpAndSettle();
    expect(store.lockOn, isTrue, reason: 'turning it off needs proof too');
    answer = 'ok';
    await tester.tap(button);
    await tester.pumpAndSettle();
    expect(store.lockOn, isFalse);
    answer = 'none';
    await tester.tap(button);
    await tester.pumpAndSettle();
    expect(store.lockOn, isFalse);
    expect(find.text('Set a screen lock on your phone first.'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('tapping a reminder opens its subscription once', (tester) async {
    tester.view.physicalSize = const Size(360, 2800);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    SharedPreferences.setMockInitialValues({'introSeen': true});
    final store = Store(await SharedPreferences.getInstance(), clock: () => DateTime(2027, 1, 1, 9));
    await store.save(sub('a', DateTime(2027, 1, 12)));
    // Tapped before the screen was there, as when the tap starts the app.
    store.openFrom('a|2027-01-11T09:00:00.000|2027-01-12T00:00:00.000');
    await tester.pumpWidget(SubieApp(store: store));
    await tester.pumpAndSettle();
    expect(find.byType(SubSheet), findsOneWidget);
    store.openFrom('a|x|y');
    await tester.pumpAndSettle();
    expect(find.byType(SubSheet), findsOneWidget);
    await tester.binding.handlePopRoute();
    await tester.pumpAndSettle();
    expect(find.byType(SubSheet), findsNothing);
    store.openFrom(null);
    store.openFrom('gone|x|y');
    await tester.pumpAndSettle();
    expect(find.byType(SubSheet), findsNothing);
    store.openFrom('a|x|y');
    await tester.pumpAndSettle();
    expect(find.byType(SubSheet), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  test('a shared plan counts only your share, and a new split leaves the past', () {
    final s = Subscription.fromJson({...sub('a', DateTime(2026, 11, 10), amount: 1200).toJson(), 'people': 4});
    expect(s.spent(DateTime(2027, 2, 1)), {'PKR': 900.0});
    expect(s.yearly, 3600);
    expect(priceText(s, const {}), 'Rs 300, your share');
    final earlier = s.pricesAfter(1200, 'PKR', DateTime(2027, 2, 1), split: 2);
    final now = Subscription.fromJson({
      ...s.toJson(),
      'people': 2,
      'earlier': (Subscription.fromJson({...s.toJson(), 'people': 4}).toJson()['earlier']! as List),
    });
    final kept = Subscription.fromJson({
      ...now.toJson(),
      'earlier': [for (final p in earlier) [p.until.toIso8601String(), p.amount, p.currency, p.cycle?.name, p.everyDays, p.people]],
    });
    expect(kept.spent(DateTime(2027, 3, 1)), {'PKR': 1500.0});
    expect(Subscription.fromJson(kept.toJson()).earlier, kept.earlier);
  });

  test('a split then a new billing the same day leaves the past; shares add up exactly', () async {
    final s = sub('a', DateTime(2026, 11, 12), amount: 900);
    final today = DateTime(2027, 3, 1);
    List<Object?> raw(List<Price> v) => [for (final p in v) [p.until.toIso8601String(), p.amount, p.currency, p.cycle?.name, p.everyDays, p.people]];
    final split = Subscription.fromJson({...s.toJson(), 'people': 3, 'earlier': raw(s.pricesAfter(900, 'PKR', today, split: 3))});
    final yearly = Subscription.fromJson({...split.toJson(), 'cycle': 'yearly', 'earlier': raw(split.pricesAfter(900, 'PKR', today, often: Cycle.yearly, split: 3))});
    expect(yearly.spent(today), s.spent(today));

    SharedPreferences.setMockInitialValues({});
    final store = Store(await SharedPreferences.getInstance(), clock: () => DateTime(2027, 1, 1));
    for (var i = 0; i < 6; i++) {
      await store.save(Subscription.fromJson({...sub('s$i', DateTime(2027, 1, 5), amount: 100).toJson(), 'people': 8}));
    }
    expect(store.monthTotal(DateTime(2027, 1)), 75);
    expect(store.leftToPay(DateTime(2027, 1)), 75);
  });

  testWidgets('choose how many share it, and only your part is counted', (tester) async {
    tester.view.physicalSize = const Size(360, 2800);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    SharedPreferences.setMockInitialValues({'introSeen': true});
    final store = Store(await SharedPreferences.getInstance(), clock: () => DateTime(2027, 3, 1, 9));
    await store.save(sub('a', DateTime(2027, 1, 12), amount: 900));
    await tester.pumpWidget(SubieApp(store: store));
    await tester.pumpAndSettle();
    store.openFrom('a|x|y');
    await tester.pumpAndSettle();
    await tester.tap(find.text('Edit'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Just me'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('3 people').last);
    await tester.pumpAndSettle();
    await tester.tap(find.text('Save'));
    await tester.pumpAndSettle();
    expect(find.text('Did the split change?'), findsOneWidget);
    await tester.tap(find.text('It changed'));
    await tester.pumpAndSettle();
    expect(store.items.single.people, 3);
    expect(store.monthTotal(DateTime(2027, 2)), 900);
    expect(store.monthTotal(DateTime(2027, 3)), 300);
    expect(find.text('Your share'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  test('cancelling stops the charges and keeps the past', () {
    final s = sub('a', DateTime(2026, 11, 10), amount: 1000);
    final gone = s.cancel(DateTime(2027, 1, 10));
    expect(gone.spent(DateTime(2027, 4, 1)), {'PKR': 3000.0}, reason: 'the charge that day was taken');
    expect(gone.next(DateTime(2027, 1, 10)), isNull);
    expect(gone.saved(DateTime(2027, 4, 1)), {'PKR': 2000.0});
    expect(gone.yearly, 12000);
    expect(planReminders([gone], DateTime(2027, 1, 1)), isEmpty);
    expect(Subscription.fromJson(gone.toJson()).cancelled, DateTime(2027, 1, 10));

    final back = gone.resubscribe(DateTime(2027, 4, 10));
    expect(back.cancelled, isNull);
    expect(back.spent(DateTime(2027, 4, 11)), {'PKR': 4000.0}, reason: 'nothing for the months in between');
    expect(gone.resubscribe(DateTime(2027, 1, 10)).pauses, isEmpty);
  });

  test('a charge paid ahead still counts after cancelling', () {
    final s = Subscription.fromJson({...sub('a', DateTime(2027, 1, 12), amount: 100).toJson(), 'paidTo': DateTime(2027, 2, 12).toIso8601String()});
    final gone = s.cancel(DateTime(2027, 2, 11));
    expect(gone.spent(DateTime(2027, 2, 20)), {'PKR': 200.0});
    expect(gone.saved(DateTime(2027, 2, 20)), isEmpty);
    expect(gone.resubscribe(DateTime(2027, 2, 20)).spent(DateTime(2027, 2, 21)), {'PKR': 200.0});
    expect(totalsText({'USD': 120}, const {}), '\$120');
  });

  testWidgets('cancel one from its details, find it and take it up again', (tester) async {
    tester.view.physicalSize = const Size(360, 2800);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    SharedPreferences.setMockInitialValues({'introSeen': true});
    final store = Store(await SharedPreferences.getInstance(), clock: () => DateTime(2027, 1, 1, 9));
    await store.save(sub('a', DateTime(2027, 1, 12), amount: 900));
    await tester.pumpWidget(SubieApp(store: store));
    await tester.pumpAndSettle();
    store.openFrom('a|x|y');
    await tester.pumpAndSettle();
    await tester.tap(find.text("I've cancelled it"));
    await tester.pumpAndSettle();
    expect(store.items.single.cancelled, DateTime(2027, 1, 1));
    expect(find.text("I've subscribed again"), findsOneWidget);
    await tester.binding.handlePopRoute();
    await tester.pumpAndSettle();
    expect(find.text('Cancelled (1)'), findsOneWidget);
    expect(find.text('Nothing active'), findsOneWidget);
    await tester.tap(find.text('Cancelled (1)'));
    await tester.pumpAndSettle();
    expect(find.text('You save Rs 10,800 a year'), findsOneWidget);
    await tester.tap(find.text('a'));
    await tester.pumpAndSettle();
    await tester.tap(find.text("I've subscribed again"));
    await tester.pumpAndSettle();
    expect(store.items.single.cancelled, isNull);
    await tester.binding.handlePopRoute();
    await tester.pumpAndSettle();
    expect(find.text('Nothing cancelled'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('a reminder tap over a row sheet or a form loses nothing', (tester) async {
    tester.view.physicalSize = const Size(360, 2800);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    SharedPreferences.setMockInitialValues({'introSeen': true});
    final store = Store(await SharedPreferences.getInstance(), clock: () => DateTime(2027, 1, 1, 9));
    await store.save(sub('a', DateTime(2027, 1, 12)));
    await tester.pumpWidget(SubieApp(store: store));
    await tester.pumpAndSettle();
    await tester.tap(find.text('a').last);
    await tester.pumpAndSettle();
    store.openFrom('a|x|y');
    await tester.pumpAndSettle();
    expect(find.byType(SubSheet, skipOffstage: false), findsOneWidget);

    // Paused from a sheet over its own edit form: saving keeps that.
    await tester.tap(find.text('Edit'));
    await tester.pumpAndSettle();
    store.openFrom('a|x|y');
    await tester.pumpAndSettle();
    expect(find.byType(SubSheet), findsNothing, reason: 'its sheet is already under the form');
    await store.save(store.items.single.setPaused(true, store.today));
    await tester.tap(find.text('Save'));
    await tester.pumpAndSettle();
    expect(store.items.single.paused, isTrue);

    await store.openFromLaunch('a|once|y');
    store.opening.value = null;
    await store.openFromLaunch('a|once|y');
    expect(store.opening.value, isNull);
    expect(tester.takeException(), isNull);
  });

  testWidgets('a chosen folder gets a fresh backup after every change', (tester) async {
    tester.view.physicalSize = const Size(360, 3600);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    final written = <Map<Object?, Object?>>[];
    var broken = false;
    tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(const MethodChannel('subie/files'), (call) async {
      if (call.method == 'folder') return {'uri': 'content://f', 'name': 'Backups'};
      if (call.method == 'keep') {
        if (broken) throw PlatformException(code: 'file');
        written.add(call.arguments as Map<Object?, Object?>);
      }
      return null;
    });
    SharedPreferences.setMockInitialValues({'introSeen': true});
    final store = Store(await SharedPreferences.getInstance(), clock: () => DateTime(2027, 1, 1, 9));
    await tester.pumpWidget(SubieApp(store: store));
    await tester.pumpAndSettle();
    await tester.tap(find.bySemanticsLabel('Settings'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Choose a folder'));
    await tester.pumpAndSettle();
    expect(written, isEmpty, reason: 'nothing to keep yet');

    await store.save(sub('a', DateTime(2027, 1, 12)));
    await tester.pumpAndSettle();
    expect(written.single['name'], 'subie-auto-2027-01-01.json');
    expect(readBackup(written.single['text']! as String).items.single.id, 'a');
    expect(find.text('Saving to Backups. Last saved 1 Jan 2027.'), findsOneWidget);
    await store.autoBackup();
    expect(written, hasLength(1), reason: 'nothing changed');

    broken = true;
    await store.save(sub('b', DateTime(2027, 1, 13)));
    await tester.pumpAndSettle();
    expect(find.text("Couldn't save to Backups. Choose the folder again."), findsOneWidget);
    broken = false;
    await store.autoBackup(again: true);
    await tester.pumpAndSettle();
    expect(written, hasLength(2));
    expect(store.autoFailed, isFalse);

    await store.remove('a');
    await store.remove('b');
    await tester.pumpAndSettle();
    expect(written, hasLength(3), reason: 'an empty list is not written over a backup');
    await tester.tap(find.text('Turn off'));
    await tester.pumpAndSettle();
    expect(store.autoFolder, isNull);
    expect(tester.takeException(), isNull);
  });

  testWidgets('pick several, then pause, move, delete and undo', (tester) async {
    tester.view.physicalSize = const Size(360, 2800);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    SharedPreferences.setMockInitialValues({'introSeen': true});
    final store = Store(await SharedPreferences.getInstance(), clock: () => DateTime(2027, 1, 1, 9));
    await store.save(sub('aa', DateTime(2027, 1, 3)));
    await store.save(sub('bb', DateTime(2027, 1, 4)));
    await store.save(sub('cc', DateTime(2027, 1, 5)));
    await tester.pumpWidget(SubieApp(store: store));
    await tester.pumpAndSettle();
    await tester.longPress(find.text('aa').last);
    await tester.pumpAndSettle();
    expect(find.text('1 selected'), findsOneWidget);
    await tester.tap(find.text('cc').last);
    await tester.pumpAndSettle();
    await tester.tap(find.text('Pause'));
    await tester.pumpAndSettle();
    expect([for (final s in store.items) s.paused], [true, false, true]);

    await tester.longPress(find.text('bb').last);
    await tester.pumpAndSettle();
    await tester.binding.handlePopRoute();
    await tester.pumpAndSettle();
    expect(find.textContaining('selected'), findsNothing);

    await tester.longPress(find.text('aa').last);
    await tester.pumpAndSettle();
    await tester.tap(find.text('Select all'));
    await tester.tap(find.text('Move'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Work').last);
    await tester.pumpAndSettle();
    expect(store.items.map((s) => s.list).toSet(), {'Work'});

    await tester.longPress(find.text('aa').last);
    await tester.pumpAndSettle();
    await tester.tap(find.text('cc').last);
    await tester.tap(find.text('Delete'));
    await tester.pumpAndSettle();
    expect([for (final s in store.items) s.id], ['bb']);
    await tester.tap(find.text('Undo'));
    await tester.pumpAndSettle();
    expect([for (final s in store.items) s.id], ['aa', 'bb', 'cc']);
    expect(tester.takeException(), isNull);
  });

  testWidgets('duplicate starts a new one from the next charge', (tester) async {
    tester.view.physicalSize = const Size(360, 2800);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    SharedPreferences.setMockInitialValues({'introSeen': true});
    final store = Store(await SharedPreferences.getInstance(), clock: () => DateTime(2027, 3, 1, 9));
    await store.save(sub('a', DateTime(2027, 1, 12), amount: 900));
    await tester.pumpWidget(SubieApp(store: store));
    await tester.pumpAndSettle();
    store.openFrom('a|x|y');
    await tester.pumpAndSettle();
    await tester.tap(find.text('Duplicate'));
    await tester.pumpAndSettle();
    expect(find.text('New subscription'), findsOneWidget);
    await tester.tap(find.text('Save'));
    await tester.pumpAndSettle();
    expect(store.items, hasLength(2));
    expect(store.items.last.id, isNot('a'));
    expect(store.items.last.amount, 900);
    expect(store.items.last.first, DateTime(2027, 3, 12));
    expect(tester.takeException(), isNull);
  });

  test('a card running out is said on the row and once in a reminder', () {
    Subscription card(String id) => Subscription.fromJson({...sub(id, DateTime(2027, 1, 12)).toJson(), 'payWith': 'Bank card', 'cardEnds': DateTime(2027, 3).toIso8601String()});
    final a = card('a');
    expect(a.cardRunsOut(DateTime(2027, 1, 1)), isNull);
    expect(rowNote(a, DateTime(2027, 2, 20)), 'Card expires 31 Mar');
    expect(rowNote(a, DateTime(2027, 4, 2)), 'Card expired');
    final warned = planReminders([a, card('b'), card('c')], DateTime(2027, 1, 1)).where((p) => p.card);
    expect(warned.single.at, DateTime(2027, 3, 1, 9));
    expect(warned.single.body, 'Update it for a, b and 1 more');
    expect(Subscription.fromJson(a.toJson()).cardEnds, DateTime(2027, 3));
    expect(a.cancel(DateTime(2027, 2, 20)).cardRunsOut(DateTime(2027, 2, 21)), isNull);
  });

  testWidgets('icon shortcuts open a new subscription or this month', (tester) async {
    tester.view.physicalSize = const Size(360, 2800);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    SharedPreferences.setMockInitialValues({'introSeen': true});
    final store = Store(await SharedPreferences.getInstance(), clock: () => DateTime(2027, 1, 15, 9));
    store.shortcut.value = 'add';
    await tester.pumpWidget(SubieApp(store: store));
    await tester.pumpAndSettle();
    expect(find.text('New subscription'), findsOneWidget);
    await tester.binding.handlePopRoute();
    await tester.pumpAndSettle();
    await tester.tap(find.bySemanticsLabel('Next month'));
    await tester.pumpAndSettle();
    expect(find.text('February 2027'), findsOneWidget);
    store.shortcut.value = 'month';
    await tester.pumpAndSettle();
    expect(find.text('January 2027'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('a shortcut or reminder waits for the lock, and keeps the form', (tester) async {
    tester.view.physicalSize = const Size(360, 2800);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    var answer = 'ok';
    tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(const MethodChannel('subie/files'), (call) async => call.method == 'unlock' ? answer : null);
    SharedPreferences.setMockInitialValues({'introSeen': true, 'lockOn': true});
    final store = Store(await SharedPreferences.getInstance(), clock: () => DateTime(2027, 1, 15, 9));
    await tester.pumpWidget(SubieApp(store: store));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Add subscription'));
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(TextField).first, 'Draft');
    answer = 'no';
    for (final s in [AppLifecycleState.inactive, AppLifecycleState.hidden, AppLifecycleState.inactive, AppLifecycleState.resumed]) {
      tester.binding.handleAppLifecycleStateChanged(s);
    }
    await tester.pumpAndSettle();
    store.shortcut.value = 'month';
    await tester.pumpAndSettle();
    expect(store.shortcut.value, 'month');
    answer = 'ok';
    await tester.tap(find.text('Unlock'));
    await tester.pumpAndSettle();
    expect(store.shortcut.value, isNull);
    expect(find.text('Draft'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  test('a copy keeps the billing day, and a finished charge warns of no card', () {
    final month = sub('m', DateTime(2027, 1, 31));
    final short = month.copyStart(DateTime(2027, 2, 10));
    expect(short.first, DateTime(2027, 1, 31));
    // The copy keeps the 31st, and January is not counted again.
    final copy = Subscription.fromJson({...sub('c', short.first).toJson(), 'pauses': [[short.held.single.from.toIso8601String(), short.held.single.to!.toIso8601String()]]});
    expect(copy.chargesBetween(DateTime(2027, 1, 1), DateTime(2027, 3, 31)), [DateTime(2027, 2, 28), DateTime(2027, 3, 31)]);
    expect(month.copyStart(DateTime(2027, 3, 1)), (first: DateTime(2027, 3, 31), held: const <Pause>[]));
    final held = sub('p', DateTime(2027, 1, 12)).setPaused(true, DateTime(2027, 2, 1));
    expect(held.copyStart(DateTime(2027, 3, 1)).first, DateTime(2027, 3, 12));
    Subscription card(Subscription s) => Subscription.fromJson({...s.toJson(), 'payWith': 'Bank card', 'cardEnds': DateTime(2027, 3).toIso8601String()});
    final once = card(sub('o', DateTime(2025, 5, 1), cycle: Cycle.once));
    expect(rowNote(once, DateTime(2027, 2, 20)), 'Ended');
    expect(planReminders([once], DateTime(2027, 1, 1)).where((p) => p.card), isEmpty);
    expect(rowNote(card(held), DateTime(2027, 2, 20)), 'Paused');
  });

  testWidgets('a swipe turns the month, from the total or the calendar', (tester) async {
    tester.view.physicalSize = const Size(360, 2800);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    SharedPreferences.setMockInitialValues({'introSeen': true});
    final store = Store(await SharedPreferences.getInstance(), clock: () => DateTime(2027, 1, 15, 9));
    await tester.pumpWidget(SubieApp(store: store));
    await tester.pumpAndSettle();
    await tester.fling(find.text('January 2027'), const Offset(-200, 0), 1000);
    await tester.pumpAndSettle();
    expect(find.text('February 2027'), findsOneWidget);
    await tester.fling(find.text('M'), const Offset(200, 0), 1000);
    await tester.pumpAndSettle();
    expect(find.text('January 2027'), findsOneWidget);
    // A short, slow pull goes back.
    await tester.timedDrag(find.text('January 2027'), const Offset(-40, 0), const Duration(seconds: 1));
    await tester.pumpAndSettle();
    expect(find.text('January 2027'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('a held-back copy billed differently starts at its next charge', (tester) async {
    tester.view.physicalSize = const Size(360, 2800);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    SharedPreferences.setMockInitialValues({'introSeen': true});
    final store = Store(await SharedPreferences.getInstance(), clock: () => DateTime(2027, 2, 10, 9));
    await store.save(sub('a', DateTime(2027, 1, 31), amount: 900));
    await tester.pumpWidget(SubieApp(store: store));
    await tester.pumpAndSettle();
    store.openFrom('a|x|y');
    await tester.pumpAndSettle();
    await tester.tap(find.text('Duplicate'));
    await tester.pumpAndSettle();
    expect(find.text('31 Jan 2027'), findsOneWidget);
    await tester.tap(find.text('Yearly'));
    await tester.pumpAndSettle();
    expect(find.text('28 Feb 2027'), findsOneWidget);
    await tester.tap(find.text('Save'));
    await tester.pumpAndSettle();
    expect(store.items.last.first, DateTime(2027, 2, 28));
    expect(store.items.last.pauses, isEmpty);
    expect(tester.takeException(), isNull);
  });

  test('bank charges, payments, the budget and what to ask about', () async {
    SharedPreferences.setMockInitialValues({'introSeen': true});
    final store = Store(await SharedPreferences.getInstance(), clock: () => DateTime(2027, 6, 1));
    await store.save(Subscription.fromJson({...sub('a', DateTime(2027, 1, 3), amount: 1000).toJson(), 'tax': 5}));
    final a = store.items.single;
    expect(a.share, 1050);
    expect(store.monthSpend(DateTime(2027, 6)), 1050);
    expect(store.dueSoon(), 1050);

    await store.markPaid('a', DateTime(2027, 6, 3));
    expect(store.dueSoon(), 0);
    expect(store.items.single.history(store.today).first, (charge: DateTime(2027, 6, 3), amount: 1050.0, currency: 'PKR', paid: true));
    await store.markUnpaid('a', DateTime(2027, 6, 3));
    expect(store.dueSoon(), 1050);
    expect(store.items.single.payments, isEmpty);

    // Three months on and never asked.
    expect(store.toAsk?.id, 'a');
    await store.save(store.items.single.markUsed(store.today));
    expect(store.toAsk, isNull);
    // A yearly one is asked about ahead of renewing.
    final yearly = Subscription.fromJson({...sub('y', DateTime(2026, 6, 10), cycle: Cycle.yearly).toJson(), 'checked': '2027-05-01'});
    expect(yearly.askDue(DateTime(2027, 6, 1)), isTrue);
    expect(yearly.askDue(DateTime(2027, 5, 10)), isFalse);

    await store.setBudget(2000);
    final back = readBackup(writeBackup(store.backup()));
    expect(back.settings['budget'], 2000);
    expect(back.items.single.tax, 5);

    final csv = writeCsv([Subscription.fromJson({...sub('=1+1', DateTime(2027, 1, 3)).toJson(), 'note': 'a, b'})], const {}, store.today);
    expect(csv.split('\r\n').last, startsWith("'=1+1,"));
    expect(csv, contains('"a, b"'));
  });

  test('old prices keep their bank charges, and a fix reaches what was paid', () {
    final s = sub('a', DateTime(2027, 1, 10), amount: 1000);
    final raised = Subscription.fromJson({
      ...s.toJson(),
      'tax': 10,
      'earlier': [
        for (final p in s.pricesAfter(1000, 'PKR', DateTime(2027, 6, 1), charges: 10)) [p.until.toIso8601String(), p.amount, p.currency],
      ],
    });
    expect(raised.spent(DateTime(2027, 6, 1))['PKR'], 5000);
    expect(Subscription.fromJson(raised.toJson()).priceOn(DateTime(2027, 6, 10)).amount, closeTo(1100, .001));

    final wrong = s.pay(DateTime(2027, 5, 10));
    final fixed = Subscription.fromJson({...wrong.toJson(), 'amount': 100}).repriced();
    expect(fixed.payments.single.amount, 100);

    // Unmarking the only payment leaves nothing marked.
    final ahead = s.pay(DateTime(2027, 6, 10)).unpay(DateTime(2027, 6, 10));
    expect(ahead.paidTo, isNull);
    // One marked before payments were written down still shows.
    final old = Subscription.fromJson({...s.toJson(), 'paidTo': '2027-05-10'});
    expect([for (final p in old.history(DateTime(2027, 6, 1))) if (p.paid) p.charge], [DateTime(2027, 5, 10)]);
    final again = s.cancel(DateTime(2027, 2, 1)).resubscribe(DateTime(2027, 6, 1));
    expect(again.askDue(DateTime(2027, 6, 1)), isFalse);
  });

  test('only web addresses can be cancel links', () {
    expect('${webLink(' netflix.com/cancel ')}', 'https://netflix.com/cancel');
    expect('${webLink('http://a.bc')}', 'http://a.bc');
    expect(webLink('foo.com/?next=http://b.com')!.host, 'foo.com');
    expect(siteName(webLink('awww.com')!), 'awww.com');
    expect(siteName(webLink('www.münchen.de')!), 'münchen.de');
    for (final bad in ['', 'netflix', 'me@gmail.com', 'mailto:me@gmail.com', '...', '1.5', 'a..b', 'tel:12345', 'file:///etc/hosts', 'intent://x.y', 'a b.com', 'javascript:alert(1)']) {
      expect(webLink(bad), isNull, reason: bad);
    }
  });

  testWidgets('a description and a cancel link are kept and shown', (tester) async {
    tester.view.physicalSize = const Size(360, 1600);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    String? opened;
    tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(const MethodChannel('subie/files'), (call) async {
      opened = (call.arguments as Map)['url'] as String;
      return true;
    });
    SharedPreferences.setMockInitialValues({'introSeen': true, 'findLogos': false});
    final store = Store(await SharedPreferences.getInstance());
    await tester.pumpWidget(SubieApp(store: store));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Add subscription'));
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(TextField).at(0), 'Gym');
    await tester.enterText(find.byType(TextField).at(1), '900');
    await tester.enterText(find.widgetWithText(TextField, 'Cancel link'), 'not a link');
    await tester.enterText(find.widgetWithText(TextField, 'Description'), 'Shared with Ali');
    await tester.tap(find.text('Save'));
    await tester.pumpAndSettle();
    expect(find.text("The cancel link isn't a web address."), findsOneWidget);
    await tester.enterText(find.widgetWithText(TextField, 'Cancel link'), 'www.gym.pk/cancel');
    await tester.tap(find.text('Save'));
    await tester.pumpAndSettle();
    expect(readBackup(writeBackup(store.backup())).items.single.note, 'Shared with Ali');
    await tester.tap(find.text('Gym').last);
    await tester.pumpAndSettle();
    expect(find.text('Shared with Ali'), findsWidgets);
    await tester.tap(find.text('Cancel on gym.pk'));
    await tester.pumpAndSettle();
    expect(opened, 'https://www.gym.pk/cancel');
    expect(tester.takeException(), isNull);
  });

  test('a backup restores everything, and a bad one changes nothing', () async {
    SharedPreferences.setMockInitialValues({});
    final a = Store(await SharedPreferences.getInstance());
    await a.save(sub('a', DateTime(2027, 1, 12)));
    await a.setReminders(at: 600);
    final text = writeBackup(a.backup());

    SharedPreferences.setMockInitialValues({});
    final b = Store(await SharedPreferences.getInstance());
    await b.save(sub('b', DateTime(2027, 1, 3)));
    await b.restore(readBackup(text), replace: false);
    expect(b.items.map((s) => s.id), ['b', 'a']);
    expect(b.remindAt, 540);
    await b.restore(readBackup(text), replace: true);
    expect(b.items.map((s) => s.id), ['a']);
    expect(b.remindAt, 600);

    expect(readBackup('\uFEFF$text').items, hasLength(1));
    expect(() => readBackup(text.substring(0, text.length - 20)), throwsA(predicate((e) => '$e'.contains('damaged'))));

    for (final bad in [text.replaceFirst('"first": "2027', '"first": "+275760'), text.replaceFirst('"version": 1', '"version": 0'), 'nope', '{}', '[1]', text.replaceFirst('"version": 1', '"version": 2'), text.replaceFirst('"amount"', '"amunt"'), text.replaceFirst('"logo": null', '"logo": "%%"'), text.replaceFirst('"reminders": [', '"reminders": ["x",')]) {
      expect(() => readBackup(bad), throwsFormatException, reason: bad);
    }
  });

  testWidgets('back up writes a file and restore reads it', (tester) async {
    tester.view.physicalSize = const Size(360, 2800);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    String? file;
    tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(const MethodChannel('subie/files'), (call) async {
      if (call.method == 'open') return file;
      file = (call.arguments as Map)['text'] as String;
      return true;
    });
    SharedPreferences.setMockInitialValues({'introSeen': true});
    final store = Store(await SharedPreferences.getInstance());
    await store.save(sub('a', DateTime(2027, 1, 12)));
    await tester.pumpWidget(SubieApp(store: store));
    await tester.pumpAndSettle();
    await tester.tap(find.bySemanticsLabel('Settings'));
    await tester.pumpAndSettle();
    await tester.ensureVisible(find.text('Back up'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Back up'));
    await tester.pumpAndSettle();
    expect(find.text('Saved 1 subscription.'), findsOneWidget);
    await store.remove('a');
    await tester.ensureVisible(find.text('Restore'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Restore'));
    await tester.pumpAndSettle();
    expect(store.items.single.id, 'a');
    await tester.ensureVisible(find.text('Restore'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Restore'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Add'));
    await tester.pumpAndSettle();
    expect(store.items, hasLength(1));

    // Replace can be taken back.
    await store.save(sub('b', DateTime(2027, 1, 3)));
    await tester.ensureVisible(find.text('Restore'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Restore'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Replace'));
    await tester.pumpAndSettle();
    expect(store.items.map((s) => s.id), ['a']);
    await tester.ensureVisible(find.text('Undo restore'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Undo restore'));
    await tester.pumpAndSettle();
    expect(store.items.map((s) => s.id), ['a', 'b']);
    expect(tester.takeException(), isNull);
  });

  test('a late alarm is left alone, and ids stay put', () {
    final now = DateTime(2027, 1, 12, 10);
    expect(isLate('a|2027-01-12T09:00:00.000', {'a'}, now), isTrue);
    expect(isLate('a|2027-01-13T09:00:00.000', {'a'}, now), isFalse);
    expect(isLate('a|2027-01-12T09:00:00.000', {}, now), isFalse);
    final s = sub('a', DateTime(2027, 2, 1));
    expect(planReminders([s], now).map(reminderId), planReminders([s], now).map(reminderId));
  });

  test('reminders come before the charge, and only in the future', () {
    final plan = planReminders([sub('a', DateTime(2027, 1, 12))], DateTime(2027, 1, 12, 10));
    expect(plan.first.at, DateTime(2027, 2, 11, 9));
    expect(plan.first.title, 'a charges tomorrow');
    expect(homeMoney(14249), 'Rs 14,249');
  });

  test('the icon follows the name', () {
    expect(iconFor('Netflix Premium'), 'netflix');
    expect(iconFor('ChatGPT'), 'ai');
    expect(iconFor('Google Photos'), 'photos');
    expect(iconFor('Home Wi-Fi'), 'internet');
    expect(iconFor('Rent'), 'other');
    expect(iconFor('Email air fare'), 'other');
  });

  test('pausing keeps what was already paid, and the pause is not charged', () {
    final s = sub('a', DateTime(2026, 1, 5));
    final paused = s.setPaused(true, DateTime(2027, 1, 12));
    expect(paused.spent(DateTime(2027, 1, 12)), {'PKR': 1300});
    final back = paused.setPaused(false, DateTime(2027, 4, 1));
    expect(back.spent(DateTime(2027, 4, 12)), {'PKR': 1400});
    expect(Subscription.fromJson(back.toJson()).spent(DateTime(2027, 4, 12)), {'PKR': 1400});
  });

  test('a logo is taken only from a title that starts with the words typed', () {
    Map<String, Object> app(String title) => {'trackName': title, 'artworkUrl100': 'https://a.mzstatic.com/x.jpg'};
    expect(pickArtwork('Disney+', [app('Disney+')]), isNotNull);
    expect(pickArtwork('Amazon Prime', [app('Amazon Prime Video')]), isNotNull);
    expect(pickArtwork('Canva', [app('Canvas by Instructure')]), isNull);
    expect(pickArtwork('Home internet', [app('Smart Home Manager')]), isNull);
    expect(pickArtwork('Figma', [{'trackName': 'Figma', 'artworkUrl100': 'http://evil.example/x.jpg'}]), isNull);
    expect(pickArtwork('Discord Nitro', [app('Discord - Talk, Play, Hang Out')]), isNotNull);
    expect(pickArtwork('Xbox Game Pass', [app('XBOX')]), isNotNull);
    expect(pickArtwork('Gym membership', [app('Gym')]), isNull);
    for (final n in ['DiscordNitro', 'discordnitro', 'DISCORD  nitro!', 'discord-nitro']) {
      expect(pickArtwork(n, [app('Discord - Talk, Play, Hang Out')]), isNotNull, reason: n);
    }
    expect(pickArtwork('applemusic', [app('Apple Music')]), isNotNull);
    expect(pickArtwork('canva', [app('Canvas by Instructure')]), isNull);
    expect(iconFor('NetflixPremium'), 'netflix');
    expect(iconFor('youtubepremium'), 'youtube');
    expect(searchable('Gym'), isFalse);
    expect(searchable('Disney+'), isTrue);
  });

  testWidgets('a fetched logo is saved, also when saving before it arrives', (tester) async {
    tester.view.physicalSize = const Size(390, 844);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    SharedPreferences.setMockInitialValues({'introSeen': true});
    final asked = <String>[];
    const png = 'iVBORw0KGgoAAAANSUhEUgAAAAEAAAABCAYAAAAfFcSJAAAADUlEQVR4nGNgYGBgAAAABQABh6FO1AAAAABJRU5ErkJggg==';
    findLogo = (name) async {
      asked.add(name);
      return png;
    };
    final store = Store(await SharedPreferences.getInstance(), clock: () => DateTime(2027, 1, 12));
    await tester.pumpWidget(SubieApp(store: store));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Add subscription'));
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(TextField).at(0), 'Disn');
    await tester.enterText(find.byType(TextField).at(0), 'Disney+');
    await tester.enterText(find.byType(TextField).at(1), '900');
    await tester.pump();
    await tester.tap(find.text('Save'));
    await tester.pumpAndSettle();
    expect(asked, ['Disney+']);
    expect(store.items.single.logo, png);
  });

  testWidgets('a logo arriving redraws the icon, not the screen', (tester) async {
    tester.view.physicalSize = const Size(390, 844);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    SharedPreferences.setMockInitialValues({'introSeen': true});
    findLogo = (_) async => 'iVBORw0KGgoAAAANSUhEUgAAAAEAAAABCAYAAAAfFcSJAAAADUlEQVR4nGNgYGBgAAAABQABh6FO1AAAAABJRU5ErkJggg==';
    final store = Store(await SharedPreferences.getInstance(), clock: () => DateTime(2027, 1, 12));
    await tester.pumpWidget(SubieApp(store: store));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Add subscription'));
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(TextField).at(0), 'Discord Nitro');
    await tester.pump(const Duration(milliseconds: 100));
    final save = tester.widget(find.byType(BigButton).last);
    expect(find.bySemanticsLabel('Remove logo'), findsNothing);
    await tester.pump(const Duration(seconds: 1));
    await tester.pumpAndSettle();
    expect(find.bySemanticsLabel('Remove logo'), findsOneWidget);
    // The same widget object: the screen was not built again.
    expect(identical(tester.widget(find.byType(BigButton).last), save), isTrue);
    await tester.tap(find.bySemanticsLabel('Remove logo'));
    await tester.pumpAndSettle();
    expect(find.bySemanticsLabel('Remove logo'), findsNothing);
  });

  test('pausing on a charge day keeps that charge', () {
    final s = sub('a', DateTime(2027, 1, 5)).setPaused(true, DateTime(2027, 1, 5));
    expect(s.spent(DateTime(2027, 3, 1)), {'PKR': 100});
  });

  testWidgets('a new one joins the list shown; a missing logo is retried, a removed one is not', (tester) async {
    tester.view.physicalSize = const Size(390, 844);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    SharedPreferences.setMockInitialValues({'introSeen': true});
    final asked = <String>[];
    findLogo = (name) async {
      asked.add(name);
      return null;
    };
    final store = Store(await SharedPreferences.getInstance(), clock: () => DateTime(2027, 1, 12));
    store.list = 'Work';
    await tester.pumpWidget(SubieApp(store: store));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Add subscription'));
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(TextField).at(0), 'Figma');
    await tester.enterText(find.byType(TextField).at(1), '900');
    await tester.pump(const Duration(seconds: 1));
    await tester.tap(find.text('Save'));
    await tester.pumpAndSettle();
    expect(store.items.single.list, 'Work');

    Future<void> edit() async {
      final nav = tester.state<NavigatorState>(find.byType(Navigator).first);
      nav.push(MaterialPageRoute<void>(builder: (_) => FormScreen(store: store, existing: store.items.single)));
      await tester.pumpAndSettle();
      nav.pop();
      await tester.pumpAndSettle();
    }

    asked.clear();
    await edit();
    expect(asked, ['Figma']);
    await store.save(store.items.single.withLogo(''));
    asked.clear();
    await edit();
    expect(asked, isEmpty);
  });

  testWidgets('add from empty, see it, pause it', (tester) async {
    tester.view.physicalSize = const Size(390, 844);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    SharedPreferences.setMockInitialValues({'introSeen': true});
    final store = Store(await SharedPreferences.getInstance(), clock: () => DateTime(2027, 1, 12));
    await tester.pumpWidget(SubieApp(store: store));
    await tester.pumpAndSettle();
    expect(find.text('Nothing added yet'), findsOneWidget);

    await tester.tap(find.text('Add subscription'));
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(TextField).at(0), 'Netflix');
    await tester.pumpAndSettle();
    await tester.tap(find.text('Save'));
    await tester.pumpAndSettle();
    expect(find.text('Enter the price as a whole number.'), findsOneWidget);
    await tester.enterText(find.byType(TextField).at(1), '1100');
    await tester.pump();
    await tester.tap(find.text('Save'));
    await tester.pumpAndSettle();
    expect(store.items.single.amount, 1100);
    expect(find.textContaining('All subscriptions'), findsOneWidget);

    await tester.ensureVisible(find.text('Monthly · today'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Monthly · today'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Active'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Paused').last);
    await tester.pumpAndSettle();
    expect(store.items.single.paused, isTrue);

    // Deleting closes every drawer and returns to the month.
    await tester.tap(find.text('Edit'));
    await tester.pumpAndSettle();
    await tester.scrollUntilVisible(find.text('Delete subscription'), 200, scrollable: find.descendant(of: find.byType(ListView).last, matching: find.byType(Scrollable)).first);
    // Found is not the same as on screen.
    await tester.ensureVisible(find.text('Delete subscription'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Delete subscription'));
    await tester.pumpAndSettle();
    expect(store.items, isEmpty);
    expect(find.text('Add subscription'), findsOneWidget);
    expect(find.text('Edit'), findsNothing);
    expect(tester.takeException(), isNull);
    await tester.pump(const Duration(seconds: 7));
    await tester.pumpAndSettle();
  });

  // Marked paid ahead on a yearly plan, then billed monthly: the months after
  // today were never paid.
  test('a mark paid ahead does not cover a new billing', () {
    final today = DateTime(2027, 1, 10);
    final was = sub('a', DateTime(2026, 11, 25), cycle: Cycle.yearly).pay(DateTime(2027, 11, 25));
    final now = Subscription.fromJson({...was.toJson(), 'cycle': 'monthly'}).rescheduled(today, billing: true, corrected: false);
    expect(now.isPaid(DateTime(2027, 1, 25)), isFalse);
  });

  test('a moved billing date keeps what was charged before it', () {
    final today = DateTime(2027, 1, 10);
    final was = sub('a', DateTime(2026, 6, 3));
    final moved = Subscription(
      id: 'a',
      name: 'a',
      icon: 'netflix',
      amount: 100,
      first: DateTime(2027, 1, 15),
      cycle: Cycle.yearly,
      earlier: was.pricesAfter(100, 'PKR', today, often: Cycle.yearly, from: DateTime(2027, 1, 15)),
    );
    final back = Subscription.fromJson(moved.toJson());
    for (final s in [moved, back]) {
      expect(s.spent(today), {'PKR': 800.0}, reason: 'June to January');
      expect(s.next(today), DateTime(2027, 1, 15));
    }
  });

  test('what was marked paid is what the totals count, paused or not', () {
    final s = sub('a', DateTime(2027, 1, 25)).pay(DateTime(2027, 1, 25));
    final dearer = Subscription.fromJson({...s.toJson(), 'amount': 200});
    expect(dearer.totalBetween(DateTime(2027, 1, 1), DateTime(2027, 1, 31)), 100);
    expect(dearer.spent(DateTime(2027, 1, 20)), {'PKR': 100.0});
    expect(dearer.setPaused(true, DateTime(2027, 1, 20)).totalBetween(DateTime(2027, 1, 1), DateTime(2027, 1, 31)), 100);
  });

  test('a far renewal is still reminded, a lost alarm is not, and a lock hides names', () {
    final yearly = sub('y', DateTime(2029, 6, 3), cycle: Cycle.yearly);
    final plan = planReminders([yearly], DateTime(2027, 1, 10), private: true);
    expect(plan.single.charge, DateTime(2029, 6, 3));
    expect(plan.single.title, 'A subscription charges tomorrow');
    expect(plan.single.body, isNot(contains('100')));
    final at = DateTime(2027, 1, 10, 9);
    expect(isLate('y|${at.toIso8601String()}', {'y'}, at.add(const Duration(hours: 1))), isTrue);
    expect(isLate('y|${at.toIso8601String()}', {'y'}, at.add(const Duration(days: 3))), isFalse);
  });

  testWidgets('a double tap on Save adds one and opens nothing else', (tester) async {
    SharedPreferences.setMockInitialValues({'introSeen': true});
    final store = Store(await SharedPreferences.getInstance(), clock: () => DateTime(2027, 1, 1));
    await tester.pumpWidget(SubieApp(store: store));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Add subscription'));
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(TextField).at(0), 'Gym');
    await tester.enterText(find.byType(TextField).at(1), '1499.00');
    final save = tester.getCenter(find.text('Save'));
    await tester.tapAt(save);
    await tester.pump(const Duration(milliseconds: 120));
    await tester.tapAt(save);
    await tester.pumpAndSettle();
    expect(store.items.single.amount, 1499);
    expect(find.byType(FormScreen), findsNothing);
  });

  testWidgets('leaving a half-filled form asks first', (tester) async {
    SharedPreferences.setMockInitialValues({'introSeen': true});
    final store = Store(await SharedPreferences.getInstance(), clock: () => DateTime(2027, 1, 1));
    await tester.pumpWidget(SubieApp(store: store));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Add subscription'));
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(TextField).at(0), 'Gym');
    await tester.pump();
    await tester.tap(find.text('Cancel'));
    await tester.pumpAndSettle();
    expect(find.text('Discard this subscription?'), findsOneWidget);
    await tester.tap(find.text('Keep editing'));
    await tester.pumpAndSettle();
    expect(find.byType(FormScreen), findsOneWidget);
    await tester.tap(find.text('Cancel'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Discard'));
    await tester.pumpAndSettle();
    expect(find.byType(FormScreen), findsNothing);
  });

  testWidgets('a form held sideways with the keyboard up still has room', (tester) async {
    tester.view
      ..devicePixelRatio = 1
      ..physicalSize = const Size(740, 360)
      ..viewInsets = const FakeViewPadding(bottom: 230);
    addTearDown(tester.view.reset);
    SharedPreferences.setMockInitialValues({'introSeen': true});
    final store = Store(await SharedPreferences.getInstance(), clock: () => DateTime(2027, 1, 1));
    await tester.pumpWidget(MaterialApp(home: FormScreen(store: store)));
    await tester.pumpAndSettle();
    expect(tester.getSize(find.byType(ListView)).height, greaterThan(70));
    expect(tester.takeException(), isNull);
  });

  test('two price edits on a charge day read back as they were written', () {
    final today = DateTime(2027, 3, 5);
    final was = sub('a', DateTime(2027, 1, 5));
    var s = Subscription(
      id: 'a',
      name: 'a',
      icon: 'netflix',
      amount: 200,
      first: was.first,
      cycle: Cycle.yearly,
      earlier: was.pricesAfter(200, 'PKR', DateTime(2027, 3, 6), often: Cycle.yearly),
    );
    s = Subscription.fromJson({...s.toJson(), 'amount': 300, 'earlier': Subscription(id: 'x', name: 'x', icon: 'netflix', amount: 0, first: was.first, earlier: s.pricesAfter(300, 'PKR', today)).toJson()['earlier']});
    expect(s.spent(today), {'PKR': 200.0});
    expect(Subscription.fromJson(s.toJson()).spent(today), {'PKR': 200.0});
  });

  test('a billing typed wrong leaves no ghost payments, and a yearly date keeps its mark', () {
    final today = DateTime(2027, 3, 10);
    var s = sub('a', DateTime(2027, 1, 5));
    for (var m = 1; m <= 3; m++) {
      s = s.pay(DateTime(2027, m, 5));
    }
    final yearly = Subscription.fromJson({...s.toJson(), 'cycle': 'yearly'}).rescheduled(today, billing: true, corrected: true);
    expect(yearly.payments.map((p) => p.charge), [DateTime(2027, 1, 5)]);
    final once = sub('b', DateTime(2027, 1, 5), cycle: Cycle.yearly).pay(DateTime(2027, 1, 5));
    final moved = Subscription.fromJson({...once.toJson(), 'first': DateTime(2027, 2, 5).toIso8601String()}).rescheduled(today, billing: false, corrected: true);
    expect(moved.payments.single.charge, DateTime(2027, 2, 5));
  });

  test('a yearly renewal is asked about once, and a long plan still reminds', () {
    final yearly = sub('y', DateTime(2026, 4, 1), cycle: Cycle.yearly).markUsed(DateTime(2027, 3, 18));
    expect(yearly.askDue(DateTime(2027, 4, 1)), isFalse);
    expect(sub('y', DateTime(2026, 4, 1), cycle: Cycle.yearly).markUsed(DateTime(2027, 1, 20)).askDue(DateTime(2027, 3, 20)), isTrue);
    final long = Subscription(id: 'c', name: 'c', icon: 'other', amount: 1, first: DateTime(2027, 1, 11), cycle: Cycle.custom, everyDays: 730);
    expect(planReminders([long], DateTime(2027, 1, 10, 10)).single.charge, DateTime(2029, 1, 10));
  });

  testWidgets('a price change, then a billing change on a charge day, keeps that charge', (tester) async {
    SharedPreferences.setMockInitialValues({'introSeen': true});
    final store = Store(await SharedPreferences.getInstance(), clock: () => DateTime(2027, 3, 5));
    await store.save(sub('a', DateTime(2027, 1, 5)));
    Future<void> change(Future<void> Function() what) async {
      await tester.pumpWidget(MaterialApp(home: Builder(builder: (context) => TextButton(onPressed: () => Navigator.push(context, MaterialPageRoute<void>(builder: (_) => FormScreen(store: store, existing: store.items.single))), child: const Text('open')))));
      await tester.pumpAndSettle();
      await tester.tap(find.text('open'));
      await tester.pumpAndSettle();
      await what();
      await tester.pumpAndSettle();
      await tester.tap(find.text('Save'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('It changed'));
      await tester.pumpAndSettle();
    }

    await change(() => tester.enterText(find.byType(TextField).at(1), '200'));
    await change(() => tester.tap(find.text('Yearly')));
    final s = Subscription.fromJson(store.items.single.toJson());
    expect(s.chargesBetween(DateTime(2027, 1, 1), DateTime(2027, 3, 5)), [DateTime(2027, 1, 5), DateTime(2027, 2, 5), DateTime(2027, 3, 5)]);
    expect(s.spent(DateTime(2027, 3, 6)), {'PKR': 400.0});
  });

  test('a corrected date never turns a past payment into a future one', () {
    final today = DateTime(2027, 3, 10);
    final was = sub('a', DateTime(2027, 1, 5)).pay(DateTime(2027, 3, 5));
    final now = Subscription.fromJson({...was.toJson(), 'first': DateTime(2027, 1, 18).toIso8601String()}).rescheduled(today, billing: false, corrected: true);
    expect(now.isPaid(DateTime(2027, 3, 18)), isFalse);
    expect(now.payments.single.charge, DateTime(2027, 2, 18));
  });

  test('a date put right a week later keeps the payment made', () {
    final today = DateTime(2027, 3, 10);
    final was = sub('a', DateTime(2027, 1, 5)).pay(DateTime(2027, 3, 5));
    final now = Subscription.fromJson({...was.toJson(), 'first': DateTime(2027, 1, 12).toIso8601String()}).rescheduled(today, billing: false, corrected: true);
    expect(now.payments.single.charge, DateTime(2027, 2, 12));
  });

  test('a charge within the week is counted down, a later one dated', () {
    final today = DateTime(2027, 1, 12);
    expect(rowNote(sub('a', today), today), 'Monthly · today');
    expect(rowNote(sub('a', DateTime(2027, 1, 13)), today), 'Monthly · tomorrow');
    expect(rowNote(sub('a', DateTime(2027, 1, 18)), today), 'Monthly · in 6 days');
    expect(rowNote(sub('a', DateTime(2027, 1, 19)), today), 'Monthly · 19 Jan');
    expect(chargesSoon(sub('a', DateTime(2027, 1, 18)), today), isTrue);
    expect(chargesSoon(sub('a', DateTime(2027, 1, 19)), today), isFalse);
    expect(chargesSoon(sub('a', today).pay(today), today), isFalse);
  });

  test('names are offered by how they or their words begin', () {
    expect(suggestions('n'), isEmpty);
    expect(suggestions('net'), ['Netflix']);
    expect(suggestions('prem'), ['YouTube Premium', 'Telegram Premium', 'LinkedIn Premium', 'X Premium']);
    expect(suggestions('Netflix'), isEmpty);
  });

  test('the list is ordered by date, monthly cost or name, and remembered', () async {
    SharedPreferences.setMockInitialValues({});
    final store = Store(await SharedPreferences.getInstance(), clock: () => DateTime(2027, 1, 12));
    await store.save(sub('b', DateTime(2027, 1, 13), amount: 200));
    await store.save(sub('a', DateTime(2027, 1, 20), amount: 100));
    // Rs 1,200 a year is Rs 100 a month, level with a and below b.
    await store.save(sub('d', DateTime(2027, 1, 25), amount: 1200, cycle: Cycle.yearly));
    await store.save(sub('c', DateTime(2027, 1, 30), amount: 300));
    List<String> names() => [for (final s in store.listed()) s.name];
    expect(names(), ['b', 'a', 'd', 'c']);
    await store.setSort('price');
    expect(names().take(2), ['c', 'b']);
    await store.setSort('name');
    expect(names(), ['a', 'b', 'c', 'd']);
    await store.setSort('nonsense');
    expect(store.sort, 'name');
  });

  testWidgets('a month is picked, paid days are ticked and the progress said', (tester) async {
    tester.view.physicalSize = const Size(390, 844);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    SharedPreferences.setMockInitialValues({'introSeen': true});
    final store = Store(await SharedPreferences.getInstance(), clock: () => DateTime(2027, 1, 12));
    await store.save(sub('a', DateTime(2027, 1, 5)));
    await store.save(sub('b', DateTime(2027, 1, 20), amount: 300));
    await tester.pumpWidget(SubieApp(store: store));
    await tester.pumpAndSettle();
    expect(find.bySemanticsLabel(RegExp(r'^Rs 100\s+paid$')), findsOneWidget);
    expect(find.bySemanticsLabel('5 January, a, paid'), findsOneWidget);
    expect(find.bySemanticsLabel('20 January, b'), findsOneWidget);
    await tester.tap(find.text('January 2027'));
    await tester.pumpAndSettle();
    await tester.tap(find.bySemanticsLabel('Next year'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Jun'));
    await tester.pumpAndSettle();
    expect(find.text('June 2028'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('a suggested name fills the form and moves to the price', (tester) async {
    tester.view.physicalSize = const Size(390, 844);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    SharedPreferences.setMockInitialValues({'introSeen': true});
    final store = Store(await SharedPreferences.getInstance(), clock: () => DateTime(2027, 1, 12));
    await tester.pumpWidget(SubieApp(store: store));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Add subscription'));
    await tester.pumpAndSettle();
    await tester.tap(find.byType(TextField).at(0));
    await tester.enterText(find.byType(TextField).at(0), 'spo');
    await tester.pumpAndSettle();
    await tester.tap(find.text('Spotify'));
    await tester.pumpAndSettle();
    expect(tester.widget<TextField>(find.byType(TextField).at(0)).controller!.text, 'Spotify');
    expect(tester.widget<TextField>(find.byType(TextField).at(1)).focusNode!.hasFocus, isTrue);
  });

  testWidgets('a date is picked from the month and a time from the wheels', (tester) async {
    tester.view.physicalSize = const Size(390, 844);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    SharedPreferences.setMockInitialValues({'introSeen': true});
    final store = Store(await SharedPreferences.getInstance(), clock: () => DateTime(2027, 1, 12));
    await tester.pumpWidget(SubieApp(store: store));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Add subscription'));
    await tester.pumpAndSettle();
    await tester.ensureVisible(find.text('12 Jan 2027'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('12 Jan 2027'));
    await tester.pumpAndSettle();
    await tester.tap(find.bySemanticsLabel('Next month'));
    await tester.pumpAndSettle();
    await tester.tap(find.bySemanticsLabel('3 February 2027'));
    await tester.pumpAndSettle();
    expect(find.text('3 Feb 2027'), findsOneWidget);
    expect(find.byType(DateDialog), findsNothing);

    final context = tester.element(find.text('3 Feb 2027'));
    int? picked;
    showPuffDialog<int>(context, (_) => const TimeDialog(minute: 9 * 60)).then((v) => picked = v);
    await tester.pumpAndSettle();
    await tester.drag(find.byType(ListWheelScrollView).first, const Offset(0, -48));
    await tester.pumpAndSettle();
    await tester.tap(find.text('PM'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Set'));
    await tester.pumpAndSettle();
    expect(picked, 22 * 60);
    expect(tester.takeException(), isNull);
  });

  testWidgets('suggestions work with motion off, and the price stays in sight on a short phone', (tester) async {
    tester.view.physicalSize = const Size(360, 640);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    addTearDown(tester.platformDispatcher.clearAllTestValues);
    SharedPreferences.setMockInitialValues({'introSeen': true});
    final store = Store(await SharedPreferences.getInstance(), clock: () => DateTime(2027, 1, 12));
    await tester.pumpWidget(SubieApp(store: store));
    await tester.pumpAndSettle();
    for (final still in [true, false]) {
      tester.platformDispatcher.accessibilityFeaturesTestValue = FakeAccessibilityFeatures(disableAnimations: still);
      await tester.tap(find.text('Add subscription'));
      await tester.pumpAndSettle();
      tester.view.viewInsets = const FakeViewPadding(bottom: 280);
      await tester.tap(find.byType(TextField).at(0));
      await tester.enterText(find.byType(TextField).at(0), 'pre');
      await tester.pumpAndSettle();
      await tester.testTextInput.receiveAction(TextInputAction.next);
      // Frame by frame, as a phone does, then past the wait.
      await tester.pumpAndSettle();
      await tester.pump(const Duration(milliseconds: 500));
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);
      final price = find.byWidgetPredicate((w) => w is TextField && w.decoration?.hintText == '0' && w.focusNode != null);
      expect(tester.getTopLeft(price).dy, greaterThanOrEqualTo(52), reason: 'motion off: $still');
      tester.view.viewInsets = FakeViewPadding.zero;
      await tester.tap(find.text('Cancel'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Discard'));
      await tester.pumpAndSettle();
    }
  });

  testWidgets('a slow drag works the switch, and a long menu opens at its choice', (tester) async {
    tester.view.physicalSize = const Size(390, 844);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    var on = false;
    var picked = 0;
    await tester.pumpWidget(MaterialApp(home: Scaffold(body: Center(child: StatefulBuilder(
      builder: (context, set) => Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Toggle(value: on, onChanged: (v) => set(() => on = v)),
          MenuValue<int>(value: 18, options: {for (var i = 1; i <= 20; i++) i: '$i people'}, onPick: (v) => picked = v),
        ],
      ),
    )))));
    await tester.timedDrag(find.byType(Toggle), const Offset(45, 0), const Duration(milliseconds: 800));
    await tester.pumpAndSettle();
    expect(on, isTrue);
    await tester.timedDrag(find.byType(Toggle), const Offset(-45, 0), const Duration(milliseconds: 800));
    await tester.pumpAndSettle();
    expect(on, isFalse);
    await tester.tap(find.text('18 people'));
    await tester.pumpAndSettle();
    expect(find.text('18 people').last.hitTestable(), findsOneWidget);
    tester.view.physicalSize = const Size(844, 390);
    await tester.pumpAndSettle();
    expect(find.text('17 people'), findsNothing);
    expect(picked, 0);
    expect(tester.takeException(), isNull);
  });

  testWidgets("the summary card holds what is paid, what is close and the budget", (tester) async {
    tester.view.physicalSize = const Size(390, 844);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    SharedPreferences.setMockInitialValues({"introSeen": true, "findLogos": false, "askUse": false, "budget": 1000});
    final store = Store(await SharedPreferences.getInstance(), clock: () => DateTime(2027, 6, 15, 9));
    Subscription s(String name, double amount, int day) =>
        Subscription(id: name, name: name, icon: "other", amount: amount, first: DateTime(2027, 1, day), cycle: Cycle.monthly, checked: DateTime(2027, 6, 1));
    await store.save(s("Nayatel", 900, 12));
    await store.save(s("Zong", 400, 20));
    await tester.pumpWidget(SubieApp(store: store));
    await tester.pumpAndSettle();
    expect(find.bySemanticsLabel(RegExp(r"^Rs 900\s+paid$")), findsOneWidget);
    expect(find.bySemanticsLabel(RegExp(r"^Rs 400\s+next 7\s+days$")), findsOneWidget);
    expect(find.bySemanticsLabel(RegExp(r"^Rs 300\s+over budget$")), findsOneWidget);
    expect(find.text("Regular month"), findsNothing);
    // Another month has only the budget to say.
    await tester.tap(find.bySemanticsLabel("Next month"));
    await tester.pumpAndSettle();
    expect(find.bySemanticsLabel(RegExp(r"paid$")), findsNothing);
    expect(find.bySemanticsLabel(RegExp(r"^Rs 300\s+over budget$")), findsOneWidget);
  });

  test("a letter tile takes the first letter a name shows", () {
    expect(letterOf("  nayatel"), "N");
    expect(letterOf("\u200Bzong"), "Z");
    expect(letterOf("   "), "");
    expect(letterOf("\u200F\u00AD\u3164bill"), "B");
  });


  group("csv import", () {
    final today = DateTime(2027, 6, 15);
    Imported read(String text, {List<Subscription> have = const [], double bankTax = 0}) =>
        readCsv(text, today: today, icon: iconFor, have: have, bankTax: bankTax);

    test("takes back what the export wrote", () {
      final mine = [
        Subscription(id: "1", name: "=1+1", icon: "other", amount: 1100, first: DateTime(2027, 1, 31), note: "a, \"b\"\nc", list: "Work"),
        Subscription(id: "2", name: "ChatGPT", icon: "ai", amount: 21, currency: "USD", tax: 4, people: 2, cycle: Cycle.yearly, first: DateTime(2027, 3, 2)),
        Subscription(id: "3", name: "Gym", icon: "gym", amount: 4000, cycle: Cycle.custom, everyDays: 10, first: DateTime(2027, 5, 1)).setPaused(true, today),
      ];
      final got = read("\uFEFF${writeCsv(mine, const {"USD": 280}, today)}");
      expect(got.skipped, isEmpty);
      for (final (i, s) in got.items.indexed) {
        final m = mine[i];
        expect((s.name, s.amount, s.currency, s.cycle, s.people, s.tax, s.first, s.note, s.list, s.paused),
            (m.name, m.amount, m.currency, m.cycle, m.people, m.tax, m.first, m.note, m.list, m.paused));
      }
      expect(got.items[2].everyDays, 10);
      expect({for (final s in got.items) s.id}.length, 3);
    });

    test("reads a sheet typed by hand", () {
      final got = read("Name;Amount;Date\nNetflix;Rs 1.100,50;20/06/2027\nSpotify;\$9,99;3 Jul 2027\n", bankTax: 5);
      expect(got.items.map((s) => (s.amount, s.currency, s.tax, s.first)),
          [(1100.5, "PKR", 0.0, DateTime(2027, 6, 20)), (9.99, "USD", 5.0, DateTime(2027, 7, 3))]);
      expect(got.items.first.icon, "netflix");
      // A day above 12 in second place: the month is written first.
      expect(read("name,price,date\na,1,7/4/2027\nb,1,6/20/2027").items.first.first, DateTime(2027, 7, 4));
    });

    test("a billing day changed since the start follows the next payment", () {
      final s = read("name,price,next payment,started\na,1,2027-06-20,2027-01-05").items.single;
      expect(s.first, DateTime(2027, 6, 20));
    });

    test("a second file adds to the first and never writes over it", () async {
      SharedPreferences.setMockInitialValues({});
      final store = Store(await SharedPreferences.getInstance(), clock: () => today);
      for (final file in ["name,price\nNetflix,100\nSpotify,200", "name,price\nGym,300\nCloud,400"]) {
        await store.restore((items: read(file, have: store.items).items, settings: const {}), replace: false);
      }
      expect(store.items.map((s) => s.name), ["Netflix", "Spotify", "Gym", "Cloud"]);
    });

    test("never turns one price or currency into another", () {
      final got = read("name,price\na,.99\nb,\$.99\nc,1.100\nd,\"1,100/-\"\ne,CN¥5\nf,₹500\ng,AU\$ 5\nh,Rs. 40\ni,(5.00)\nj,−5\nk,XQZ 10\nl,XY\$5\nm,\uFFFD5");
      expect(got.items.map((s) => (s.name, s.amount, s.currency)), [
        ("a", 0.99, "PKR"), ("b", 0.99, "USD"), ("c", 1100.0, "PKR"), ("d", 1100.0, "PKR"),
        ("e", 5.0, "CNY"), ("f", 500.0, "INR"), ("g", 5.0, "AUD"), ("h", 40.0, "PKR"),
      ]);
      expect(got.skipped.length, 5);
    });

    test("cancelled and paused ones keep their days", () {
      final mine = [
        Subscription(id: "1", name: "old", icon: "other", amount: 100, first: DateTime(2025, 1, 5)).cancel(DateTime(2025, 3, 10)),
        Subscription(id: "2", name: "held", icon: "other", amount: 100, first: DateTime(2027, 1, 5)).setPaused(true, DateTime(2027, 4, 1)),
      ];
      final got = read(writeCsv(mine, const {}, today)).items;
      expect(got.first.spent(today), mine.first.spent(today));
      expect(got.last.spent(today), mine.last.spent(today));
      expect(read("name,price,status\na,1,cancelled\nb,1,expired").skipped.length, 2);
    });

    test("says what it did not read, and stops at an open quote", () {
      expect(read("name,price,colour\na,1,red").unread, ["colour"]);
      expect(read("name,price,period\na,1,Yearly").items.single.cycle, Cycle.yearly);
      expect(() => read("name,price,note\na,1,\"hi\nb,2,x"), throwsFormatException);
    });

    test("joins no numbers and drops no bank charges", () {
      final got = read("name,price,currency,bank charges\na,10 per 3 months,PKR\nb,5 for 2,PKR\nc,1e3,PKR\nd,PKR.500,PKR\ne,100,USD,4%\nf,100,USD,lots");
      expect(got.items.map((s) => (s.name, s.amount, s.tax)), [("d", 500.0, 0.0), ("e", 100.0, 4.0)]);
      expect(got.skipped.length, 4);
      final have = [Subscription(id: "x", name: "Netflix", icon: "netflix", amount: 1, first: today, list: "Family")];
      expect(read("name,price\nNetflix,100", have: have).items, isEmpty);
      expect(read("name,price,list\nNetflix,100,Work", have: have).items, hasLength(1));
    });

    test("a moved billing day and a pause before cancelling survive the trip", () {
      final moved = Subscription(id: "1", name: "moved", icon: "other", amount: 100, first: DateTime(2027, 5, 31),
          earlier: [(until: DateTime(2027, 5, 31), amount: 100.0, currency: "PKR", cycle: Cycle.monthly, everyDays: 30, people: 1, tax: 0.0, first: DateTime(2027, 1, 30), made: DateTime(2027, 5, 31))]);
      final held = Subscription(id: "2", name: "held", icon: "other", amount: 100, first: DateTime(2026, 1, 5))
          .setPaused(true, DateTime(2026, 6, 10))
          .cancel(DateTime(2027, 6, 1));
      final got = read(writeCsv([moved, held], const {}, today)).items;
      expect(got.first.first, DateTime(2027, 5, 31));
      expect(got.first.chargesBetween(DateTime(2027, 7, 1), DateTime(2027, 7, 31)), [DateTime(2027, 7, 31)]);
      expect(got.last.spent(today), held.spent(today));
    });

    test("leaves out what it cannot read, and says why", () {
      final have = [Subscription(id: "x", name: "Netflix", icon: "netflix", amount: 1, first: today)];
      final got = read("name,price,billed,date,currency\nnetflix,5\n,5\nb,free\nc,5,fortnightly\nd,5,,31/02/2027\ne,5,,,XYZ\nf,-5\ng,5\ng,5", have: have);
      expect(got.items.map((s) => s.name), ["g"]);
      expect(got.skipped.length, 8);
      expect(() => read(""), throwsFormatException);
      expect(() => read("a,b\n1,2"), throwsFormatException);
      expect(() => read("name,price\n"), throwsFormatException);
    });
  });


  testWidgets('Donate in Settings opens the Patreon page', (tester) async {
    tester.view.physicalSize = const Size(360, 3600);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    String? opened;
    tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(const MethodChannel('subie/files'), (call) async {
      if (call.method == 'link') opened = (call.arguments as Map)['url'] as String;
      return null;
    });
    SharedPreferences.setMockInitialValues({'introSeen': true});
    final store = Store(await SharedPreferences.getInstance(), clock: () => DateTime(2027, 1, 1));
    await tester.pumpWidget(SubieApp(store: store));
    await tester.pumpAndSettle();
    await tester.tap(find.bySemanticsLabel('Settings'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Donate'));
    await tester.pumpAndSettle();
    expect(opened, 'https://www.patreon.com/cw/TheRyko');
    expect(tester.takeException(), isNull);
  });

  test('the main currency carries the budget and the rates over, and a backup keeps it', () async {
    addTearDown(() => home = 'PKR');
    SharedPreferences.setMockInitialValues({'introSeen': true, 'budget': 2800, 'rates': '{"USD":280,"EUR":308}'});
    final store = Store(await SharedPreferences.getInstance(), clock: () => DateTime(2027, 1, 1));
    await store.save(sub('a', DateTime(2027, 1, 12), amount: 1400));
    expect(await store.setHome('USD'), isNull);
    expect(home, 'USD');
    expect(store.budget, 10);
    expect(store.rates['PKR'], closeTo(1 / 280, 1e-9));
    expect(store.rates['EUR'], closeTo(1.1, 1e-9));
    expect(store.rates.containsKey('USD'), isFalse);
    expect(store.items.single.currency, 'PKR');
    expect(store.monthTotal(DateTime(2027, 1)), 5);
    expect(homeMoney(9.994), '\$9.99');
    expect(rateText(1 / 280), '\$0.003571');
    expect(writeCsv(store.items, store.rates, store.today), contains('Your share in USD'));

    final kept = writeBackup(store.backup());
    await store.setHome('PKR');
    expect(store.budget, 2800);
    await store.restore(readBackup(kept), replace: true);
    expect(home, 'USD');
    expect(store.budget, 10);
    expect(Store(await SharedPreferences.getInstance()).budget, 10);
    expect(home, 'USD');
  });

  test('fetched rates are kept in rupees, whatever is being counted in', () {
    addTearDown(() => home = 'PKR');
    home = 'JPY';
    final got = parseRates('{"usd":{"pkr":280,"eur":0.8,"usd":1,"jpy":140}}');
    expect(got['USD'], 280);
    expect(got['JPY'], 2);
    expect(got.containsKey('PKR'), isFalse);
  });

  testWidgets('any currency can be searched for and made the main one', (tester) async {
    tester.view.physicalSize = const Size(360, 3600);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    addTearDown(() => home = 'PKR');
    SharedPreferences.setMockInitialValues({'introSeen': true, 'ownRates': '{"CHF":320}'});
    final store = Store(await SharedPreferences.getInstance(), clock: () => DateTime(2027, 1, 1));
    await tester.pumpWidget(SubieApp(store: store));
    await tester.pumpAndSettle();
    await tester.tap(find.bySemanticsLabel('Settings'));
    await tester.pumpAndSettle();
    await tester.tap(find.bySemanticsLabel('Main currency, PKR'));
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(TextField), 'swiss');
    await tester.pumpAndSettle();
    await tester.tap(find.text('CHF  Swiss franc'));
    await tester.pumpAndSettle();
    expect(store.items, isEmpty);
    expect(home, 'CHF');
    expect(find.text('Now counting in CHF.'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  test('switching there and back changes no budget and no typed rate', () async {
    addTearDown(() => home = 'PKR');
    SharedPreferences.setMockInitialValues({'introSeen': true, 'budget': 50000, 'ownRates': '{"USD":300}', 'rates': '{"USD":277,"IRR":0.000137,"KWD":900}'});
    final store = Store(await SharedPreferences.getInstance(), clock: () => DateTime(2027, 1, 1));
    for (final code in ['IRR', 'KWD', 'USD', 'PKR']) {
      expect(await store.setHome(code), isNull);
    }
    expect(store.budget, 50000);
    expect(store.ownRates, {'USD': 300.0});

    await store.setHome('IRR');
    expect(store.budget, greaterThan(100000000));
    await store.setHome('USD');
    await store.setOwnRate('EUR', 1.2);
    await store.setOwnRate('KWD', 3.25);
    expect(store.ownRates['KWD'], closeTo(3.25, 1e-9));
    await store.setBudget(19.99);
    expect(store.budget, 19.99);
    await store.setHome('PKR');
    expect(store.ownRates['USD'], closeTo(300, 1e-9));
    expect(store.budget, 5997);
    expect(rateText(0.0000004921), 'Rs 0.0000004921');
  });

  test('restoring another currency offline keeps the rates, and undo puts all back', () async {
    addTearDown(() => home = 'PKR');
    SharedPreferences.setMockInitialValues({'introSeen': true, 'budget': 4000, 'rates': '{"USD":280}'});
    final store = Store(await SharedPreferences.getInstance(), clock: () => DateTime(2027, 1, 1));
    await store.save(sub('a', DateTime(2027, 1, 12), amount: 500));
    final before = store.backup();
    await store.restore((items: before.items, settings: {...before.settings, 'currency': 'USD', 'budget': 20, 'budgetIn': 'USD'}), replace: true);
    expect(store.budget, 20);
    expect(store.monthTotal(DateTime(2027, 1)), 1.79);
    await store.restore(before, replace: true);
    expect(home, 'PKR');
    expect(store.budget, 4000);
    expect(store.rates['USD'], 280);
  });

  test('csv import gives a shared sign to the currency being counted in', () {
    addTearDown(() => home = 'PKR');
    String currencyOf(String price) => readCsv('name,price\na,$price', today: DateTime(2027, 1, 1), icon: (_) => 'other', have: const []).items.single.currency;
    for (final (code, price, means) in [('INR', 'Rs 499', 'INR'), ('CAD', r'$9', 'CAD'), ('CNY', '¥25', 'CNY'), ('USD', '₩9900', 'KRW'), ('PKR', r'$9', 'USD')]) {
      home = code;
      expect(currencyOf(price), means, reason: '$price counting in $code');
    }
  });

  test('a typed rate speaks for its own pair only, and works with nothing fetched', () async {
    addTearDown(() => home = 'PKR');
    SharedPreferences.setMockInitialValues({'introSeen': true, 'currency': 'USD', 'rates': '{"USD":280,"EUR":308}'});
    var store = Store(await SharedPreferences.getInstance(), clock: () => DateTime(2027, 1, 1));
    await store.setOwnRate('PKR', 1 / 300);
    expect(store.rates['EUR'], closeTo(1.1, 1e-9));
    await store.setHome('EUR');
    expect(store.ownRates, isEmpty);
    await store.setOwnRate('USD', 0.5);
    await store.setOwnRate('USD', null);
    expect(store.rates['USD'], closeTo(280 / 308, 1e-9));
    await store.setHome('USD');
    expect(store.ownRates.keys, ['PKR']);
    await store.setOwnRate('PKR', null);
    expect(store.rates['PKR'], closeTo(1 / 280, 1e-9));

    SharedPreferences.setMockInitialValues({'introSeen': true, 'currency': 'USD'});
    store = Store(await SharedPreferences.getInstance(), clock: () => DateTime(2027, 1, 1));
    await store.setOwnRate('EUR', 1.2);
    expect(store.rates, {'EUR': 1.2});
  });

  testWidgets('a screenshot of a payment fills the form', (tester) async {
    tester.view.physicalSize = const Size(360, 2400);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    const channel = MethodChannel('subie/files');
    List<Map<String, Object>>? picture;
    tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(channel, (call) async => call.method == 'scan' ? picture : null);
    addTearDown(() => tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(channel, null));
    Map<String, Object> line(String text, int left, int top, int height) => {'text': text, 'left': left, 'top': top, 'right': left + 200, 'bottom': top + height};
    SharedPreferences.setMockInitialValues({'introSeen': true, 'findLogos': false, 'ownRates': '{"USD":280}'});
    final store = Store(await SharedPreferences.getInstance(), clock: () => DateTime(2027, 1, 7));
    await tester.pumpWidget(SubieApp(store: store));
    await tester.pumpAndSettle();
    await tester.tap(find.bySemanticsLabel(RegExp('^Add subscription')).first);
    await tester.pumpAndSettle();

    // The picker closed, then a picture with no price on it.
    await tester.tap(find.bySemanticsLabel('Fill from a screenshot'));
    await tester.pumpAndSettle();
    picture = [line('Holiday', 0, 0, 24)];
    await tester.tap(find.bySemanticsLabel('Fill from a screenshot'));
    await tester.pumpAndSettle();
    expect(find.text("Couldn't find a price in that picture."), findsOneWidget);

    picture = [
      line('Netflix.com', 0, 0, 32), line('Rs. 3,078.00', 0, 80, 72), line('31 Dec 2026', 0, 200, 24),
      line('Transaction Amount', 0, 300, 24), line('USD 10.00', 400, 300, 24),
      line('Transaction Amount (PKR)', 0, 360, 24), line('Rs. 2,760.00', 400, 362, 24),
      line('Visa **** 1111', 0, 420, 24),
    ];
    await tester.tap(find.bySemanticsLabel('Fill from a screenshot'));
    await tester.pumpAndSettle();
    final first = picture;
    // Another picture with less on it leaves nothing of the first behind.
    picture = [line('Jazz Internet', 0, 0, 32), line('PKR 1,500', 0, 80, 72)];
    await tester.tap(find.bySemanticsLabel('Fill from a screenshot'));
    await tester.pumpAndSettle();
    expect(find.text('Visa ••1111'), findsNothing);
    picture = first;
    await tester.tap(find.bySemanticsLabel('Fill from a screenshot'));
    await tester.pumpAndSettle();
    expect(find.textContaining('Filled in. Check the price, how often it repeats'), findsOneWidget);
    expect(tester.takeException(), isNull);
    await tester.tap(find.bySemanticsLabel(RegExp('^(Save|Add)')).last);
    await tester.pumpAndSettle();
    final s = store.items.single;
    expect((s.name, s.amount, s.currency, s.tax, s.first, s.note), ('Netflix', 10.0, 'USD', 11.52, DateTime(2026, 12, 31), 'Visa ••1111'));
  });

  test('setting a rate in one currency keeps the one typed in another', () async {
    addTearDown(() => home = 'PKR');
    SharedPreferences.setMockInitialValues({'introSeen': true, 'ownRates': '{"USD":300}', 'rates': '{"USD":277,"EUR":300}'});
    final store = Store(await SharedPreferences.getInstance(), clock: () => DateTime(2027, 1, 1));
    await store.setHome('EUR');
    await store.setOwnRate('USD', 0.95);
    await store.setOwnRate('USD', null);
    await store.setHome('PKR');
    expect(store.rates['USD'], 300);
  });

  testWidgets("a receipt for one you have records the payment and offers the new price", (tester) async {
    tester.view.physicalSize = const Size(360, 2400);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    const channel = MethodChannel("subie/files");
    Map<String, Object> line(String text, int left, int top, int height) => {"text": text, "left": left, "top": top, "right": left + 200, "bottom": top + height};
    final picture = [
      line("Netflix.com", 0, 0, 32), line("Rs. 3,078.00", 0, 80, 72), line("05 Jan 2027", 0, 200, 24),
      line("Transaction Amount", 0, 300, 24), line("USD 10.00", 400, 300, 24),
      line("Total Amount", 0, 360, 24), line("Rs. 3,078.00", 400, 360, 24),
    ];
    final asked = <String>[];
    tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(channel, (call) async {
      asked.add(call.method);
      return call.method == "scan" || call.method == "shared" ? picture : null;
    });
    addTearDown(() => tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(channel, null));
    SharedPreferences.setMockInitialValues({"introSeen": true, "findLogos": false, "ownRates": '{"USD":280}'});
    final store = Store(await SharedPreferences.getInstance(), clock: () => DateTime(2027, 1, 7));
    await store.save(sub("n", DateTime(2026, 10, 5), name: "Netflix", amount: 8, currency: "USD"));
    await tester.pumpWidget(SubieApp(store: store));
    await tester.pumpAndSettle();
    store.shortcut.value = "share";
    await tester.pumpAndSettle();
    expect(asked, contains("shared"));
    expect(find.text("You already have Netflix"), findsOneWidget);
    await tester.tap(find.text("Record payment"));
    await tester.pumpAndSettle();
    expect(find.textContaining("went up by \$2"), findsOneWidget);
    await tester.tap(find.text("Update price"));
    await tester.pumpAndSettle();
    final s = store.items.single;
    expect(s.amount, 10);
    expect(s.priceOn(DateTime(2027, 1, 5)), (amount: 3078.0, currency: "PKR"));
    expect(s.priceOn(DateTime(2026, 12, 5)).amount, 8);
    expect(find.text("New subscription"), findsNothing);
    expect(tester.takeException(), isNull);
  });

  testWidgets("the recap card adds up the year so far", (tester) async {
    SharedPreferences.setMockInitialValues({"introSeen": true});
    final store = Store(await SharedPreferences.getInstance(), clock: () => DateTime(2027, 3, 10));
    await store.save(sub("a", DateTime(2027, 1, 5), name: "Netflix", amount: 1000));
    await tester.pumpWidget(MaterialApp(home: Material(child: Center(child: RecapCard(store: store, year: 2027)))));
    expect(find.text("2027 so far"), findsOneWidget);
    expect(find.text("Rs 3,000"), findsWidgets);
    expect(find.text("Rs 1,000"), findsOneWidget);
  });

  testWidgets("large text cuts nothing off a subscription or its sheets", (tester) async {
    tester.view.physicalSize = const Size(360, 740);
    tester.view.devicePixelRatio = 1;
    tester.platformDispatcher.textScaleFactorTestValue = 2;
    addTearDown(tester.view.reset);
    addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
    SharedPreferences.setMockInitialValues({"introSeen": true, "findLogos": false});
    final store = Store(await SharedPreferences.getInstance(), clock: () => DateTime(2027, 1, 7));
    await store.save(sub("a", DateTime(2026, 10, 12), name: "YouTube Premium Family", amount: 123456));
    await tester.pumpWidget(SubieApp(store: store));
    await tester.pumpAndSettle();
    store.opening.value = "a";
    await tester.pumpAndSettle();
    expect(find.text("Edit"), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets("the home screen fits a narrow phone", (tester) async {
    tester.view.physicalSize = const Size(240, 640);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    SharedPreferences.setMockInitialValues({"introSeen": true, "findLogos": false});
    final store = Store(await SharedPreferences.getInstance(), clock: () => DateTime(2027, 1, 7));
    await store.save(sub("a", DateTime(2026, 10, 12), name: "YouTube Premium Family", amount: 123456));
    final found = <String>[];
    final was = FlutterError.onError;
    FlutterError.onError = (d) => found.add(d.toString());
    await tester.pumpWidget(SubieApp(store: store));
    await tester.pumpAndSettle();
    FlutterError.onError = was;
    if (found.isNotEmpty) debugPrint(found.join("\n"));
    expect(found, isEmpty);
  });

  test("a receipt is matched, dated and priced with care", () {
    Receipt got(String name, {double amount = 8}) => (name: name, amount: amount, currency: "USD", charged: amount, chargedIn: "USD", date: null, tax: null, estimated: false, card: null);
    Subscription named(String name) => sub(name, DateTime(2026, 10, 5), currency: "USD", amount: 8);
    expect(paidBy(got("Apple"), [named("Apple Music")]), isNull);
    expect(paidBy(got("Canvas Shoes"), [named("Canva")]), isNull);
    expect(paidBy(got("Netflix"), [named("Netflix Premium")])?.name, "Netflix Premium");

    final netflix = named("Netflix");
    expect(chargeFor(netflix, DateTime(2027, 1, 25)), DateTime(2027, 1, 5));
    expect(chargeFor(netflix, DateTime(2026, 12, 21)), DateTime(2026, 12, 5));
    expect(chargeFor(netflix, DateTime(2027, 1, 3)), DateTime(2027, 1, 5));

    final dearer = netflix.priced(10, DateTime(2027, 1, 5), today: DateTime(2027, 1, 7));
    expect(newPrice(dearer, got("Netflix"), DateTime(2026, 12, 5)), isNull);
    expect(newPrice(dearer, got("Netflix", amount: 12), DateTime(2027, 1, 5)), 12);

    final paid = netflix.pay(DateTime(2027, 1, 5), (amount: 3078, currency: "PKR"));
    expect(paid.currenciesUsed, contains("PKR"));
    final taxed = Subscription.fromJson({...paid.toJson(), "tax": 4.0}).repriced(paid);
    expect(taxed.priceOn(DateTime(2027, 1, 5)), (amount: 3078.0, currency: "PKR"));
  });
}
