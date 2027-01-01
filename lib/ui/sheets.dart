/// The drawers over the month: a day, one subscription, and the year.
library;

import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../data/links.dart';
import '../data/plan.dart';
import '../data/store.dart';
import '../data/subscription.dart';
import '../puff/puff.dart';
import 'controls.dart';
import 'extras.dart';
import 'form_screen.dart';
import 'glyph.dart';
import 'parts.dart';
import 'service_icon.dart';
import 'kit.dart';
import 'recap.dart';
import 'theme.dart';
import 'feel.dart';

class DaySheet extends StatelessWidget {
  const DaySheet({super.key, required this.store, required this.date});

  final Store store;
  final DateTime date;

  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: store,
    builder: (context, _) {
      final subs = store.chargeDays(date)[date.day] ?? const <Subscription>[];
      final total = store.dayTotal(date);
      return Floating(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            const Grip(),
            const SizedBox(height: 12),
            Padding(
              padding: const EdgeInsets.only(left: 8, bottom: 12),
              child: Row(
                children: [
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text('${date == store.today ? 'Today, ' : ''}${shortDate(date)}', style: bold.copyWith(fontSize: 20)),
                        Text(
                          '${subs.length} ${subs.length == 1 ? 'charge' : 'charges'}, ${homeMoney(total)}${subs.any((s) => s.lacksRate(date, date, store.rates)) ? ', some without a rate' : ''}',
                          style: dim.copyWith(fontSize: 13, color: soft),
                        ),
                      ],
                    ),
                  ),
                  IconTap(Glyph.close, 'Close', () => Navigator.pop(context)),
                ],
              ),
            ),
            for (var i = 0; i < subs.length; i++)
              Reveal(
                index: i,
                rise: 8,
                child: SubRow(
                  subs[i],
                  rates: store.rates,
                  marks: store.marks(subs[i]),
                  on: date,
                  inSheet: true,
                  note: cycleName(subs[i]),
                  onTap: () => showPuffSheet<void>(context, (_) => SubSheet(store: store, id: subs[i].id)),
                ),
              ),
          ],
        ),
      );
    },
  );
}

class SubSheet extends StatelessWidget {
  const SubSheet({super.key, required this.store, required this.id});

  final Store store;
  final String id;

  /// Which ones are up, the latest last.
  static final showing = <String>[];

  static String _often(Cycle c, int days) => switch (c) {
    Cycle.monthly => 'monthly',
    Cycle.yearly => 'yearly',
    Cycle.once => 'once',
    Cycle.custom => 'every $days days',
  };

  Future<void> _forgetPrices(BuildContext context, String id) async {
    final sure = await showPuffDialog<bool>(
      context,
      (context) => PuffDialog(
        title: 'Clear price history?',
        content: const Text('Past charges will count at the price it has now. Charges you marked paid keep what you paid.'),
        actions: [
          ('Cancel', () => Navigator.pop(context), Kind.plain),
          ('Clear', () => Navigator.pop(context, true), Kind.danger),
        ],
      ),
    );
    if (sure != true) return;
    for (final s in store.items.where((e) => e.id == id)) {
      await store.save(s.forgetPrices());
    }
  }

  /// Takes the charge on [day] out of everything, or puts it back.
  Future<void> _skip(String id, DateTime day, bool skip) async {
    Buzz.pick();
    // Read again: a logo may have landed meanwhile.
    for (final now in store.items.where((e) => e.id == id)) {
      await store.save(skip ? now.skip(day) : now.unskip(day));
    }
  }

  /// Just the price, without the whole form.
  Future<void> _quickPrice(BuildContext context, String id) async {
    Subscription? current() => store.items.where((e) => e.id == id).firstOrNull;
    final s = current();
    if (s == null) return;
    final typed = await showPuffDialog<num>(
      context,
      (context) => NumberDialog(
        title: s.people > 1 ? 'Full price' : 'Price',
        value: s.amount,
        code: s.currency,
        prefix: '${currencies[s.currency]!.$1} ',
        decimal: !whole.contains(s.currency),
        percent: false,
      ),
    );
    // Closed, emptied, or saved as it was.
    if (typed == null || typed <= 0 || typed > maxAmount || typed == s.amount) return;
    var now = current();
    if (now == null) return;
    var changed = false;
    if (now.chargedBefore(store.today)) {
      if (!context.mounted) return;
      final answer = await showPuffDialog<bool>(
        context,
        (context) => PuffDialog(
          title: 'Did the price change?',
          content: Text('${money(s.amount, s.currency, true)} to ${money(typed, s.currency, true)}. If it changed, past charges stay as they were.'),
          actions: [
            ('Cancel', () => Navigator.pop(context), Kind.plain),
            ('Fix a mistake', () => Navigator.pop(context, false), Kind.plain),
            ('It changed', () => Navigator.pop(context, true), Kind.main),
          ],
        ),
      );
      if (answer == null) return;
      changed = answer;
      now = current();
      if (now == null) return;
    }
    Buzz.done();
    await store.save(now.requoted(typed.toDouble(), store.today, changed: changed));
  }

  /// In its own currency when it only ever had one.
  String _spent(Subscription s, DateTime today) {
    final totals = s.spent(today);
    final rates = store.rates;
    final pkr = money(sumHome(totals, rates));
    if (totals.length > 1) {
      final short = totals.keys.any((c) => c != home && !rates.containsKey(c));
      return '≈ $pkr${short ? ', some without a rate' : ''}';
    }
    final code = totals.isEmpty ? s.currency : totals.keys.first;
    final own = money(totals[code] ?? 0, code);
    return code == home || rates[code] == null ? own : '$own (≈ $pkr)';
  }

  /// " (up 22%)", when the two can be compared.
  static String _change(Price before, double now, String code) {
    if (before.currency != code || before.amount <= 0 || before.amount == now) return '';
    final by = ((now - before.amount) * 100 / before.amount).round();
    return by == 0 ? '' : ' (${by > 0 ? 'up' : 'down'} ${by.abs()}%)';
  }

  Widget _group(BuildContext context, List<(String, String)> lines) => Container(
    margin: const EdgeInsets.only(top: 12),
    decoration: BoxDecoration(color: const Color(0x14FFFFFF), borderRadius: corner(8)),
    child: Column(
      children: [
        for (var i = 0; i < lines.length; i++)
          Container(
            constraints: const BoxConstraints(minHeight: 46),
            margin: const EdgeInsets.symmetric(horizontal: 16),
            decoration: i == lines.length - 1
                ? null
                : const BoxDecoration(border: Border(bottom: BorderSide(color: Color(0x1AFFFFFF)))),
            child: Row(
              children: [
                // Not flexible, so the value gets all the rest.
                ConstrainedBox(
                  constraints: BoxConstraints(maxWidth: MediaQuery.sizeOf(context).width * .4),
                  child: Text(lines[i].$1, style: const TextStyle(color: pale, fontSize: 14, fontWeight: FontWeight.w500)),
                ),
                const SizedBox(width: 12),
                Expanded(child: Text(lines[i].$2, style: bold.copyWith(fontSize: 14), textAlign: TextAlign.end)),
              ],
            ),
          ),
      ],
    ),
  );

  @override
  Widget build(BuildContext context) => _Noted(
    id: id,
    child: ListenableBuilder(listenable: store, builder: _details),
  );

  Widget _details(BuildContext context, Widget? _) {
      final found = store.items.where((s) => s.id == id);
      // Deleted from the edit screen: nothing left to show.
      if (found.isEmpty) {
        return Floating(child: Center(child: Text('Deleted', style: bold)));
      }
      final s = found.first;
      final today = store.today;
      final next = s.next(today);
      final away = next == null ? 0 : DateTime.utc(next.year, next.month, next.day)
          .difference(DateTime.utc(today.year, today.month, today.day))
          .inDays;
      return Floating(
        top: 96,
        padding: const EdgeInsets.fromLTRB(16, 12, 16, 16),
        child: Column(
          children: [
            const Grip(),
            const SizedBox(height: 12),
            // Edit moves to a line of its own when text is too large to share one.
            SizedBox(
              width: double.infinity,
              child: Wrap(
              alignment: WrapAlignment.spaceBetween,
              spacing: 8,
              runSpacing: 8,
              crossAxisAlignment: WrapCrossAlignment.center,
              children: [
                if (s.cancelled != null || (next == null && !s.paused))
                  Text(s.cancelled != null ? 'Cancelled' : 'Ended', style: bold.copyWith(fontSize: 14))
                else
                Builder(
                  builder: (pill) => Pill(
                    label: s.paused ? 'Paused, change status' : 'Active, change status',
                    color: const Color(0x1FFFFFFF),
                    onTap: () async {
                      final paused = await pickFrom(pill, const {false: 'Active', true: 'Paused'});
                      if (paused == null) return;
                      // Read again: a logo may have landed while the menu was open.
                      for (final now in store.items.where((e) => e.id == id)) {
                        await store.save(now.setPaused(paused, store.today));
                      }
                    },
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Container(
                          width: 8,
                          height: 8,
                          decoration: BoxDecoration(color: s.paused ? soft : const Color(0xFF4ADE80), shape: BoxShape.circle),
                        ),
                        const SizedBox(width: 8),
                        Text(s.paused ? 'Paused' : 'Active', style: bold.copyWith(fontSize: 14)),
                        const SizedBox(width: 8),
                        const Glyph(Glyph.upDown, size: 14),
                      ],
                    ),
                  ),
                ),
              ],
              ),
            ),
            const SizedBox(height: 12),
            // The price drops to its own line rather than squeeze the name.
            SizedBox(
              width: double.infinity,
              child: Wrap(
                alignment: WrapAlignment.spaceBetween,
                crossAxisAlignment: WrapCrossAlignment.center,
                spacing: 12,
                runSpacing: 4,
                children: [
                  Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Landing(id: s.id, child: ServiceIcon(s.icon, logo: s.logo, name: s.name, size: 52)),
                      const SizedBox(width: 12),
                      Flexible(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(s.name, style: bold.copyWith(fontSize: 20)),
                            Text(s.trial && next != null && next == s.first ? '${cycleName(s)} · trial ends ${shortDate(next)}' : cycleName(s), style: const TextStyle(color: pale, fontSize: 13, fontWeight: FontWeight.w500)),
                          ],
                        ),
                      ),
                    ],
                  ),
                  // The price is also the way to change it.
                  Press(
                    onTap: () => _quickPrice(context, s.id),
                    label: 'Change price, ${money(s.share, s.currency)}',
                    radius: 8,
                    child: ExcludeSemantics(
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Flexible(child: FittedBox(fit: BoxFit.scaleDown, child: Text(money(s.share, s.currency), style: bold.copyWith(fontSize: 24, fontFeatures: figures)))),
                          const SizedBox(width: 6),
                          const Glyph(Glyph.pencil, size: 14, color: soft),
                        ],
                      ),
                    ),
                  ),
                ],
              ),
            ),
            // Under the name, and all of it.
            if (s.note.trim().isNotEmpty)
              Padding(
                padding: const EdgeInsets.only(top: 8),
                child: SizedBox(width: double.infinity, child: Text(s.note.trim(), style: const TextStyle(color: pale, fontSize: 14, fontWeight: FontWeight.w500))),
              ),
            // More room when the date pill stands above its button.
            SizedBox(height: next != null && !s.isPaid(next) ? 20 : 12),
            Row(
              children: [
                if (next != null) ...[
                  Expanded(
                    child: s.isPaid(next)
                        ? BigButton('Mark as not paid', height: 48, fontSize: 14, color: raised, textColor: ink, onTap: () {
                            Buzz.pick();
                            store.markUnpaid(s.id, next);
                          })
                        // The date rides the button's top edge, so the words never grow.
                        : Stack(
                            clipBehavior: Clip.none,
                            alignment: Alignment.topCenter,
                            fit: StackFit.passthrough,
                            children: [
                              BigButton('Mark paid', said: 'Mark ${shortDate(next)} as paid', height: 48, fontSize: 14, glyph: Glyph.check, onTap: () {
                            Buzz.done();
                            store.markPaid(s.id, next);
                          }),
                              Positioned(
                                top: -10,
                                // It says nothing the button doesn't, and takes no taps from it.
                                child: IgnorePointer(
                                  child: ExcludeSemantics(
                                    child: Container(
                                      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
                                      decoration: BoxDecoration(color: ink, borderRadius: corner(6)),
                                      child: Text(shortDate(next), style: bold.copyWith(fontSize: 11, color: bg)),
                                    ),
                                  ),
                                ),
                              ),
                            ],
                          ),
                  ),
                  const SizedBox(width: 8),
                ],
                Expanded(
                  child: BigButton(
                    'Edit',
                    height: 48,
                    fontSize: 14,
                    color: raised,
                    textColor: ink,
                    onTap: () => Navigator.push(
                      context,
                      MaterialPageRoute<void>(settings: const RouteSettings(name: 'form'), builder: (_) => FormScreen(store: store, existing: s)),
                    ),
                  ),
                ),
              ],
            ),
            _group(context, [
              ('Amount', money(s.amount, s.currency)),
              if (s.people > 1) ('Split between', '${s.people} people'),
              if (s.tax > 0) ('Bank charges', percent(s.tax)),
              if (s.people > 1 || s.tax > 0) (s.people > 1 ? 'Your share' : 'You pay', money(s.share, s.currency)),
              if (s.currency != home) ...[
                ('In $home', store.rates[s.currency] == null ? 'No rate yet' : '≈ ${money(store.inHome(s, s.share))}'),
                if (store.rates[s.currency] case final rate?) ('Rate', '1 ${s.currency} = ${rateText(rate)}'),
              ],
              (
                'Next payment',
                next == null
                    ? '—'
                    : '${shortDate(next)} (${s.isPaid(next) ? 'paid' : away == 0 ? 'today' : away == 1 ? 'tomorrow' : 'in $away days'})',
              ),
              ('Total spent', _spent(s, today)),
              if (s.cancelled case final d?) ...[
                ('Cancelled', '${shortDate(d)} ${d.year}'),
                ('Saves a year', totalsText({s.currency: s.yearly}, store.rates)),
                ('Saved so far', totalsText(s.saved(today), store.rates)),
              ] else
                ('Reminders', reminderText(s.reminders)),
            ]),
            if (s.earlier.isNotEmpty)
              _group(context, [
                ('Price now', '${money(s.amount, s.currency)}${s.people > 1 ? ' ÷ ${s.people}' : ''}${_change(s.earlier.last, s.amount, s.currency)}'),
                for (final p in s.earlier.reversed) ('Until ${shortDate(p.until)} ${p.until.year}', '${money(p.amount, p.currency)}${p.people > 1 ? ' ÷ ${p.people}' : ''}${p.cycle == null ? '' : ' ${_often(p.cycle!, p.everyDays)}'}'),
              ]),
            if (s.pricedDifferently)
              TextTap('Clear price history', onTap: () => _forgetPrices(context, s.id)),
            _group(context, [
              ('Category', s.category),
              ('Pay with', s.payWith),
              if (s.cardEnds case final m? when s.payWith == 'Bank card')
                ('Card expires', '${months[m.month - 1]} ${m.year}${switch (s.cardRunsOut(today)) { null => '', final last when last.isBefore(today) => ', expired', _ => ', soon' }}'),
            ]),
            _group(context, [('List', s.list)]),
            PaymentHistory(s, today: today, store: store),
            const SizedBox(height: 12),
            ActionRows([
              if (webLink(s.cancelUrl) case final link?) ('Cancel on ${siteName(link)}', () => openOrCopy(context, link), danger),
              if (next != null && !s.isPaid(next) && s.cycle != Cycle.once) ('Skip the ${shortDate(next)} charge', () => _skip(s.id, next, true), ink),
              // Offered until a month after the day it was for.
              if (s.skipped.isNotEmpty && !s.skipped.last.isBefore(DateTime(today.year, today.month, today.day - 31)))
                ('Undo skip of ${shortDate(s.skipped.last)}', () => _skip(s.id, s.skipped.last, false), ink),
              ('Duplicate', () => openForm(context, store, copy: s), ink),
              if (s.cancelled != null || s.cycle != Cycle.once)
                (
                  s.cancelled == null ? "I've cancelled it" : "I've subscribed again",
                  () {
                    s.cancelled == null ? Buzz.gone() : Buzz.pick();
                    // Read again: a logo may have landed meanwhile.
                    for (final now in store.items.where((e) => e.id == id)) {
                      store.save(now.cancelled == null ? now.cancel(store.today) : now.resubscribe(store.today));
                    }
                  },
                  ink,
                ),
            ]),
          ],
        ),
      );
  }
}

class _Noted extends StatefulWidget {
  const _Noted({required this.id, required this.child});

  final String id;
  final Widget child;

  @override
  State<_Noted> createState() => _NotedState();
}

class _NotedState extends State<_Noted> {
  var _up = false;
  Animation<double>? _time;

  // Off the list as soon as it starts to leave, not once it has gone.
  void _note(bool up) {
    if (up == _up) return;
    _up = up;
    if (up) return SubSheet.showing.add(widget.id);
    final at = SubSheet.showing.lastIndexOf(widget.id);
    if (at >= 0) SubSheet.showing.removeAt(at);
  }

  void _turned(AnimationStatus s) => _note(s == AnimationStatus.forward || s == AnimationStatus.completed);

  @override
  void initState() {
    super.initState();
    _note(true);
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _time?.removeStatusListener(_turned);
    _time = ModalRoute.of(context)?.animation?..addStatusListener(_turned);
  }

  @override
  void dispose() {
    _time?.removeStatusListener(_turned);
    _note(false);
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => widget.child;
}

/// Which notifications are coming, and when they arrive.
class RemindersSheet extends StatelessWidget {
  const RemindersSheet({super.key, required this.store});

  final Store store;

  /// With the year once it is far off.
  String _date(DateTime d) => '${shortDate(d)}${d.difference(store.today).inDays > 330 ? ' ${d.year}' : ''}';

  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: store,
    builder: (context, _) {
      final on = store.remindersOn;
      final plan = on ? planReminders(store.items, store.now, minute: store.remindAt, rates: store.rates, snoozes: store.snoozes, showPrice: store.priceInReminders, countdown: store.trialCountdown).take(20).toList() : const <Planned>[];
      final time = timeOf(store.remindAt).format(context);
      return Floating(
        top: 96,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            const Grip(),
            const SizedBox(height: 8),
            const SheetTitle('Reminders'),
            NotificationControls(store: store, radius: 8),
            const SizedBox(height: 16),
            Text('Coming up', style: bold.copyWith(fontSize: 16)),
            const SizedBox(height: 8),
            if (plan.isEmpty)
              Text(on ? 'Nothing yet. Turn on a reminder in a subscription.' : 'Notifications are off', style: dim),
            for (var i = 0; i < plan.length; i++)
              Reveal(
                // Two can share a moment: today's charge and next week's.
                key: ValueKey((plan[i].sub.id, plan[i].at, plan[i].title)),
                index: i,
                rise: 8,
                child: ConstrainedBox(
                  constraints: const BoxConstraints(minHeight: 56),
                  child: Row(
                    children: [
                      ServiceIcon(plan[i].sub.icon, logo: plan[i].sub.logo, name: plan[i].sub.name, size: 36),
                      const SizedBox(width: 12),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            // By the day it charges: "tomorrow" is only true when the reminder arrives.
                            Text(plan[i].card ? plan[i].title : '${plan[i].sub.name} ${plan[i].sub.trial && plan[i].charge == plan[i].sub.first ? 'trial ends' : 'charges'} ${_date(plan[i].charge)}', style: bold.copyWith(fontSize: 14)),
                            Text('Reminds ${_date(plan[i].at)}, $time, ${plan[i].body}', style: dim.copyWith(fontSize: 13)),
                          ],
                        ),
                      ),
                    ],
                  ),
                ),
              ),
          ],
        ),
      );
    },
  );
}

const _hues = [
  Color(0xFF5EEAD4), Color(0xFFFB923C), Color(0xFF60A5FA), Color(0xFFF472B6), Color(0xFFA78BFA), Color(0xFFFACC15),
  Color(0xFF4ADE80), Color(0xFFF87171), Color(0xFF22D3EE), Color(0xFFC2A57A), Color(0xFFE879F9), Color(0xFFCBD5E1),
];

class Insights extends StatefulWidget {
  const Insights({super.key, required this.store});

  final Store store;

  @override
  State<Insights> createState() => _InsightsState();
}

class _InsightsState extends State<Insights> {
  late var _year = widget.store.today.year;
  var _by = 'Category';
  /// By name, so it is still the one picked in another year.
  String? _picked;

  Widget _card(String title, String value, String note) => Expanded(
    child: Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(color: const Color(0x14FFFFFF), borderRadius: corner(8)),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(title, style: const TextStyle(color: pale, fontSize: 13, fontWeight: FontWeight.w500)),
          const SizedBox(height: 12),
          FittedBox(child: RollingNumber(value, style: bold.copyWith(fontSize: 20, color: ink))),
          const SizedBox(height: 12),
          Text(note, style: dim),
        ],
      ),
    ),
  );

  Widget _choice<T>(String label, Map<T, String> options, ValueChanged<T> onPick) => Builder(
    builder: (pill) => Pill(
      label: label,
      color: const Color(0x1AFFFFFF),
      onTap: () async {
        final v = await pickFrom<T>(pill, options);
        if (v != null && mounted) setState(() => onPick(v));
      },
      child: Row(
        children: [
          Text(label, style: const TextStyle(fontSize: 14, fontWeight: FontWeight.w500)),
          const SizedBox(width: 4),
          const Glyph(Glyph.upDown, size: 14),
        ],
      ),
    ),
  );

  @override
  Widget build(BuildContext context) => ListenableBuilder(listenable: widget.store, builder: (context, _) => _sheet(context));

  Widget _sheet(BuildContext context) {
    final from = DateTime(_year);
    final to = DateTime(_year, 12, 31);
    final groups = <String, num>{};
    for (final s in widget.store.shown) {
      final t = widget.store.homeBetween(s, from, to);
      final key = switch (_by) { 'Pay with' => s.payWith, 'List' => s.list, _ => s.category };
      if (t > 0) groups[key] = (groups[key] ?? 0) + t;
    }
    final sorted = groups.entries.toList()..sort((a, b) => b.value.compareTo(a.value));
    final total = sorted.fold<num>(0, (sum, e) => sum + e.value);
    // A list's or category's own colour, where it has one.
    final chosen = switch (_by) { 'List' => widget.store.tints(Group.list), 'Category' => widget.store.tints(Group.category), _ => const <String, String>{} };
    // The rest keep clear of the colours picked.
    final own = [for (final e in sorted) tintColours[chosen[e.key]]];
    final free = [for (final hue in _hues) if (!own.contains(hue)) hue];
    var spare = 0;
    final hues = [for (final colour in own) colour ?? free[spare++ % free.length]];
    final monthly = [for (var m = 1; m <= 12; m++) widget.store.monthTotal(DateTime(_year, m))];
    var peak = 0;
    for (var i = 1; i < 12; i++) {
      if (monthly[i] > monthly[peak]) peak = i;
    }
    final today = widget.store.today;
    final active = widget.store.shown.where((s) => s.next(today) != null).toList();
    final trials = active.where((s) => s.trial && s.next(today) == s.first).length;
    final subs = active.length - trials;
    final picked = sorted.isEmpty ? null : sorted.firstWhere((e) => e.key == _picked, orElse: () => sorted.first);
    final list = widget.store.list;
    String share(num v) => '${(v * 100 / total).round()}%';

    return Floating(
      top: 56,
      color: cell,
      padding: const EdgeInsets.fromLTRB(16, 12, 16, 16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Grip(),
          const SizedBox(height: 8),
          const SheetTitle('Insights'),
          const SizedBox(height: 8),
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Flexible(child: FittedBox(fit: BoxFit.scaleDown, child: _choice<int>('$_year', {for (var y = today.year - 2; y <= today.year + 2; y++) y: '$y'}, (v) => _year = v))),
              Flexible(child: FittedBox(fit: BoxFit.scaleDown, child: _choice<String>(_by, const {'Category': 'Category', 'Pay with': 'Pay with', 'List': 'List'}, (v) {
                _by = v;
                _picked = null;
              }))),
            ],
          ),
          const SizedBox(height: 8),
          Text(
            '$subs active ${subs == 1 ? 'subscription' : 'subscriptions'}${trials == 0 ? '' : ' and $trials ${trials == 1 ? 'trial' : 'trials'}'}${list == null ? '' : ' in $list'}',
            style: dim.copyWith(fontSize: 13, fontWeight: FontWeight.w500),
          ),
          const SizedBox(height: 12),
          if (widget.store.missingRate) const Text('Some prices have no rate yet and are left out', style: dim),
          if (picked == null)
            Padding(
              padding: const EdgeInsets.all(24),
              child: Center(child: Text(widget.store.missingRate ? 'Nothing to count yet' : 'Nothing charges this year', style: dim)),
            )
          else ...[
            Center(
              child: SizedBox(
                width: 180,
                height: 180,
                child: Semantics(
                  label: 'Spending by $_by: ${sorted.map((e) => '${e.key} ${share(e.value)}').join(', ')}',
                  child: TweenAnimationBuilder<double>(
                    key: ValueKey('$_year $_by'),
                    tween: Tween(begin: 0, end: 1),
                    duration: Puff.off(context) ? Duration.zero : Puff.reveal,
                    curve: Puff.expo,
                    builder: (_, t, child) => CustomPaint(
                      painter: _Donut([for (final e in sorted) e.value / total], hues, t),
                      child: child,
                    ),
                    child: ExcludeSemantics(
                      // Kept inside the ring, both lines shrinking at large text sizes.
                      child: Center(
                        child: SizedBox(
                          width: 116,
                          child: Column(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              FittedBox(fit: BoxFit.scaleDown, child: Text(picked.key, style: bold.copyWith(fontSize: 16), maxLines: 1)),
                              FittedBox(fit: BoxFit.scaleDown, child: Text('${homeMoney(picked.value)} · ${share(picked.value)}', style: dim.copyWith(fontSize: 13, fontWeight: FontWeight.w500))),
                            ],
                          ),
                        ),
                      ),
                    ),
                  ),
                ),
              ),
            ),
            const SizedBox(height: 12),
            for (var i = 0; i < sorted.length; i++)
              Reveal(
                index: i,
                rise: 8,
                child: Semantics(
                  selected: sorted[i].key == picked.key,
                  child: Press(
                  onTap: () {
                    Buzz.pick();
                    setState(() => _picked = sorted[i].key);
                  },
                  label: '${sorted[i].key}, ${share(sorted[i].value)}',
                  radius: 8,
                  child: ExcludeSemantics(child: Ink(
                    padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 8),
                    decoration: BoxDecoration(color: sorted[i].key == picked.key ? const Color(0x14FFFFFF) : null, borderRadius: corner(8)),
                    child: Row(
                      children: [
                        Container(width: 10, height: 10, decoration: BoxDecoration(color: hues[i], shape: BoxShape.circle)),
                        const SizedBox(width: 12),
                        Expanded(child: Text(sorted[i].key, maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(fontSize: 14, fontWeight: FontWeight.w500))),
                        const SizedBox(width: 8),
                        // The ring says it too, so at large text the name gets the room.
                        if (MediaQuery.textScalerOf(context).scale(14) <= 18) ...[
                          Text(share(sorted[i].value), style: const TextStyle(color: soft, fontSize: 14, fontWeight: FontWeight.w500)),
                          const SizedBox(width: 8),
                        ],
                        SizedBox(
                          width: math.max(94, MediaQuery.sizeOf(context).width * .28),
                          child: FittedBox(fit: BoxFit.scaleDown, alignment: Alignment.centerRight, child: Text(homeMoney(sorted[i].value), style: bold.copyWith(fontSize: 14, fontFeatures: figures))),
                        ),
                      ],
                    ),
                  ),
                  )),
                ),
              ),
          ],
          if (picked != null) ...[
            const SizedBox(height: 16),
            SpendBars(key: ValueKey(_year), amounts: monthly, now: _year == today.year ? today.month : null),
          ],
          const Spacer(),
          const SizedBox(height: 12),
          if (picked != null && _year <= today.year)
            Center(child: TextTap('Share a $_year recap', onTap: () => showRecap(context, widget.store, _year))),
          Row(
            children: [
              _card('Yearly forecast', homeMoney(total), total > 0 ? 'Peak: ${months[peak]}' : 'No charges'),
              const SizedBox(width: 12),
              _card('Average month', homeMoney(total / 12), '$subs ${subs == 1 ? 'subscription' : 'subscriptions'}'),
            ],
          ),
        ],
      ),
    );
  }
}

/// A ring of round-ended arcs with small gaps, from twelve o'clock.
class _Donut extends CustomPainter {
  _Donut(this.parts, this.hues, this.grown);

  final List<double> parts;
  final List<Color> hues;
  final double grown;

  @override
  void paint(Canvas canvas, Size size) {
    final rect = Rect.fromCircle(center: size.center(Offset.zero), radius: 72);
    const full = math.pi * 2;
    // Each round end reaches half the stroke past its arc.
    const cap = 7 / 72;
    var from = -math.pi / 2;
    for (var i = 0; i < parts.length; i++) {
      final sweep = parts[i] * full * grown;
      // Too thin for round ends, which would lie over its neighbours. Judged
      // by the full slice, so the ends don't change while the ring grows.
      final thin = parts.length > 1 && parts[i] * full <= (cap + .02) * 2;
      final gap = parts.length == 1 ? 0.0 : thin ? math.min(.01, sweep / 4) : cap + .02;
      canvas.drawArc(
        rect,
        from + gap,
        math.max(sweep - gap * 2, .001),
        false,
        Paint()
          ..style = PaintingStyle.stroke
          ..strokeWidth = 14
          ..strokeCap = thin ? StrokeCap.butt : StrokeCap.round
          ..color = hues[i],
      );
      from += sweep;
    }
  }

  @override
  bool shouldRepaint(_Donut old) => old.grown != grown || old.parts.join() != parts.join() || old.hues.join() != hues.join();
}
