import 'dart:convert';
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:subie/data/backup.dart';
import 'package:subie/data/logos.dart';
import 'package:subie/data/reminders.dart';
import 'package:subie/data/store.dart';
import 'package:subie/data/subscription.dart';
import 'package:subie/main.dart';
import 'package:subie/ui/form_screen.dart';
import 'package:subie/ui/own_icon.dart';
import 'package:subie/ui/swipe.dart';
import 'package:subie/ui/theme.dart';

Subscription sub(String id, {double amount = 100, String icon = 'netflix', String? logo, DateTime? first, String name = 'Netflix'}) =>
    Subscription(id: id, name: name, icon: icon, logo: logo, amount: amount, first: first ?? DateTime(2027, 1, 20));

Future<Store> open([Map<String, Object> saved = const {}]) async {
  SharedPreferences.setMockInitialValues({'introSeen': true, ...saved});
  return Store(await SharedPreferences.getInstance(), clock: () => DateTime(2027, 1, 7));
}

Future<void> close(WidgetTester t) async {
  await t.pumpWidget(const SizedBox());
  await t.pump(const Duration(seconds: 10));
}

void main() {
  setUp(() => findLogo = (_) async => null);
  tearDown(() {
    monthFirst = false;
    wholeMoney = false;
  });

  test('dates and amounts are written as chosen, reminders too, and rates stay exact', () async {
    final store = await open();
    var reworded = 0;
    store.onChanged = (_) async => reworded++;
    await store.save(Subscription(id: 'n', name: 'Netflix', icon: 'netflix', amount: 9.6, first: DateTime(2027, 1, 20), reminders: [3]));
    reworded = 0;
    expect([shortDate(DateTime(2027, 1, 8)), money(9.6)], ['8 Jan', 'Rs 9.60']);
    await store.setLook('dates', 'monthFirst');
    await store.setLook('amounts', 'whole');
    expect(reworded, 2);
    expect([shortDate(DateTime(2027, 1, 8)), money(9.6), money(-0.4), money(9.6, null, true), rateText(2.25)], ['Jan 8', 'Rs 10', 'Rs 0', 'Rs 9.60', 'Rs 2.25']);
    final planned = planReminders(store.items, store.now).first;
    expect('${planned.title} ${planned.body}', allOf(contains('Jan 20'), contains('Rs 10'), isNot(contains('9.6'))));
    expect(store.items.single.amount, 9.6, reason: 'display only');
    // As a notification button's own run does: only a Store, no app.
    monthFirst = wholeMoney = false;
    Store(await SharedPreferences.getInstance());
    expect([monthFirst, wholeMoney], [true, true]);
  });

  test('the new settings go into a backup, and junk does not come out of one', () async {
    final store = await open();
    await store.save(sub('n'));
    await store.setLook('dates', 'monthFirst');
    await store.setSwipe('edit', false);
    await store.setSwipe('pause', false);
    await store.showFigure('paid', false);
    await store.setTint(Group.list, 'Work', 'sky');
    await store.setTint(Group.category, 'Work', 'pink');
    final text = writeBackup(store.backup());

    final other = await open();
    await other.restore(readBackup(text), replace: true);
    expect(other.look('dates'), 'monthFirst');
    expect(monthFirst, isTrue);
    expect(other.swipe, ['paid', 'delete']);
    expect(other.figuresHidden, {'paid'});
    expect(other.tints(Group.list), {'Work': 'sky'});
    expect(other.tints(Group.category), {'Work': 'pink'});

    final junk = jsonDecode(text) as Map;
    junk['settings'] = <String, Object?>{
      ...(junk['settings'] as Map).cast<String, Object?>(),
      'swipe': ['fly', 'paid', 'pause', 'delete', 'edit'],
      'figuresHidden': ['moon', 'week'],
      'listTints': {'Work': 'puce', 'Home': 'red'},
      'categoryTints': 'none',
      'amounts': 'half',
    };
    await other.restore(readBackup(jsonEncode(junk)), replace: true);
    // Too many to be a choice, so back to none made.
    expect(other.swipeChosen, isFalse);
    expect(other.figuresHidden, {'week'});
    expect(other.tints(Group.list), {'Home': 'red'});
    expect(other.tints(Group.category), {'Work': 'pink'});
    expect(other.look('amounts'), 'decimals');
  });

  test('a swipe keeps at least one action and at most three', () async {
    final store = await open();
    expect(store.swipeChosen, isFalse);
    expect(await store.setSwipe('edit', true), isFalse);
    expect(await store.setSwipe('pause', false), isTrue);
    expect(await store.setSwipe('paid', false), isTrue);
    expect(await store.setSwipe('delete', false), isFalse);
    expect(store.swipe, ['delete']);
  });

  test('a colour follows a rename and goes with a delete', () async {
    final store = await open();
    await store.setTint(Group.list, 'Work', 'red');
    await store.setTint(Group.category, 'Work', 'green');
    await store.renameGroup(Group.list, 'Work', 'Office');
    expect(store.tints(Group.list), {'Office': 'red'});
    expect(store.tints(Group.category), {'Work': 'green'});
    await store.removeGroup(Group.list, 'Office');
    expect(store.tints(Group.list), isEmpty);
  });

  testWidgets('tapping the total turns it to the year, a day and back, and is remembered', (t) async {
    final store = await open();
    // Monthly from 20 January: twelve charges of 365 in 2027.
    await store.save(sub('n', amount: 365));
    await t.pumpWidget(SubieApp(store: store));
    await t.pumpAndSettle();
    expect(find.text('left to pay'), findsOneWidget);

    await t.tap(find.bySemanticsLabel(RegExp('tap to show the year')));
    await t.pumpAndSettle();
    expect(find.text('in all of 2027'), findsOneWidget);
    expect(find.bySemanticsLabel(RegExp('Rs 4,380')), findsWidgets);
    expect(store.look('totalView'), 'year');

    await t.tap(find.bySemanticsLabel(RegExp('tap to show a day')));
    await t.pumpAndSettle();
    expect(find.text('a day, on average in 2027'), findsOneWidget);
    expect(find.bySemanticsLabel(RegExp(r'Rs 12\b')), findsWidgets);

    await t.tap(find.bySemanticsLabel(RegExp('tap to show the month')));
    await t.pumpAndSettle();
    expect(find.text('left to pay'), findsOneWidget);
    await close(t);
  });

  testWidgets('a hidden figure leaves the card, and the week is not said again elsewhere', (t) async {
    final store = await open();
    await store.save(sub('n', first: DateTime(2027, 1, 9)));
    await store.setBudget(500);
    await t.pumpWidget(SubieApp(store: store));
    await t.pumpAndSettle();
    expect(find.textContaining('under budget', findRichText: true), findsOneWidget);
    await store.showFigure('budget', false);
    await store.showFigure('week', false);
    await t.pumpAndSettle();
    expect(find.textContaining('under budget', findRichText: true), findsNothing);
    expect(find.textContaining('paid', findRichText: true), findsWidgets);
    expect(find.textContaining('next 7', findRichText: true), findsNothing);
    await store.showFigure('paid', false);
    await t.pumpAndSettle();
    expect(find.textContaining('in 7', findRichText: true), findsNothing);
    await close(t);
  });

  testWidgets('a swipe offers what was chosen, and a row with nothing to offer does not swipe', (t) async {
    final store = await open();
    await store.save(sub('n', first: DateTime(2027, 1, 9)));
    await store.setSwipe('pause', false);
    await store.setSwipe('edit', true);
    // Tall enough that the row is built.
    t.view.physicalSize = const Size(800, 2400);
    t.view.devicePixelRatio = 1;
    addTearDown(t.view.reset);
    await t.pumpWidget(SubieApp(store: store));
    await t.pumpAndSettle();
    expect([for (final a in t.widget<SwipeRow>(find.byType(SwipeRow)).actions) a.label], ['Paid', 'Edit', 'Delete']);
    await store.setSwipe('edit', false);
    await store.setSwipe('delete', false);
    await store.save(store.items.single.setPaused(true, store.today));
    await t.pumpAndSettle();
    expect(find.byType(SwipeRow), findsNothing);
    expect(t.takeException(), isNull);
    await close(t);
  });

  testWidgets('an icon chosen by hand survives a rename, and can be given up', (t) async {
    final looked = <String>[];
    findLogo = (name) async {
      looked.add(name);
      return null;
    };
    final store = await open();
    late String chosen;
    await t.runAsync(() async => chosen = await drawnIcon('🎬'));
    expect(logoWidth(chosen), 192);
    await store.save(sub('n', name: 'Cinema', icon: ownIcon, logo: chosen));
    await t.pumpWidget(SubieApp(store: store));
    await t.pumpAndSettle();
    openForm(t.element(find.byType(Scaffold).first), store, copy: store.items.single);
    await t.pumpAndSettle();
    await t.enterText(find.byType(TextField).first, 'Pictures');
    await t.pump(const Duration(seconds: 1));
    expect(find.bySemanticsLabel('Back to automatic icon'), findsOneWidget);
    expect(looked, isEmpty);

    await t.tap(find.bySemanticsLabel('Back to automatic icon'));
    await t.pumpAndSettle();
    expect(find.bySemanticsLabel('Back to automatic icon'), findsNothing);
    expect(looked, ['Pictures']);
    expect(t.takeException(), isNull);
    await close(t);
  });

  test('a logo chosen by hand is never sharpened over', () async {
    final store = await open();
    var asked = 0;
    findLogo = (_) async {
      asked++;
      return null;
    };
    // A 1 by 1 PNG, far narrower than what gets fetched again.
    await store.save(sub('n', icon: ownIcon, logo: 'iVBORw0KGgoAAAANSUhEUgAAAAEAAAABCAYAAAAfFcSJAAAADUlEQVR42mNk+M9QDwADhgGAWjR9awAAAABJRU5ErkJggg=='));
    await store.sharpenLogos();
    expect(asked, 0);
  });

  testWidgets('a colour picked in Settings is kept, and Insights draws it', (t) async {
    final store = await open();
    await store.save(sub('n'));
    t.view.physicalSize = const Size(800, 4000);
    t.view.devicePixelRatio = 1;
    addTearDown(t.view.reset);
    await t.pumpWidget(SubieApp(store: store));
    await t.pumpAndSettle();
    await t.tap(find.bySemanticsLabel('Settings'));
    await t.pumpAndSettle();
    await t.tap(find.bySemanticsLabel('Edit category Entertainment'));
    await t.pumpAndSettle();
    await t.tap(find.bySemanticsLabel('Colour Pink'));
    await t.tap(find.bySemanticsLabel('Save'));
    await t.pumpAndSettle();
    expect(store.tints(Group.category), {'Entertainment': 'pink'});
    Navigator.of(t.element(find.bySemanticsLabel('Edit category Entertainment'))).pop();
    await t.pumpAndSettle();
    await t.tap(find.bySemanticsLabel('Insights'));
    await t.pumpAndSettle();
    expect(find.text('Insights'), findsOneWidget);
    expect(t.takeException(), isNull);
    await close(t);
  });

  testWidgets('a swipe opens the form to edit or to copy', (t) async {
    final store = await open();
    await store.save(sub('n'));
    await store.setSwipe('paid', false);
    await store.setSwipe('pause', false);
    await store.setSwipe('edit', true);
    await store.setSwipe('duplicate', true);
    t.view.physicalSize = const Size(800, 2400);
    t.view.devicePixelRatio = 1;
    addTearDown(t.view.reset);
    await t.pumpWidget(SubieApp(store: store));
    await t.pumpAndSettle();
    for (final (label, title) in [('Edit', 'Edit subscription'), ('Duplicate', 'New subscription')]) {
      final row = t.widget<SwipeRow>(find.byType(SwipeRow));
      row.actions.firstWhere((a) => a.label == label).onTap();
      await t.pumpAndSettle();
      expect(find.byType(FormScreen), findsOneWidget);
      expect(find.text(title), findsOneWidget);
      Navigator.of(t.element(find.byType(FormScreen))).pop();
      await t.pumpAndSettle();
    }
    await close(t);
  });

  testWidgets('an icon chosen by hand is still there after a rename is saved', (t) async {
    findLogo = (_) async => 'iVBORw0KGgo=';
    final store = await open();
    late String chosen;
    await t.runAsync(() async => chosen = await drawnIcon('🎬'));
    await store.save(sub('n', name: 'Cinema', icon: ownIcon, logo: chosen));
    await t.pumpWidget(SubieApp(store: store));
    await t.pumpAndSettle();
    Navigator.of(t.element(find.byType(Scaffold).first)).push(MaterialPageRoute<void>(builder: (_) => FormScreen(store: store, existing: store.items.single)));
    await t.pumpAndSettle();
    await t.enterText(find.byType(TextField).first, 'Pictures');
    await t.pumpAndSettle(const Duration(seconds: 1));
    await t.tap(find.bySemanticsLabel(RegExp('^Save')));
    await t.pumpAndSettle();
    expect(store.items.single.name, 'Pictures');
    expect(store.items.single.icon, ownIcon);
    expect(store.items.single.logo, chosen);
    await close(t);
  });

  testWidgets('a photo is cut square and small', (t) async {
    await t.runAsync(() async {
      final recorder = ui.PictureRecorder();
      Canvas(recorder).drawRect(const Rect.fromLTWH(0, 0, 900, 600), Paint()..color = accent);
      final image = await recorder.endRecording().toImage(900, 600);
      final bytes = (await image.toByteData(format: ui.ImageByteFormat.png))!.buffer.asUint8List();
      final out = await shrunkPhoto(Uint8List.fromList(bytes));
      expect(logoWidth(out), 192);
      expect(out.length, lessThanOrEqualTo(maxIconText));
    });
  });
}
