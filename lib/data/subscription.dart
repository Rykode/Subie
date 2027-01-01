/// One subscription and the days it charges.
library;

import 'dart:math';

import 'currencies.dart';
export 'currencies.dart';

enum Cycle { monthly, yearly, once, custom }

/// The longest custom gap between charges: ten years.
const maxDays = 3650;

/// From the day of pausing to the day of resuming; no [to] while still paused.
typedef Pause = ({DateTime from, DateTime? to});

/// What it cost for the charges before [until].
/// [cycle] is how often it was charged then; null if that hasn't changed.
/// [first] is the day it was counted from then; null if that hasn't changed.
typedef Price = ({DateTime until, double amount, String currency, Cycle? cycle, int everyDays, int people, double tax, DateTime? first, DateTime? made});

/// One charge marked paid, and what it cost then.
typedef Payment = ({DateTime charge, double amount, String currency});

/// The most a bank is allowed to add, in percent.
const maxTax = 100.0;

/// "4%", "2.5%".
String percent(double v) => '${v == v.roundToDouble() ? v.round() : v}%';

/// The most payments kept for one subscription: ten years of monthly ones.
const maxPayments = 120;

/// How long between asking whether something is still used.
const askAfter = 90;

/// How long before a yearly renewal to ask.
const askBeforeRenewal = 14;

/// The most a plan can be split between.
const maxPeople = 20;

class Subscription {
  const Subscription({
    required this.id,
    required this.name,
    required this.icon,
    required this.amount,
    this.people = 1,
    required this.first,
    this.cycle = Cycle.monthly,
    this.everyDays = 30,
    this.trial = false,
    this.reminders = const [1],
    this.category = 'Entertainment',
    this.payWith = 'Bank card',
    this.list = 'Personal',
    this.pauses = const [],
    this.logo,
    this.currency = 'PKR',
    this.note = '',
    this.cancelUrl = '',
    this.earlier = const [],
    this.paidTo,
    this.cancelled,
    this.cardEnds,
    this.payments = const [],
    this.checked,
    this.tax = 0,
    this.skipped = const [],
    this.passed = const [],
  });

  final String id;

  /// Charges that never happened: a free month, or one refunded. Oldest first.
  final List<DateTime> skipped;
  bool isSkipped(DateTime d) => skipped.contains(d);

  /// Charges before [paidTo] that were gone past without being marked: marking
  /// a later one says nothing about them. Oldest first.
  final List<DateTime> passed;

  Subscription skip(DateTime charge) => _skipping({...skipped, day(charge)});
  Subscription unskip(DateTime charge) => _skipping({...skipped}..remove(day(charge)));

  Subscription _skipping(Set<DateTime> v) {
    final all = v.toList()..sort();
    // The oldest are let go of first.
    return Subscription.fromJson({...toJson(), 'skipped': [for (final d in all.length > maxPayments ? all.sublist(all.length - maxPayments) : all) d.toIso8601String()]});
  }
  final String name;

  /// Key into the drawn service icons.
  final String icon;

  /// In [currency].
  final double amount;

  /// A key of [currencies].
  final String currency;

  final String note;

  /// The description on one line, to sit under the name.
  String get about => note.trim().replaceAll(RegExp(r'\s+'), ' ');

  /// The page where it can be cancelled, as typed.
  final String cancelUrl;

  /// Charges up to this day have been marked paid, ahead of their time or on it.
  final DateTime? paidTo;
  bool isPaid(DateTime d) => paidTo != null && !d.isAfter(paidTo!) && !passed.contains(d);

  /// What the bank adds on top, in percent.
  final double tax;
  double get _taxed => 1 + tax / 100;

  /// What was marked paid, oldest first.
  final List<Payment> payments;

  /// The day it was last said to be in use.
  final DateTime? checked;

  /// Whether it is time to ask if it is still used: every few months, and
  /// ahead of a yearly renewal.
  bool askDue(DateTime today) {
    if (cancelled != null || paused || cycle == Cycle.once) return false;
    int since(DateTime d) => DateTime.utc(today.year, today.month, today.day).difference(DateTime.utc(d.year, d.month, d.day)).inDays;
    final asked = since(checked ?? first);
    if (asked >= askAfter) return true;
    if (cycle != Cycle.yearly) return false;
    final due = next(today);
    if (due == null) return false;
    final left = -since(due);
    // Once for a renewal: not if the last answer was already about this one.
    return left <= askBeforeRenewal && asked + left > askBeforeRenewal * 2;
  }

  Subscription markUsed(DateTime today) => Subscription.fromJson({...toJson(), 'checked': today.toIso8601String()});

  /// Marked paid up to [charge], with what it cost written down.
  /// [paid] is what a receipt shows left the account, for this person's part.
  Subscription pay(DateTime charge, [({double amount, String currency})? paid]) {
    final d = day(charge);
    final cost = paid ?? _listPrice(d);
    final kept = [for (final p in payments) if (p.charge != d) p, (charge: d, amount: cost.amount, currency: cost.currency)]..sort((a, b) => a.charge.compareTo(b.charge));
    // Skipped ones too: one put back later hasn't been paid either.
    final gone = {...passed}..remove(d);
    final from = paidTo;
    if (from == null || d.isAfter(from)) {
      gone.addAll(chargesBetween(from == null ? start : DateTime(from.year, from.month, from.day + 1), DateTime(d.year, d.month, d.day - 1), withSkipped: true));
    }
    return Subscription.fromJson({
      ...toJson(),
      'passed': _days(gone),
      'paidTo': (paidTo == null || d.isAfter(paidTo!) ? d : paidTo!).toIso8601String(),
      'payments': _paid(kept.length > maxPayments ? kept.sublist(kept.length - maxPayments) : kept),
      'skipped': [for (final x in skipped) if (x != d) x.toIso8601String()],
    });
  }

  /// The price is now [to]. With [changed] it really changed, so what was
  /// charged before keeps its price; otherwise it had been typed wrong.
  Subscription requoted(double to, DateTime today, {required bool changed}) {
    if (changed && chargedBefore(today)) return priced(to, today, today: today);
    return Subscription.fromJson({...toJson(), 'amount': to}).repriced(this);
  }

  /// Takes the mark off [charge] alone. [back] is how far it was paid before,
  /// which may not have been written down as a payment.
  Subscription unpay(DateTime charge, [DateTime? back]) {
    final d = day(charge);
    if (!isPaid(d) && !payments.any((p) => p.charge == d)) return this;
    final kept = [for (final p in payments) if (p.charge != d) p];
    var to = paidTo;
    final gone = {...passed};
    if (to != null && d.isBefore(to)) {
      // A later one stays marked, so this one is only gone past.
      gone.add(d);
    } else {
      // Paid up to what is still written down, or to an older mark before this one.
      to = kept.isEmpty ? null : kept.last.charge;
      if (back != null && back.isBefore(d) && !passed.contains(back) && (to == null || back.isAfter(to))) to = back;
    }
    return Subscription.fromJson({
      ...toJson(),
      'paidTo': to?.toIso8601String(),
      'payments': _paid(kept),
      'passed': _days([for (final x in gone) if (to != null && x.isBefore(to)) x]),
    });
  }

  /// For saving: in order, and the oldest let go of first.
  static List<String> _days(Iterable<DateTime> v) {
    final all = v.toList()..sort();
    return [for (final d in all.length > maxPayments ? all.sublist(all.length - maxPayments) : all) d.toIso8601String()];
  }

  /// What was marked paid from the last price change on, at the price as it now
  /// is: for when what was saved before had been typed wrong. With [was], one
  /// that differs from what it listed then came from a receipt, and stays.
  Subscription repriced([Subscription? was]) {
    bool keeps(Payment p) {
      if (was == null) return false;
      final listed = was._listPrice(p.charge);
      return listed.currency != p.currency || (listed.amount - p.amount).abs() > (mils.contains(p.currency) ? .0004 : .004);
    }

    final since = earlier.isEmpty ? null : earlier.last.until;
    return Subscription.fromJson({
      ...toJson(),
      'payments': _paid([
        for (final p in payments)
          if ((since != null && p.charge.isBefore(since)) || keeps(p)) p else (charge: p.charge, amount: _listPrice(p.charge).amount, currency: _listPrice(p.charge).currency),
      ]),
    });
  }

  /// After the billing or the first payment changed: the marks have to follow,
  /// or they would cover charges that were never paid. [corrected] is a date
  /// that had been typed wrong, so a mark moves to the charge it was meant for.
  /// A change that really happened keeps what was paid and drops what was only
  /// paid ahead.
  Subscription rescheduled(DateTime today, {required bool billing, required bool corrected, DateTime? was}) {
    // A change of billing cancels what was only paid ahead.
    var kept = billing || !corrected ? [for (final p in payments) if (!p.charge.isAfter(today)) p] : payments;
    var to = paidTo;
    // The last thing paid, never just "today": today's charge may not have been.
    if ((billing || !corrected) && to != null && to.isAfter(today)) to = kept.isEmpty ? null : kept.last.charge;
    // How far a typed date can have been from the one meant.
    final reach = switch (cycle) {
      Cycle.once => 36500,
      Cycle.yearly => 183,
      Cycle.monthly => 20,
      Cycle.custom => everyDays < 2 ? 1 : everyDays ~/ 2,
    };
    // [at] is where to look for the charge that [d] was meant to be.
    DateTime? nearest(DateTime d, DateTime at) {
      // What was paid by now can't turn into a charge that is still to come.
      var end = DateTime(at.year, at.month, at.day + reach);
      if (!d.isAfter(today) && end.isAfter(today)) end = today;
      final near = chargesBetween(DateTime(at.year, at.month, at.day - reach), end);
      // Nothing that close: the charge before it is the one that was paid.
      if (near.isEmpty) return d.isAfter(today) ? null : chargesBetween(first, d).lastOrNull;
      int away(DateTime c) => c.difference(at).inHours.abs();
      return near.reduce((a, b) => away(b) < away(a) ? b : a);
    }

    if (corrected) {
      // The earliest mark off the schedule says how far the date was out, and
      // the rest move by as much: the nth old charge becomes the nth new one,
      // rather than each the one it happens to be closest to.
      // [was], the first payment as it had been typed, says it outright.
      int? shift = was == null ? null : DateTime.utc(first.year, first.month, first.day).difference(DateTime.utc(was.year, was.month, was.day)).inDays;
      DateTime? follow(DateTime d) {
        if (chargesBetween(d, d).isNotEmpty) return d;
        if (shift case final n?) return nearest(d, DateTime(d.year, d.month, d.day + n));
        final found = nearest(d, d);
        if (found != null) shift = DateTime.utc(found.year, found.month, found.day).difference(DateTime.utc(d.year, d.month, d.day)).inDays;
        return found;
      }

      final moved = <DateTime, Payment>{};
      // One already on a charge keeps its own amount; the others move in around it.
      bool on(Payment p) => chargesBetween(p.charge, p.charge).isNotEmpty;
      for (final p in [...kept.where(on), ...kept.where((p) => !on(p))]) {
        if (follow(p.charge) case final d?) moved.putIfAbsent(d, () => (charge: d, amount: p.amount, currency: p.currency));
      }
      kept = moved.values.toList()..sort((a, b) => a.charge.compareTo(b.charge));
      if (to != null) {
        to = follow(to) ?? to;
        // Never behind what is written down as paid.
        if (kept.isNotEmpty && kept.last.charge.isAfter(to)) to = kept.last.charge;
      }
    }
    // A skipped charge moves with a date put right; one that no longer falls
    // on a charge day is forgotten.
    final skips = <String>{};
    final shift = was == null ? 0 : DateTime.utc(first.year, first.month, first.day).difference(DateTime.utc(was.year, was.month, was.day)).inDays;
    for (final d in skipped) {
      if (chargesBetween(d, d, withSkipped: true).isNotEmpty) {
        skips.add(d.toIso8601String());
      } else if (corrected) {
        final at = DateTime(d.year, d.month, d.day + shift);
        final near = chargesBetween(DateTime(at.year, at.month, at.day - reach), DateTime(at.year, at.month, at.day + reach), withSkipped: true);
        int away(DateTime c) => c.difference(at).inHours.abs();
        if (near.isEmpty) continue;
        final to = near.reduce((a, b) => away(b) < away(a) ? b : a);
        // What was paid was not skipped.
        if (!kept.any((p) => p.charge == to)) skips.add(to.toIso8601String());
      }
    }
    // One gone past stays so, on whatever day it is now.
    final gone = <DateTime>{};
    for (final d in passed) {
      var now = chargesBetween(d, d, withSkipped: true).firstOrNull;
      if (now == null && corrected) {
        final at = DateTime(d.year, d.month, d.day + shift);
        now = chargesBetween(DateTime(at.year, at.month, at.day - reach), DateTime(at.year, at.month, at.day + reach), withSkipped: true).firstOrNull;
      }
      if (now != null && to != null && now.isBefore(to) && !kept.any((p) => p.charge == now)) gone.add(now);
    }
    return Subscription.fromJson({...toJson(), 'paidTo': to?.toIso8601String(), 'payments': _paid(kept), 'skipped': skips.toList(), 'passed': _days(gone)});
  }

  /// Forgets what it used to cost. Changes of billing stay, at today's price,
  /// and so does what was marked paid.
  Subscription forgetPrices() => Subscription.fromJson({
    ...toJson(),
    'earlier': _earlierJson([
      for (final p in earlier)
        if (p.cycle != null) (until: p.until, amount: amount, currency: currency, cycle: p.cycle, everyDays: p.everyDays, people: people, tax: tax, first: p.first, made: p.made),
    ]),
  });

  /// Whether any past price differs from today's.
  bool get pricedDifferently => earlier.any((p) => p.amount != amount || p.currency != currency || p.people != people || p.tax != tax);

  /// The first charge there ever was, however the date has been moved since.
  DateTime get start => earlier.fold(first, (a, p) => p.first != null && p.first!.isBefore(a) ? p.first! : a);

  /// Every charge up to [today], and any paid ahead, newest first.
  List<({DateTime charge, double amount, String currency, bool paid})> history(DateTime today) {
    final kept = {for (final p in payments) p.charge: p};
    // Skipped ones are listed too, to say so.
    final days = {...chargesBetween(start, today), ...kept.keys, for (final d in skipped) if (chargesBetween(d, d, withSkipped: true).isNotEmpty) d}.toList()..sort((a, b) => b.compareTo(a));
    return [
      for (final d in days)
        if (kept[d] case final p?)
          (charge: d, amount: p.amount, currency: p.currency, paid: true)
        else
          (charge: d, amount: priceOn(d).amount, currency: priceOn(d).currency, paid: d == paidTo && !isSkipped(d)),
    ];
  }

  static List<List<Object>> _paid(List<Payment> v) => [
    for (final p in v) [p.charge.toIso8601String(), p.amount, p.currency],
  ];

  /// How many split the plan equally; [share] is the part that counts here.
  final int people;
  double get share => amount / people * _taxed;

  /// The month the card paying for it runs out, as that month's first day.
  final DateTime? cardEnds;

  /// How early to say that a card is running out.
  static const cardNotice = 45;

  /// The last day of that month, once it is near or past; null before that, or
  /// when no card pays for it any more.
  DateTime? cardRunsOut(DateTime today) {
    final m = cardEnds;
    if (m == null || cancelled != null || payWith != 'Bank card') return null;
    final last = DateTime(m.year, m.month + 1, 0);
    return DateTime.utc(last.year, last.month, last.day).difference(DateTime.utc(today.year, today.month, today.day)).inDays > cardNotice ? null : last;
  }

  /// The day it was cancelled; nothing is charged after it.
  final DateTime? cancelled;

  /// The last day a cancelled one still charges for: the day it was cancelled,
  /// or later if a charge after that was already marked paid.
  DateTime? get _end {
    final c = cancelled;
    final p = paidTo;
    return c == null || p == null || !p.isAfter(c) ? c : p;
  }

  /// What a year of it costs now, in its own currency. A one-time one none.
  double get yearly => switch (cycle) {
    Cycle.monthly => share * 12,
    Cycle.yearly => share,
    Cycle.once => 0,
    Cycle.custom => share * 365 / everyDays,
  };

  /// What would have been charged since it was cancelled, up to yesterday.
  Map<String, double> saved(DateTime today) {
    final c = _end;
    if (c == null) return const {};
    final running = Subscription.fromJson({...toJson(), 'cancelled': null, 'pauses': const <Object>[]});
    return running.totalsBetween(DateTime(c.year, c.month, c.day + 1), DateTime(today.year, today.month, today.day - 1));
  }

  Subscription cancel(DateTime today) => Subscription.fromJson({...toJson(), 'cancelled': today.toIso8601String()});

  /// Taken up again: the time in between counts as a pause.
  Subscription resubscribe(DateTime today) {
    final c = cancelled;
    if (c == null) return this;
    // Just taken up again, so there is nothing to ask about yet.
    final back = Subscription.fromJson({...toJson(), 'cancelled': null, 'checked': today.toIso8601String()});
    final end = _end!;
    if (c == today || !end.isBefore(today)) return back;
    // One paused when it was cancelled only has that pause to end.
    if (back.paused) return back.setPaused(false, today);
    return Subscription.fromJson({...back.toJson(), 'pauses': _encode([...pauses, (from: end, to: today)])});
  }

  /// Past prices, oldest first. [amount] is what it costs now.
  final List<Price> earlier;

  /// What the charge on [d] cost this person, or will. What was marked paid is
  /// what was paid, whatever has been typed since.
  ({double amount, String currency}) priceOn(DateTime d) {
    for (final p in payments) {
      if (p.charge == d) return (amount: p.amount, currency: p.currency);
    }
    return _listPrice(d);
  }

  ({double amount, String currency}) _listPrice(DateTime d) {
    for (final p in earlier) {
      if (d.isBefore(p.until)) return (amount: p.amount / p.people * (1 + p.tax / 100), currency: p.currency);
    }
    return (amount: share, currency: currency);
  }

  /// Whether something charged in the span can't be put into rupees.
  bool lacksRate(DateTime from, DateTime to, Map<String, double> rates) =>
      totalsBetween(from, to).keys.any((c) => c != home && !rates.containsKey(c));

  Set<String> get currenciesUsed => {currency, for (final p in earlier) p.currency, for (final p in payments) p.currency};

  /// The history after the price becomes [to] of [code], or the billing
  /// changes to [often], on [today]. One entry
  /// a day at most, and going back the same day takes it away again.
  List<Price> pricesAfter(double to, String code, DateTime today, {Cycle? often, int? days, int? split, double? charges, DateTime? from, DateTime? made}) {
    final on = made ?? today;
    final heads = split ?? people;
    final next = often ?? cycle;
    final gap = days ?? everyDays;
    bool sameAs(Cycle c, int n) => c == next && (c != Cycle.custom || n == gap);
    final anchor = from ?? first;
    final moved = anchor != first;
    // Stretches that were counted from the first payment as it was keep it.
    final old = !moved
        ? earlier
        : [
            for (final p in earlier)
              if (p.cycle != null && p.first == null) (until: p.until, amount: p.amount, currency: p.currency, cycle: p.cycle, everyDays: p.everyDays, people: p.people, tax: p.tax, first: first, made: p.made) else p,
          ];
    // A change already made today, which may hold until tomorrow, is built on:
    // a second entry ending before it would reorder them when read back.
    if (old.isNotEmpty && !old.last.until.isBefore(today)) {
      final before = old.last;
      final back = before.amount == to && before.currency == code && before.people == heads && before.tax == (charges ?? tax) && sameAs(before.cycle ?? cycle, before.cycle == null ? everyDays : before.everyDays) && (before.first ?? first) == anchor;
      final rest = old.sublist(0, old.length - 1);
      if (back) return rest;
      // The billing changes now, after something else did today: note how it was.
      if (sameAs(cycle, everyDays) && !moved) return old;
      // Already noted, but the billing has now changed again today.
      if (before.cycle != null) {
        return [...rest, (until: before.until, amount: before.amount, currency: before.currency, cycle: before.cycle, everyDays: before.everyDays, people: before.people, tax: before.tax, first: before.first, made: on)];
      }
      return [...rest, (until: before.until, amount: before.amount, currency: before.currency, cycle: cycle, everyDays: everyDays, people: before.people, tax: before.tax, first: moved ? first : null, made: on)];
    }
    final kept = sameAs(cycle, everyDays) && !moved ? null : cycle;
    return [...old, (until: today, amount: amount, currency: currency, cycle: kept, everyDays: everyDays, people: people, tax: tax, first: moved ? first : null, made: on)];
  }

  /// The price is [to] from the charge on [from]; earlier ones keep theirs.
  Subscription priced(double to, DateTime from, {required DateTime today}) => Subscription.fromJson({
    ...toJson(),
    'amount': to,
    'earlier': _earlierJson(pricesAfter(to, currency, from, made: today)),
  });

  /// Whether anything has been charged before [today].
  bool chargedBefore(DateTime today) => chargesBetween(start, DateTime(today.year, today.month, today.day - 1)).isNotEmpty;

  /// The first charge, or the day a trial ends. Date only.
  final DateTime first;
  final Cycle cycle;
  final int everyDays;
  final bool trial;

  /// How many days before each charge to remind, one for each; none is never.
  final List<int> reminders;
  final String category;
  final String payWith;
  final String list;
  final List<Pause> pauses;

  /// A fetched app icon, base64, kept here so it shows offline. Null if none
  /// has been found yet; empty if one was removed by hand.
  final String? logo;

  Subscription withLogo(String? v) => Subscription.fromJson({...toJson(), 'logo': v});

  bool get paused => pauses.isNotEmpty && pauses.last.to == null;

  /// Cancelled or paused on [today] itself, so today's charge is already taken.
  bool stoppedOn(DateTime today) => cancelled == today || (paused && pauses.last.from == today);

  // A charge due on the day of pausing has already been taken, and so has one
  // marked paid ahead.
  bool _pausedOn(DateTime d) =>
      d != paidTo && !payments.any((p) => p.charge == d) && pauses.any((p) => d.isAfter(p.from) && (p.to == null || d.isBefore(p.to!)));

  static DateTime day(DateTime d) => DateTime(d.year, d.month, d.day);

  /// The [n]th charge, counting from 0 at [first]. Months clamp: 31 Jan,
  /// 28 Feb, 31 Mar.
  static DateTime _nth(DateTime first, int n, Cycle cycle, int everyDays) {
    switch (cycle) {
      case Cycle.once:
        return first;
      case Cycle.custom:
        return DateTime(first.year, first.month, first.day + n * everyDays);
      case Cycle.monthly:
      case Cycle.yearly:
        final months = n * (cycle == Cycle.yearly ? 12 : 1);
        final last = DateTime(first.year, first.month + months + 1, 0);
        return DateTime(
          last.year,
          last.month,
          first.day < last.day ? first.day : last.day,
        );
    }
  }

  /// A charge number safely before [from], so long histories aren't walked.
  static int _near(DateTime first, DateTime from, Cycle cycle, int everyDays) {
    final n = switch (cycle) {
      Cycle.once => 0,
      Cycle.custom => everyDays < 1 ? 0 : from.difference(first).inDays ~/ everyDays - 1,
      Cycle.monthly => (from.year - first.year) * 12 + from.month - first.month - 1,
      Cycle.yearly => from.year - first.year - 1,
    };
    return n < 0 ? 0 : n;
  }

  /// Charge days from [from] to [to], both included. Days while paused don't
  /// count, nor do skipped ones unless asked for [withSkipped].
  List<DateTime> chargesBetween(DateTime from, DateTime to, {bool withSkipped = false}) {
    final out = <DateTime>[];
    // A charge due on the day of cancelling has already been taken.
    if (_end case final end? when to.isAfter(end)) to = end;
    var start = from;
    // Each stretch of the past on the schedule it had then.
    for (final p in earlier) {
      if (p.cycle == null || !start.isBefore(p.until)) continue;
      final last = DateTime(p.until.year, p.until.month, p.until.day - 1);
      out.addAll(_charges(p.first ?? first, start, last.isBefore(to) ? last : to, p.cycle!, p.everyDays));
      start = p.until;
    }
    if (!start.isAfter(to)) out.addAll(_charges(first, start, to, cycle, everyDays));
    if (!withSkipped && skipped.isNotEmpty) out.removeWhere(isSkipped);
    // A later mark keeps a cancelled one going, but not for what was never paid.
    if (cancelled case final c? when passed.isNotEmpty) out.removeWhere((d) => d.isAfter(c) && passed.contains(d));
    return out;
  }

  List<DateTime> _charges(DateTime first, DateTime from, DateTime to, Cycle cycle, int everyDays) {
    final out = <DateTime>[];
    for (var n = _near(first, from, cycle, everyDays); ; n++) {
      final d = _nth(first, n, cycle, everyDays);
      if (d.isAfter(to)) break;
      if (!d.isBefore(from) && !_pausedOn(d)) out.add(d);
      if (cycle == Cycle.once || (cycle == Cycle.custom && everyDays < 1)) break;
    }
    return out;
  }

  /// Where a duplicate of this one begins: at its next charge, paused or not.
  /// When a short month has cut that charge short, starting there would keep
  /// the shorter day for good, so it starts when it last fell on its own day,
  /// held back from then so nothing past is counted.
  ({DateTime first, List<Pause> held}) copyStart(DateTime today) {
    final due = setPaused(false, today).next(today);
    if (due == null) return (first: today, held: const []);
    if (due.day == first.day || (cycle != Cycle.monthly && cycle != Cycle.yearly)) return (first: due, held: const []);
    final step = cycle == Cycle.monthly ? 1 : 12;
    for (var back = step; ; back += step) {
      final d = DateTime(due.year, due.month - back, first.day);
      if (d.day == first.day) return (first: d, held: [(from: DateTime(d.year, d.month, d.day - 1), to: due)]);
    }
  }

  DateTime? next(DateTime today) {
    if (paused || cancelled != null) return null;
    if (cycle == Cycle.once) return first.isBefore(today) || isSkipped(first) ? null : first;
    // Far enough to get past every skipped one.
    final span = (cycle == Cycle.custom ? everyDays : 367) * (skipped.length + 1);
    final after = first.isAfter(today) ? first : today;
    final found = chargesBetween(
      today,
      DateTime(after.year, after.month, after.day + span),
    );
    return found.isEmpty ? null : found.first;
  }

  /// What is charged in a span, for each currency it was charged in. A trial's
  /// [first] day is its first paid one.
  Map<String, double> totalsBetween(DateTime from, DateTime to) {
    final count = <({double amount, String currency}), int>{};
    for (final d in chargesBetween(from, to)) {
      final p = priceOn(d);
      count[p] = (count[p] ?? 0) + 1;
    }
    final out = <String, double>{};
    for (final e in count.entries) {
      out[e.key.currency] = (out[e.key.currency] ?? 0) + e.key.amount * e.value;
    }
    return out;
  }

  /// The same as one number; only for a single currency.
  double totalBetween(DateTime from, DateTime to) => totalsBetween(from, to).values.fold(0, (a, b) => a + b);

  /// Charged before [today], and whatever has been marked paid today or ahead.
  Map<String, double> spent(DateTime today) {
    final yesterday = DateTime(today.year, today.month, today.day - 1);
    final paid = paidTo;
    final out = totalsBetween(start, paid != null && paid.isAfter(yesterday) ? paid : yesterday);
    // One ahead that a later mark went past hasn't been spent.
    for (final d in passed) {
      if (!d.isAfter(yesterday)) continue;
      for (final e in totalsBetween(d, d).entries) {
        out[e.key] = (out[e.key] ?? 0) - e.value;
      }
    }
    return out..removeWhere((_, v) => v.abs() < .0001);
  }

  /// Pauses or resumes as of [today]; what was charged before stays.
  Subscription setPaused(bool value, DateTime today) {
    if (value == paused) return this;
    final next = value
        ? [...pauses, (from: today, to: null)]
        : [...pauses.take(pauses.length - 1), (from: pauses.last.from, to: today)];
    return Subscription.fromJson({...toJson(), 'pauses': _encode(next)});
  }

  static List<List<String?>> _encode(List<Pause> v) => [
    for (final p in v) [p.from.toIso8601String(), p.to?.toIso8601String()],
  ];

  Map<String, Object?> toJson() => {
    'id': id,
    'name': name,
    'icon': icon,
    // Whole amounts stay whole numbers in the file.
    'amount': amount == amount.roundToDouble() ? amount.round() : amount,
    'first': first.toIso8601String(),
    'cycle': cycle.name,
    'everyDays': everyDays,
    'trial': trial,
    'reminders': reminders,
    'category': category,
    'payWith': payWith,
    'list': list,
    'pauses': _encode(pauses),
    'logo': logo,
    'currency': currency,
    'people': people,
    'note': note,
    'cancelUrl': cancelUrl,
    'paidTo': paidTo?.toIso8601String(),
    'cancelled': cancelled?.toIso8601String(),
    'cardEnds': cardEnds?.toIso8601String(),
    'payments': _paid(payments),
    'checked': checked?.toIso8601String(),
    'tax': tax,
    'earlier': _earlierJson(earlier),
    if (skipped.isNotEmpty) 'skipped': [for (final d in skipped) d.toIso8601String()],
    if (passed.isNotEmpty) 'passed': [for (final d in passed) d.toIso8601String()],
  };

  static List<List<Object?>> _earlierJson(List<Price> v) => [
    for (final p in v) [p.until.toIso8601String(), p.amount, p.currency, if (p.cycle != null || p.people > 1 || p.tax > 0 || p.first != null) ...[p.cycle?.name, p.everyDays, p.people, p.tax], if (p.first != null || p.cycle != null) p.first?.toIso8601String(), if (p.cycle != null) p.made?.toIso8601String()],
  ];

  factory Subscription.fromJson(Map<String, Object?> j) => Subscription(
    id: j['id']! as String,
    name: j['name']! as String,
    icon: j['icon']! as String,
    amount: (j['amount']! as num).toDouble(),
    currency: j['currency'] as String? ?? 'PKR',
    people: (j['people'] as int? ?? 1).clamp(1, maxPeople),
    note: j['note'] as String? ?? '',
    cancelUrl: j['cancelUrl'] as String? ?? '',
    paidTo: j['paidTo'] == null ? null : day(DateTime.parse(j['paidTo']! as String)),
    cancelled: j['cancelled'] == null ? null : day(DateTime.parse(j['cancelled']! as String)),
    cardEnds: j['cardEnds'] == null ? null : day(DateTime.parse(j['cardEnds']! as String)),
    tax: (j['tax'] as num? ?? 0).toDouble().clamp(0, maxTax).toDouble(),
    checked: j['checked'] == null ? null : day(DateTime.parse(j['checked']! as String)),
    payments: [
      for (final p in j['payments'] as List? ?? const [])
        (charge: day(DateTime.parse((p as List)[0] as String)), amount: (p[1] as num).toDouble(), currency: p[2] as String),
    ]..sort((a, b) => a.charge.compareTo(b.charge)),
    earlier: [
      for (final p in j['earlier'] as List? ?? const [])
        (
          until: day(DateTime.parse((p as List)[0] as String)),
          amount: (p[1] as num).toDouble(),
          currency: p[2] as String,
          cycle: p.length > 3 && p[3] != null ? Cycle.values.byName(p[3] as String) : null,
          everyDays: p.length > 4 ? (p[4] as int).clamp(1, maxDays) : 30,
          people: p.length > 5 ? (p[5] as int).clamp(1, maxPeople) : 1,
          tax: p.length > 6 ? (p[6] as num).toDouble().clamp(0, maxTax).toDouble() : 0,
          first: p.length > 7 && p[7] != null ? day(DateTime.parse(p[7] as String)) : null,
          made: p.length > 8 && p[8] != null ? day(DateTime.parse(p[8] as String)) : null,
        ),
    ]..sort((a, b) => a.until.compareTo(b.until)),
    first: day(DateTime.parse(j['first']! as String)),
    cycle: Cycle.values.byName(j['cycle']! as String),
    everyDays: (j['everyDays'] as int? ?? 30).clamp(1, maxDays),
    // Nothing renews after a one-time charge, whatever an older save says.
    trial: (j['trial'] as bool? ?? false) && j['cycle'] != 'once',
    // Saved before there could be several: one number, -1 for never.
    reminders: (j['reminders'] == null ? null : List<int>.from(j['reminders']! as List)) ??
        switch (j['remindDays'] as int? ?? 1) { < 0 => const [], final d => [d] },
    category: switch (j['category'] as String?) { null || '' => 'Entertainment', final c => c },
    payWith: j['payWith'] as String? ?? 'Bank card',
    list: switch (j['list'] as String?) { null || '' => 'Personal', final l => l },
    logo: j['logo'] as String?,
    skipped: [for (final d in j['skipped'] as List? ?? const []) day(DateTime.parse(d as String))]..sort(),
    // Only ever before the mark, and once each.
    passed: j['paidTo'] == null
        ? const []
        : ({for (final d in j['passed'] as List? ?? const []) day(DateTime.parse(d as String))}.where((d) => d.isBefore(day(DateTime.parse(j['paidTo']! as String)))).toList()..sort()),
    pauses: [
      for (final p in j['pauses'] as List? ?? const [])
        (
          from: day(DateTime.parse((p as List)[0] as String)),
          to: p[1] == null ? null : day(DateTime.parse(p[1] as String)),
        ),
    ],
  );
}

const payments = ['Bank card', 'Wallet', 'Cash'];

const reminderNames = {0: 'On the day', 1: '1 day before', 3: '3 days before', 7: '1 week before'};

String reminderName(int days) => reminderNames[days] ?? '$days days before';

String reminderText(List<int> days) => days.isEmpty ? 'Never' : days.map(reminderName).join(', ');

const months = [
  'January', 'February', 'March', 'April', 'May', 'June', 'July',
  'August', 'September', 'October', 'November', 'December',
];

/// How dates and amounts are written, chosen in Settings. Display only.
bool monthFirst = false;
bool wholeMoney = false;

/// "8 Jan", or "Jan 8".
String shortDate(DateTime d) => _dated(d, months[d.month - 1].substring(0, 3));

/// "8 January", or "January 8".
String longDate(DateTime d) => _dated(d, months[d.month - 1]);

String _dated(DateTime d, String month) => monthFirst ? '$month ${d.day}' : '${d.day} $month';

/// Far above any real rate; anything bigger is a damaged file.
const maxRate = 1000000000;

/// The largest price or budget: a dollar is millions of some currencies.
const maxAmount = 10000000000000;

/// How much of [home] one of each other currency is.
typedef Rates = Map<String, double>;

String _grouped(String digits) => digits.replaceAllMapped(RegExp(r'(\d)(?=(\d{3})+$)'), (m) => '${m[1]},');

/// "Rs 14,249", "$9.99", "AED 40". In [home] unless told otherwise.
/// [exact] keeps the decimals whatever Settings says, as a rate or a question
/// about a price needs.
String money(num v, [String? code, bool exact = false]) {
  final symbol = currencies[code ?? home]?.$1 ?? code ?? home;
  // Rounded as a number first, so nothing is written as "-0".
  final parts = wholeMoney && !exact ? ['${v.round()}', '0'] : v.toStringAsFixed(mils.contains(code ?? home) ? 3 : 2).split('.');
  final number = int.parse(parts[1]) == 0 ? _grouped(parts[0]) : '${_grouped(parts[0])}.${parts[1]}';
  return RegExp(r'[A-Za-z]$').hasMatch(symbol) ? '$symbol $number' : '$symbol$number';
}

/// To what [home] is counted in: whole, hundredths or thousandths.
num inUnits(num v) {
  if (whole.contains(home)) return v.round();
  final per = mils.contains(home) ? 1000 : 100;
  return (v * per).round() / per;
}

String homeMoney(num n) => money(inUnits(n));

/// A rate can be far below one, so it keeps four figures.
String rateText(double r) {
  if (r >= 1) return money(r, null, true);
  final symbol = currencies[home]?.$1 ?? home;
  // Enough places for four figures, never written with an exponent.
  final places = (3 - (log(r) / ln10).floor()).clamp(2, 20);
  final number = r.toStringAsFixed(places).replaceFirst(RegExp(r'\.?0+$'), '');
  return RegExp(r'[A-Za-z]$').hasMatch(symbol) ? '$symbol $number' : '$symbol$number';
}

/// [v] of [code] in [home]; null when there is no rate for it.
num? toHome(num v, String code, Rates rates) {
  if (code == home) return inUnits(v);
  final rate = rates[code];
  return rate == null ? null : inUnits(v * rate);
}

/// Several currencies' amounts as one; a currency with no rate counts 0.
num sumHome(Map<String, double> totals, Rates rates) =>
    inUnits(totals.entries.fold(0.0, (sum, e) => sum + (e.key == home ? e.value : e.value * (rates[e.key] ?? 0))));

/// In [home], or as it is where a rate is missing.
String totalsText(Map<String, double> totals, Rates rates) =>
    totals.keys.every((c) => c == home || rates.containsKey(c))
    ? homeMoney(sumHome(totals, rates))
    : totals.entries.map((e) => money(e.value, e.key)).join(' + ');

/// "Rs 900", or "$9.99 (≈ Rs 2,762)".
String priceText(Subscription s, Rates rates) {
  final own = money(s.share, s.currency);
  final converted = s.currency == home ? null : toHome(s.share, s.currency, rates);
  final text = converted == null ? own : '$own (≈ ${money(converted)})';
  final note = [if (s.people > 1) 'your share', if (s.tax > 0) 'with bank charges'].join(' ');
  return note.isEmpty ? text : '$text, $note';
}
