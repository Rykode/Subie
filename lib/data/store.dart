/// Every subscription, kept on the phone as one JSON value.
library;

import 'dart:async';
import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'backup.dart';
import 'links.dart';
import 'plan.dart';
import 'logos.dart';
import 'subscription.dart';

/// The two ways of sorting subscriptions that are yours to name.
enum Group {
  list(['Personal', 'Work']),
  category(['Entertainment', 'Work', 'Health', 'Utilities', 'Storage']);

  const Group(this.atFirst);
  final List<String> atFirst;
  String get key => '${name}Names';
  String of(Subscription s) => this == Group.list ? s.list : s.category;
}

/// What the icon of one whose picture was chosen by hand is called. It draws
/// as any unknown one would, should the picture be gone.
const ownIcon = 'own';

const maxGroupName = 24;
const maxBudget = maxAmount;

class Store extends ChangeNotifier {
  Store(this._prefs, {DateTime Function()? clock})
    : _clock = clock ?? DateTime.now {
    // Before anything is counted or worded.
    final chosen = _prefs.getString('currency');
    home = currencies.containsKey(chosen) ? chosen! : 'PKR';
    _format();
    addListener(() => unawaited(autoBackup()));
    final saved = _prefs.getString(_key);
    if (saved == null) return;
    try {
      for (final j in jsonDecode(saved) as List) {
        try {
          _items.add(Subscription.fromJson((j as Map).cast<String, Object?>()));
        } catch (e) {
          unreadable++;
          debugPrint('Could not read a saved subscription: $e');
        }
      }
    } catch (e) {
      unreadable = 1;
      debugPrint('Could not read saved subscriptions: $e');
    }
    // Keep what can't be read aside, so the next save doesn't destroy it.
    if (unreadable > 0) _prefs.setString('$_key.unreadable', saved);
  }

  static const _key = 'subscriptions';
  final SharedPreferences _prefs;
  final DateTime Function() _clock;
  final _items = <Subscription>[];

  Future<void>? _reloading;

  /// A reload puts back what was saved when it began, so anything saved while
  /// one runs has to wait for it.
  Future<void> _reload() => _reloading ??= _prefs.reload().whenComplete(() => _reloading = null);

  Future<T> _put<T>(Future<T> Function() write) {
    final busy = _reloading;
    return busy == null ? write() : busy.then((_) => _put(write), onError: (_) => _put(write));
  }

  /// Runs after every change, for reminders.
  Future<void> Function(List<Subscription>)? onChanged;

  /// Fetches today's rates.
  Future<Rates> Function()? onRates;

  /// The subscription whose reminder was tapped, until the home screen shows it.
  final opening = ValueNotifier<String?>(null);

  /// A reminder's payload starts with its subscription. A test one has none.
  void openFrom(String? payload) {
    final id = payload?.split('|').first ?? '';
    if (id.isNotEmpty) opening.value = id;
  }

  /// The tap that started the app. Android can hand the same one over again
  /// when it brings the app back, so each counts once.
  Future<bool> openFromLaunch(String? payload) async {
    if (payload == null || payload == _prefs.getString('launchedFrom')) return false;
    await _put(() => _prefs.setString('launchedFrom', payload));
    openFrom(payload);
    return true;
  }

  /// The cancel page of the subscription a reminder is about, if it has one.
  Uri? cancelPage(String? payload) {
    final i = indexOf(payload?.split('|').first ?? '');
    return i < 0 ? null : webLink(_items[i].cancelUrl);
  }

  /// An icon shortcut, until the home screen acts on it.
  final shortcut = ValueNotifier<String?>(null);

  /// Shows a test notification; returns what stopped it, or null.
  Future<String?> Function()? onTest;

  /// Whether the phone is keeping notifications back.
  Future<bool> Function()? onBlocked;

  /// Asks to be allowed to notify; returns what stopped it, or null.
  Future<String?> Function()? onAllow;

  /// The first run: nothing saved and the intro not seen.
  bool get needsIntro => !(_prefs.getBool('introSeen') ?? false) && _items.isEmpty;
  Future<void> finishIntro() => _put(() => _prefs.setBool('introSeen', true));

  List<int> get defaultReminders => _prefs.getStringList('defaultReminders')?.map(int.parse).toList() ?? const [1];
  Future<void> setDefaultReminders(List<int> v) async {
    await _put(() => _prefs.setStringList('defaultReminders', [for (final d in v) '$d']));
    notifyListeners();
  }

  String get defaultPay => _prefs.getString('defaultPay') ?? payments.first;
  Future<void> setDefaultPay(String v) async {
    await _put(() => _prefs.setString('defaultPay', v));
    notifyListeners();
  }

  /// Logos saved before they were asked for at full size are fetched again.
  /// The picture's own size says which, so a restored backup is caught too.
  /// At most once a day, so a name no longer found isn't asked for endlessly.
  Future<void> sharpenLogos() async {
    final day = today.toIso8601String();
    if (!findLogos || _prefs.getString('sharpTried') == day) return;
    // One chosen by hand is never fetched over.
    bool small(Subscription s) => s.icon != ownIcon && (logoWidth(s.logo) ?? 999) <= 100;
    final names = {for (final s in items) if (small(s)) s.name};
    if (names.isEmpty) return;
    await _put(() => _prefs.setString('sharpTried', day));
    for (final name in names) {
      // Turned off since the last one.
      if (!findLogos) return;
      String? logo;
      try {
        logo = await findLogo(name);
      } catch (e) {
        debugPrint('No sharper logo: $e');
      }
      if (logo == null) continue;
      // One at a time, each read as it is now: it may have been deleted, paid
      // or edited while the one before was being saved.
      for (final id in [for (final s in items) if (s.name == name) s.id]) {
        for (final now in items.where((e) => e.id == id && e.name == name && small(e)).toList()) {
          await save(now.withLogo(logo));
        }
      }
    }
  }

  // How it looks, chosen in Settings.
  static const looks = {
    'accent': {'cobalt': 'Cobalt', 'champagne': 'Champagne', 'teal': 'Teal', 'violet': 'Violet', 'coral': 'Coral'},
    'background': {'grey': 'Grey', 'black': 'Black', 'slate': 'Slate'},
    'calendar': {'stickers': 'Tilted', 'straight': 'Straight', 'dots': 'Dots'},
    'weekStart': {'monday': 'Monday', 'sunday': 'Sunday'},
    'motion': {'full': 'Full', 'subtle': 'Subtle', 'none': 'Off'},
    'corners': {'soft': 'Soft', 'sharp': 'Sharp', 'round': 'Round'},
    'density': {'comfortable': 'Comfortable', 'compact': 'Compact'},
    'haptics': {'on': 'On', 'off': 'Off'},
    'icon': {'cobalt': 'Cobalt', 'champagne': 'Champagne', 'teal': 'Teal', 'violet': 'Violet', 'coral': 'Coral'},
    'dates': {'dayFirst': '8 Jan', 'monthFirst': 'Jan 8'},
    'amounts': {'decimals': 'With decimals', 'whole': 'No decimals'},
    // Changed by tapping the total on the home screen.
    'totalView': {'month': 'This month', 'year': 'The year', 'day': 'Per day'},
  };

  /// The globals that say how dates and amounts are written.
  void _format() {
    monthFirst = look('dates') == 'monthFirst';
    wholeMoney = look('amounts') == 'whole';
  }

  /// What a swipe on a row can offer, and how many at once.
  static const swipeNames = {'paid': 'Paid', 'pause': 'Pause', 'delete': 'Delete', 'edit': 'Edit', 'duplicate': 'Duplicate'};
  static const maxSwipe = 3;

  /// Nothing chosen yet: a row offers Paid or else Pause, and Delete.
  bool get swipeChosen => _goodSwipe(_prefs.getStringList('swipe')) != null;
  List<String> get swipe => _goodSwipe(_prefs.getStringList('swipe')) ?? const ['paid', 'pause', 'delete'];

  static List<String>? _goodSwipe(List<dynamic>? v) {
    final out = [for (final k in swipeNames.keys) if (v?.contains(k) ?? false) k];
    return out.isEmpty || out.length > maxSwipe ? null : out;
  }

  /// False when that would leave none, or too many.
  Future<bool> setSwipe(String action, bool on) async {
    final next = {...swipe};
    on ? next.add(action) : next.remove(action);
    final good = _goodSwipe(next.toList());
    if (good == null) return false;
    await _put(() => _prefs.setStringList('swipe', good));
    notifyListeners();
    return true;
  }

  /// The figures under the home total.
  static const figureNames = {'paid': 'Paid this month', 'week': 'Next 7 days', 'budget': 'Budget'};
  Set<String> get figuresHidden => {...?_prefs.getStringList('figuresHidden')};
  Future<void> showFigure(String figure, bool shown) async {
    final hidden = figuresHidden;
    shown ? hidden.remove(figure) : hidden.add(figure);
    await _put(() => _prefs.setStringList('figuresHidden', hidden.toList()));
    notifyListeners();
  }

  /// The colours a list or category can be given.
  static const tintNames = {'red': 'Red', 'amber': 'Amber', 'lime': 'Lime', 'green': 'Green', 'sky': 'Sky', 'purple': 'Purple', 'pink': 'Pink'};

  /// Each named one's colour; lists and categories are kept apart.
  Map<String, String> tints(Group g) {
    try {
      return _goodTints(jsonDecode(_prefs.getString('${g.name}Tints') ?? '{}'));
    } catch (_) {
      return {};
    }
  }

  static Map<String, String> _goodTints(Object? v) => {
    if (v is Map)
      for (final e in v.entries)
        if (e.key case final String name when tintNames.containsKey(e.value)) name: e.value as String,
  };

  /// The colours a row of [s] is marked with: its list's, then its category's.
  List<String> marks(Subscription s) => [for (final g in Group.values) if (tints(g)[g.of(s)] case final colour?) colour];

  Future<void> _keepTints(Group g, Map<String, String> v) => _put(() => _prefs.setString('${g.name}Tints', jsonEncode(v)));

  /// Null takes the colour away.
  Future<void> setTint(Group g, String name, String? colour) async {
    final next = tints(g)..remove(name);
    if (tintNames.containsKey(colour)) next[name] = colour!;
    await _keepTints(g, next);
    notifyListeners();
  }

  /// The parts of the home screen, in the order Subie came with.
  static const homeParts = {'total': 'Total', 'next': 'Next charge', 'calendar': 'Calendar', 'list': 'All subscriptions'};

  List<String> get homeOrder {
    final saved = <String>{...?_prefs.getStringList('homeOrder')}.where(homeParts.containsKey).toList();
    return [...saved, ...homeParts.keys.where((part) => !saved.contains(part))];
  }

  Set<String> get homeHidden => {...?_prefs.getStringList('homeHidden')};

  Future<void> moveUp(String part) async {
    final order = homeOrder;
    final at = order.indexOf(part);
    if (at < 1) return;
    order
      ..removeAt(at)
      ..insert(at - 1, part);
    await _put(() => _prefs.setStringList('homeOrder', order));
    notifyListeners();
  }

  Future<void> showPart(String part, bool shown) async {
    final hidden = homeHidden;
    shown ? hidden.remove(part) : hidden.add(part);
    await _put(() => _prefs.setStringList('homeHidden', hidden.toList()));
    notifyListeners();
  }

  /// The choice for [key], or its first, which is how Subie came.
  String look(String key) {
    final v = _prefs.getString(key);
    return looks[key]!.containsKey(v) ? v! : looks[key]!.keys.first;
  }

  Future<void> setLook(String key, String v) async {
    await _put(() => _prefs.setString(key, v));
    _format();
    notifyListeners();
    // Reminders waiting are worded the old way.
    if (key == 'dates' || key == 'amounts') await _remind();
  }

  /// A louder reminder, three days and one day before a free trial ends.
  bool get trialCountdown => _prefs.getBool('trialCountdown') ?? true;

  /// Whether reminders say what will be charged.
  bool get priceInReminders => _prefs.getBool('priceInReminders') ?? true;

  static const sounds = {'default': 'Phone default', 'silent': 'Silent'};
  String get reminderSound => sounds.containsKey(_prefs.getString('reminderSound')) ? _prefs.getString('reminderSound')! : 'default';

  Future<void> setReminderWords({bool? countdown, bool? price, String? sound}) async {
    if (countdown != null) await _put(() => _prefs.setBool('trialCountdown', countdown));
    if (price != null) await _put(() => _prefs.setBool('priceInReminders', price));
    if (sound != null && sounds.containsKey(sound)) await _put(() => _prefs.setString('reminderSound', sound));
    notifyListeners();
    await _remind();
  }

  // Receipt pictures: which file goes with which payment. Kept on this phone
  // only, never in a backup.
  Map<String, String> get _receipts {
    try {
      return (jsonDecode(_prefs.getString('receipts') ?? '{}') as Map).cast<String, String>();
    } catch (_) {
      return {};
    }
  }

  static String _receiptKey(String id, DateTime charge) => '$id|${charge.toIso8601String().substring(0, 10)}';

  String? receiptFor(String id, DateTime charge) => _receipts[_receiptKey(id, charge)];

  Future<void> setReceipt(String id, DateTime charge, String? file) async {
    await _keepReceiptAs(id, charge, file);
    await autoBackup();
  }

  Future<void> _keepReceiptAs(String id, DateTime charge, String? file) async {
    final all = _receipts;
    final key = _receiptKey(id, charge);
    file == null ? all.remove(key) : all[key] = file;
    await _put(() => _prefs.setString('receipts', jsonEncode(all)));
    notifyListeners();
  }

  /// A payment moved by a date put right takes its picture along.
  void _carryReceipts(Subscription was, Subscription now) {
    // Only a new schedule moves payments, and it keeps their order: the nth
    // stays the nth, whatever its date and amount are now.
    if (was.first == now.first && was.cycle == now.cycle && was.everyDays == now.everyDays) return;
    final all = _receipts;
    final files = [for (final p in was.payments) all.remove(_receiptKey(was.id, p.charge))];
    if (files.every((f) => f == null)) return;
    // With as many payments as before, the nth is still the nth. Otherwise each
    // goes to the payment nearest its old day that has none.
    final free = [for (final p in now.payments) p.charge];
    for (var i = 0; i < files.length; i++) {
      final file = files[i];
      if (file == null) continue;
      final old = was.payments[i].charge;
      var to = old;
      if (was.payments.length == now.payments.length) {
        to = now.payments[i].charge;
      } else if (free.isNotEmpty) {
        int away(DateTime d) => d.difference(old).inHours.abs();
        to = free.reduce((a, b) => away(b) < away(a) ? b : a);
      }
      free.remove(to);
      // Kept under its old day where there is nowhere else for it.
      final key = _receiptKey(was.id, to);
      all[all.containsKey(key) ? _receiptKey(was.id, old) : key] = file;
    }
    unawaited(_put(() => _prefs.setString('receipts', jsonEncode(all))));
  }

  /// Deletes the pictures of subscriptions that are gone. Only run as the app
  /// starts, when there is nothing left to undo. A picture is never dropped for
  /// its payment's day alone: dates get put right, and backups brought back.
  Future<void> sweepReceipts() async {
    // What couldn't be read may still own some.
    if (unreadable > 0 || _prefs.containsKey('$_key.unreadable')) return;
    final all = _receipts
      ..removeWhere((key, _) => !_items.any((s) => key.startsWith('${s.id}|')));
    await _put(() => _prefs.setString('receipts', jsonEncode(all)));
    await sweepReceiptPictures(all.values.toList());
  }

  /// Whether names are looked up online for their logo.
  bool get findLogos => _prefs.getBool('findLogos') ?? true;
  Future<void> setFindLogos(bool v) async {
    await _put(() => _prefs.setBool('findLogos', v));
    notifyListeners();
  }

  /// Kept on this phone only: a backup must not lock another one.
  bool get lockOn => _prefs.getBool('lockOn') ?? false;
  Future<void> setLock(bool v) async {
    await _put(() => _prefs.setBool('lockOn', v));
    notifyListeners();
    // Reminders say less while it is on.
    await _remind();
  }

  /// Android's own backup brings settings to another phone that belong to the
  /// one they were made on. [fresh] is whether this install is new there.
  Future<void> arrived({required bool fresh}) async {
    if (fresh && (_prefs.getBool('installed') ?? false)) {
      for (final key in const ['lockOn', 'autoFolder', 'autoFolderName', 'autoAt', 'autoFailed', 'launchedFrom', 'receipts']) {
        await _put(() => _prefs.remove(key));
      }
    }
    await _put(() => _prefs.setBool('installed', true));
  }

  var _switch = 0;

  /// Counts everything in [code] from now on. Nothing saved is rewritten: the
  /// budget and the rates are only read differently. Returns what stopped it.
  Future<String?> setHome(String code) async {
    if (!currencies.containsKey(code)) return null;
    // Counted first: going back to the one in use also ends a wait for another.
    final turn = ++_switch;
    if (code == home) return null;
    if (!rates.containsKey(code)) {
      final problem = await refreshRates();
      // Another one was picked while this one waited.
      if (turn != _switch) return null;
      if (problem != null) return problem;
      if (!rates.containsKey(code)) return 'There is no rate for $code yet.';
    }
    home = code;
    await _put(() => _prefs.setString('currency', code));
    notifyListeners();
    await _remind();
    return null;
  }

  String get _budgetIn => switch (_prefs.getString('budgetIn')) { final String c when currencies.containsKey(c) => c, _ => 'PKR' };

  /// The most to spend in a month, in [home]; 0 is no budget. It is kept in the
  /// currency it was typed in.
  num get budget {
    final typed = _prefs.get('budget') as num? ?? 0;
    final from = _budgetIn;
    if (typed == 0 || from == home) return typed;
    final rate = rates[from];
    return rate == null ? 0 : inUnits(typed * rate);
  }

  Future<void> setBudget(num v) => _keepBudget(v, home).then((_) => notifyListeners());

  Future<void> _keepBudget(num v, String code) async {
    final most = v.clamp(0, maxBudget);
    most == most.roundToDouble() ? await _put(() => _prefs.setInt('budget', most.round())) : await _put(() => _prefs.setDouble('budget', most.toDouble()));
    await _put(() => _prefs.setString('budgetIn', code));
  }

  /// What the bank usually adds to a foreign price, in percent.
  double get bankTax => _prefs.getDouble('bankTax') ?? 0;
  Future<void> setBankTax(double v) async {
    await _put(() => _prefs.setDouble('bankTax', v.clamp(0, maxTax).toDouble()));
    notifyListeners();
  }

  /// The order of the home list: by 'next' charge, 'price' (what a month of it costs) or 'name'.
  String get sort => _prefs.getString('sort') ?? 'next';
  Future<void> setSort(String v) async {
    if (!sorts.containsKey(v)) return;
    await _put(() => _prefs.setString('sort', v));
    notifyListeners();
  }

  static const sorts = {'next': 'Next charge', 'price': 'Monthly cost', 'name': 'Name'};

  /// The home list, in the order asked for.
  List<Subscription> listed() {
    final all = upcoming();
    final known = rates;
    // A month of it, in rupees; one with no rate goes last.
    double cost(Subscription s) {
      final month = s.cycle == Cycle.once ? s.share : s.yearly / 12;
      return (toHome(month, s.currency, known) ?? -1).toDouble();
    }

    if (sort == 'name') all.sort((a, b) => a.name.toLowerCase().compareTo(b.name.toLowerCase()));
    // Ended and paused ones cost nothing now, so they stay at the bottom.
    int gone(Subscription s) => s.next(today) == null ? 1 : 0;
    if (sort == 'price') {
      all.sort((a, b) => gone(a) != gone(b) ? gone(a) - gone(b) : cost(b).compareTo(cost(a)));
    }
    return all;
  }

  /// Whether to ask now and then if something is still used.
  bool get askUse => _prefs.getBool('askUse') ?? true;
  Future<void> setAskUse(bool v) async {
    await _put(() => _prefs.setBool('askUse', v));
    notifyListeners();
  }

  /// The next one to ask about: the dearest of those due.
  Subscription? get toAsk {
    if (!askUse) return null;
    final due = [for (final s in shown) if (s.askDue(today)) s];
    if (due.isEmpty) return null;
    return due.reduce((a, b) => sumHome({b.currency: b.yearly}, rates) > sumHome({a.currency: a.yearly}, rates) ? b : a);
  }

  /// What the charges on [date] come to, added up and then rounded.
  num dayTotal(DateTime date) => sumHome(_together([for (final s in shown) s.totalsBetween(date, date)]), rates);

  /// Records that couldn't be read when the app started; they are set aside.
  var unreadable = 0;

  /// Everything charging in a month against the budget, whatever list is shown.
  num monthSpend(DateTime month) {
    final from = DateTime(month.year, month.month);
    final to = DateTime(month.year, month.month + 1, 0);
    return sumHome(_together([for (final s in _items) s.totalsBetween(from, to)]), rates);
  }

  /// Still to be charged in the next [days] days, today included.
  num dueSoon([int days = 7]) => _left(today, DateTime(today.year, today.month, today.day + days - 1));

  /// Charged from [from] to [to] and not marked paid.
  num _left(DateTime from, DateTime to) => sumHome(_together(shown.expand((s) {
    final paid = s.paidTo;
    // Gone past by a later mark, and still owed.
    final missed = [
      for (final d in s.passed)
        if (paid != null && d.isBefore(paid) && !d.isBefore(from) && !d.isAfter(to) && !(d == today && s.stoppedOn(today))) s.totalsBetween(d, d),
    ];
    final after = paid == null || paid.isBefore(from) ? from : DateTime(paid.year, paid.month, paid.day + 1);
    // The charge on the day of cancelling or pausing has been taken.
    if (!s.stoppedOn(today) || after.isAfter(today) || to.isBefore(today)) return [s.totalsBetween(after, to), ...missed];
    return [
      ...missed,
      s.totalsBetween(after, DateTime(today.year, today.month, today.day - 1)),
      s.totalsBetween(DateTime(today.year, today.month, today.day + 1), to),
    ];
  })), rates);

  bool get remindersOn => _prefs.getBool('remindersOn') ?? true;

  /// When reminders arrive, in minutes from midnight.
  int get remindAt => _prefs.getInt('remindAt') ?? 9 * 60;

  Future<void> setReminders({bool? on, int? at}) async {
    if (on != null) await _put(() => _prefs.setBool('remindersOn', on));
    if (at != null) await _put(() => _prefs.setInt('remindAt', at));
    notifyListeners();
    await _remind();
  }

  Future<void> _remind() async {
    try {
      await onChanged?.call(items);
    } catch (e) {
      debugPrint('Could not set reminders: $e');
    }
  }

  /// The list being looked at; null is all of them.
  String? get list => _list;
  set list(String? v) {
    _list = v;
    notifyListeners();
  }

  String? _list;
  Iterable<Subscription> get shown =>
      _items.where((s) => _list == null || s.list == _list);

  DateTime get now => _clock();
  DateTime get today => Subscription.day(now);
  List<Subscription> get items => List.unmodifiable(_items);

  Future<void> save(Subscription s) {
    final i = _items.indexWhere((e) => e.id == s.id);
    if (i >= 0) _carryReceipts(_items[i], s);
    i < 0 ? _items.add(s) : _items[i] = s;
    return _write();
  }

  Future<void> remove(String id) {
    _items.removeWhere((e) => e.id == id);
    return _write();
  }

  final _renames = <(Group, String, String)>[];

  /// Taken at a delete, so [putBack] knows what has been renamed since.
  int get renameMark => _renames.length;

  /// Where one sits, for putting it back after a delete.
  int indexOf(String id) => _items.indexWhere((e) => e.id == id);

  Future<void> putBack(Subscription s, int index, {int? since}) => putBackAll([(s, index)], since: since);

  /// Several at once, written once.
  Future<void> putBackAll(List<(Subscription, int)> gone, {int? since}) {
    var any = false;
    for (final (s, index) in [...gone]..sort((a, b) => a.$2.compareTo(b.$2))) {
      any = _insert(s, index, since) || any;
    }
    return any ? _write() : Future.value();
  }

  Future<void> saveAll(Iterable<Subscription> changed) {
    for (final s in changed) {
      final i = indexOf(s.id);
      if (i >= 0) _items[i] = s;
    }
    return _write();
  }

  Future<void> removeAll(Set<String> ids) {
    _items.removeWhere((e) => ids.contains(e.id));
    return _write();
  }

  bool _insert(Subscription s, int index, int? since) {
    if (indexOf(s.id) >= 0) return false;
    // A list or category renamed or deleted since then stays that way.
    for (final (g, from, to) in _renames.skip(since ?? _renames.length)) {
      if (g.of(s) == from) s = Subscription.fromJson({...s.toJson(), g.name: to});
    }
    _items.insert(index.clamp(0, _items.length), s);
    return true;
  }

  /// What is saved under [key]: a currency's rate, or "CODE/BASE" for one
  /// typed while counting in something other than rupees.
  Map<String, double> _read(String key) {
    try {
      return {
        for (final e in (jsonDecode(_prefs.getString(key) ?? '{}') as Map).entries)
          // Turned over, it has to be a sensible rate too.
          if (e.value case final num v when v > 0 && v <= maxRate && 1 / v <= maxRate && _pair(e.key as String) != null) e.key as String: v.toDouble(),
      };
    } catch (_) {
      return {};
    }
  }

  static (String, String)? _pair(String key) {
    final at = key.split('/');
    final (code, base) = (at.first, at.length > 1 ? at[1] : 'PKR');
    return at.length < 3 && code != base && currencies.containsKey(code) && currencies.containsKey(base) ? (code, base) : null;
  }

  /// The fetched rates: rupees for one of each currency.
  Rates _online() => {..._read('rates'), 'PKR': 1.0};

  /// How much of [home] one of each other currency is. A typed rate speaks for
  /// its own pair only, either way round, and needs nothing fetched.
  Rates get rates {
    final online = _online();
    final mine = online[home];
    final out = {
      if (mine != null)
        for (final e in online.entries)
          if (e.key != home) e.key: e.value / mine,
    };
    final typed = [for (final e in _read('ownRates').entries) (_pair(e.key)!, e.value)];
    for (final ((code, base), v) in typed) {
      if (code == home) out[base] = 1 / v;
    }
    // One typed this way round wins over one turned over.
    for (final ((code, base), v) in typed) {
      if (base == home) out[code] = v;
    }
    return out;
  }

  /// Those of [rates] that were typed by hand.
  Rates get ownRates {
    final all = rates;
    return {
      for (final key in _read('ownRates').keys)
        if (_pair(key)! case (final code, final base))
          if (base == home) code: all[code]! else if (code == home) base: all[base]!,
    };
  }

  DateTime? get ratesAt => DateTime.tryParse(_prefs.getString('ratesAt') ?? '');

  /// [rate] is in [home]; null goes back to the online one.
  Future<void> setOwnRate(String code, double? rate) async {
    final next = _read('ownRates')..removeWhere((key, _) => _pair(key) == (code, home) || _pair(key) == (home, code));
    if (rate != null) next[home == 'PKR' ? code : '$code/$home'] = rate;
    await _put(() => _prefs.setString('ownRates', jsonEncode(next)));
    notifyListeners();
    await _remind();
  }

  Future<String?>? _fetching;

  /// Returns what stopped it, or null. With [ifStale], only when some price
  /// needs a rate and the last ones are half a day old or missing.
  Future<String?> refreshRates({bool ifStale = false}) async {
    final fetch = onRates;
    if (fetch == null) return null;
    if (ifStale) {
      // What has to be turned into [home]: prices, and the budget.
      final foreign = {for (final s in _items) ...s.currenciesUsed, if ((_prefs.get('budget') ?? 0) != 0) _budgetIn}..remove(home);
      final old = ratesAt == null || now.difference(ratesAt!) > const Duration(hours: 12);
      final known = _online();
      if (foreign.isEmpty || (!old && {...foreign, home}.every(known.containsKey))) return null;
    }
    return _fetching ??= () async {
      try {
        final got = await fetch();
        if (got.isEmpty) return "Couldn't read the rates.";
        await _put(() => _prefs.setString('rates', jsonEncode(got)));
        await _put(() => _prefs.setString('ratesAt', now.toIso8601String()));
        notifyListeners();
        await _remind();
        return null;
      } catch (e) {
        debugPrint('Could not get rates: $e');
        return "Couldn't get rates. Check your connection.";
      } finally {
        _fetching = null;
      }
    }();
  }

  /// [v] of [s]'s currency in [home]; nothing when there is no rate yet.
  num inHome(Subscription s, num v) => toHome(v, s.currency, rates) ?? 0;

  /// What [s] charges from [from] to [to], in [home].
  num homeBetween(Subscription s, DateTime from, DateTime to) => sumHome(s.totalsBetween(from, to), rates);

  /// Some price shown can't be counted in the totals yet.
  bool get missingRate {
    final known = rates;
    return shown.any((s) => s.currenciesUsed.any((c) => c != home && !known.containsKey(c)));
  }

  /// The saved names, and any a subscription has that isn't among them, as
  /// one added from a backup might.
  List<String> groups(Group g) =>
      {...?_prefs.getStringList(g.key), if (_prefs.getStringList(g.key) == null) ...g.atFirst, for (final s in _items) g.of(s)}.toList();

  int countIn(Group g, String name) => _items.where((s) => g.of(s) == name).length;

  Future<void> addGroup(Group g, String name) async {
    await _put(() => _prefs.setStringList(g.key, [...groups(g), name]));
    notifyListeners();
  }

  Future<void> renameGroup(Group g, String from, String to) {
    _moveTint(g, from, to);
    return _replaceGroup(g, from, to, [for (final n in groups(g)) n == from ? to : n]);
  }

  /// What was in it moves to the first of the rest. The last one stays.
  Future<void> removeGroup(Group g, String name) async {
    final rest = [for (final n in groups(g)) if (n != name) n];
    if (rest.isEmpty) return;
    _moveTint(g, name, null);
    await _replaceGroup(g, name, rest.first, rest);
  }

  /// A renamed one keeps its colour; a deleted one's goes with it.
  void _moveTint(Group g, String from, String? to) {
    final colours = tints(g);
    final had = colours.remove(from);
    if (had == null) return;
    if (to != null) colours[to] = had;
    unawaited(_keepTints(g, colours));
  }

  Future<void> _replaceGroup(Group g, String from, String to, List<String> names) async {
    _renames.add((g, from, to));
    await _put(() => _prefs.setStringList(g.key, names));
    for (var i = 0; i < _items.length; i++) {
      if (g.of(_items[i]) == from) _items[i] = Subscription.fromJson({..._items[i].toJson(), g.name: to});
    }
    if (g == Group.list && _list == from) _list = to;
    await _write();
  }

  /// Reminders asked for again that haven't had their day yet.
  List<Snooze> get snoozes => [
    for (final line in _prefs.getStringList('snoozes') ?? const <String>[])
      if (line.split('|') case [final id, final charge, final at])
        if ((DateTime.tryParse(charge), DateTime.tryParse(at)) case (final DateTime c, final DateTime a)) (id: id, charge: c, at: a),
    ..._queuedSnoozes,
  ];
  final _queuedSnoozes = <Snooze>[];

  /// Takes in what reminder buttons left, without saving. Returns the lines
  /// for snoozes.
  List<String> applyActions() {
    final later = <String>[];
    for (final line in _prefs.getStringList('actions') ?? const <String>[]) {
      final parts = line.split('|');
      if (parts.length < 3) continue;
      final charge = DateTime.tryParse(parts[2]);
      final i = indexOf(parts[1]);
      if (charge == null || i < 0) continue;
      if (parts[0] == 'paid') {
        final s = _items[i];
        final d = Subscription.day(charge);
        // The notification may be old: its charge may have moved since, or
        // have been marked in the app, perhaps with what a receipt showed.
        if (s.chargesBetween(d, d).isNotEmpty && !s.payments.any((p) => p.charge == d)) {
          _paidBefore[(s.id, d)] = s.paidTo;
          _items[i] = s.pay(d);
        }
      } else if (parts[0] == 'later' && parts.length == 4) {
        final at = DateTime.tryParse(parts[3]);
        if (at == null) continue;
        later.add('${parts[1]}|${parts[2]}|${parts[3]}');
        _queuedSnoozes.add((id: parts[1], charge: charge, at: at));
      }
    }
    return later;
  }

  Future<void> _taking = Future.value();

  /// The same, saved. Run when the app opens or comes back, and when a button
  /// is pressed while it is open.
  Future<void> takeActions() => _taking = _taking.catchError((_) {}).then((_) => _take());

  Future<void> _take() async {
    await _reload();
    if ((_prefs.getStringList('actions') ?? const []).isEmpty) return;
    final taken = _prefs.getStringList('actions')!;
    final later = applyActions();
    _queuedSnoozes.clear();
    final old = now.subtract(const Duration(days: 2));
    await _put(() => _prefs.setStringList('snoozes', {
      for (final line in [...?_prefs.getStringList('snoozes'), ...later])
        if (DateTime.tryParse(line.split('|').last)?.isAfter(old) ?? false) line,
    }.toList()));
    // A button pressed while this ran stays for next time.
    await _reload();
    final left = [...?_prefs.getStringList('actions')];
    for (final line in taken) {
      left.remove(line);
    }
    left.isEmpty ? await _put(() => _prefs.remove('actions')) : await _put(() => _prefs.setStringList('actions', left));
    await _write();
  }

  /// How far each was paid before [markPaid], for taking that mark off again.
  final _paidBefore = <(String, DateTime), DateTime?>{};

  Future<void> markPaid(String id, DateTime charge) async {
    final i = indexOf(id);
    if (i < 0) return;
    _paidBefore[(id, Subscription.day(charge))] = _items[i].paidTo;
    _items[i] = _items[i].pay(charge);
    await _write();
  }

  Future<void> markUnpaid(String id, DateTime charge) async {
    final i = indexOf(id);
    if (i < 0) return;
    _items[i] = _items[i].unpay(charge, _paidBefore.remove((id, Subscription.day(charge))));
    await _write();
  }

  // Automatic backup. Kept on this phone only, never in a backup.
  String? get autoFolder => _prefs.getString('autoFolder');
  String get autoFolderName => _prefs.getString('autoFolderName') ?? 'your folder';
  DateTime? get autoBackedUp => DateTime.tryParse(_prefs.getString('autoAt') ?? '');
  bool get autoFailed => _prefs.getBool('autoFailed') ?? false;

  Future<void> setAutoFolder(String? uri, [String name = '']) async {
    while (_reloading != null) {
      await _reloading;
    }
    final old = autoFolder;
    _tried = null;
    // Forgotten before the folder changes, and with no wait in between: a
    // backup that sees the new folder must take it as one not written to yet.
    await Future.wait([
      _put(() => _prefs.remove('autoAt')),
      _put(() => _prefs.remove('autoFailed')),
      if (uri == null) _put(() => _prefs.remove('autoFolder')) else ...[_put(() => _prefs.setString('autoFolder', uri)), _put(() => _prefs.setString('autoFolderName', name))],
    ]);
    if (old != null && old != uri) {
      try {
        await forgetFolder(old);
      } catch (e) {
        debugPrint('Could not let go of the folder: $e');
      }
    }
    notifyListeners();
  }

  String? _tried;
  Future<void>? _backing;

  /// Writes today's file if anything differs from the last try. [again] tries
  /// even so, as when the app is opened.
  Future<void> autoBackup({bool again = false}) async {
    if (again) _tried = null;
    // One at a time; the running one looks again when it is done.
    return _backing ??= _keep().whenComplete(() => _backing = null);
  }

  Future<void> _keep() async {
    var changed = false;
    while (true) {
      final folder = autoFolder;
      // An empty list never replaces a backup.
      if (folder == null || _items.isEmpty) break;
      final day = today.toIso8601String().substring(0, 10);
      final text = await backupText();
      if (_tried == '$folder $day $text') break;
      _tried = '$folder $day $text';
      final failed = autoFailed;
      final last = autoBackedUp;
      try {
        await writeToFolder(folder, 'subie-auto-$day.json', text, fresh: last == null);
        while (_reloading != null) {
          await _reloading;
        }
        // Switched off or moved while it was writing.
        if (autoFolder != folder) continue;
        await _put(() => _prefs.setString('autoAt', today.toIso8601String()));
        await _put(() => _prefs.setBool('autoFailed', false));
        changed = changed || failed || last != today;
      } catch (e) {
        debugPrint('Automatic backup failed: $e');
        if (autoFolder != folder) continue;
        await _put(() => _prefs.setBool('autoFailed', true));
        changed = changed || !failed;
      }
    }
    if (changed) notifyListeners();
  }

  /// Whether receipt pictures go into backups made on this phone.
  bool get receiptsInBackup => _prefs.getBool('receiptsInBackup') ?? true;
  Future<void> setReceiptsInBackup(bool v) async {
    await _put(() => _prefs.setBool('receiptsInBackup', v));
    notifyListeners();
    await autoBackup(again: true);
  }

  final _pictures = <String, String>{};

  /// How many pictures the last backup had no room for.
  var receiptsLeftOut = 0;

  /// [backup] as a file, with the newest receipt pictures that fit.
  Future<String> backupText() async {
    final pictures = <Map<String, String>>[];
    var size = 0, left = 0;
    if (receiptsInBackup) {
      final newest = _receipts.entries.toList()..sort((a, b) => b.key.split('|').last.compareTo(a.key.split('|').last));
      for (final e in newest) {
        final at = e.key.lastIndexOf('|');
        final id = e.key.substring(0, at);
        if (indexOf(id) < 0) continue;
        var jpg = _pictures[e.value];
        if (jpg == null) {
          final bytes = await readReceiptPicture(e.value);
          if (bytes == null) continue;
          jpg = _pictures[e.value] = base64Encode(bytes);
        }
        if (jpg.length > maxPictureText || size + jpg.length > maxReceiptText) {
          left++;
          continue;
        }
        size += jpg.length;
        pictures.add({'id': id, 'charge': e.key.substring(at + 1), 'jpg': jpg});
      }
    }
    receiptsLeftOut = left;
    return writeBackup(backup(), receipts: pictures);
  }

  /// Which picture is on which payment, to put back if a restore is undone.
  Map<String, String> get receiptMarks => _receipts;

  Future<void> putReceiptMarks(Map<String, String> marks) async {
    await _put(() => _prefs.setString('receipts', jsonEncode(marks)));
    notifyListeners();
    await autoBackup();
  }

  /// Puts back the pictures of the subscriptions now saved. Answers how many
  /// couldn't be kept.
  Future<int> restoreReceipts(List<ReceiptPicture> found) async {
    final stamp = DateTime.now().microsecondsSinceEpoch;
    final marks = _receipts;
    var failed = 0, kept = 0;
    for (final (i, r) in found.indexed) {
      if (indexOf(r.id) < 0) continue;
      final name = 'r${stamp}x$i.jpg';
      if (await putReceiptPicture(name, r.jpg)) {
        marks[_receiptKey(r.id, r.charge)] = name;
        kept++;
      } else {
        failed++;
      }
    }
    // Saved once: every save rewrites the automatic backup.
    if (kept > 0) await putReceiptMarks(marks);
    return failed;
  }

  Backup backup() => (
    items: items,
    settings: {
      'currency': home,
      'remindersOn': remindersOn,
      'remindAt': remindAt,
      'defaultReminders': defaultReminders,
      'trialCountdown': trialCountdown,
      'priceInReminders': priceInReminders,
      'reminderSound': reminderSound,
      'defaultPay': defaultPay,
      'findLogos': findLogos,
      for (final key in looks.keys) key: look(key),
      'homeOrder': homeOrder,
      'homeHidden': homeHidden.toList(),
      if (swipeChosen) 'swipe': swipe,
      'figuresHidden': figuresHidden.toList(),
      for (final g in Group.values) '${g.name}Tints': tints(g),
      'budget': _prefs.get('budget') as num? ?? 0,
      'budgetIn': _budgetIn,
      'askUse': askUse,
      'sort': sort,
      'bankTax': bankTax,
      'ownRates': _read('ownRates'),
      for (final g in Group.values) g.key: groups(g),
    },
  );

  /// With [replace], the backup becomes everything, settings too. Without it,
  /// its subscriptions are added, over any with the same id.
  ///
  /// The list is written before anything else, so a write that fails leaves
  /// everything as it was. It is taken in before that write is waited for, so
  /// a save made meanwhile is added to it rather than lost.
  Future<void> restore(Backup b, {required bool replace}) async {
    final mine = {for (final g in Group.values) g: _items.isEmpty ? _prefs.getStringList(g.key) : null};
    final next = replace ? <Subscription>[] : [..._items];
    for (final s in b.items) {
      final i = next.indexWhere((e) => e.id == s.id);
      i < 0 ? next.add(s) : next[i] = s;
    }
    for (final s in next) {
      final was = indexOf(s.id);
      if (was >= 0 && _items[was] != s) _carryReceipts(_items[was], s);
    }
    final before = [..._items];
    final text = jsonEncode([for (final s in next) s.toJson()]);
    _items
      ..clear()
      ..addAll(next);
    try {
      if (!await _put(() => _prefs.setString(_key, text))) {
        throw StateError('Storage refused the write');
      }
    } catch (_) {
      // Back as it was, keeping whatever was saved during the wait.
      final since = [for (final s in _items) if (!next.contains(s)) s];
      _items
        ..clear()
        ..addAll(before);
      for (final s in since) {
        final i = indexOf(s.id);
        i < 0 ? _items.add(s) : _items[i] = s;
      }
      // Such a save wrote the backup's list out with it.
      if (since.isNotEmpty) await _put(() => _prefs.setString(_key, jsonEncode([for (final s in _items) s.toJson()])));
      rethrow;
    }
    try {
      if (replace) {
        _list = null;
        await _applySettings(b.settings);
      }
      // Names that only came with a subscription are kept, so they outlive it.
      for (final g in Group.values) {
        final names = {...?mine[g], ...groups(g)}.toList();
        if (mine[g] != null || names.any((n) => !(_prefs.getStringList(g.key) ?? g.atFirst).contains(n))) {
          await _put(() => _prefs.setStringList(g.key, names));
        }
      }
    } finally {
      notifyListeners();
      await _remind();
    }
    unawaited(refreshRates(ifStale: true));
  }

  Future<void> _applySettings(Map<String, Object?> v) async {
    // A backup from before there was a choice was in rupees.
    final code = switch (v['currency']) { final String c when currencies.containsKey(c) => c, _ => 'PKR' };
    home = code;
    await _put(() => _prefs.setString('currency', code));
    if (v['remindersOn'] case final bool on) await _put(() => _prefs.setBool('remindersOn', on));
    if (v['remindAt'] case final int at when at >= 0 && at < 24 * 60) await _put(() => _prefs.setInt('remindAt', at));
    if (v['defaultReminders'] case final List days) {
      await _put(() => _prefs.setStringList('defaultReminders', [for (final d in days.whereType<int>()) if (d >= 0 && d <= 365) '$d']));
    }
    for (final key in const ['trialCountdown', 'priceInReminders']) {
      if (v[key] case final bool on) await _put(() => _prefs.setBool(key, on));
    }
    if (v['reminderSound'] case final String sound when sounds.containsKey(sound)) await _put(() => _prefs.setString('reminderSound', sound));
    if (v['defaultPay'] case final String pay when payments.contains(pay)) await _put(() => _prefs.setString('defaultPay', pay));
    if (v['findLogos'] case final bool find) await _put(() => _prefs.setBool('findLogos', find));
    for (final key in const ['homeOrder', 'homeHidden']) {
      if (v[key] case final List<dynamic> parts) await _put(() => _prefs.setStringList(key, [for (final p in parts) if (homeParts.containsKey(p)) p as String]));
    }
    for (final e in looks.entries) {
      if (v[e.key] case final String choice when e.value.containsKey(choice)) await _put(() => _prefs.setString(e.key, choice));
    }
    _format();
    // A backup without a choice was made with the way Subie came.
    if (_goodSwipe(switch (v['swipe']) { final List<dynamic> actions => actions, _ => null }) case final good?) {
      await _put(() => _prefs.setStringList('swipe', good));
    } else {
      await _put(() => _prefs.remove('swipe'));
    }
    if (v['figuresHidden'] case final List<dynamic> figures) {
      await _put(() => _prefs.setStringList('figuresHidden', [for (final f in figureNames.keys) if (figures.contains(f)) f]));
    }
    for (final g in Group.values) {
      if (v['${g.name}Tints'] case final Map colours) await _keepTints(g, _goodTints(colours));
    }
    if (v['budget'] case final num most when most >= 0 && most <= maxBudget) {
      await _keepBudget(most, switch (v['budgetIn']) { final String c when currencies.containsKey(c) => c, _ => 'PKR' });
    }
    if (v['bankTax'] case final num tax when tax >= 0 && tax <= maxTax) await _put(() => _prefs.setDouble('bankTax', tax.toDouble()));
    if (v['askUse'] case final bool ask) await _put(() => _prefs.setBool('askUse', ask));
    if (v['sort'] case final String by when sorts.containsKey(by)) await _put(() => _prefs.setString('sort', by));
    if (v['ownRates'] case final Map own) await _put(() => _prefs.setString('ownRates', jsonEncode(own)));
    for (final g in Group.values) {
      if (v[g.key] case final List names) {
        final good = {for (final n in names.whereType<String>()) if (n.trim().isNotEmpty) n}.toList();
        if (good.isNotEmpty) await _put(() => _prefs.setStringList(g.key, good));
      }
    }
  }

  Future<void> _write() async {
    // Never filtered to a list that is gone.
    if (_list != null && !groups(Group.list).contains(_list)) _list = null;
    notifyListeners();
    await _put(() => _prefs.setString(
      _key,
      jsonEncode([for (final s in _items) s.toJson()]),
    ));
    await _remind();
    unawaited(refreshRates(ifStale: true));
  }

  /// What charges on each day of [month], by day number.
  Map<int, List<Subscription>> chargeDays(DateTime month) {
    final from = DateTime(month.year, month.month);
    final to = DateTime(month.year, month.month + 1, 0);
    final out = <int, List<Subscription>>{};
    for (final s in shown) {
      for (final d in s.chargesBetween(from, to)) {
        (out[d.day] ??= []).add(s);
      }
    }
    return out;
  }

  num monthTotal(DateTime month) {
    final from = DateTime(month.year, month.month);
    final to = DateTime(month.year, month.month + 1, 0);
    final known = rates;
    // Added up first and rounded once, so shares don't drift.
    return sumHome(_together([for (final s in shown) s.totalsBetween(from, to)]), known);
  }

  /// The same for a whole year, also added up and then rounded.
  num yearTotal(int year) => sumHome(_together([for (final s in shown) s.totalsBetween(DateTime(year), DateTime(year, 12, 31))]), rates);

  /// Still to be charged from today to the end of [month].
  num leftToPay(DateTime month) {
    var from = DateTime(month.year, month.month);
    final to = DateTime(month.year, month.month + 1, 0);
    if (today.isAfter(from)) from = today;
    return _left(from, to);
  }

  static Map<String, double> _together(Iterable<Map<String, double>> all) {
    final out = <String, double>{};
    for (final totals in all) {
      for (final e in totals.entries) {
        out[e.key] = (out[e.key] ?? 0) + e.value;
      }
    }
    return out;
  }

  /// Soonest charge first; paused and finished ones last.
  /// The latest first.
  List<Subscription> get cancelled => [for (final s in shown) if (s.cancelled != null) s]..sort((a, b) => b.cancelled!.compareTo(a.cancelled!));
  num get savedAYear => cancelled.fold<num>(0, (sum, s) => sum + sumHome({s.currency: s.yearly}, rates));
  num get savedSoFar => cancelled.fold<num>(0, (sum, s) => sum + sumHome(s.saved(today), rates));

  List<Subscription> upcoming() {
    final far = DateTime(9999);
    return [for (final s in shown) if (s.cancelled == null) s]
      ..sort((a, b) => (a.next(today) ?? far).compareTo(b.next(today) ?? far));
  }
}
