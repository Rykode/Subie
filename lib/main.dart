import 'dart:async';

import 'package:flutter/material.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'data/backup.dart';
import 'data/links.dart';
import 'data/rates.dart';
import 'data/reminders.dart';
import 'data/store.dart';
import 'puff/puff.dart';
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
  Future<void> plan(_) => reminders.reschedule(store.items, on: store.remindersOn, minute: store.remindAt, rates: store.rates, snoozes: store.snoozes, private: store.lockOn, showPrice: store.priceInReminders, countdown: store.trialCountdown, silent: store.reminderSound == 'silent');
  // The drawer opens as for any tap, and the page over it.
  Future<void> cancelPage(String? payload) async {
    final link = store.cancelPage(payload);
    if (link == null) return;
    try {
      await openLink(link);
    } catch (e) {
      debugPrint('Could not open the cancel page: $e');
    }
  }
  AppLifecycleListener(
    onResume: () {
      shortcut();
      // The day, the zone or the permission may have changed while away.
      store.takeActions().then((_) => plan(null)).catchError((Object e) => debugPrint('Reminders are off: $e')).then((_) => store.autoBackup(again: true));
      store.refreshRates(ifStale: true);
    },
  );
  // A button pressed with the app open: it is taken in at once.
  listenForActions(() => store.takeActions().catchError((Object e) => debugPrint('Could not take the reminder in: $e')));
  // Reminders must never keep the app from opening.
  try {
    reminders.onTap = store.openFrom;
    reminders.onLaunch = store.openFromLaunch;
    reminders.onCancel = (payload) {
      store.openFrom(payload);
      unawaited(cancelPage(payload));
    };
    reminders.onCancelLaunch = (payload) async {
      if (await store.openFromLaunch(payload)) await cancelPage(payload);
    };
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
  // Just started, so nothing can be undone any more.
  await store.sweepReceipts();
  await store.refreshRates(ifStale: true);
  await store.sharpenLogos();
}

class SubieApp extends StatefulWidget {
  const SubieApp({super.key, required this.store});

  final Store store;

  @override
  State<SubieApp> createState() => _SubieAppState();
}

class _SubieAppState extends State<SubieApp> {
  late String _looks;

  Store get store => widget.store;
  String? _icon;

  /// Takes on what Settings says about the look; what it was, to tell a change.
  String _apply() {
    applyLooks(
      accentName: store.look('accent'),
      background: store.look('background'),
      calendar: store.look('calendar'),
      sunday: store.look('weekStart') == 'sunday',
      motion: store.look('motion'),
      corners: store.look('corners'),
      density: store.look('density'),
      haptics: store.look('haptics'),
    );
    // Only when it isn't the one already asked for.
    final icon = store.look('icon');
    if (icon != _icon) unawaited(setAppIcon(_icon = icon));
    return [for (final key in Store.looks.keys) store.look(key)].join();
  }

  void _changed() {
    if ([for (final key in Store.looks.keys) store.look(key)].join() == _looks) return;
    setState(() => _looks = _apply());
    // The colours are read as things are drawn, so everything is drawn again,
    // where it stands.
    void redraw(Element e) {
      e.markNeedsBuild();
      e.visitChildren(redraw);
    }

    (context as Element).visitChildren(redraw);
  }

  @override
  void initState() {
    super.initState();
    _looks = _apply();
    store.addListener(_changed);
  }

  @override
  void dispose() {
    store.removeListener(_changed);
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => LockGate(store: store, child: _app());

  Widget _app() => MaterialApp(
    title: 'Subie',
    debugShowCheckedModeBanner: false,
    theme: theme,
    builder: (context, child) {
      // Motion turned off in Settings counts as the phone's own setting does.
      final media = MediaQuery.of(context);
      final still = media.disableAnimations || Puff.level == 'none';
      return MediaQuery(
        data: media.copyWith(disableAnimations: still),
        child: PuffMotion(prefs: Puff.prefs, child: HeroMode(enabled: !still, child: ToastHost(child: TapGuard(child: child!)))),
      );
    },
    navigatorObservers: [toastWatch],
    // The wheel glides, and there are no scrollbars (desktop adds them by itself).
    scrollBehavior: const PuffScrollBehavior(parent: MaterialScrollBehavior()).copyWith(scrollbars: false),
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
