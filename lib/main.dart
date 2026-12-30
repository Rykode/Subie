import 'dart:async';

import 'package:flutter/material.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'data/backup.dart';
import 'data/links.dart';
import 'data/rates.dart';
import 'data/reminders.dart';
import 'data/store.dart';
import 'puff/puff.dart';
import 'puff/smooth_scroll.dart';
import 'ui/lock.dart';
import 'ui/month_screen.dart';
import 'ui/onboarding.dart';
import 'ui/theme.dart';
import 'ui/toast.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  final store = Store(await SharedPreferences.getInstance());
  final reminders = Reminders();
  // Before the first screen, which may be the lock.
  if (await freshInstall() case final fresh?) await store.arrived(fresh: fresh);
  runApp(SubieApp(store: store));
  store.onRates = fetchRates;
  Future<void> shortcut() async => store.shortcut.value = await takeShortcut() ?? store.shortcut.value;
  unawaited(shortcut());
  Future<void> plan(_) => reminders.reschedule(store.items, on: store.remindersOn, minute: store.remindAt, rates: store.rates, snoozes: store.snoozes, private: store.lockOn);
  AppLifecycleListener(
    onResume: () {
      shortcut();
      // The day, the zone or the permission may have changed while away.
      store.takeActions().then((_) => plan(null)).catchError((Object e) => debugPrint('Reminders are off: $e')).then((_) => store.autoBackup(again: true));
      store.refreshRates(ifStale: true);
    },
  );
  // Reminders must never keep the app from opening.
  try {
    reminders.onTap = store.openFrom;
    reminders.onLaunch = store.openFromLaunch;
    await reminders.start();
    store.onBlocked = reminders.blocked;
    store.onChanged = plan;
    store.onTest = reminders.test;
    store.onAllow = reminders.allow;
    await store.takeActions();
    await plan(store.items);
  } catch (e) {
    debugPrint('Reminders are off: $e');
    await store.takeActions();
  }
  unawaited(store.autoBackup(again: true));
  await store.refreshRates(ifStale: true);
}

class SubieApp extends StatelessWidget {
  const SubieApp({super.key, required this.store});

  final Store store;

  @override
  Widget build(BuildContext context) => LockGate(store: store, child: _app());

  Widget _app() => MaterialApp(
    title: 'Subie',
    debugShowCheckedModeBanner: false,
    theme: theme,
    builder: (context, child) => ToastHost(child: TapGuard(child: child!)),
    navigatorObservers: [toastWatch],
    // The wheel glides, and there are no scrollbars (desktop adds them by itself).
    scrollBehavior: const PuffScrollBehavior().copyWith(scrollbars: false),
    home: store.needsIntro
        ? Builder(
            builder: (intro) => Onboarding(
              store: store,
              onDone: () => Navigator.pushReplacement(intro, MaterialPageRoute<void>(builder: (_) => MonthScreen(store: store))),
            ),
          )
        : MonthScreen(store: store),
  );
}
