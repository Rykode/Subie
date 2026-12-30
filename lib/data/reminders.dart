/// Hands the planned reminders to the phone.
library;

import 'dart:ui';

import 'package:flutter/foundation.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_local_notifications/flutter_local_notifications.dart';
import 'package:flutter_timezone/flutter_timezone.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:timezone/data/latest_all.dart' as tzdata;
import 'package:timezone/timezone.dart' as tz;

import 'plan.dart';
import 'store.dart';
import 'subscription.dart';

export 'plan.dart';

/// A button on a reminder was pressed. Runs on its own, app open or not, so it
/// only leaves a note for the app and sets the alarms again to match.
@pragma('vm:entry-point')
Future<void> reminderAction(NotificationResponse response) =>
    // One at a time: two quick presses must not write over each other.
    _acting = _acting.catchError((_) {}).then((_) => _act(response));

Future<void> _acting = Future.value();

Future<void> _act(NotificationResponse response) async {
  WidgetsFlutterBinding.ensureInitialized();
  DartPluginRegistrant.ensureInitialized();
  try {
    final prefs = await SharedPreferences.getInstance();
    await prefs.reload();
    final note = queuedAction(response.actionId, response.payload, DateTime.now(), prefs.getInt('remindAt') ?? 9 * 60);
    if (note == null) return;
    await prefs.setStringList('actions', [...?prefs.getStringList('actions'), note]);
    final store = Store(prefs);
    // In memory only: the app is what saves subscriptions.
    store.applyActions();
    final reminders = Reminders(asks: false);
    await reminders.start();
    await reminders.reschedule(store.items, on: store.remindersOn, minute: store.remindAt, rates: store.rates, snoozes: store.snoozes, private: store.lockOn);
  } catch (e) {
    debugPrint('Could not act on the reminder: $e');
  }
}

class Reminders {
  Reminders({this.asks = true});

  /// Off where there is no screen to ask on.
  final bool asks;

  /// A reminder itself was tapped, not one of its buttons. Set before [start].
  void Function(String? payload)? onTap;

  /// The same, for the tap that started the app.
  void Function(String? payload)? onLaunch;

  final _plugin = FlutterLocalNotificationsPlugin();
  var _ready = false;

  Future<void> start() async {
    if (kIsWeb || defaultTargetPlatform != TargetPlatform.android) return;
    tzdata.initializeTimeZones();
    await _zone();
    await _plugin.initialize(
      settings: const InitializationSettings(
        android: AndroidInitializationSettings('ic_notify'),
      ),
      onDidReceiveNotificationResponse: (r) => onTap?.call(r.payload),
      onDidReceiveBackgroundNotificationResponse: reminderAction,
    );
    _ready = true;
    // The tap that started the app isn't sent to the callback above.
    if (onLaunch != null) {
      final launch = await _plugin.getNotificationAppLaunchDetails();
      if (launch?.didNotificationLaunchApp ?? false) onLaunch!(launch!.notificationResponse?.payload);
    }
  }

  /// The phone's time zone, which may have changed since it was last read.
  Future<void> _zone() async {
    final zone = await FlutterTimezone.getLocalTimezone();
    if (zone.identifier == _zoneName) return;
    _zoneName = zone.identifier;
    // Alarms are fixed moments, so all of them have to be set again.
    _allSet = false;
    try {
      tz.setLocalLocation(tz.getLocation(zone.identifier));
    } catch (_) {
      // An unknown zone name: each reminder is still the same instant in UTC.
      tz.setLocalLocation(tz.UTC);
    }
  }

  String? _zoneName;

  /// Whether every alarm has been set since the app started. Android drops
  /// them when an app is force stopped, while the list of them stays.
  var _allSet = false;

  var _asked = false;

  Future<void> _last = Future.value();

  /// One at a time, so an older list can't be scheduled over a newer one.
  Future<void> reschedule(List<Subscription> items, {bool on = true, int minute = 9 * 60, Rates rates = const {}, List<Snooze> snoozes = const [], bool private = false}) =>
      _last = _last.catchError((_) {}).then((_) => _schedule(items, on, minute, rates, snoozes, private));

  /// Whether Android is keeping them back.
  Future<bool> blocked() async =>
      _ready && await _plugin.resolvePlatformSpecificImplementation<AndroidFlutterLocalNotificationsPlugin>()?.areNotificationsEnabled() == false;

  static const _details = NotificationDetails(
    android: AndroidNotificationDetails(
      'charges',
      'Upcoming charges',
      channelDescription: 'Before a subscription charges',
    ),
  );

  static const _charge = NotificationDetails(
    android: AndroidNotificationDetails(
      'charges',
      'Upcoming charges',
      channelDescription: 'Before a subscription charges',
      actions: [AndroidNotificationAction('paid', 'Paid'), AndroidNotificationAction('later', 'Remind me tomorrow')],
    ),
  );

  Future<bool?> _ask() async => _plugin
      .resolvePlatformSpecificImplementation<AndroidFlutterLocalNotificationsPlugin>()
      ?.requestNotificationsPermission();

  /// Asks to be allowed to notify. Returns what stopped it, or null.
  Future<String?> allow() async {
    if (!_ready) return 'Notifications only work on your phone.';
    if (await _ask() == false) return "Notifications are blocked. Allow them in the phone's settings.";
    return null;
  }

  /// Shows one now. Returns what stopped it, or null.
  Future<String?> test() async {
    if (!_ready) return 'Test notifications only work on your phone.';
    if (await _ask() == false) return "Notifications are blocked. Allow them in the phone's settings.";
    // Its own id, clear of the planned ones.
    await _plugin.show(id: 1000, title: 'Subie reminders work', body: 'This is how a charge will look.', notificationDetails: _details);
    return null;
  }

  Future<void> _schedule(List<Subscription> items, bool on, int minute, Rates rates, List<Snooze> snoozes, bool private) async {
    if (!_ready) return;
    await _zone();
    final plan = planReminders(on ? items : const [], DateTime.now(), minute: minute, rates: rates, snoozes: snoozes, private: private);
    // Once a run. The prompt is a screen of its own, and coming back from it
    // plans again: asking each time would never end.
    if (asks && !_asked && plan.isNotEmpty) {
      _asked = true;
      await _ask();
    }
    // Only waiting alarms are cancelled, so what is already in the shade stays.
    // A late one is left to arrive: Android may deliver well after its time.
    final ids = {for (final s in items) if ((s.reminders.isNotEmpty || s.cardEnds != null) && s.cancelled == null) s.id};
    final wanted = {for (final p in plan) reminderId(p)};
    final waiting = await _plugin.pendingNotificationRequests();
    // What is wanted is replaced in place, never cancelled first, so dying
    // part way leaves the alarms there were.
    for (final w in waiting) {
      if (wanted.contains(w.id) || (on && isLate(w.payload, ids, DateTime.now()))) continue;
      await _plugin.cancel(id: w.id);
    }
    final have = {for (final w in waiting) w.id: (w.title, w.body, w.payload)};
    for (var i = 0; i < plan.length; i++) {
      // A card warning has no charge, so no buttons and nothing to mark.
      final payload = '${plan[i].sub.id}|${plan[i].at.toIso8601String()}${plan[i].card ? '' : '|${plan[i].charge.toIso8601String()}'}';
      if (_allSet && have[reminderId(plan[i])] == (plan[i].title, plan[i].body, payload)) continue;
      await _plugin.zonedSchedule(
        id: reminderId(plan[i]),
        payload: payload,
        title: plan[i].title,
        body: plan[i].body,
        scheduledDate: tz.TZDateTime.from(plan[i].at, tz.local),
        notificationDetails: plan[i].card ? _details : _charge,
        androidScheduleMode: AndroidScheduleMode.inexactAllowWhileIdle,
      );
    }
    _allSet = true;
  }
}
