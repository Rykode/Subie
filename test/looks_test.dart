import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:subie/data/store.dart';
import 'package:subie/data/subscription.dart';
import 'package:subie/main.dart';
import 'package:subie/puff/puff.dart';
import 'package:subie/ui/looks.dart';
import 'package:subie/ui/month_screen.dart';
import 'package:subie/ui/settings_screen.dart';
import 'package:subie/ui/theme.dart';

void main() {
  tearDown(() => applyLooks(accentName: 'cobalt', background: 'grey', calendar: 'stickers', sunday: false, motion: 'full'));

  testWidgets('a look chosen in Settings takes hold where it stands', (t) async {
    SharedPreferences.setMockInitialValues({'introSeen': true});
    final store = Store(await SharedPreferences.getInstance(), clock: () => DateTime(2027, 1, 7));
    await store.save(Subscription(id: 'n', name: 'Netflix', icon: 'netflix', amount: 100, first: DateTime(2027, 1, 20)));
    await t.pumpWidget(SubieApp(store: store));
    await t.pumpAndSettle();
    Navigator.of(t.element(find.byType(MonthScreen))).push(MaterialPageRoute<void>(builder: (_) => SettingsScreen(store: store)));
    await t.pumpAndSettle();

    await t.tap(find.bySemanticsLabel('Appearance'));
    await t.pumpAndSettle();
    await t.tap(find.bySemanticsLabel('Coral accent'));
    await store.setLook('background', 'black');
    await store.setLook('calendar', 'dots');
    await store.setLook('weekStart', 'sunday');
    await store.setLook('motion', 'none');
    await t.pumpAndSettle();

    expect(accent, accents['coral']!.$1);
    expect(bg, const Color(0xFF000000));
    expect(Puff.level, 'none');
    expect(find.byType(LookScreen), findsOneWidget, reason: 'stays where it was');
    expect(Theme.of(t.element(find.byType(LookScreen))).scaffoldBackgroundColor, bg);
    await store.moveUp('list');
    await store.showPart('total', false);
    await store.setLook('density', 'compact');
    await store.setLook('corners', 'sharp');
    Navigator.of(t.element(find.byType(LookScreen))).pop();
    await t.pumpAndSettle();
    Navigator.of(t.element(find.byType(SettingsScreen))).pop();
    await t.pumpAndSettle();
    expect(store.homeOrder, ['total', 'next', 'list', 'calendar']);
    expect(find.text('Netflix'), findsWidgets);
    expect(t.takeException(), isNull);
    // 1 January 2027 is a Friday: five places before it in a week from Sunday.
    expect(leading(DateTime(2027, 1)), 5);
    await t.pumpWidget(const SizedBox());
    await t.pump(const Duration(seconds: 10));
  });

  test('an unknown choice falls back to the way Subie came', () async {
    SharedPreferences.setMockInitialValues({'accent': 'puce'});
    final store = Store(await SharedPreferences.getInstance());
    expect([for (final key in Store.looks.keys) store.look(key)], ['cobalt', 'grey', 'stickers', 'monday', 'full', 'soft', 'comfortable', 'on', 'cobalt', 'dayFirst', 'decimals', 'month']);
  });

  testWidgets('the first change after opening is applied whole', (t) async {
    SharedPreferences.setMockInitialValues({'introSeen': true});
    final store = Store(await SharedPreferences.getInstance(), clock: () => DateTime(2027, 1, 7));
    await t.pumpWidget(SubieApp(store: store));
    await t.pumpAndSettle();
    await store.setLook('background', 'black');
    await t.pumpAndSettle();
    expect(Theme.of(t.element(find.byType(MonthScreen))).scaffoldBackgroundColor, const Color(0xFF000000));
    await store.setLook('motion', 'none');
    await t.pumpAndSettle();
    expect(MediaQuery.disableAnimationsOf(t.element(find.byType(MonthScreen))), isTrue);
    await t.pumpWidget(const SizedBox());
    await t.pump(const Duration(seconds: 10));
  });
}
