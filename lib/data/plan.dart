/// Which reminders are due, and when. No phone needed, so it can be listed
/// and tested anywhere.
library;

import 'subscription.dart';

typedef Planned = ({DateTime at, String title, String body, Subscription sub, DateTime charge, bool card, bool countdown});

/// How many days before a free trial ends the louder reminders come.
const trialWarnings = [3, 1];

/// A reminder asked for again: about [charge], to arrive [at].
typedef Snooze = ({String id, DateTime charge, DateTime at});

/// What a button on a reminder leaves behind, for the app to take in. The
/// notification's payload is "id|time|charge".
String? queuedAction(String? action, String? payload, DateTime now, int minute) {
  final parts = payload?.split('|') ?? const [];
  if (parts.length != 3 || DateTime.tryParse(parts[2]) == null) return null;
  if (action == 'paid') return 'paid|${parts[0]}|${parts[2]}';
  if (action != 'later') return null;
  final at = DateTime(now.year, now.month, now.day + 1, minute ~/ 60, minute % 60);
  return 'later|${parts[0]}|${parts[2]}|${at.toIso8601String()}';
}

/// [name] stands for the subscription's own where that isn't to be shown.
String _title(Subscription s, DateTime charge, DateTime at, String name) {
  final away = DateTime.utc(charge.year, charge.month, charge.day).difference(DateTime.utc(at.year, at.month, at.day)).inDays;
  final trial = s.trial && charge == s.first;
  if (away < 0) return '$name ${trial ? 'trial ended' : 'charged'} on ${shortDate(charge)}';
  final when = away == 0 ? 'today' : away == 1 ? 'tomorrow' : 'on ${shortDate(charge)}';
  return trial ? '$name trial ends $when' : '$name charges $when';
}

int _soonest(Planned a, Planned b) => a.at.compareTo(b.at);

/// The same reminder keeps the same number from one planning to the next
/// (FNV-1a), so one already shown isn't replaced by another.
int reminderId(Planned p) {
  var h = 0x811c9dc5;
  for (final c in '${p.sub.id}|${p.at.toIso8601String()}|${p.title}'.codeUnits) {
    h = ((h ^ c) * 0x01000193) & 0x7fffffff;
  }
  return h;
}

/// How long after its time an alarm may still be on its way.
const _grace = Duration(hours: 12);

/// Whether a waiting alarm is only late: its time has just passed, and its
/// subscription is still there. [payload] is "id|time". One long past was
/// lost, and would arrive with old news.
bool isLate(String? payload, Set<String> ids, DateTime now) {
  final parts = payload?.split('|') ?? const [];
  if (parts.length < 2 || !ids.contains(parts[0])) return false;
  final at = DateTime.tryParse(parts[1]);
  return at != null && !at.isAfter(now) && now.difference(at) <= _grace;
}

/// Soonest first. [minute] is the time of day, counted from midnight. Android
/// caps how many alarms an app may hold (500 on some phones), so only the next
/// year or so is planned, and each one's next charge however far off, [limit]
/// at most. The places are dealt out in turns: every subscription gets its next
/// one before any gets a second. [private] leaves names and prices out, and
/// [showPrice] off leaves only the prices out. With [countdown], a free trial's
/// end is warned of [trialWarnings] days before, in place of what would have
/// been said then.
List<Planned> planReminders(
  List<Subscription> items,
  DateTime now, {
  int minute = 9 * 60,
  int limit = 200,
  Rates rates = const {},
  List<Snooze> snoozes = const [],
  bool private = false,
  bool showPrice = true,
  bool countdown = false,
}) {
  const hidden = 'Open Subie to see it.';
  final today = Subscription.day(now);
  final until = DateTime(today.year, today.month, today.day + 400);
  final each = <List<Planned>>[];
  for (final s in items) {
    if (s.cancelled != null) continue;
    final own = <Planned>[];
    final name = private ? 'A subscription' : s.name;
    final body = private ? hidden : showPrice ? priceText(s, rates) : 'Open Subie to see the price.';
    for (final z in snoozes) {
      if (z.id != s.id || !z.at.isAfter(now) || s.isPaid(z.charge) || s.paused) continue;
      // The date or the billing has moved since it was asked for.
      if (s.chargesBetween(z.charge, z.charge).isEmpty) continue;
      if (own.any((p) => p.at == z.at && p.charge == z.charge)) continue;
      own.add((at: z.at, title: _title(s, z.charge, z.at, name), body: body, sub: s, charge: z.charge, card: false, countdown: false));
    }
    final due = [for (final d in s.chargesBetween(today, until)) if (!s.isPaid(d) && !(d == today && s.stoppedOn(today))) d];
    // Further off than that, such as every few years: still the next one.
    bool reminds(DateTime d) => s.reminders.any((b) => DateTime(d.year, d.month, d.day - b, minute ~/ 60, minute % 60).isAfter(now));
    if (s.reminders.isNotEmpty && !due.any(reminds)) {
      due.addAll(s.chargesBetween(DateTime(until.year, until.month, until.day + 1), DateTime(until.year, until.month, until.day + maxDays + 366)).where((d) => !s.isPaid(d) && reminds(d)).take(1));
    }
    final trialEnd = countdown && s.trial && s.cycle != Cycle.once ? s.first : null;
    for (final d in due) {
      if (d == trialEnd) {
        for (final before in trialWarnings) {
          final at = DateTime(d.year, d.month, d.day - before, minute ~/ 60, minute % 60);
          if (!at.isAfter(now) || own.any((p) => p.at == at && p.charge == d)) continue;
          final after = private || !showPrice ? 'The first charge is on ${shortDate(d)}.' : 'Then ${priceText(s, rates)} from ${shortDate(d)}.';
          own.add((
            at: at,
            title: '$name: $before ${before == 1 ? 'day' : 'days'} left in your free trial',
            body: private ? hidden : '$after Tap to keep or cancel.',
            sub: s,
            charge: d,
            card: false,
            countdown: true,
          ));
        }
      }
      for (final before in s.reminders) {
        final at = DateTime(d.year, d.month, d.day - before, minute ~/ 60, minute % 60);
        // One asked for again may already sit at this moment.
        if (!at.isAfter(now) || own.any((p) => p.at == at && p.charge == d)) continue;
        own.add((
          at: at,
          title: _title(s, d, at, name),
          charge: d,
          card: false,
          countdown: false,
          body: body,
          sub: s,
        ));
      }
    }
    each.add(own..sort(_soonest));
  }
  // One warning for each month a card runs out, however many it pays for.
  final cards = <DateTime, List<Subscription>>{};
  for (final s in items) {
    if (s.cardEnds case final m? when s.cancelled == null && !s.paused && s.payWith == 'Bank card' && s.next(m) != null) (cards[m] ??= []).add(s);
  }
  for (final e in cards.entries) {
    // As the month starts, while the card still works.
    final at = DateTime(e.key.year, e.key.month, 1, minute ~/ 60, minute % 60);
    if (!at.isAfter(now)) continue;
    final names = [for (final s in e.value) s.name];
    final named = names.length <= 2 ? names.join(' and ') : '${names.take(2).join(', ')} and ${names.length - 2} more';
    final last = DateTime(e.key.year, e.key.month + 1, 0);
    each.add([(at: at, title: 'Your card expires on ${shortDate(last)}', charge: last, card: true, countdown: false, body: private ? hidden : 'Update it for $named', sub: e.value.first)]);
  }
  final out = <Planned>[];
  for (var turn = 0; out.length < limit; turn++) {
    final round = [for (final own in each) if (turn < own.length) own[turn]]..sort(_soonest);
    if (round.isEmpty) break;
    out.addAll(round.take(limit - out.length));
  }
  return out..sort(_soonest);
}
