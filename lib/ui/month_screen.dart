/// The home screen: the month, what it costs, and every subscription.
library;

import 'package:flutter/material.dart';

import '../data/store.dart';
import '../data/subscription.dart';
import '../puff/puff.dart';
import 'cancelled.dart';
import 'extras.dart';
import 'form_screen.dart';
import 'feel.dart';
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
    if (by != 0) Buzz.pick();
    setState(() {
      _direction = by.sign;
      _seen.removeWhere((id) => id is DateTime || id is (DateTime, int));
      _month = DateTime(_month.year, _month.month + by);
    });
  }

  int _monthsTo(DateTime to) => (to.year - _month.year) * 12 + to.month - _month.month;

  Future<void> _jump() async {
    final to = await showPuffDialog<DateTime>(context, (_) => MonthPicker(shown: _month, now: store.today, costly: _costly));
    if (to != null && mounted) _go(_monthsTo(to));
  }

  /// The months of a year that cost clearly more than the rest of it.
  Set<int> _costly(int year) {
    final totals = [for (var m = 1; m <= 12; m++) store.monthTotal(DateTime(year, m))];
    final charged = totals.where((t) => t > 0);
    if (charged.isEmpty) return const {};
    final usual = charged.fold<num>(0, (a, b) => a + b) / charged.length;
    return {for (var m = 1; m <= 12; m++) if (totals[m - 1] > usual * 1.15) m};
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
    if (which == 'add' || which == 'share') {
      openForm(context, store, shared: which == 'share');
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

  void _pick(String id) {
    Buzz.pick();
    setState(() => _picked.contains(id) ? _picked.remove(id) : _picked.add(id));
  }

  List<Subscription> get _chosen => [for (final s in store.items) if (_picked.contains(s.id)) s];

  void _done() {
    // What was under the pick bar is something else now.
    holdTaps();
    setState(_picked.clear);
  }

  Future<void> _pauseAll(bool pause) async {
    Buzz.pick();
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
    Buzz.gone();
    final mark = store.renameMark;
    showUndo(gone.length == 1 ? '${gone.first.$1.name} deleted' : '${gone.length} subscriptions deleted', () => store.putBackAll(gone, since: mark), name: gone.length == 1 ? gone.first.$1.name : null);
    await store.removeAll({for (final g in gone) g.$1.id});
  }

  Widget _pickBar(List<Subscription> all) => Padding(
    padding: const EdgeInsets.fromLTRB(20, 8, 8, 0),
    child: Row(
      children: [
        IconTap(Glyph.close, 'Stop selecting', _done),
        const SizedBox(width: 8),
        Expanded(
          child: FittedBox(
            alignment: Alignment.centerLeft,
            fit: BoxFit.scaleDown,
            child: Text('${_picked.length} selected', maxLines: 1, style: bold.copyWith(fontSize: 16)),
          ),
        ),
        TextTap('Select all', onTap: () {
          Buzz.pick();
          setState(() => _picked.addAll([for (final s in all) s.id]));
        }),
      ],
    ),
  );

  Widget _pickActions() {
    final pause = _chosen.any((s) => !s.paused);
    Widget button(String text, VoidCallback onTap, {Color? color, Color textColor = ink}) =>
        Expanded(child: BigButton(text, color: color ?? raised, textColor: textColor, fontSize: 14, onTap: onTap));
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

  /// What a swipe on a row offers, as chosen in Settings. Until it is: paid,
  /// when a charge is near, else pause, and delete.
  List<SwipeAction> _actions(Subscription s) {
    final next = s.next(store.today);
    final due = next != null && !s.isPaid(next) && next.difference(store.today).inDays <= 31;
    final picked = store.swipe;
    // One that has ended has nothing left to pause.
    final pause = picked.contains('pause') && (s.paused || next != null) && (store.swipeChosen || !due);
    // Read when tapped: it may have changed since the row was built.
    void current(void Function(Subscription) act) {
      for (final now in store.items.where((e) => e.id == s.id)) {
        act(now);
      }
    }

    return [
      if (due && picked.contains('paid'))
        (
          label: 'Paid',
          glyph: Glyph.check,
          color: const Color(0xFF26382F),
          textColor: const Color(0xFF86EFAC),
          onTap: () {
            Buzz.done();
            store.markPaid(s.id, next);
            showUndo('${s.name} marked paid', () => store.markUnpaid(s.id, next), name: s.name);
          },
        ),
      if (pause)
        (
          label: s.paused ? 'Resume' : 'Pause',
          glyph: Glyph.upDown,
          color: raised,
          textColor: ink,
          onTap: () {
            Buzz.pick();
            // Read again: a logo may have landed since the row was built.
            for (final now in store.items.where((e) => e.id == s.id)) {
              store.save(now.setPaused(!now.paused, store.today));
            }
          },
        ),
      if (picked.contains('edit'))
        (
          label: 'Edit',
          glyph: Glyph.pencil,
          color: raised,
          textColor: ink,
          onTap: () {
            Buzz.pick();
            current((now) => Navigator.push(context, MaterialPageRoute<void>(settings: const RouteSettings(name: 'form'), builder: (_) => FormScreen(store: store, existing: now))));
          },
        ),
      if (picked.contains('duplicate'))
        (
          label: 'Duplicate',
          glyph: Glyph.plus,
          color: raised,
          textColor: ink,
          onTap: () {
            Buzz.pick();
            current((now) => openForm(context, store, copy: now));
          },
        ),
      if (picked.contains('delete'))
      (
        label: 'Delete',
        glyph: Glyph.close,
        color: const Color(0xFF3A2830),
        textColor: danger,
        onTap: () {
          final at = store.indexOf(s.id);
          if (at < 0) return;
          final gone = store.items[at];
          Buzz.gone();
          final mark = store.renameMark;
          showUndo('${gone.name} deleted', () => store.putBackAll([(gone, at)], since: mark), name: gone.name);
          store.removeAll({gone.id});
        },
      ),
    ];
  }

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
          // No room for squares round the icons beside the list's name.
          final narrow = MediaQuery.sizeOf(context).width < 340;
          final chip = narrow ? null : card;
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
                    padding: EdgeInsets.fromLTRB(20, 8, narrow ? 8 : 20, 0),
                    child: Row(
                      spacing: narrow ? 0 : 6,
                      children: [
                        // Takes what the buttons leave, so a long name is cut short.
                        Expanded(child: Align(alignment: Alignment.centerLeft, child: _listMenu())),
                        IconTap(Glyph.search, 'Search', fill: chip, size: 20, () => _sheet((_) => _Search(store: store, onOpen: _open))),
                        IconTap(Glyph.bell, 'Reminders', fill: chip, size: 20, () => _sheet((_) => RemindersSheet(store: store))),
                        IconTap(Glyph.bars, 'Insights', fill: chip, size: 20, () => _sheet((_) => Insights(store: store))),
                        IconTap(Glyph.sliders, 'Settings', fill: chip, size: 20, () => Navigator.push(context, MaterialPageRoute<void>(builder: (_) => SettingsScreen(store: store)))),
                      ],
                    ),
                  ),
                  Expanded(
                    child: FadeTop(child: ListView(
                      scrollCacheExtent: const ScrollCacheExtent.pixels(0),
                      padding: const EdgeInsets.fromLTRB(20, 0, 20, 100),
                      children: [
                        const SizedBox(height: 8),
                        ..._home(context, all, picking),
                        if (store.cancelled.isNotEmpty)
                          Padding(padding: const EdgeInsets.only(top: 16), child: CancelledRow(store: store)),
                      ],
                    ),
                  )),
                ],
              ),
              Positioned(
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
                        colors: [bg.withAlpha(0), bg],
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

  /// The home screen's parts, as Settings orders them. What sits together
  /// above or below the list turns with the month together.
  List<Widget> _home(BuildContext context, List<Subscription> all, bool picking) {
    final hidden = store.homeHidden;
    final head = _head(all, totalShown: !hidden.contains('total'));
    final out = <Widget>[];
    var turning = <Widget>[head.nav];
    var first = true;
    // Near the top, where an empty screen is looked at.
    var welcome = store.items.isEmpty;
    if (welcome && hidden.contains('total')) {
      turning.add(_welcome());
      welcome = false;
      first = false;
    }
    void flush() {
      if (turning.isEmpty) return;
      out.add(TurnSwipe(onTurn: _go, child: Column(children: turning)));
      turning = [];
    }

    void part(Widget child, double gap) {
      turning.add(first ? child : Padding(padding: EdgeInsets.only(top: gap), child: child));
      first = false;
    }

    for (final name in store.homeOrder) {
      if (hidden.contains(name)) continue;
      switch (name) {
        case 'total':
          part(head.total, 12);
          if (welcome) part(_welcome(), 0);
          welcome = false;
        case 'next':
          if (head.next case final next?) part(next, 12);
        case 'calendar':
          part(_calendar(context), 16);
        default:
          flush();
          out.addAll(_list(context, all, picking));
          first = false;
      }
    }
    flush();
    return [
      ...out,
      if (hidden.contains('list')) ..._notices(picking),
    ];
  }

  List<Widget> _notices(bool picking) => [
    if (store.unreadable > 0)
      Container(
        margin: const EdgeInsets.only(top: 24),
        padding: const EdgeInsets.all(16),
        decoration: BoxDecoration(color: card, borderRadius: corner(10)),
        child: Text(
          "Some saved subscriptions couldn't be read. They are set aside, not deleted. Restore a backup to get them back.",
          style: bold.copyWith(fontSize: 14, color: danger),
        ),
      ),
    // Stays while picking, so the rows don't move under the finger.
    IgnorePointer(ignoring: picking, child: UseCard(store: store, onNo: (id) => _sheet((_) => SubSheet(store: store, id: id)))),
  ];

  List<Widget> _list(BuildContext context, List<Subscription> all, bool picking) => [
    ..._notices(picking),
    if (all.isNotEmpty) ...[
      const SizedBox(height: 16),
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
                radius: 8,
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
          scrolled: _settled,
          child: picking
              ? SubRow(all[i], rates: store.rates, marks: store.marks(all[i]), note: rowNote(all[i], store.today), picked: _picked.contains(all[i].id), soon: chargesSoon(all[i], store.today), onTap: () => _pick(all[i].id))
              : _swiped(all[i], SubRow(all[i], rates: store.rates, marks: store.marks(all[i]), note: rowNote(all[i], store.today), soon: chargesSoon(all[i], store.today), onTap: () => _open(all[i]), onLongPress: () => _pick(all[i].id))),
        ),
    ],
  ];

  /// A row with nothing to offer, such as only Paid with no charge near,
  /// doesn't swipe.
  Widget _swiped(Subscription s, Widget row) {
    final actions = _actions(s);
    return actions.isEmpty ? row : SwipeRow(actions: actions, child: row);
  }

  Widget _listMenu() => Builder(
    builder: (anchor) => Press(
      label: 'Choose a list',
      radius: 8,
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

  ({Widget nav, Widget total, Widget? next}) _head(List<Subscription> all, {required bool totalShown}) {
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
    final chip = unknown ? 'Rate missing' : empty ? 'Nothing due' : paid ? 'All paid' : store.budget > 0 && spend > store.budget && !store.figuresHidden.contains('budget') ? null : yearly ? 'Yearly charge this month' : null;
    final after = unknown ? 'some prices are left out' : empty || paid ? null : current ? 'left to pay' : 'due';
    Widget arrive(int i, Widget child) => Reveal(id: ('head', i), seen: _seen, index: i, child: child);
    return (
      nav: arrive(0, Row(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              IconTap(Glyph.left, 'Previous month', () => _go(-1), size: 18),
              const SizedBox(width: 8),
              // Narrower on a very narrow phone, so both arrows stay on screen.
              Flexible(
                child: SizedBox(
                  width: 150,
                  child: Press(
                    onTap: _jump,
                    label: '${months[_month.month - 1]} ${_month.year}, choose a month',
                    radius: 8,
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
              ),
              const SizedBox(width: 8),
              IconTap(Glyph.right, 'Next month', () => _go(1), size: 18),
            ],
          )),
      total: arrive(1, Container(
            width: double.infinity,
            padding: const EdgeInsets.all(14),
            decoration: BoxDecoration(color: card, borderRadius: corner(10)),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
              _total(amount),
              const SizedBox(height: 4),
              if (store.look('totalView') != 'month')
                Text(
                  '${store.look('totalView') == 'year' ? 'in all of ${_month.year}' : 'a day, on average in ${_month.year}'}${store.shown.any((s) => s.lacksRate(DateTime(_month.year), DateTime(_month.year, 12, 31), known)) ? ', some prices are left out' : ''}',
                  style: const TextStyle(color: soft, fontSize: 13, fontWeight: FontWeight.w500),
                )
              else if (all.isEmpty && !unknown)
                Text(store.items.isEmpty ? 'Nothing added yet' : store.shown.isEmpty ? 'Nothing in this list yet' : 'Nothing active', style: TextStyle(color: soft, fontSize: 13, fontWeight: FontWeight.w500))
              else
                Wrap(
                  spacing: 8,
                  runSpacing: 8,
                  crossAxisAlignment: WrapCrossAlignment.center,
                  children: [
                    if (chip != null)
                      Container(
                        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                        decoration: BoxDecoration(color: orange || unknown ? const Color(0xFF44262A) : const Color(0xFF1E3A2B), borderRadius: corner(6)),
                        child: Row(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                if (chip == 'All paid') ...[const Glyph(Glyph.check, size: 12, color: Color(0xFF86EFAC)), const SizedBox(width: 6)],
                                Flexible(child: Text(chip, style: TextStyle(color: orange || unknown ? const Color(0xFFFF9E8A) : const Color(0xFF86EFAC), fontSize: 13, fontWeight: FontWeight.w500))),
                              ],
                            ),
                      ),
                    if (after != null) Text(after, style: const TextStyle(color: soft, fontSize: 13, fontWeight: FontWeight.w500)),
                  ],
                ),
              // The figures are the month's, so they go with the month's total.
              if (store.look('totalView') == 'month') _summary(current: current, unknown: unknown, empty: empty, spend: spend, days: days),
              ],
            ),
          )),
      next: switch (current ? _nextCharge(unknown: unknown, empty: empty, totalShown: totalShown) : null) { final due? => arrive(2, due), null => null },
    );
  }

  /// What is charged soonest and not yet marked paid.
  Widget? _nextCharge({required bool unknown, required bool empty, required bool totalShown}) {
    final today = store.today;
    final due = <(DateTime, Subscription)>[];
    for (final s in store.shown) {
      // The charge on the day of cancelling or pausing has been taken.
      final from = s.cancelled != null || s.paused ? DateTime(today.year, today.month, today.day + 1) : today;
      // Most are due within the year; only the rest are looked for further on.
      for (final years in const [1, 80]) {
        final next = s.chargesBetween(from, DateTime(today.year + years, today.month, today.day)).where((d) => !s.isPaid(d)).firstOrNull;
        if (next != null) {
          due.add((next, s));
          break;
        }
      }
    }
    if (due.isEmpty) return null;
    final week = store.dueSoon();
    // No row of figures to say the week in.
    final alone = !totalShown || store.look('totalView') != 'month' || _rowless(counting: !unknown && !empty);
    // Of those on one day, the dearest is named.
    // Without a rate the bare number has to do.
    num worth((DateTime, Subscription) e) {
      final c = e.$2.priceOn(e.$1);
      return toHome(c.amount, c.currency, store.rates) ?? c.amount;
    }

    due.sort((a, b) => a.$1 == b.$1 ? worth(b).compareTo(worth(a)) : a.$1.compareTo(b.$1));
    final (day, s) = due.first;
    final more = due.where((e) => e.$1 == day).length - 1;
    final away = DateTime.utc(day.year, day.month, day.day).difference(DateTime.utc(today.year, today.month, today.day)).inDays;
    final date = day.year == today.year ? shortDate(day) : '${shortDate(day)} ${day.year}';
    // Past a year, the date says more than a count of days.
    final how = away == 0 ? 'Today, ' : away == 1 ? 'Tomorrow, ' : away > 365 ? '' : 'In $away days, ';
    final when = '$how$date${more > 0 ? ' and $more more' : ''}';
    final cost = s.priceOn(day);
    final price = s.trial && cost.amount == 0 ? 'Free' : money(cost.amount, cost.currency);
    // Large text or a narrow screen puts the button under the name.
    final stacked = MediaQuery.textScalerOf(context).scale(16) >= 20 || MediaQuery.sizeOf(context).width < 300;
    // Marking paid what is months away would be a slip, not a wish.
    final payable = away <= 31;
    final extra = alone && week > 0 && !store.figuresHidden.contains('week') ? '${homeMoney(week)} in 7\u00a0days' : null;
    Widget paid() => Press(
      onTap: () {
        // The next charge's button lands under the finger.
        holdTaps();
        Buzz.done();
        store.markPaid(s.id, day);
        showUndo('${s.name} marked paid', () => store.markUnpaid(s.id, day), name: s.name);
      },
      label: 'Mark ${s.name} paid',
      radius: 8,
      child: Ink(
        height: 44,
        padding: const EdgeInsets.symmetric(horizontal: 12),
        decoration: BoxDecoration(color: raised, borderRadius: corner(8)),
        child: ExcludeSemantics(
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              const Glyph(Glyph.check, size: 16),
              const SizedBox(width: 6),
              Text('Paid', style: bold.copyWith(fontSize: 14)),
            ],
          ),
        ),
      ),
    );
    return Container(
      padding: const EdgeInsets.all(8),
      decoration: BoxDecoration(color: card, borderRadius: corner(10)),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Expanded(
                child: Press(
                  onTap: () {
                    takeFlight(s.id, 'next');
                    _open(s);
                  },
                  label: 'Next charge, ${s.name}, ${s.about.isEmpty ? '' : '${s.about}, '}$when, $price${extra == null ? '' : ', ${homeMoney(week)} in the next 7 days'}',
                  radius: 8,
                  child: ExcludeSemantics(
                    child: Padding(
                      padding: const EdgeInsets.all(4),
                      child: Row(
                        children: [
                          Flies(id: s.id, place: 'next', child: ServiceIcon(s.icon, logo: s.logo, name: s.name, size: 44)),
                          const SizedBox(width: 12),
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                Text(s.name, maxLines: 1, overflow: TextOverflow.ellipsis, style: bold.copyWith(fontSize: 16)),
                                if (s.about.isNotEmpty) Text(s.about, maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(color: pale, fontSize: 13, fontWeight: FontWeight.w500)),
                                Text('$price, $when', style: dim.copyWith(fontSize: 13, color: away < 7 ? warm : soft)),
                                if (extra != null) Text(extra, style: dim),
                              ],
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                ),
              ),
              if (payable && !stacked) ...[const SizedBox(width: 8), paid()],
            ],
          ),
          if (payable && stacked) Padding(padding: const EdgeInsets.only(left: 4, top: 4), child: paid()),
        ],
      ),
    );
  }

  /// Neither what is paid nor the budget is shown under the total, so the
  /// week's figure is said on the next charge's card.
  bool _rowless({required bool counting}) {
    final hidden = store.figuresHidden;
    return !(counting && !hidden.contains('paid')) && !(store.budget > 0 && !hidden.contains('budget'));
  }

  /// The total as Settings has it: the month, its year, or a day of that year.
  Widget _total(num monthly) {
    final view = store.look('totalView');
    final days = DateTime.utc(_month.year + 1).difference(DateTime.utc(_month.year)).inDays;
    final amount = switch (view) {
      'year' => store.yearTotal(_month.year),
      'day' => store.yearTotal(_month.year) / days,
      _ => monthly,
    };
    final next = switch (view) { 'month' => 'year', 'year' => 'day', _ => 'month' };
    return Press(
      onTap: () {
        Buzz.pick();
        store.setLook('totalView', next);
      },
      label: 'Total, tap to show ${switch (next) { 'year' => 'the year', 'day' => 'a day', _ => 'the month' }}',
      radius: 8,
      child: SizedBox(
        height: 52,
        width: double.infinity,
        child: FittedBox(
          alignment: Alignment.centerLeft,
          fit: BoxFit.scaleDown,
          child: Row(
            children: [
              // A day's share is small: without its decimals it could read as nothing.
              RollingNumber(money(inUnits(amount), null, view == 'day'), style: bold.copyWith(fontSize: 40, color: ink)),
              const SizedBox(width: 12),
              const Glyph(Glyph.upDown, size: 16, color: soft),
            ],
          ),
        ),
      ),
    );
  }

  Widget _summary({required bool current, required bool unknown, required bool empty, required num spend, required Map<int, List<Subscription>> days}) {
    final total = store.monthTotal(_month);
    final counting = current && !unknown && !empty;
    final paid = counting ? (total - store.leftToPay(_month)).clamp(0, total) : 0;
    final soon = current ? store.dueSoon() : 0;
    final budget = store.budget;
    final over = spend > budget;
    final state = over ? danger : spend >= budget * .9 ? warm : ink;
    final hidden = store.figuresHidden;
    final facts = <Fact>[
      if (counting && !hidden.contains('paid')) (value: homeMoney(paid), label: 'paid', color: ink),
      if (soon > 0 && !hidden.contains('week')) (value: homeMoney(soon), label: 'next 7\u00a0days', color: warm),
      // The budget is for every list, so say so while one is on show.
      if (budget > 0 && !hidden.contains('budget')) (value: homeMoney((budget - spend).abs()), label: '${over ? 'over' : 'under'} budget${store.list == null ? '' : ', all lists'}', color: state),
    ];
    // On its own, the week's figure goes on the next charge's card instead.
    final onNext = current && _rowless(counting: counting) && !store.homeHidden.contains('next');
    if (facts.isEmpty || onNext) return const SizedBox.shrink();
    // This month shows how much is paid; another, how much of the budget it takes.
    final fraction = counting ? paid / total : budget > 0 && !hidden.contains('budget') ? spend / budget : null;
    return SummaryCard(key: ValueKey(store.list), facts: facts, fraction: fraction, weeks: counting ? _weeks(days) : null, color: counting || state == ink ? accent : state);
  }

  /// The month a week at a time: settled, due within seven days, later, or
  /// with nothing in it.
  List<Color> _weeks(Map<int, List<Subscription>> days) {
    final today = store.today;
    final soon = DateTime(today.year, today.month, today.day + 6);
    Color week(int i) {
      var any = false, waiting = false;
      for (final e in days.entries) {
        if (((e.key - 1) ~/ 7).clamp(0, 3) != i) continue;
        final date = DateTime(_month.year, _month.month, e.key);
        for (final s in e.value) {
          any = true;
          if (date.isBefore(today) || s.isPaid(date) || (date == today && s.stoppedOn(today))) continue;
          if (!date.isAfter(soon)) return soonBar;
          waiting = true;
        }
      }
      return !any ? raised : waiting ? laterBar : accent;
    }
    return [for (var i = 0; i < 4; i++) week(i)];
  }

  /// Before anything has been added.
  Widget _welcome() => Container(
    width: double.infinity,
    margin: const EdgeInsets.only(top: 12),
    padding: const EdgeInsets.all(16),
    decoration: BoxDecoration(color: card, borderRadius: corner(10)),
    child: Column(
      children: [
        ExcludeSemantics(
          child: FittedBox(
            fit: BoxFit.scaleDown,
            child: Row(
              spacing: 8,
              children: [for (final s in const ['netflix', 'spotify', 'cloud', 'gym']) ServiceIcon(s, size: 32)],
            ),
          ),
        ),
        const SizedBox(height: 12),
        Text('Add one, or share a receipt to Subie.', textAlign: TextAlign.center, style: dim.copyWith(fontSize: 13)),
      ],
    ),
  );

  Widget _calendar(BuildContext context) {
    final days = store.chargeDays(_month);
    final blanks = leading(_month);
    final count = DateTime(_month.year, _month.month + 1, 0).day;
    var charge = 0;
    // Each card scales up after the one before it.
    Widget pop(int i, Widget card) => Reveal(
      id: (_month, i),
      seen: _seen,
      index: i,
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
          pop(i, DecoratedBox(decoration: BoxDecoration(color: blankCell, borderRadius: corner(8)))),
        for (var d = 1; d <= count; d++)
          pop(blanks + d - 1, _Day(
            date: DateTime(_month.year, _month.month, d),
            today: store.today,
            subs: days[d] ?? const [],
            list: store.list,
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
            for (final d in weekLetters)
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
    required this.list,
    required this.order,
    required this.seen,
    required this.onTap,
  });

  final Set<Object> seen;

  final DateTime date;
  final DateTime today;
  final List<Subscription> subs;

  /// Which list is shown.
  final String? list;

  /// Place among the month's charge days, for the swing in.
  final int order;
  final VoidCallback onTap;

  static const _turns = [-.19, .14, -.12, .21, -.16, .12];

  @override
  Widget build(BuildContext context) {
    final isToday = date == today;
    // Gone by, or marked: there is nothing more to do about it.
    final done = subs.isNotEmpty && (date.isBefore(today) || subs.every((s) => s.isPaid(date) || (date == today && s.stoppedOn(today))));
    final label = [
      longDate(date),
      if (isToday) 'today',
      if (subs.isNotEmpty) subs.map((s) => s.name).join(' and '),
      if (done) 'paid',
    ].join(', ');
    return Press(
      onTap: () {
        Buzz.pick();
        if (subs.length == 1) takeFlight(subs.first.id, context);
        onTap();
      },
      label: label,
      radius: 8,
      child: ExcludeSemantics(
        child: Stack(
          fit: StackFit.expand,
          clipBehavior: Clip.none,
          children: [
            Ink(
              decoration: BoxDecoration(
                color: subs.isEmpty || calendarStyle == 'dots' ? cell : Colors.transparent,
                borderRadius: corner(8),
                border: isToday ? Border.all(color: ink, width: 2) : null,
              ),
            ),
            if (subs.isEmpty)
              Padding(
                padding: const EdgeInsets.all(3),
                child: Center(child: FittedBox(fit: BoxFit.scaleDown, child: Text('${date.day}', maxLines: 1, style: bold.copyWith(fontSize: 13, color: isToday ? ink : soft)))),
              )
            else if (calendarStyle == 'dots') ...[
              Opacity(opacity: done ? .4 : 1, child: _dotted(isToday)),
              Positioned(left: -4, top: -4, child: DoneBadge(key: ValueKey((date, list)), done: done, color: const Color(0xFF86EFAC), ink: bg)),
            ] else ...[
              Padding(
                padding: const EdgeInsets.all(4),
                child: Reveal(
                  id: date,
                  seen: seen,
                  index: order,
                  // Only a sticker swings into its tilt.
                  tile: _tilted,
                  rise: _tilted ? null : 14,
                  scale: _tilted ? null : .6,
                  child: Opacity(opacity: done ? .4 : 1, child: Transform.rotate(angle: _tilted ? _turns[order % _turns.length] : 0, child: _sticker(context))),
                ),
              ),
              Positioned(
                left: -4,
                top: -4,
                child: DoneBadge(key: ValueKey((date, list)), done: done, color: const Color(0xFF86EFAC), ink: bg),
              ),
              if (subs.length > 1)
                Positioned(
                  right: -4,
                  top: -4,
                  child: Container(
                    height: 16,
                    padding: const EdgeInsets.symmetric(horizontal: 4),
                    alignment: Alignment.center,
                    decoration: BoxDecoration(color: accent, borderRadius: corner(6)),
                    child: Text(
                      '${subs.length}',
                      textScaler: TextScaler.noScaling,
                      style: TextStyle(color: onAccent, fontSize: 11, fontWeight: FontWeight.w600),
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
                      borderRadius: corner(6),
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

  bool get _tilted => calendarStyle == 'stickers';

  /// The date, with a dot for each of the first three charges.
  Widget _dotted(bool isToday) => Column(
    mainAxisAlignment: MainAxisAlignment.center,
    children: [
      Text('${date.day}', textScaler: TextScaler.noScaling, style: bold.copyWith(fontSize: 13, color: isToday ? ink : pale)),
      const SizedBox(height: 4),
      Row(
        mainAxisAlignment: MainAxisAlignment.center,
        spacing: 3,
        children: [for (var i = 0; i < subs.length && i < 3; i++) Container(width: 6, height: 6, decoration: BoxDecoration(color: accent, shape: BoxShape.circle))],
      ),
    ],
  );

  Widget _sticker(BuildContext day) => LayoutBuilder(
    builder: (_, box) {
      final side = box.maxWidth;
      Widget icon(Subscription s, double size) => ServiceIcon(s.icon, logo: s.logo, name: s.name, size: size);
      if (subs.length == 1) return Flies(id: subs.first.id, place: day, child: icon(subs.first, side));
      // The first one whole, with the next peeking out from behind it.
      final size = side * .72;
      return Stack(
        children: [
          Positioned(
            top: 0,
            right: 0,
            child: Transform.rotate(angle: _tilted ? .2 : 0, child: icon(subs[1], size)),
          ),
          Positioned(
            left: 0,
            bottom: 0,
            // A rim in the page's colour keeps the two apart.
            child: Container(
              padding: const EdgeInsets.all(1.5),
              decoration: BoxDecoration(color: bg, borderRadius: corner(size * .18 + 1.5)),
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
  final _typed = TextEditingController();

  @override
  void dispose() {
    _typed.dispose();
    super.dispose();
  }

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
            controller: _typed,
            autofocus: true,
            onChanged: (v) => setState(() => _query = v),
            style: bold.copyWith(fontSize: 14),
            contextMenuBuilder: fieldMenu,
            decoration: field(hint: 'Name', icon: const Center(widthFactor: 1, heightFactor: 1, child: Glyph(Glyph.search, size: 20, color: soft))).copyWith(
              suffixIcon: asked.isEmpty
                  ? null
                  : IconTap(Glyph.close, 'Clear search', () {
                      _typed.clear();
                      setState(() => _query = '');
                    }, size: 14),
            ),
          ),
          const SizedBox(height: 12),
          if (asked.isNotEmpty && found.isNotEmpty)
            Padding(padding: const EdgeInsets.only(bottom: 8), child: Text('${found.length} of ${store.items.length}', style: dim)),
          if (found.isEmpty) const Text('No subscriptions match', style: dim),
          for (final s in found)
            SubRow(s, rates: widget.store.rates, marks: widget.store.marks(s), note: rowNote(s, widget.store.today), soon: chargesSoon(s, widget.store.today), onTap: () => widget.onOpen(s)),
        ],
      ),
    );
  }
}
