/// The home screen: the month, what it costs, and every subscription.
library;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../data/store.dart';
import '../data/subscription.dart';
import '../puff/puff.dart';
import 'cancelled.dart';
import 'extras.dart';
import 'form_screen.dart';
import 'glyph.dart';
import 'lock.dart';
import 'parts.dart';
import 'qol.dart';
import 'service_icon.dart';
import 'settings_screen.dart';
import 'sheets.dart';
import 'swipe.dart';
import 'kit.dart';
import 'theme.dart';
import 'toast.dart';

class MonthScreen extends StatefulWidget {
  const MonthScreen({super.key, required this.store});

  final Store store;

  @override
  State<MonthScreen> createState() => _MonthScreenState();
}

class _MonthScreenState extends State<MonthScreen> with WidgetsBindingObserver {
  late var _month = DateTime(store.today.year, store.today.month);
  var _direction = 0;
  late var _today = store.today;

  /// What has already arrived, so scrolling back doesn't replay it.
  final _seen = <Object>{};
  var _settled = false;

  Store get store => widget.store;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    WidgetsBinding.instance.addPostFrameCallback((_) => _settled = true);
    store.opening.addListener(_fromReminder);
    store.shortcut.addListener(_fromShortcut);
    appLocked.addListener(_waiting);
    // It may have been tapped before this screen was there.
    WidgetsBinding.instance.addPostFrameCallback((_) {
      _waiting();
    });
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    store.opening.removeListener(_fromReminder);
    store.shortcut.removeListener(_fromShortcut);
    appLocked.removeListener(_waiting);
    super.dispose();
  }

  /// The day may have changed while away.
  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state != AppLifecycleState.resumed) return;
    setState(() {
      // Looking at "this month" keeps looking at it when the month turns.
      if (_month == DateTime(_today.year, _today.month)) {
        _month = DateTime(store.today.year, store.today.month);
      }
      _today = store.today;
    });
  }

  void _go(int by) {
    if (by != 0) HapticFeedback.selectionClick();
    setState(() {
      _direction = by.sign;
      _seen.removeWhere((id) => id is DateTime || id is (DateTime, int));
      _month = DateTime(_month.year, _month.month + by);
    });
  }

  int _monthsTo(DateTime to) => (to.year - _month.year) * 12 + to.month - _month.month;

  Future<void> _jump() async {
    final to = await showPuffDialog<DateTime>(context, (_) => MonthPicker(shown: _month, now: store.today));
    if (to != null && mounted) _go(_monthsTo(to));
  }

  Future<void> _sortBy(BuildContext anchor) async {
    final by = await pickFrom<String>(anchor, Store.sorts, current: store.sort);
    if (by == null || !mounted || by == store.sort) return;
    // The rows arrive again, one after another, in their new places.
    _settled = false;
    _seen.removeWhere((id) => id is (String, String));
    // The list is rebuilt when the choice has been written.
    await store.setSort(by);
    WidgetsBinding.instance.addPostFrameCallback((_) => _settled = true);
  }

  /// What was tapped while locked is done once it opens.
  void _waiting() {
    // The shortcut first: it clears the screen, and a reminder opens on top.
    _fromShortcut();
    _fromReminder();
  }

  void _fromShortcut() {
    final which = store.shortcut.value;
    if (which == null || !mounted || appLocked.value) return;
    store.shortcut.value = null;
    if (which == 'add') {
      openForm(context, store);
    } else {
      // A half-filled form stays where it is.
      Navigator.popUntil(context, (route) => route.isFirst || route.settings.name == 'form');
      _done();
      _go(_monthsTo(store.today));
    }
  }

  void _fromReminder() {
    final id = store.opening.value;
    if (id == null || !mounted || appLocked.value) return;
    store.opening.value = null;
    // Already the one on show, however it was opened.
    if (store.indexOf(id) < 0 || SubSheet.showing.lastOrNull == id) return;
    // On top of whatever is open, so a half-filled form is not lost.
    _sheet((_) => SubSheet(store: store, id: id));
  }

  /// The ones picked, while several are being dealt with.
  final _picked = <String>{};

  void _pick(String id) => setState(() => _picked.contains(id) ? _picked.remove(id) : _picked.add(id));

  List<Subscription> get _chosen => [for (final s in store.items) if (_picked.contains(s.id)) s];

  void _done() {
    // What was under the pick bar is something else now.
    holdTaps();
    setState(_picked.clear);
  }

  Future<void> _pauseAll(bool pause) async {
    final changed = [for (final s in _chosen) s.setPaused(pause, store.today)];
    _done();
    await store.saveAll(changed);
  }

  Future<void> _moveAll(BuildContext anchor) async {
    final to = await pickFrom<String>(anchor, {for (final l in store.groups(Group.list)) l: l});
    if (to == null || !mounted) return;
    final changed = [for (final s in _chosen) Subscription.fromJson({...s.toJson(), 'list': to})];
    _done();
    await store.saveAll(changed);
  }

  /// No question first: the message that follows takes it back.
  Future<void> _deleteAll() async {
    final gone = [for (final s in _chosen) (s, store.indexOf(s.id))];
    if (gone.isEmpty) return;
    _done();
    final mark = store.renameMark;
    showUndo(gone.length == 1 ? '${gone.first.$1.name} deleted' : '${gone.length} subscriptions deleted', () => store.putBackAll(gone, since: mark));
    await store.removeAll({for (final g in gone) g.$1.id});
  }

  Widget _pickBar(List<Subscription> all) => Padding(
    padding: const EdgeInsets.fromLTRB(20, 8, 8, 0),
    child: Row(
      children: [
        IconTap(Glyph.close, 'Stop selecting', _done),
        const SizedBox(width: 8),
        Expanded(child: Text('${_picked.length} selected', style: bold.copyWith(fontSize: 16))),
        TextTap('Select all', onTap: () => setState(() => _picked.addAll([for (final s in all) s.id]))),
      ],
    ),
  );

  Widget _pickActions() {
    final pause = _chosen.any((s) => !s.paused);
    Widget button(String text, VoidCallback onTap, {Color color = raised, Color textColor = ink}) =>
        Expanded(child: BigButton(text, color: color, textColor: textColor, fontSize: 14, onTap: onTap));
    return Row(
      children: [
        button(pause ? 'Pause' : 'Resume', () => _pauseAll(pause)),
        const SizedBox(width: 8),
        Expanded(
          child: Builder(
            builder: (anchor) => BigButton('Move', color: raised, textColor: ink, fontSize: 14, onTap: () => _moveAll(anchor)),
          ),
        ),
        const SizedBox(width: 8),
        button('Delete', _deleteAll, textColor: danger),
      ],
    );
  }

  void _sheet(WidgetBuilder builder) => showPuffSheet<void>(context, builder);

  void _open(Subscription s) => _sheet((_) => SubSheet(store: store, id: s.id));

  /// What a swipe on a row offers.
  List<SwipeAction> _actions(Subscription s) => [
    (
      label: s.paused ? 'Resume' : 'Pause',
      color: raised,
      textColor: ink,
      onTap: () {
        // Read again: a logo may have landed since the row was built.
        for (final now in store.items.where((e) => e.id == s.id)) {
          store.save(now.setPaused(!now.paused, store.today));
        }
      },
    ),
    (
      label: 'Edit',
      color: accent,
      textColor: onAccent,
      onTap: () {
        for (final now in store.items.where((e) => e.id == s.id)) {
          Navigator.push(context, MaterialPageRoute<void>(settings: const RouteSettings(name: 'form'), builder: (_) => FormScreen(store: store, existing: now)));
        }
      },
    ),
  ];

  @override
  Widget build(BuildContext context) => Scaffold(
    body: SafeArea(
      child: ListenableBuilder(
        listenable: store,
        builder: (context, _) {
          final all = store.listed();
          // Gone, or filtered away: no longer picked.
          _picked.retainAll({for (final s in all) s.id});
          final picking = _picked.isNotEmpty;
          return PopScope(
            // Back stops the picking before it leaves.
            canPop: !picking,
            onPopInvokedWithResult: (popped, _) {
              if (!popped) _done();
            },
            child: Stack(
            children: [
              Column(
                children: [
                  // The header stays put; the month scrolls under it.
                  if (picking) _pickBar(all) else Padding(
                    padding: const EdgeInsets.fromLTRB(20, 8, 8, 0),
                    child: Row(
                      children: [
                        // Takes what the buttons leave, so a long name is cut short.
                        Expanded(child: Align(alignment: Alignment.centerLeft, child: _listMenu())),
                        IconTap(Glyph.search, 'Search', () => _sheet((_) => _Search(store: store, onOpen: _open))),
                        IconTap(Glyph.bell, 'Reminders', () => _sheet((_) => RemindersSheet(store: store))),
                        IconTap(Glyph.bars, 'Insights', () => _sheet((_) => Insights(store: store))),
                        IconTap(Glyph.sliders, 'Settings', () => Navigator.push(context, MaterialPageRoute<void>(builder: (_) => SettingsScreen(store: store)))),
                      ],
                    ),
                  ),
                  Expanded(
                    child: FadeTop(child: ListView(
                      scrollCacheExtent: const ScrollCacheExtent.pixels(0),
                      padding: const EdgeInsets.fromLTRB(20, 0, 20, 100),
                      children: [
                        const SizedBox(height: 8),
                        // The total and the calendar turn together.
                        TurnSwipe(
                          onTurn: _go,
                          child: Column(children: [_head(all), const SizedBox(height: 16), _calendar(context)]),
                        ),
                        if (store.unreadable > 0)
                          Container(
                            margin: const EdgeInsets.only(top: 24),
                            padding: const EdgeInsets.all(16),
                            decoration: BoxDecoration(color: card, borderRadius: BorderRadius.circular(20)),
                            child: Text(
                              "Some saved subscriptions couldn't be read. They are set aside, not deleted. Restore a backup to get them back.",
                              style: bold.copyWith(fontSize: 14, color: danger),
                            ),
                          ),
                        if (!picking) UseCard(store: store, onNo: (id) => _sheet((_) => SubSheet(store: store, id: id))),
                        if (all.isNotEmpty) ...[
                          const SizedBox(height: 24),
                          // The order goes under the title when large text leaves no room.
                          SizedBox(
                            width: double.infinity,
                            child: Wrap(
                              alignment: WrapAlignment.spaceBetween,
                              crossAxisAlignment: WrapCrossAlignment.center,
                              spacing: 8,
                              children: [
                                // Its own words to a screen reader, apart from the button.
                                Semantics(
                                  container: true,
                                  header: true,
                                  child: Text.rich(
                                    TextSpan(children: [
                                      TextSpan(text: 'All subscriptions', style: bold.copyWith(fontSize: 16)),
                                      TextSpan(text: '  ${all.length}', style: dim.copyWith(fontSize: 13, fontWeight: FontWeight.w500)),
                                    ]),
                                  ),
                                ),
                                Builder(
                                  builder: (anchor) => Press(
                                    onTap: () => _sortBy(anchor),
                                    label: 'Sort by ${Store.sorts[store.sort]}',
                                    radius: 12,
                                    child: ExcludeSemantics(
                                      child: ConstrainedBox(
                                        constraints: const BoxConstraints(minHeight: 44),
                                        child: Row(
                                          mainAxisSize: MainAxisSize.min,
                                          children: [
                                            Flexible(child: Text(Store.sorts[store.sort]!, style: dim.copyWith(fontSize: 13))),
                                            const SizedBox(width: 4),
                                            const Glyph(Glyph.upDown, size: 14),
                                          ],
                                        ),
                                      ),
                                    ),
                                  ),
                                ),
                              ],
                            ),
                          ),
                          const SizedBox(height: 4),
                          for (var i = 0; i < all.length; i++)
                            Reveal(
                              key: ValueKey((store.sort, all[i].id)),
                              id: (store.sort, all[i].id),
                              seen: _seen,
                              index: _settled ? 0 : i,
                              rise: _settled ? Puff.scrollRise : Puff.rise,
                              child: picking
                                  ? SubRow(all[i], rates: store.rates, note: rowNote(all[i], store.today), picked: _picked.contains(all[i].id), soon: chargesSoon(all[i], store.today), onTap: () => _pick(all[i].id))
                                  : SwipeRow(
                                      actions: _actions(all[i]),
                                      child: SubRow(all[i], rates: store.rates, note: rowNote(all[i], store.today), soon: chargesSoon(all[i], store.today), onTap: () => _open(all[i]), onLongPress: () => _pick(all[i].id)),
                                    ),
                            ),
                        ],
                        if (store.cancelled.isNotEmpty)
                          Padding(padding: const EdgeInsets.only(top: 16), child: CancelledRow(store: store)),
                      ],
                    ),
                  )),
                ],
              ),
              const Positioned(
                left: 0,
                right: 0,
                bottom: 0,
                height: 120,
                child: IgnorePointer(
                  child: DecoratedBox(
                    decoration: BoxDecoration(
                      gradient: LinearGradient(
                        begin: Alignment.topCenter,
                        end: Alignment.bottomCenter,
                        colors: [Color(0x001C1C1E), bg],
                        stops: [0, .7],
                      ),
                    ),
                  ),
                ),
              ),
              Positioned(
                left: 20,
                right: 20,
                bottom: 20,
                child: picking ? Reveal(key: const ValueKey('picking'), rise: 8, child: _pickActions()) : Reveal(
                  index: 2,
                  child: BigButton(
                    'Add subscription',
                    glyph: Glyph.plus,
                    shadow: true,
                    onTap: () => openForm(context, store),
                  ),
                ),
              ),
            ],
            ),
          );
        },
      ),
    ),
  );

  Widget _listMenu() => Builder(
    builder: (anchor) => Press(
      label: 'Choose a list',
      radius: 12,
      onTap: () async {
        final v = await pickFrom<String>(anchor, {'': 'All lists', for (final l in store.groups(Group.list)) l: l}, current: store.list ?? '');
        if (v != null) store.list = v.isEmpty ? null : v;
      },
      child: SizedBox(
        height: 44,
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Flexible(
              child: Text(store.list ?? 'All lists', overflow: TextOverflow.ellipsis, maxLines: 1, style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w500)),
            ),
            const SizedBox(width: 4),
            const Glyph(Glyph.upDown, size: 16),
          ],
        ),
      ),
    ),
  );

  Widget _head(List<Subscription> all) {
    final days = store.chargeDays(_month);
    final yearly = days.values.any((l) => l.any((s) => s.cycle == Cycle.yearly));
    final now = DateTime(store.today.year, store.today.month);
    final current = _month == now;
    final past = _month.isBefore(now);
    // A past month shows its whole total; the others what is still to pay.
    final amount = past ? store.monthTotal(_month) : store.leftToPay(_month);
    // A charge with no rate counts for nothing, so don't call the month paid.
    final known = store.rates;
    final unknown = store.shown.any((s) => s.lacksRate(_month, DateTime(_month.year, _month.month + 1, 0), known));
    final empty = store.monthTotal(_month) == 0 && !unknown;
    final paid = !unknown && !empty && (past || amount == 0);
    final orange = yearly && !paid && !empty;
    final spend = store.budget > 0 ? store.monthSpend(_month) : 0;
    // Said only when the month is out of the ordinary.
    final chip = unknown ? 'Rate missing' : empty ? 'Nothing due' : paid ? 'All paid' : store.budget > 0 && spend > store.budget ? null : yearly ? 'Yearly charge this month' : null;
    final after = unknown ? 'some prices are left out' : empty || paid ? null : current ? 'left to pay' : 'due';
    return Reveal(
      id: ('head', 0),
      seen: _seen,
      child: Column(
        children: [
          Row(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              IconTap(Glyph.left, 'Previous month', () => _go(-1), size: 18),
              const SizedBox(width: 8),
              SizedBox(
                width: 150,
                child: Press(
                  onTap: _jump,
                  label: '${months[_month.month - 1]} ${_month.year}, choose a month',
                  radius: 12,
                  child: ExcludeSemantics(
                    child: SizedBox(
                      height: 44,
                      child: Center(
                        child: FittedBox(
                          fit: BoxFit.scaleDown,
                          child: Text('${months[_month.month - 1]} ${_month.year}', style: bold.copyWith(color: soft, fontSize: 14)),
                        ),
                      ),
                    ),
                  ),
                ),
              ),
              const SizedBox(width: 8),
              IconTap(Glyph.right, 'Next month', () => _go(1), size: 18),
            ],
          ),
          SizedBox(
            height: 62,
            child: FittedBox(
              fit: BoxFit.scaleDown,
              child: RollingNumber(homeMoney(amount), style: bold.copyWith(fontSize: 50, color: ink)),
            ),
          ),
          const SizedBox(height: 8),
          if (all.isEmpty && !unknown)
            Text(store.items.isEmpty ? 'Nothing added yet' : store.shown.isEmpty ? 'Nothing in this list yet' : 'Nothing active', style: TextStyle(color: soft, fontSize: 13, fontWeight: FontWeight.w500))
          else
            Wrap(
              spacing: 8,
              runSpacing: 8,
              alignment: WrapAlignment.center,
              crossAxisAlignment: WrapCrossAlignment.center,
              children: [
                if (chip != null)
                  Container(
                    padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 4),
                    decoration: BoxDecoration(color: orange || unknown ? const Color(0xFF43301C) : const Color(0xFF1E3A2B), borderRadius: BorderRadius.circular(12)),
                    child: Text(chip, style: TextStyle(color: orange || unknown ? const Color(0xFFFDBA74) : const Color(0xFF86EFAC), fontSize: 13, fontWeight: FontWeight.w500)),
                  ),
                if (after != null) Text(after, style: const TextStyle(color: soft, fontSize: 13, fontWeight: FontWeight.w500)),
              ],
            ),
          _summary(current: current, unknown: unknown, empty: empty, spend: spend),
        ],
      ),
    );
  }

  Widget _summary({required bool current, required bool unknown, required bool empty, required num spend}) {
    final total = store.monthTotal(_month);
    final counting = current && !unknown && !empty;
    final paid = counting ? (total - store.leftToPay(_month)).clamp(0, total) : 0;
    final soon = current ? store.dueSoon() : 0;
    final budget = store.budget;
    final over = spend > budget;
    final state = over ? danger : spend >= budget * .9 ? warm : ink;
    final facts = <Fact>[
      if (counting) (value: homeMoney(paid), label: 'paid', color: ink),
      if (soon > 0) (value: homeMoney(soon), label: 'next 7\u00a0days', color: warm),
      // The budget is for every list, so say so while one is on show.
      if (budget > 0) (value: homeMoney((budget - spend).abs()), label: '${over ? 'over' : 'under'} budget${store.list == null ? '' : ', all lists'}', color: state),
    ];
    if (facts.isEmpty) return const SizedBox.shrink();
    // This month shows how much is paid; another, how much of the budget it takes.
    final fraction = counting ? paid / total : budget > 0 ? spend / budget : null;
    return SummaryCard(facts: facts, fraction: fraction, color: counting || state == ink ? accent : state);
  }

  Widget _calendar(BuildContext context) {
    final days = store.chargeDays(_month);
    final blanks = _month.weekday - 1;
    final count = DateTime(_month.year, _month.month + 1, 0).day;
    var charge = 0;
    // Each card scales up after the one before it.
    Widget pop(int i, Widget card) => Reveal(
      id: (_month, i),
      seen: _seen,
      index: i,
      last: 41,
      step: Puff.cardStep,
      time: Puff.card,
      rise: 0,
      scale: .4,
      child: card,
    );
    final grid = GridView(
      key: ValueKey(_month),
      gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
        crossAxisCount: 7,
        mainAxisSpacing: 4,
        crossAxisSpacing: 4,
        mainAxisExtent: 46,
      ),
      shrinkWrap: true,
      clipBehavior: Clip.none,
      padding: EdgeInsets.zero,
      physics: const NeverScrollableScrollPhysics(),
      children: [
        for (var i = 0; i < blanks; i++)
          pop(i, DecoratedBox(decoration: BoxDecoration(color: blankCell, borderRadius: BorderRadius.circular(12)))),
        for (var d = 1; d <= count; d++)
          pop(blanks + d - 1, _Day(
            date: DateTime(_month.year, _month.month, d),
            today: store.today,
            subs: days[d] ?? const [],
            order: days.containsKey(d) ? charge++ : 0,
            seen: _seen,
            onTap: () {
              final subs = days[d] ?? const <Subscription>[];
              final date = DateTime(_month.year, _month.month, d);
              if (subs.isEmpty) {
                openForm(context, store, date: date);
              } else if (subs.length == 1) {
                _open(subs.first);
              } else {
                _sheet((_) => DaySheet(store: store, date: date));
              }
            },
          )),
      ],
    );
    return Column(
      children: [
        Row(
          children: [
            for (final d in const ['M', 'T', 'W', 'T', 'F', 'S', 'S'])
              Expanded(child: Text(d, textAlign: TextAlign.center, style: dim.copyWith(fontWeight: FontWeight.w500))),
          ],
        ),
        const SizedBox(height: 8),
        TweenAnimationBuilder<double>(
          key: ValueKey('slide $_month'),
          tween: Tween(begin: _direction == 0 || Puff.off(context) ? 0 : 1, end: 0),
          // Slow enough to be followed, and gentler off the mark than expo.
          duration: Puff.reveal,
          curve: Puff.soft,
          builder: (_, v, child) => Transform.translate(
            offset: Offset(v * 80 * _direction, 0),
            child: Opacity(opacity: (1 - v).clamp(0, 1), child: child),
          ),
          child: grid,
        ),
      ],
    );
  }
}

class _Day extends StatelessWidget {
  const _Day({
    required this.date,
    required this.today,
    required this.subs,
    required this.order,
    required this.seen,
    required this.onTap,
  });

  final Set<Object> seen;

  final DateTime date;
  final DateTime today;
  final List<Subscription> subs;

  /// Place among the month's charge days, for the swing in.
  final int order;
  final VoidCallback onTap;

  static const _turns = [-.19, .14, -.12, .21, -.16, .12];

  @override
  Widget build(BuildContext context) {
    final isToday = date == today;
    // Gone by, or marked: there is nothing more to do about it.
    final done = subs.isNotEmpty && (date.isBefore(today) || subs.every((s) => s.isPaid(date)));
    final label = [
      '${date.day} ${months[date.month - 1]}',
      if (isToday) 'today',
      if (subs.isNotEmpty) subs.map((s) => s.name).join(' and '),
      if (done) 'paid',
    ].join(', ');
    return Press(
      onTap: onTap,
      label: label,
      radius: 12,
      child: ExcludeSemantics(
        child: Stack(
          fit: StackFit.expand,
          clipBehavior: Clip.none,
          children: [
            Ink(
              decoration: BoxDecoration(
                color: subs.isEmpty ? cell : Colors.transparent,
                borderRadius: BorderRadius.circular(12),
                border: isToday ? Border.all(color: ink, width: 2) : null,
              ),
            ),
            if (subs.isEmpty)
              Center(child: Text('${date.day}', style: bold.copyWith(fontSize: 13, color: isToday ? ink : soft)))
            else ...[
              Padding(
                padding: const EdgeInsets.all(4),
                child: Reveal(
                  id: date,
                  seen: seen,
                  index: order,
                  rise: 14,
                  scale: .6,
                  turn: -.6,
                  child: Opacity(opacity: done ? .4 : 1, child: Transform.rotate(angle: _turns[order % _turns.length], child: _sticker())),
                ),
              ),
              if (done)
                const Positioned(
                  left: -4,
                  top: -4,
                  child: CircleAvatar(radius: 8, backgroundColor: accent, child: Glyph(Glyph.check, size: 12, color: onAccent)),
                ),
              if (subs.length > 2)
                Positioned(
                  right: -4,
                  top: -4,
                  child: Container(
                    height: 16,
                    padding: const EdgeInsets.symmetric(horizontal: 4),
                    alignment: Alignment.center,
                    decoration: BoxDecoration(color: accent, borderRadius: BorderRadius.circular(8)),
                    child: Text(
                      '+${subs.length - 1}',
                      textScaler: TextScaler.noScaling,
                      style: const TextStyle(color: onAccent, fontSize: 11, fontWeight: FontWeight.w600),
                    ),
                  ),
                ),
              Positioned(
                right: -4,
                bottom: -4,
                child: Reveal(
                  id: (date, -1),
                  seen: seen,
                  index: order,
                  rise: 0,
                  scale: .6,
                  child: Container(
                    constraints: const BoxConstraints(minWidth: 20),
                    height: 18,
                    padding: const EdgeInsets.symmetric(horizontal: 4),
                    alignment: Alignment.center,
                    decoration: BoxDecoration(
                      color: Colors.white,
                      borderRadius: BorderRadius.circular(8),
                      boxShadow: const [BoxShadow(color: Color(0x8C000000), blurRadius: 6, offset: Offset(0, 2))],
                    ),
                    child: Text(
                      '${date.day}',
                      textScaler: TextScaler.noScaling,
                      style: const TextStyle(color: Color(0xFF111111), fontSize: 11, fontWeight: FontWeight.w600),
                    ),
                  ),
                ),
              ),
            ],
          ],
        ),
      ),
    );
  }

  Widget _sticker() => LayoutBuilder(
    builder: (_, box) {
      final side = box.maxWidth;
      Widget icon(Subscription s, double size) => ServiceIcon(s.icon, logo: s.logo, name: s.name, size: size);
      if (subs.length == 1) return icon(subs.first, side);
      // The first one whole, with the next peeking out from behind it.
      final size = side * .72;
      return Stack(
        children: [
          Positioned(
            top: 0,
            right: 0,
            child: Transform.rotate(angle: .2, child: icon(subs[1], size)),
          ),
          Positioned(
            left: 0,
            bottom: 0,
            // A rim in the page's colour keeps the two apart.
            child: Container(
              padding: const EdgeInsets.all(1.5),
              decoration: BoxDecoration(color: bg, borderRadius: BorderRadius.circular(size * .26 + 1.5)),
              child: icon(subs.first, size - 1.5),
            ),
          ),
        ],
      );
    },
  );
}

class _Search extends StatefulWidget {
  const _Search({required this.store, required this.onOpen});

  final Store store;
  final void Function(Subscription) onOpen;

  @override
  State<_Search> createState() => _SearchState();
}

class _SearchState extends State<_Search> {
  var _query = '';

  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: widget.store,
    builder: (context, _) => _results(),
  );

  Widget _results() {
    // Every list and the cancelled ones too: whatever is looked for by name.
    final asked = _query.trim().toLowerCase();
    final store = widget.store;
    final far = DateTime(9999);
    final found = [for (final s in store.items) if (s.name.toLowerCase().contains(asked)) s]
      ..sort((a, b) {
        final gone = (a.cancelled == null ? 0 : 1) - (b.cancelled == null ? 0 : 1);
        return gone != 0 ? gone : (a.next(store.today) ?? far).compareTo(b.next(store.today) ?? far);
      });
    return Floating(
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          const Grip(),
          const SizedBox(height: 8),
          const SheetTitle('Search'),
          const SizedBox(height: 8),
          TextField(
            autofocus: true,
            onChanged: (v) => setState(() => _query = v),
            style: bold.copyWith(fontSize: 14),
            contextMenuBuilder: fieldMenu,
            decoration: field(hint: 'Name', icon: const Center(widthFactor: 1, heightFactor: 1, child: Glyph(Glyph.search, size: 20, color: soft))),
          ),
          const SizedBox(height: 12),
          if (found.isEmpty) const Text('No subscriptions match', style: dim),
          for (final s in found)
            SubRow(s, rates: widget.store.rates, note: rowNote(s, widget.store.today), soon: chargesSoon(s, widget.store.today), onTap: () => widget.onOpen(s)),
        ],
      ),
    );
  }
}
