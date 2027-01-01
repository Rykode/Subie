/// Adding or changing one subscription.
library;

import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../data/backup.dart';
import '../data/links.dart';
import '../data/logos.dart';
import '../data/receipt.dart';
import '../data/store.dart';
import '../data/subscription.dart';
import '../puff/puff.dart';
import 'controls.dart';
import 'currency_controls.dart';
import 'glyph.dart';
import 'groups.dart';
import 'parts.dart';
import 'qol.dart';
import 'service_icon.dart';
import 'own_icon.dart';
import 'kit.dart';
import 'lock.dart';
import 'theme.dart';
import 'feel.dart';
import 'toast.dart';

void openForm(BuildContext context, Store store, {DateTime? date, Subscription? copy, bool shared = false}) {
  Navigator.push(
    context,
    MaterialPageRoute<void>(settings: const RouteSettings(name: 'form'), builder: (_) => FormScreen(store: store, date: date, copy: copy, shared: shared)),
  );
}

class FormScreen extends StatefulWidget {
  const FormScreen({super.key, required this.store, this.existing, this.copy, this.date, this.shared = false});

  /// Opened for a picture shared to the app, which is read at once.
  final bool shared;

  final Store store;
  final Subscription? existing;

  /// One to start a new subscription from.
  final Subscription? copy;
  final DateTime? date;

  @override
  State<FormScreen> createState() => _FormScreenState();
}

class _FormScreenState extends State<FormScreen> {
  late final old = widget.existing;

  /// What the fields start from.
  late final seed = widget.existing ?? widget.copy;
  late final _name = TextEditingController(text: seed?.name ?? '')..addListener(_typed);

  /// Its own notifier, so a logo arriving redraws the icon and nothing else.
  late final _logo = ValueNotifier<String?>(seed?.logo);
  late var _asked = seed?.name ?? '';
  Timer? _wait;

  /// The saved logo was removed on this screen, though not saved yet.
  var _dropped = false;

  /// Its picture was chosen by hand, so no lookup or new name replaces it.
  late var _own = seed?.icon == ownIcon;

  /// Asked for the automatic icon, so what was there before isn't kept.
  var _restored = false;

  /// The lookup for [_asked] while it is still running.
  Future<String?>? _looking;

  void _typed() {
    final name = _name.text.trim();
    if (name == _asked) return _edited();
    _asked = name;
    _wait?.cancel();
    _looking = null;
    if (_own) return _edited();
    final kept = name != seed?.name || seed?.icon == ownIcon ? null : (_dropped ? '' : seed?.logo);
    _logo.value = kept;
    _edited();
    // Wait for a pause in typing before sending anything.
    if (kept == null && _wantsLogo(name)) {
      _wait = Timer(const Duration(milliseconds: 700), () => _look(name));
    }
  }

  /// What was said to be wrong may be right by now.
  void _edited() => setState(() => _problem = null);

  /// Everything that can be changed here, to tell whether anything has been.
  String get _state => [
    _name.text, _price.text, _tax.text, _every.text, _note.text, _cancel.text, _currency, _cycle, _people, _first, _trial,
    _remind.toList()..sort(), _category, _pay, _cardMonth, _cardYear, _list, _dropped,
    _own ? _logo.value : '',
  ].join('|');
  late final _atFirst = _state;

  Future<void> _leave() async {
    final navigator = Navigator.of(context);
    final drop = await showPuffDialog<bool>(
      context,
      (context) => PuffDialog(
        title: old == null ? 'Discard this subscription?' : 'Discard your changes?',
        content: const Text("What you typed here isn't saved."),
        actions: [
          ('Keep editing', () => Navigator.pop(context), Kind.plain),
          ('Discard', () => Navigator.pop(context, true), Kind.danger),
        ],
      ),
    );
    if (drop == true && mounted) navigator.pop();
  }

  @override
  void initState() {
    super.initState();
    if (widget.shared) WidgetsBinding.instance.addPostFrameCallback((_) => _scan(shared: true));
    // One saved before its logo could be found gets another try.
    final e = seed;
    if (e != null && e.logo == null && _wantsLogo(e.name)) _look(e.name);
  }

  /// Netflix, Spotify and YouTube are drawn already.
  bool _wantsLogo(String name) => widget.store.findLogos && searchable(name) && !const ['netflix', 'spotify', 'youtube'].contains(iconFor(name));

  Future<String?> _look(String name) {
    final looking = findLogo(name);
    _looking = looking;
    looking.then((logo) {
      if (!mounted || _looking != looking) return;
      _looking = null;
      _logo.value = logo;
    });
    return looking;
  }

  void _dropLogo() {
    _wait?.cancel();
    _looking = null;
    _dropped = true;
    // Empty, not null: removed on purpose, so it isn't fetched again.
    _logo.value = '';
    _edited();
  }

  /// Back to what the name itself would pick, and look for its logo again.
  void _auto() {
    _own = false;
    _dropped = false;
    _restored = true;
    _logo.value = null;
    final name = _name.text.trim();
    if (_wantsLogo(name)) _look(name);
    _edited();
  }

  Future<void> _chooseIcon() async {
    FocusScope.of(context).unfocus();
    final got = await chooseIcon(context, own: _own || _logo.value == '');
    if (got == null || !mounted) return;
    if (got.png case final png?) {
      _wait?.cancel();
      _looking = null;
      _own = true;
      _dropped = false;
      _logo.value = png;
      _edited();
    } else {
      _auto();
    }
  }

  /// One still running with the same name, or the same service.
  Subscription? _twin() {
    final name = _name.text.trim().toLowerCase();
    // Once saving, the one found would be this one.
    if (name.isEmpty || _saving) return null;
    // Only a brand is one service; two gyms are two gyms.
    const brands = ['netflix', 'spotify', 'youtube'];
    final brand = iconFor(name);
    return widget.store.items.where((s) => s.cancelled == null && (s.name.trim().toLowerCase() == name || (brands.contains(brand) && s.icon == brand))).firstOrNull;
  }

  /// Follows the name as it is typed; an untouched name keeps its icon.
  String get icon => _own
      ? ownIcon
      : seed != null && _name.text == seed!.name && seed!.icon != ownIcon
      ? seed!.icon
      : iconFor(_name.text);

  /// Follows the icon until one is picked by hand.
  String get _category => _picked ?? seed?.category ?? _usual(services[icon == ownIcon ? iconFor(_name.text) : icon]!.category);

  /// The icon's own category, unless it has been renamed or deleted.
  String _usual(String c) {
    final all = widget.store.groups(Group.category);
    return all.contains(c) ? c : all.first;
  }
  String? _picked;
  late final _price = TextEditingController(text: seed == null ? '' : _plain(seed!.amount, seed!.currency))..addListener(_edited);
  late var _currency = seed?.currency ?? home;

  /// What the bank adds, in percent.
  late final _tax = TextEditingController(text: seed != null && seed!.tax > 0 ? _plain(seed!.tax) : '')..addListener(_edited);
  var _taxTyped = false;
  double get _taxed {
    // Untouched, it keeps the places the field doesn't print.
    final saved = _base;
    if (saved != null && saved.tax > 0 && _tax.text == _plain(saved.tax)) return saved.tax;
    return (double.tryParse(_tax.text) ?? 0).clamp(0, maxTax).toDouble();
  }

  /// A new one in another currency starts with what the bank usually takes.
  void _usualTax() {
    if (seed != null || _taxTyped) return;
    final usual = widget.store.bankTax;
    _tax.text = _currency != home && usual > 0 ? _plain(usual) : '';
  }

  /// Currencies that count in thousandths.

  static String _plain(double v, [String? code]) {
    if (v == v.roundToDouble()) return '${v.round()}';
    if (!mils.contains(code)) return v.toStringAsFixed(2);
    final text = v.toStringAsFixed(3);
    return text.endsWith('0') ? text.substring(0, text.length - 1) : text;
  }

  Future<void> _pickCurrency(BuildContext anchor) async {
    final code = await showPuffDialog<String>(anchor, (_) => CurrencyDialog(current: _currency));
    if (code == null || !mounted) return;
    setState(() {
      _currency = code;
      _usualTax();
    });
    final typed = double.tryParse(_price.text);
    if (whole.contains(code) && typed != null) {
      _price.text = '${typed.round()}';
    } else if (typed != null && !mils.contains(code) && RegExp(r'\.\d{3}').hasMatch(_price.text)) {
      // The field takes no third place in this one.
      _price.text = _plain(typed, code);
    }
    if (code != home && !widget.store.rates.containsKey(code)) await widget.store.refreshRates();
  }

  /// Under the price: what it comes to in the chosen currency.
  Widget _converted() => ListenableBuilder(
    listenable: widget.store,
    builder: (context, _) {
      final rate = widget.store.rates[_currency];
      final typed = double.tryParse(_price.text) ?? 0;
      return Text(
        rate == null ? 'No rate yet. Type one in Settings.' : '≈ ${homeMoney(typed * rate * (1 + _taxed / 100))}${_taxed > 0 ? ' with bank charges' : ''}  ·  1 $_currency = ${rateText(rate)}',
        textAlign: TextAlign.center,
        style: dim.copyWith(fontSize: 13),
      );
    },
  );
  late final _every = TextEditingController(text: '${seed?.everyDays ?? 30}')..addListener(_edited);
  late var _cycle = seed?.cycle ?? Cycle.monthly;
  late var _people = seed?.people ?? 1;
  // A copy starts from its next charge, so nothing past is counted twice.
  late final _copied = widget.copy?.copyStart(widget.store.today);
  late var _first = _copied?.first ?? seed?.first ?? widget.date ?? widget.store.today;
  late var _trial = widget.copy != null ? widget.copy!.trial && widget.copy!.first == _first && !_first.isBefore(widget.store.today) : seed?.trial ?? false;

  /// Whether the start is still the held-back one the copy came with.
  bool get _held => _copied != null && _copied.held.isNotEmpty && _first == _copied.first;

  /// The first payment as it will be saved. The hold only makes sense billed as
  /// the original was: changed, the copy starts at the next charge itself.
  DateTime get _start => _held && _cycle != widget.copy!.cycle ? _copied!.held.single.to! : _first;
  late final _remind = {...seed?.reminders ?? widget.store.defaultReminders};
  late var _pay = seed?.payWith ?? widget.store.defaultPay;
  // 0 when no expiry is kept.
  late var _cardMonth = seed?.cardEnds?.month ?? 0;
  late var _cardYear = seed?.cardEnds?.year ?? widget.store.today.year;
  // A new one joins the list being looked at, so it doesn't seem to vanish.
  late var _list = seed?.list ?? widget.store.list ?? widget.store.groups(Group.list).first;
  late final _note = TextEditingController(text: seed?.note ?? '')..addListener(_edited);
  late final _cancel = TextEditingController(text: seed?.cancelUrl ?? '')..addListener(_edited);
  String? _problem;
  var _saving = false;

  @override
  void dispose() {
    _wait?.cancel();
    _name.dispose();
    _nameFocus.dispose();
    _settle?.cancel();
    _priceFocus.dispose();
    _logo.dispose();
    _price.dispose();
    _every.dispose();
    _note.dispose();
    _cancel.dispose();
    super.dispose();
  }

  var _reading = false;

  /// What the last screenshot came to.
  String? _read;

  /// What the last screenshot wrote, to take back when the next has none.
  String? _scanName, _scanNote;
  DateTime? _wasFirst;
  var _scanTax = false;

  /// Fills the form from a screenshot of a payment, to be checked and saved.
  Future<void> _scan({bool shared = false}) async {
    if (_reading) return;
    setState(() {
      _reading = true;
      _read = null;
    });
    String said;
    try {
      // A shared picture opens no picker, so the lock stays as it is.
      if (!shared) steppingOut = true;
      final List<Seen>? lines;
      try {
        lines = await scanPicture(shared: shared);
      } finally {
        steppingOut = false;
      }
      if (!mounted) return;
      if (lines == null) {
        setState(() => _reading = false);
        return;
      }
      final got = readReceipt(lines, rates: widget.store.rates, today: widget.store.today);
      if (got == null) {
        said = "Couldn't find a price in that picture.";
      } else {
        final had = old == null && widget.copy == null ? paidBy(got, widget.store.items) : null;
        final day = had == null ? null : chargeFor(had, got.date ?? widget.store.today);
        if (had != null && day != null) {
          final record = await _askRecord(had, day, got);
          if (!mounted) return;
          if (record == true) return await _record(had, day, got);
          if (record == null) {
            setState(() => _reading = false);
            return;
          }
        }
        said = _fill(got);
        if (got.currency != home && !widget.store.rates.containsKey(got.currency)) await widget.store.refreshRates();
      }
    } on FormatException catch (e) {
      said = e.message;
    } on PlatformException catch (e) {
      said = e.message ?? "Couldn't read that picture.";
    } on MissingPluginException {
      said = 'Reading screenshots works on the phone only.';
    }
    if (mounted) {
      setState(() {
        _reading = false;
        _read = said;
      });
    }
  }

  /// What is on record for the charge on [day], to say before writing over it.
  String _already(Subscription s, DateTime day) {
    for (final p in s.payments) {
      if (p.charge == day) return ' It is already marked paid at ${money(p.amount, p.currency, true)}, which this replaces.';
    }
    return '';
  }

  /// True to record it, false to add another, null to do nothing.
  Future<bool?> _askRecord(Subscription s, DateTime day, Receipt got) => showPuffDialog<bool>(
    context,
    (context) => PuffDialog(
      title: 'You already have ${s.name}',
      content: Text('Mark the ${shortDate(day)} ${day.year} payment as paid, at ${money(got.charged, got.chargedIn, true)}?${_already(s, day)} The picture is kept with it.'),
      actions: [
        ('Cancel', () => Navigator.pop(context), Kind.plain),
        ('Add as new', () => Navigator.pop(context, false), Kind.plain),
        ('Record payment', () => Navigator.pop(context, true), Kind.main),
      ],
    ),
  );

  Future<void> _record(Subscription asked, DateTime day, Receipt got) async {
    final store = widget.store;
    // As it is now: it may have changed while a question was up.
    Subscription? current() => store.items.where((s) => s.id == asked.id).firstOrNull;
    var had = current();
    if (had == null) return Navigator.pop(context);
    final price = newPrice(had, got, day);
    var update = false;
    if (price != null) {
      final by = money((price - had.amount).abs(), had.currency, true);
      final shown = had;
      final answer = await showPuffDialog<bool>(
        context,
        (context) => PuffDialog(
          title: price > shown.amount ? '${shown.name} went up by $by' : '${shown.name} is $by cheaper',
          content: Text('It was ${money(shown.amount, shown.currency, true)} and this receipt shows ${money(price, shown.currency, true)}. Use the new price from this payment on?'),
          actions: [
            ('Keep the old', () => Navigator.pop(context, false), Kind.plain),
            ('Update price', () => Navigator.pop(context, true), Kind.main),
          ],
        ),
      );
      if (!mounted) return;
      // Closed without an answer: nothing is recorded.
      if (answer == null) return setState(() => _reading = false);
      update = answer;
    }
    had = current();
    if (had == null) return Navigator.pop(context);
    final before = had;
    final after = update ? before.priced(price!, day, today: store.today) : before;
    final paid = paidPart(after, got);
    // This form, even if another has opened over it.
    final route = ModalRoute.of(context)!;
    route.isCurrent ? Navigator.pop(context) : Navigator.of(context).removeRoute(route);
    Buzz.done();
    final picture = store.receiptFor(before.id, day);
    var undone = false;
    showUndo('${before.name}: payment recorded', () {
      undone = true;
      store.save(before);
      store.setReceipt(before.id, day, picture);
    }, name: before.name);
    await store.save(after.pay(day, paid));
    final file = 'r${DateTime.now().microsecondsSinceEpoch}.jpg';
    if (await keepReceipt(file) && !undone) await store.setReceipt(before.id, day, file);
    // A currency new to the app needs a rate to be counted.
    if (paid.currency != home && !store.rates.containsKey(paid.currency)) await store.refreshRates();
  }

  String _fill(Receipt got) {
    if (got.name.isNotEmpty) {
      _name.text = _scanName = got.name;
    } else if (_name.text == _scanName) {
      _name.text = '';
    }
    if (_scanTax) {
      _scanTax = _taxTyped = false;
      _tax.text = '';
    }
    if (_wasFirst case final was?) {
      _first = was;
      _wasFirst = null;
    }
    if (_note.text == _scanNote) _note.text = '';
    _scanNote = null;
    _currency = got.currency;
    _price.text = whole.contains(got.currency) ? '${got.amount.round()}' : _plain(got.amount, got.currency);
    // What the receipt shows stands over the usual bank charges.
    if (got.tax != null) {
      _taxTyped = _scanTax = true;
      _tax.text = _plain(got.tax!);
    } else {
      _usualTax();
    }
    if (got.date case final day?) {
      _wasFirst = _first;
      _first = day;
    }
    if (got.card case final card?) {
      _pay = 'Bank card';
      if (_note.text.isEmpty) _note.text = _scanNote = card;
    }
    final check = [
      if (got.name.isEmpty) 'the name',
      if (got.date == null) 'the date',
      'how often it repeats',
    ].join(', ');
    return 'Filled in. Check the price, $check before saving.${got.estimated ? " Bank charges are estimated from today's rate." : ''}';
  }

  /// The saved copy that the untouched fields show.
  late var _base = widget.existing;

  /// What was not changed here follows the saved copy, which a receipt or a
  /// sheet may have changed since this screen was opened.
  void _catchUp() {
    final was = _base;
    final now = widget.store.items.where((s) => s.id == was?.id).firstOrNull;
    if (was == null || now == null || identical(was, now)) return;
    _base = now;
    T take<T>(T shown, T before, T after) => shown == before ? after : shown;
    void text(TextEditingController c, String before, String after) {
      if (before != after && c.text == before) c.text = after;
    }

    String tax(Subscription s) => s.tax > 0 ? _plain(s.tax) : '';
    String days(Iterable<int> d) => (d.toList()..sort()).join(',');
    final sameLogo = !_dropped && _logo.value == was.logo && _own == (was.icon == ownIcon);
    if (sameLogo) _own = now.icon == ownIcon;
    text(_name, was.name, now.name);
    if (sameLogo) _logo.value = now.logo;
    // The price and its currency go together.
    if (_currency == was.currency && _price.text == _plain(was.amount, was.currency)) {
      _currency = now.currency;
      _price.text = _plain(now.amount, now.currency);
    }
    text(_tax, tax(was), tax(now));
    text(_every, '${was.everyDays}', '${now.everyDays}');
    text(_note, was.note, now.note);
    text(_cancel, was.cancelUrl, now.cancelUrl);
    _cycle = take(_cycle, was.cycle, now.cycle);
    _people = take(_people, was.people, now.people);
    _first = take(_first, was.first, now.first);
    _trial = take(_trial, was.trial, now.trial);
    _pay = take(_pay, was.payWith, now.payWith);
    _list = take(_list, was.list, now.list);
    if (was.category != now.category && (_picked ?? was.category) == was.category) _picked = now.category;
    if (days(_remind) == days(was.reminders)) {
      _remind
        ..clear()
        ..addAll(now.reminders);
    }
    if (_cardMonth == (was.cardEnds?.month ?? 0) && (_cardMonth == 0 || _cardYear == was.cardEnds!.year)) {
      _cardMonth = now.cardEnds?.month ?? 0;
      _cardYear = now.cardEnds?.year ?? _cardYear;
    }
    setState(() {});
  }

  Future<void> _save() async {
    if (_saving) return;
    _catchUp();
    final name = _name.text.trim();
    final unedited = _base;
    // Likewise: an untouched price is the saved one, not what the field prints.
    final price = unedited != null && _currency == unedited.currency && _price.text == _plain(unedited.amount, unedited.currency)
        ? unedited.amount
        : double.tryParse(_price.text);
    final every = int.tryParse(_every.text) ?? 0;
    final problem = name.isEmpty
        ? 'Give it a name.'
        : price == null
        ? (whole.contains(_currency) ? 'Enter the price as a whole number.' : 'Enter the price.')
        : _cycle == Cycle.custom && (every < 1 || every > maxDays)
        ? 'Days between charges: 1 to $maxDays.'
        : _cancel.text.trim().isNotEmpty && webLink(_cancel.text) == null
        ? "The cancel link isn't a web address."
        : null;
    if (problem != null) return setState(() => _problem = problem);
    _saving = true;
    // As it is now: a sheet opened over this form may have changed it.
    var was = old;
    for (final s in widget.store.items) {
      if (s.id == old?.id) was = s;
    }
    final today = widget.store.today;
    var earlier = was?.earlier ?? const <Price>[];
    final moved = was != null && was.first != _start;
    final billing = was != null && (was.cycle != _cycle || (_cycle == Cycle.custom && was.everyDays != every));
    final split = was != null && was.people != _people;
    final taxed = was != null && was.tax != _taxed;
    final priced = was != null && (was.amount != price || was.currency != _currency);
    final repriced = was != null && (priced || billing || split || taxed || moved);
    var kept = false;
    if (repriced && was.chargedBefore(today)) {
      // Everything the answer will cover, each said.
      String often(Cycle c, int days) => switch (c) {
        Cycle.monthly => 'monthly',
        Cycle.yearly => 'yearly',
        Cycle.once => 'one-time',
        Cycle.custom => 'every $days days',
      };
      String heads(int n) => n == 1 ? 'just you' : '$n people';
      String date(DateTime d) => '${shortDate(d)} ${d.year}';
      final changes = [
        if (priced) ('price', '${money(was.amount, was.currency, true)} to ${money(price!, _currency, true)}.'),
        if (billing) ('billing', 'Billed ${often(was.cycle, was.everyDays)}, now ${often(_cycle, every)}.'),
        if (moved) ('billing date', 'Counted from ${date(was.first)}, now ${date(_start)}.'),
        if (split) ('split', 'Shared by ${heads(was.people)}, now ${heads(_people)}.'),
        if (taxed) ('bank charges', 'Bank charges ${_plain(was.tax)}%, now ${_plain(_taxed)}%.'),
      ];
      final changed = await _askPrice(changes.length == 1 ? changes.single.$1 : 'plan', '${changes.map((c) => c.$2).join(' ')} ');
      if (changed == null || !mounted) {
        _saving = false;
        return;
      }
      if (changed) {
        kept = true;
        // Today's charge has been taken as it was billed until now. If the
        // billing already changed today, what that change found still holds.
        final changedToday = was.earlier.where((p) => p.cycle != null && p.made == today);
        final gone = (billing || moved) && (changedToday.isEmpty ? was.chargesBetween(today, today).isNotEmpty : changedToday.first.until.isAfter(today));
        final from = gone ? DateTime(today.year, today.month, today.day + 1) : today;
        earlier = was.pricesAfter(price!, _currency, from, often: _cycle, days: _cycle == Cycle.custom ? every : 30, split: _people, charges: _taxed, from: _start, made: today);
      }
    }
    // The question may have been up a while: take in what was marked meanwhile.
    for (final s in widget.store.items) {
      if (s.id == old?.id) was = s;
    }
    // A price recorded while it was up: start again from that.
    if (was != null && (was.amount != _base!.amount || was.currency != _base!.currency)) {
      _saving = false;
      return _save();
    }
    // Saved before the logo arrived: add it afterwards.
    final late = _own ? null : (_wait?.isActive ?? false) ? _look(name) : _looking;
    _wait?.cancel();
    final store = widget.store;
    final id = old?.id ?? DateTime.now().microsecondsSinceEpoch.toString();
    final navigator = Navigator.of(context);
    final copied = widget.copy != null;
    // A copy goes back to the list, where it can be seen.
    copied ? navigator.popUntil((route) => route.isFirst) : navigator.pop();
    // It may have arrived in the store while this screen was open.
    final current = store.items.where((s) => s.id == id && s.name == name);
    final saved = Subscription(
        id: id,
        // A picture just given up for the automatic one isn't taken back.
        logo: _logo.value ?? (_restored || current.isEmpty || current.first.icon == ownIcon ? null : current.first.logo),
        name: name,
        icon: icon,
        amount: price!,
        currency: _currency,
        note: _note.text.trim(),
        earlier: earlier,
        cancelUrl: _cancel.text.trim(),
        first: _start,
        people: _people,
        cycle: _cycle,
        everyDays: _cycle == Cycle.custom ? every : 30,
        // Nothing renews after a one-time charge, so it can't be a trial.
        trial: _trial && _cycle != Cycle.once,
        reminders: _remind.toList()..sort(),
        category: _category,
        payWith: _pay,
        cardEnds: _pay == 'Bank card' && _cardMonth > 0 ? DateTime(_cardYear, _cardMonth) : null,
        list: _list,
        // The hold belongs to the start it came with.
        // A start moved since takes with it whatever was held back before it.
        pauses: was == null
            ? (_held && _start == _first ? _copied!.held : const [])
            : _start == was.first || kept
            ? was.pauses
            : [for (final p in was.pauses) if (p.to == null || !p.from.isBefore(was.first)) p],
        tax: _taxed,
        skipped: was?.skipped ?? const [],
        passed: was?.passed ?? const [],
        paidTo: was?.paidTo,
        payments: was?.payments ?? const [],
        // Just added, so there is nothing to ask about yet.
        checked: was == null ? widget.store.today : was.checked,
        cancelled: was?.cancelled,
    );
    // Paid ahead of a real change keeps what was paid; otherwise it follows.
    var after = billing || moved ? saved.rescheduled(today, billing: billing, corrected: !kept, was: was?.first) : saved;
    // Only a price that was typed wrong: a date put right changes no amount.
    if ((priced || split || taxed) && !kept) after = after.repriced(was);
    if (copied) showUndo('$name added', () => store.remove(id), name: name);
    await widget.store.save(after);
    final logo = await late;
    if (logo == null) return;
    for (final s in store.items) {
      if (s.id == id && s.name == name && s.logo != '' && s.icon != ownIcon) return store.save(s.withLogo(logo));
    }
  }

  /// True if the price really changed, false if the old one was typed wrong;
  /// null to keep editing.
  Future<bool?> _askPrice(String what, String from) {
    return showPuffDialog<bool>(
      context,
      (context) => PuffDialog(
        title: 'Did the $what change?',
        content: Text(
          '$from'
          'If it changed, past charges stay as they were.',
        ),
        actions: [
          ('Cancel', () => Navigator.pop(context), Kind.plain),
          ('Fix a mistake', () => Navigator.pop(context, false), Kind.plain),
          ('It changed', () => Navigator.pop(context, true), Kind.main),
        ],
      ),
    );
  }

  /// No question first: the message that follows takes it back.
  Future<void> _delete() async {
    final store = widget.store;
    final at = store.indexOf(old!.id);
    if (at < 0) return;
    // As saved, not as this screen has it: a logo may have landed since.
    final gone = store.items[at];
    // Every drawer underneath was about this subscription.
    // Home, or a form that was already open underneath.
    final here = ModalRoute.of(context);
    Navigator.popUntil(context, (route) => route.isFirst || (route != here && route.settings.name == 'form'));
    final mark = store.renameMark;
    Buzz.gone();
    showUndo('${gone.name} deleted', () => store.putBack(gone, at, since: mark), name: gone.name);
    await store.remove(gone.id);
  }

  /// The logo flies here from the drawer, when this is an edit.
  Widget _lands(Widget child) => old == null ? child : Landing(id: old!.id, child: child);

  Future<void> _pickDate() async {
    FocusScope.of(context).unfocus();
    final today = widget.store.today;
    final picked = await showPuffDialog<DateTime>(
      context,
      (_) => DateDialog(initial: _start, today: today, month: (context, shown) => showPuffDialog<DateTime>(context, (_) => MonthPicker(shown: shown, now: today))),
    );
    if (picked != null && mounted) setState(() => _first = picked);
  }

  final _nameFocus = FocusNode();
  late final _priceFocus = FocusNode()..addListener(_showPrice);

  /// The suggestions above fold away as the price takes over, after the list
  /// has already scrolled to it. Bring it back once they are gone.
  void _showPrice() {
    if (!_priceFocus.hasFocus) return;
    _settle?.cancel();
    _settle = Timer(Puff.glide + const Duration(milliseconds: 60), () {
      final at = _priceFocus.context;
      if (!mounted || at == null || !_priceFocus.hasFocus) return;
      Scrollable.ensureVisible(at, alignment: .5, duration: Puff.off(context) ? Duration.zero : Puff.glide, curve: Puff.glideCurve);
    });
  }

  Timer? _settle;

  Widget _bare(
    TextEditingController c,
    String label,
    double size, {
    FocusNode? focus,
    VoidCallback? next,
    bool number = false,
    bool decimal = false,
    double? width,
    TextAlign align = TextAlign.center,
    String? hint,
  }) => SizedBox(
    width: width,
    child: TextField(
      controller: c,
      focusNode: focus,
      contextMenuBuilder: fieldMenu,
      textInputAction: next == null ? null : TextInputAction.next,
      onSubmitted: next == null ? null : (_) => next(),
      textAlign: align,
      keyboardType: number ? TextInputType.numberWithOptions(decimal: decimal) : TextInputType.text,
      textCapitalization: TextCapitalization.sentences,
      style: bold.copyWith(fontSize: size),
      inputFormatters: decimal
          ? [c == _price && mils.contains(_currency) ? milsInput : decimalInput]
          : number
          ? [wholeInput]
          : [LengthLimitingTextInputFormatter(40)],
      decoration: InputDecoration(
        hintText: hint ?? label,
        hintStyle: bold.copyWith(fontSize: size, color: const Color(0xFF6B6B70)),
        border: InputBorder.none,
        isDense: true,
        contentPadding: const EdgeInsets.symmetric(vertical: 2),
      ),
    ),
  );

  /// A box with its label inside, ringed while it is typed in.
  Widget _boxed(String label, FocusNode focus, Widget child) => ListenableBuilder(
    listenable: focus,
    child: child,
    builder: (context, child) => AnimatedContainer(
      duration: Puff.off(context) ? Duration.zero : Puff.glide,
      curve: Puff.glideCurve,
      margin: const EdgeInsets.only(top: 8),
      padding: const EdgeInsets.fromLTRB(14, 8, 8, 6),
      decoration: BoxDecoration(color: card, borderRadius: corner(10), border: Border.all(color: focus.hasFocus ? accent : card, width: 2)),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          ExcludeSemantics(child: Text(label, style: dim.copyWith(color: focus.hasFocus ? accent : soft))),
          child!,
        ],
      ),
    ),
  );

  /// Read out as one, name and control, unless there are two controls.
  Widget _line(String label, Widget control, {bool last = false, bool merge = true}) {
    // Large text on a narrow screen puts the value under its label.
    final stacked = MediaQuery.sizeOf(context).width / (MediaQuery.textScalerOf(context).scale(14) / 14) < 240;
    final name = Text(label, style: const TextStyle(color: pale, fontSize: 14, fontWeight: FontWeight.w500));
    // Shrinks rather than overflows at large text sizes.
    final value = Align(
      alignment: Alignment.centerRight,
      child: FittedBox(fit: BoxFit.scaleDown, child: control),
    );
    final line = Container(
    constraints: const BoxConstraints(minHeight: 52),
    margin: const EdgeInsets.symmetric(horizontal: 16),
    decoration: last ? null : BoxDecoration(border: Border(bottom: BorderSide(color: raised))),
    child: stacked
        ? Padding(
            padding: const EdgeInsets.symmetric(vertical: 8),
            child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [name, value]),
          )
        : Row(
            children: [
              // Not flexible, so the value gets all the rest and stays on the right.
              ConstrainedBox(constraints: const BoxConstraints(maxWidth: 170), child: name),
              const SizedBox(width: 8),
              Expanded(child: value),
            ],
          ),
    );
    return merge ? MergeSemantics(child: line) : line;
  }

  /// The four in a row, or two by two when large text would run them together.
  Widget _billing(BuildContext context, Map<Cycle, String> cycles) {
    final big = MediaQuery.textScalerOf(context).scale(13) > 15;
    Widget choice(MapEntry<Cycle, String> c) => Expanded(
      child: Semantics(
        selected: _cycle == c.key,
        child: Press(
          onTap: () {
            Buzz.pick();
            setState(() => _cycle = c.key);
          },
          label: c.value,
          radius: 6,
          child: AnimatedContainer(
            duration: Puff.off(context) ? Duration.zero : Puff.glide,
            curve: Puff.glideCurve,
            height: big ? 52 : 44,
            padding: const EdgeInsets.symmetric(horizontal: 4),
            alignment: Alignment.center,
            decoration: BoxDecoration(color: _cycle == c.key ? raised : Colors.transparent, borderRadius: corner(6)),
            child: ExcludeSemantics(
              child: FittedBox(fit: BoxFit.scaleDown, child: Text(c.value, style: bold.copyWith(fontSize: 13, color: _cycle == c.key ? ink : soft))),
            ),
          ),
        ),
      ),
    );
    final all = cycles.entries.toList();
    Widget row(List<MapEntry<Cycle, String>> some) => Row(
      children: [
        for (var i = 0; i < some.length; i++) ...[if (i > 0) const SizedBox(width: 4), choice(some[i])],
      ],
    );
    return Container(
      padding: const EdgeInsets.all(4),
      decoration: BoxDecoration(color: cell, borderRadius: corner(10)),
      child: big ? Column(children: [row(all.sublist(0, 2)), const SizedBox(height: 4), row(all.sublist(2))]) : row(all),
    );
  }

  Widget _menu<T>(T value, Map<T, String> options, ValueChanged<T> onChanged) =>
      MenuValue<T>(value: value, options: options, onPick: (v) => setState(() => onChanged(v)));

  /// A menu of your own names, with a way to make another.
  Widget _groupMenu(Group group, String value, ValueChanged<String> onChanged) => MenuValue<String>(
    value: value,
    // No name can be empty, so this value is free for "+ New".
    options: {for (final name in widget.store.groups(group)) name: name, '': '+ New'},
    special: '',
    onPick: (v) async {
      final name = v == '' ? await newGroup(context, widget.store, group) : v;
      if (name != null && mounted) setState(() => onChanged(name));
    },
  );

  /// Free text, under its label.
  Widget _written(TextEditingController c, String label, int most, {int lines = 1, TextInputType? keyboard}) => Padding(
    padding: const EdgeInsets.fromLTRB(16, 4, 16, 4),
    child: TextField(
      controller: c,
      style: bold.copyWith(fontSize: 14),
      minLines: 1,
      maxLines: lines,
      keyboardType: keyboard ?? TextInputType.multiline,
      textCapitalization: keyboard == null ? TextCapitalization.sentences : TextCapitalization.none,
      autocorrect: keyboard == null,
      inputFormatters: [LengthLimitingTextInputFormatter(most)],
      contextMenuBuilder: fieldMenu,
      // A box of its own, so it reads as somewhere to type.
      decoration: field(label: label),
    ),
  );

  Widget _group(List<Widget> lines) => Container(
    margin: const EdgeInsets.only(bottom: 12),
    decoration: BoxDecoration(color: card, borderRadius: corner(10)),
    child: Material(type: MaterialType.transparency, child: Column(children: lines)),
  );

  @override
  Widget build(BuildContext context) {
    Map<String, String> same(List<String> v) => {for (final x in v) x: x};
    const cycles = {Cycle.monthly: 'Monthly', Cycle.yearly: 'Yearly', Cycle.once: 'One-time', Cycle.custom: 'Custom'};
    // With the keyboard up on a phone held sideways, the fields need the room.
    final cramped = MediaQuery.sizeOf(context).height - MediaQuery.viewInsetsOf(context).bottom < 260;
    // Read before anything is touched.
    final dirty = _atFirst != _state;
    return PopScope(
      canPop: !dirty,
      onPopInvokedWithResult: (popped, _) {
        if (!popped) _leave();
      },
      child: Scaffold(
      body: Stack(
        children: [
          SafeArea(
            child: Column(
              children: [
                if (cramped) const SizedBox.shrink() else TopBar(
                  old == null ? 'New subscription' : 'Edit subscription',
                  action: old != null || widget.copy != null
                      ? null
                      : Pill(
                          label: 'Fill from a screenshot',
                          onTap: _scan,
                          // Dimmed while a picture is being read.
                          child: AnimatedOpacity(
                            duration: Puff.off(context) ? Duration.zero : Puff.glide,
                            curve: Puff.glideCurve,
                            opacity: _reading ? .35 : 1,
                            child: const Glyph(Glyph.scan, size: 20),
                          ),
                        ),
                ),
                Expanded(
                  child: FadeTop(child: ListView(
                    padding: const EdgeInsets.fromLTRB(16, 4, 16, 12),
                    children: [
                      // Room round the icon for the corner badge to be tapped.
                      Center(
                        child: ValueListenableBuilder(
                          valueListenable: _logo,
                          builder: (context, logo, _) => SizedBox(
                          width: 112,
                          height: 84,
                          child: Stack(
                            children: [
                              Positioned(
                                left: 22,
                                top: 16,
                                child: Reveal(
                                  child: Press(
                                    onTap: _chooseIcon,
                                    label: 'Change icon',
                                    radius: 12,
                                    child: _lands(AnimatedSwitcher(
                                    duration: Puff.off(context) ? Duration.zero : Puff.glide,
                                    switchInCurve: Puff.glideCurve,
                                    transitionBuilder: (child, a) => ScaleTransition(
                                      scale: Tween(begin: .88, end: 1.0).animate(a),
                                      child: FadeTransition(opacity: a, child: child),
                                    ),
                                    child: ServiceIcon(icon, key: ValueKey(logo ?? (icon == 'other' ? letterOf(_name.text) : icon)), logo: logo, name: _name.text, size: 68),
                                  ))),
                                ),
                              ),
                              // Says the icon can be changed; taps go through to it.
                              Positioned(
                                right: 14,
                                bottom: 0,
                                child: IgnorePointer(
                                  child: Container(
                                    width: 24,
                                    height: 24,
                                    alignment: Alignment.center,
                                    decoration: BoxDecoration(color: raised, shape: BoxShape.circle, border: Border.all(color: bg, width: 2)),
                                    child: const Glyph(Glyph.pencil, size: 11),
                                  ),
                                ),
                              ),
                              if (logo != null && logo.isNotEmpty)
                                Positioned(
                                  top: 0,
                                  right: 0,
                                  child: Reveal(
                                    rise: 0,
                                    scale: .6,
                                    // A node of its own, the size of the button.
                                    child: Semantics(container: true, child: Press(
                                      onTap: _own ? _auto : _dropLogo,
                                      label: _own ? 'Back to automatic icon' : 'Remove logo',
                                      radius: 12,
                                      child: SizedBox(
                                        width: 44,
                                        height: 44,
                                        child: Center(
                                          child: Container(
                                            width: 24,
                                            height: 24,
                                            alignment: Alignment.center,
                                            decoration: BoxDecoration(
                                              color: raised,
                                              shape: BoxShape.circle,
                                              border: Border.all(color: bg, width: 2),
                                            ),
                                            child: const Glyph(Glyph.close, size: 11),
                                          ),
                                        ),
                                      ),
                                    )),
                                  ),
                                ),
                            ],
                          ),
                          ),
                        ),
                      ),
                      if (old == null && widget.copy == null) ...[
                        AnimatedSize(
                          duration: Puff.off(context) ? Duration.zero : Puff.glide,
                          curve: Puff.glideCurve,
                          child: _read == null
                              ? const SizedBox(width: double.infinity)
                              : Padding(
                                  padding: const EdgeInsets.fromLTRB(16, 8, 16, 0),
                                  child: Semantics(liveRegion: true, child: Text(_read!, textAlign: TextAlign.center, style: dim.copyWith(fontSize: 13))),
                                ),
                        ),
                        const SizedBox(height: 8),
                      ],
                      _boxed('Name', _nameFocus, Semantics(label: 'Name', child: _bare(_name, 'Name', 18, hint: 'Netflix', focus: _nameFocus, next: _priceFocus.requestFocus, align: TextAlign.start))),
                      if (old == null && widget.copy == null)
                        AnimatedSize(
                          duration: Puff.off(context) ? Duration.zero : Puff.glide,
                          curve: Puff.glideCurve,
                          child: _twin() == null
                              ? const SizedBox(width: double.infinity)
                              : Padding(
                                  padding: const EdgeInsets.fromLTRB(16, 8, 16, 0),
                                  child: Reveal(
                                    rise: 8,
                                    child: Semantics(liveRegion: true, child: Text('You already have ${_twin()!.name}. You can still add this one.', textAlign: TextAlign.center, style: dim.copyWith(fontSize: 13, color: accent))),
                                  ),
                                ),
                        ),
                      NameSuggestions(
                        name: _name,
                        focus: _nameFocus,
                        onPick: (n) {
                          _name.value = TextEditingValue(text: n, selection: TextSelection.collapsed(offset: n.length));
                          _priceFocus.requestFocus();
                        },
                      ),
                      _boxed(
                        'Price',
                        _priceFocus,
                        Row(
                          children: [
                            Expanded(child: Semantics(label: 'Price', child: _bare(_price, '0', 24, number: true, decimal: !whole.contains(_currency), focus: _priceFocus, align: TextAlign.start))),
                            const SizedBox(width: 8),
                            Builder(
                              builder: (anchor) => Press(
                                onTap: () => _pickCurrency(anchor),
                                label: 'Currency, $_currency',
                                radius: 6,
                                child: ExcludeSemantics(
                                  child: Ink(
                                    decoration: BoxDecoration(color: raised, borderRadius: corner(6)),
                                    padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 10),
                                    child: Row(
                                      mainAxisSize: MainAxisSize.min,
                                      children: [
                                        Text(currencies[_currency]!.$1, style: bold.copyWith(fontSize: 14)),
                                        const SizedBox(width: 4),
                                        const Glyph(Glyph.down, size: 12),
                                      ],
                                    ),
                                  ),
                                ),
                              ),
                            ),
                          ],
                        ),
                      ),
                      if (_currency != home) _converted(),
                      const SizedBox(height: 12),
                      _billing(context, cycles),
                      const SizedBox(height: 12),
                      Reveal(
                        index: 1,
                        child: _group([
                          _line(
                            'Split between',
                            _menu<int>(_people, {1: 'Just me', for (var i = 2; i <= maxPeople; i++) i: '$i people'}, (v) => setState(() => _people = v)),
                          ),
                          if (_cycle == Cycle.custom) _line('Days between', _bare(_every, '30', 14, number: true, width: 80)),
                          _line(
                            _trial && _cycle != Cycle.once ? 'Trial ends' : 'First payment',
                            TextTap('${shortDate(_start)} ${_start.year}', onTap: _pickDate, color: ink, padding: 0),
                          ),
                          if (_cycle != Cycle.once) _line('Free trial', Toggle(value: _trial, onChanged: (v) => setState(() => _trial = v))),
                          _line(
                            'Bank charges',
                            Row(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                SizedBox(
                                  width: 80,
                                  child: TextField(
                                    controller: _tax,
                                    contextMenuBuilder: fieldMenu,
                                    onChanged: (_) => _taxTyped = true,
                                    textAlign: TextAlign.end,
                                    keyboardType: const TextInputType.numberWithOptions(decimal: true),
                                    inputFormatters: [percentInput],
                                    style: bold.copyWith(fontSize: 14),
                                    decoration: const InputDecoration(hintText: '0', border: InputBorder.none, isDense: true),
                                  ),
                                ),
                                Text(' %', style: bold.copyWith(fontSize: 14, color: soft)),
                              ],
                            ),
                          ),
                          ReminderChips(_remind, onToggle: (d) => setState(() => _remind.contains(d) ? _remind.remove(d) : _remind.add(d))),
                        ]),
                      ),
                      const SizedBox(height: 2),
                      Reveal(
                        index: 2,
                        child: _group([
                          _line('Category', _groupMenu(Group.category, _category, (v) => _picked = v)),
                          _line('Pay with', _menu(_pay, same(payments), (v) => _pay = v)),
                          if (_pay == 'Bank card')
                            _line(
                              'Card expires',
                              merge: false,
                              Row(
                                mainAxisSize: MainAxisSize.min,
                                children: [
                                  _menu<int>(_cardMonth, {0: 'Not set', for (var m = 1; m <= 12; m++) m: months[m - 1].substring(0, 3)}, (v) => setState(() => _cardMonth = v)),
                                  if (_cardMonth > 0) ...[
                                    const SizedBox(width: 8),
                                    // A year already past stays in the list, so it can be shown.
                                    _menu<int>(_cardYear, {for (final y in {_cardYear, for (var n = 0; n <= 12; n++) widget.store.today.year + n}.toList()..sort()) y: '$y'}, (v) => setState(() => _cardYear = v)),
                                  ],
                                ],
                              ),
                            ),
                          _line('List', _groupMenu(Group.list, _list, (v) => _list = v), last: true),
                        ]),
                      ),
                      Reveal(
                        index: 3,
                        child: _group([
                          _written(_note, 'Description', 500, lines: 4),
                          _written(_cancel, 'Cancel link', 300, keyboard: TextInputType.url),
                        ]),
                      ),
                      if (old != null)
                        TextTap('Delete subscription', onTap: _delete, color: danger),
                    ],
                  )),
                ),
                Padding(
                  padding: EdgeInsets.fromLTRB(16, 0, 16, cramped ? 4 : 16),
                  child: Column(
                    children: [
                      if (_problem != null)
                        Padding(
                          padding: const EdgeInsets.only(bottom: 8),
                          child: Semantics(liveRegion: true, child: Text(_problem!, style: const TextStyle(color: Color(0xFFFF8FA3)))),
                        ),
                      BigButton('Save', height: cramped ? 40 : 52, fontSize: 16, onTap: _save),
                    ],
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    ),
    );
  }
}
