import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:subie/data/logos.dart';
import 'package:subie/data/store.dart';
import 'package:subie/data/subscription.dart';
import 'package:subie/ui/extras.dart';
import 'package:subie/ui/form_screen.dart';
import 'package:subie/ui/month_screen.dart';
import 'package:subie/ui/parts.dart';
import 'package:subie/ui/recap.dart';
import 'package:subie/ui/sheets.dart';
import 'package:subie/ui/qol.dart';
import 'package:subie/ui/swipe.dart';
import 'package:subie/ui/theme.dart';
import 'package:subie/ui/toast.dart';

final now = DateTime(2027, 1, 12);

Subscription sub(
  String id,
  DateTime first, {
  String? name,
  double amount = 100,
  String currency = 'PKR',
  Cycle cycle = Cycle.monthly,
  String note = '',
}) => Subscription(id: id, name: name ?? id, icon: 'netflix', amount: amount, currency: currency, first: first, cycle: cycle, note: note);

Future<Store> storeWith(List<Subscription> subs) async {
  SharedPreferences.setMockInitialValues({'introSeen': true});
  final store = Store(await SharedPreferences.getInstance(), clock: () => now);
  for (final s in subs) {
    await store.save(s);
  }
  return store;
}

void screen(WidgetTester tester, Size size, [double text = 1]) {
  tester.view.physicalSize = size;
  tester.view.devicePixelRatio = 1;
  tester.platformDispatcher.textScaleFactorTestValue = text;
  addTearDown(tester.view.reset);
  addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
}

Widget app(Widget home) => MaterialApp(
  builder: (_, child) => ToastHost(child: child!),
  home: home,
);

/// Opens the edit form over an empty page, so Save has somewhere to return to.
Future<void> edit(WidgetTester tester, Store store, Subscription s) async {
  final key = GlobalKey<NavigatorState>();
  await tester.pumpWidget(MaterialApp(navigatorKey: key, home: const Scaffold()));
  key.currentState!.push(MaterialPageRoute<void>(builder: (_) => FormScreen(store: store, existing: s)));
  await tester.pumpAndSettle();
}

/// The description box, the first of the two written ones.
Future<void> describe(WidgetTester tester, String text) async {
  final box = find.widgetWithText(TextField, 'Description');
  await tester.scrollUntilVisible(box, 200, scrollable: find.byType(Scrollable).first);
  await tester.enterText(box, text);
}

Future<void> quiet(WidgetTester tester) async {
  clearUndo();
  await tester.pumpWidget(const SizedBox());
  await tester.pump(const Duration(seconds: 30));
}

void main() {
  setUpAll(() async {
    TestWidgetsFlutterBinding.ensureInitialized();
    await (FontLoader('Rubik')..addFont(rootBundle.load('assets/fonts/Rubik.ttf'))).load();
  });
  setUp(() => findLogo = (_) async => null);
  tearDown(() {
    home = 'PKR';
    clearUndo();
  });

  testWidgets('saving an open form keeps a price recorded meanwhile', (tester) async {
    screen(tester, const Size(400, 900));
    final opened = sub('n', DateTime(2026, 11, 20), name: 'Netflix', amount: 999);
    final store = await storeWith([opened]);
    await edit(tester, store, store.items.single);

    final day = DateTime(2026, 12, 20);
    await store.save(store.items.single.priced(1299, day, today: now).pay(day, (amount: 1299, currency: 'PKR')));
    await describe(tester, 'Family plan');
    await tester.tap(find.text('Save'));
    await tester.pumpAndSettle();

    expect(find.textContaining('change?'), findsNothing);
    final saved = store.items.single;
    expect(saved.amount, 1299);
    expect(saved.note, 'Family plan');
    expect(saved.payments.single.amount, 1299);
    expect(saved.priceOn(day).amount, 1299);
    await quiet(tester);
  });

  testWidgets('three decimals survive a save', (tester) async {
    screen(tester, const Size(400, 900));
    final store = await storeWith([sub('k', DateTime(2027, 2, 1), amount: 1.234, currency: 'KWD')]);
    await edit(tester, store, store.items.single);
    expect(find.text('1.234'), findsOneWidget);
    // And can be typed over, to the third place.
    await tester.enterText(find.widgetWithText(TextField, '1.234'), '2.345');
    expect(find.text('2.345'), findsOneWidget);
    await tester.enterText(find.widgetWithText(TextField, '2.345'), '1.234');
    await describe(tester, 'x');
    await tester.tap(find.text('Save'));
    await tester.pumpAndSettle();
    expect(store.items.single.amount, 1.234);
    expect(Store(await SharedPreferences.getInstance()).items.single.amount, 1.234);
    await quiet(tester);
  });

  testWidgets('places the field does not print are not a change of price', (tester) async {
    screen(tester, const Size(400, 900));
    final store = await storeWith([sub('u', DateTime(2026, 10, 1), amount: 12.987, currency: 'USD')]);
    await edit(tester, store, store.items.single);
    await describe(tester, 'x');
    await tester.tap(find.text('Save'));
    await tester.pumpAndSettle();
    expect(find.textContaining('change?'), findsNothing);
    expect(store.items.single.amount, 12.987);
    expect(store.items.single.note, 'x');
    await quiet(tester);
  });

  testWidgets('the week bar leaves out one stopped today', (tester) async {
    screen(tester, const Size(400, 900));
    for (final stopped in [sub('p', now).setPaused(true, now), sub('c', now).cancel(now)]) {
      final store = await storeWith([stopped, sub('later', DateTime(2027, 1, 28))]);
      await tester.pumpWidget(app(MonthScreen(key: UniqueKey(), store: store)));
      await tester.pumpAndSettle();
      final card = tester.widget<SummaryCard>(find.byType(SummaryCard));
      expect(card.weeks, isNot(contains(warm)));
      await quiet(tester);
    }
  });

  testWidgets('the first payment date goes under its label on a narrow screen', (tester) async {
    screen(tester, const Size(280, 700), 2);
    final store = await storeWith([sub('a', DateTime(2027, 2, 1))]);
    await edit(tester, store, store.items.single);
    await tester.scrollUntilVisible(find.text('First payment'), 200, scrollable: find.byType(Scrollable).first);
    final date = find.text('1 Feb 2027');
    expect(tester.getTopLeft(date).dy, greaterThanOrEqualTo(tester.getBottomLeft(find.text('First payment')).dy));
    // At its full size, not shrunk into what the label left.
    expect(tester.getRect(date).height, greaterThanOrEqualTo(tester.getSize(date).height - .5));
    await quiet(tester);
  });

  testWidgets('a long saved figure goes under its label on the recap card', (tester) async {
    screen(tester, const Size(400, 900));
    final store = await storeWith([
      for (final c in ['USD', 'EUR', 'GBP', 'AED']) sub(c, DateTime(2026, 1, 5), amount: 12345, currency: c).cancel(DateTime(2026, 3, 1)),
    ]);
    await tester.pumpWidget(app(Scaffold(body: Center(child: RecapCard(store: store, year: 2027)))));
    await tester.pumpAndSettle();
    expect(find.text('Saved by cancelling'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('the asking card stays while picking, and one row says so in one line', (tester) async {
    screen(tester, const Size(280, 900), 2);
    final store = await storeWith([sub('a', DateTime(2026, 5, 20))]);
    expect(store.toAsk, isNotNull);
    await tester.pumpWidget(app(MonthScreen(store: store)));
    await tester.pumpAndSettle();
    expect(find.byType(UseCard), findsOneWidget);
    await tester.scrollUntilVisible(find.byType(SubRow), 200, scrollable: find.byType(Scrollable).first);
    await tester.ensureVisible(find.byType(SubRow));
    await tester.drag(find.byType(Scrollable).first, const Offset(0, -150));
    await tester.pumpAndSettle();
    await tester.longPress(find.byType(SubRow));
    await tester.pumpAndSettle();
    expect(find.byType(UseCard, skipOffstage: false), findsOneWidget);
    final said = tester.renderObject<RenderBox>(find.text('1 selected'));
    // One line of 16 point text at twice the size.
    expect(said.size.height, lessThan(48));
    await quiet(tester);
  });

  testWidgets('calendar dates fit their squares', (tester) async {
    screen(tester, const Size(280, 900), 2);
    final store = await storeWith([]);
    await tester.pumpWidget(app(MonthScreen(store: store)));
    await tester.pumpAndSettle();
    final day = find.text('28');
    final square = find.ancestor(of: day, matching: find.byType(Stack)).first;
    expect(tester.getRect(day).width, lessThanOrEqualTo(tester.getSize(square).width));
    // One line: broken in two it would fill the square's height.
    expect(tester.getSize(day).height, lessThan(40));
    await quiet(tester);
  });

  testWidgets('an ended one-time one offers no pause', (tester) async {
    screen(tester, const Size(400, 900));
    final store = await storeWith([sub('o', DateTime(2027, 1, 2), cycle: Cycle.once)]);
    await tester.pumpWidget(app(MonthScreen(store: store)));
    await tester.pumpAndSettle();
    await tester.scrollUntilVisible(find.byType(SwipeRow), 200, scrollable: find.byType(Scrollable).first);
    final labels = tester.widget<SwipeRow>(find.byType(SwipeRow)).actions.map((a) => a.label);
    expect(labels, ['Delete']);
    await quiet(tester);
  });

  testWidgets('a long name gives way to what was done', (tester) async {
    screen(tester, const Size(360, 800), 2);
    const name = 'Abcdefghij Klmnopqrst Uvwxyzabcd Efghijk';
    await tester.pumpWidget(app(const Scaffold()));
    showUndo('$name deleted', () {}, name: name);
    await tester.pumpAndSettle();
    final said = tester.widget<Text>(find.textContaining('deleted'));
    expect(said.data, contains('… deleted'));
    expect(said.semanticsLabel, '$name deleted');
    final drawn = find.descendant(of: find.textContaining('… deleted'), matching: find.byType(RichText));
    expect(tester.renderObject<RenderParagraph>(drawn).didExceedMaxLines, isFalse);
    await quiet(tester);
  });

  testWidgets('a thin slice of the ring has flat ends', (tester) async {
    screen(tester, const Size(400, 900));
    final store = await storeWith([
      sub('big', DateTime(2027, 1, 20), amount: 10000),
      sub('small', DateTime(2027, 1, 20), amount: 10).copyWithCategory('Other'),
    ]);
    await tester.pumpWidget(app(Scaffold(body: Insights(store: store))));
    await tester.pumpAndSettle();
    final ring = find.byWidgetPredicate((w) => w is CustomPaint && '${w.painter.runtimeType}' == '_Donut');
    expect(
      ring,
      paints
        ..arc(strokeCap: StrokeCap.round)
        ..arc(strokeCap: StrokeCap.butt),
    );
  });

  testWidgets('a long name keeps clear of the price', (tester) async {
    screen(tester, const Size(280, 700), 2);
    final s = sub('a', DateTime(2027, 2, 1), name: 'A very long subscription name', note: 'And a long description of it');
    await tester.pumpWidget(app(Scaffold(body: SubRow(s, rates: const {}, note: 'Monthly', onTap: () {}))));
    await tester.pumpAndSettle();
    final price = find.ancestor(of: find.text(money(100)), matching: find.byType(FittedBox));
    expect(tester.getRect(price).left - tester.getRect(find.text(s.name)).right, greaterThanOrEqualTo(12));
  });
}

extension on Subscription {
  Subscription copyWithCategory(String category) => Subscription.fromJson({...toJson(), 'category': category});
}
