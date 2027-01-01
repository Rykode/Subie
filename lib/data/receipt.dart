/// A payment, read from the text of a screenshot of it.
library;

import 'dart:math';

import 'import.dart';
import 'subscription.dart';

/// One line of text and where it stands on the picture.
typedef Seen = ({String text, double left, double top, double right, double bottom});

/// What could be made out. [tax] is what was charged on top of a foreign price,
/// in percent; [estimated] when it was worked out from today's rate instead of
/// the receipt's own figures.
typedef Receipt = ({
  String name,
  double amount,
  String currency,
  double charged,
  String chargedIn,
  DateTime? date,
  double? tax,
  bool estimated,
  String? card,
});

/// The lines as they read across: a label and its value are found apart.
List<({String text, double height})> _rows(List<Seen> lines) {
  double middle(Seen s) => (s.top + s.bottom) / 2;
  final sorted = [...lines]..sort((a, b) => middle(a).compareTo(middle(b)));
  final rows = <List<Seen>>[];
  for (final line in sorted) {
    final last = rows.isEmpty ? null : rows.last.first;
    if (last != null && (middle(line) - middle(last)).abs() < min(line.bottom - line.top, last.bottom - last.top) * .6) {
      rows.last.add(line);
    } else {
      rows.add([line]);
    }
  }
  return [
    for (final row in rows)
      (
        text: (row..sort((a, b) => a.left.compareTo(b.left))).map((s) => s.text.trim()).join('  '),
        height: row.map((s) => s.bottom - s.top).reduce(max),
      ),
  ];
}

// A sign or code, then its figures. "$13.99 CAD" says which dollar after them.
const _sign = r'(?:[A-Z]{3}|[Rr][Ss][.,]?|₨|US\$|CA\$|AU\$|HK\$|NZ\$|[$€£¥₹₺₩₱₦฿₫])';
// Figures with their separators, and only the gaps a reader leaves inside one:
// "3, 078.00", "3,078. 00", "1 299,00". Not the date after it.
const _figures = r'\d(?:[.,]?\d|, (?=\d{3}(?![\d\-/]))|\. (?=\d{2}(?![\d\-/]| ?[A-Za-z]))| (?=\d{3}[.,]\d{2}(?!\d)))*';
final _money = RegExp(
  // The code after it, unless that code has a figure of its own.
  '(?<![A-Za-z])($_sign)\\s{0,3}($_figures)(?: ?([A-Z]{3})(?![A-Za-z])(?!\\s{0,3}\\d))?'
  // Figures first, only where no figure follows the code: "card 1234 PKR 500".
  '|(?<![\\d.,+])($_figures) ?([A-Z]{3}(?![A-Za-z])|[€£₹₫])(?!\\s{0,3}\\d)',
);

/// Sums that are not what was paid.
final _other = RegExp(r'\b(balance|limit|available|remaining|avl|bal|saved|cashback|discount|rewards?|points|fees?|tax|taxes|sst|vat|gst|charges?|this month)\b|\bsavings\b(?! account)');
/// "1 USD", but not the day in "1 Jan".
final _isRate = RegExp('\\brate\\b|=|(?<![\\d.,])1 ?(?:${currencies.keys.join('|').toLowerCase()})\\b');

/// "(incl. GST)" after a total says what is in it, not that it is the tax.
final _included = RegExp(r'(?<=\b(total|amount|paid|price|charged)\b.*)(\([^)]*\binc(l[a-z]*)?\b[^)]*\)|\b(incl?\b\.?|including\b|inclusive\b)(?![^)]*\bof\W*$)[^)]*)');

typedef _Money = ({int row, String label, double value, String currency});

double? _value(String written) {
  var t = written.replaceAll(' ', '').replaceFirst(RegExp(r'[.,]+$'), '');
  // "3,078,00": the reader took the point for a comma.
  if (RegExp(r'^\d{1,3}(,\d{3})+,\d{2}$').hasMatch(t)) t = t.replaceRange(t.length - 3, t.length - 2, '.');
  final value = priceNumber(t);
  return value != null && value > 0 && value <= maxAmount ? value : null;
}

List<_Money> _amounts(List<({String text, double height})> rows) {
  final out = <_Money>[];
  for (final (i, row) in rows.indexed) {
    var from = 0;
    for (final m in _money.allMatches(row.text)) {
      // Cut short by a misread letter, or a count of days: "TRY 30 days".
      if (RegExp(r"^(['’A-Za-z\d]| ?(days?|weeks?|months?)\b|%)").hasMatch(row.text.substring(m.end)) && m[4] == null && m[3] == null) continue;
      var mark = m[1] ?? m[5]!;
      // The code after the figure settles a sign that several currencies use.
      if (m[3] != null && !RegExp(r'^[A-Z]{3}$').hasMatch(mark) && currencies.containsKey(m[3])) mark = m[3]!;
      final code = currencyOf(mark.replaceAll(',', ''));
      final value = amountIn(code, m[2] ?? m[4]!, _value(m[2] ?? m[4]!));
      if (code == null || value == null) continue;
      var label = row.text.substring(from, m.start).toLowerCase();
      // A label may stand on the line above its figure.
      if (from == 0 && label.trim().isEmpty && i > 0 && !_money.hasMatch(rows[i - 1].text)) label = rows[i - 1].text.toLowerCase();
      from = m.end;
      out.add((row: i, label: label, value: value, currency: code));
    }
  }
  return out;
}

final _written = RegExp(r'\d{4}-\d{2}-\d{2}|\d{1,2}[ \-][A-Za-z]{3,}[ \-,]+\d{4}|[A-Za-z]{3,} \d{1,2},? \d{4}|\d{1,2}[/.]\d{1,2}[/.]\d{4}');

DateTime? _day(List<({String text, double height})> rows, {required bool monthFirst, required DateTime today}) {
  DateTime? read(String row) {
    for (final m in _written.allMatches(row)) {
      // "Dec 31, 2026" the other way round.
      final text = m[0]!.replaceFirstMapped(RegExp(r'^([A-Za-z]{3,}) (\d{1,2}),?'), (w) => '${w[2]} ${w[1]}');
      final usual = dayOf(text, monthFirst: monthFirst), other = dayOf(text, monthFirst: !monthFirst);
      // A payment can't be in the future.
      if (usual != null && other != null && usual.isAfter(today) && !other.isAfter(today)) return other;
      if (usual ?? other case final day?) return day;
    }
    return null;
  }

  // When it was paid, never when it is next due.
  final later = RegExp(r'next|renew|expir|\bdue\b|valid|until', caseSensitive: false);
  final paid = RegExp(r'paid|transaction|purchase|charged', caseSensitive: false);
  final past = rows.map((r) => r.text).where((t) => !later.hasMatch(t));
  return past.where(paid.hasMatch).map(read).nonNulls.firstOrNull ?? past.map(read).nonNulls.firstOrNull;
}

/// Who was paid, without the phone numbers and codes a card statement adds.
String _tidy(String written) {
  var name = written.replaceAll(RegExp(r'\s+'), ' ').trim();
  // "PAYPAL *STEAM" is Steam; "NETFLIX*AB12" is Netflix.
  final star = name.split('*');
  if (star.length > 1) {
    final via = const ['paypal', 'google', 'sq', 'sp', 'paddle', 'apple'].contains(star.first.trim().toLowerCase());
    name = (via ? star[1] : star.first).trim();
  }
  name = name
      .replaceAll(RegExp(r'\+?\d[\d\- ()]{6,}\d'), ' ')
      // The country a card statement ends with, not any two letters: "Apple TV".
      .replaceFirst(RegExp(r'(?<=\S)\s+(US|GB|UK|PK|IE|NL|SG|AE|CA|AU|DE|FR|LU|SE|CH|IN)\s*$'), '')
      .replaceAll(RegExp(r'\.(com|net|io)\b(/\S*)?', caseSensitive: false), '')
      .replaceAll(RegExp(r'\s+'), ' ')
      .trim();
  // Statements shout.
  if (name == name.toUpperCase() && name.length > 3) {
    name = name.split(' ').map((w) => w.length < 2 ? w : w[0] + w.substring(1).toLowerCase()).join(' ');
  }
  return name.length > 40 ? name.substring(0, 40).trim() : name;
}

/// What a heading is made of. A name has at least one word that is none of these.
final _generic = {
  ...'transaction transactions payment payments receipt details detail summary successful successfully success '
          'completed complete confirmed confirmation transfer transferred funds money purchase purchased amount '
          'paid online debit debited credit credited card bank invoice order date time billed billing total '
          'subtotal sub status method type reference ref id no number alert your from account made '
          'received approved processed processing pending sent placed due history bill e '
          'your you was is has been the a an of for to from on at by with thank thanks'
      .split(' '),
};
final _letters = RegExp(r'[^\p{L}]+', unicode: true);

/// The clock and signal at the top of a phone's screen.
final _statusBar = RegExp(r'\d{1,2}:\d{2}|\d{1,3}%|\b(LTE|[45]G)\b');

/// A line about the payment itself, whatever else is on it.
final _heading = RegExp(r'^\s*(?:(?:order|invoice|receipt)\b.*(?:\d|#)|your (?:receipt|invoice|order|payment)\b)', caseSensitive: false);

bool _words(String text) =>
    RegExp(r'\p{L}{2}', unicode: true).hasMatch(text) &&
    !_heading.hasMatch(text) &&
    !text.toLowerCase().split(_letters).every((w) => w.isEmpty || _generic.contains(w)) &&
    !_statusBar.hasMatch(text) &&
    !_written.hasMatch(text);

String _name(List<({String text, double height})> rows, int headline) {
  for (final (i, row) in rows.indexed) {
    final m = RegExp(r'^(merchant details|merchant name|merchant(?! category| uic| id)|payee|paid to|description)\b\s*:?\s*(.*)$', caseSensitive: false).firstMatch(row.text);
    if (m == null) continue;
    final value = m[2]!.isEmpty && i + 1 < rows.length ? rows[i + 1].text : m[2]!;
    if (_words(value)) return _tidy(value);
  }
  // Otherwise the largest words above the figure.
  ({String text, double height})? best;
  for (final row in rows.take(headline)) {
    if (!_words(row.text) || _money.hasMatch(row.text)) continue;
    if (best == null || row.height > best.height) best = row;
  }
  return best == null ? '' : _tidy(best.text);
}

/// Null when no price can be trusted. [rates] are how much of the chosen
/// currency one of each other is. Throws [FormatException] for a payment that
/// did not go through.
Receipt? readReceipt(List<Seen> lines, {required Rates rates, required DateTime today}) {
  final rows = _rows(lines);
  final gone = RegExp(r'declined|unsuccessful|refunded|reversed|reversal|\bfailed\b|refund (received|of)|(?<!\b(request|requesting|get|claim) (a )?)\brefund\b(?! polic(y|ies)\b)|credited to your|has been credited|you received|money received', caseSensitive: false);
  if (rows.any((r) => gone.hasMatch(r.text))) throw const FormatException('That looks like a refund or a payment that did not go through.');
  final all = _amounts(rows);
  final found = all.where((m) => !_other.hasMatch(m.label.replaceAll(_included, ''))).toList();
  final paidOnly = found.where((m) => !_isRate.hasMatch(m.label + rows[m.row].text.toLowerCase())).toList();
  if (paidOnly.isEmpty) return null;
  double size(_Money m) => rows[m.row].height;
  // The figure in the largest print is what left the account.
  final headline = paidOnly.reduce((a, b) => size(b) > size(a) * 1.15 ? b : a);
  // If something much larger holds figures that were not understood, that was
  // the price, and anything else would be a guess.
  final unread = rows.indexed.any((r) =>
      r.$2.height > size(headline) * 1.3 &&
      RegExp(r'\d[\d,. ]*\d').hasMatch(r.$2.text) &&
      !_statusBar.hasMatch(r.$2.text) &&
      !RegExp(r'\b(days?|free|trial)\b', caseSensitive: false).hasMatch(r.$2.text) &&
      !_written.hasMatch(r.$2.text) &&
      !all.any((m) => m.row == r.$1));
  if (unread) return null;

  final charged = RegExp(r'total|charged|debited|you paid|amount paid');
  // The account's currency: what was charged, else the headline when it is the
  // chosen one, else what the rate is given in.
  final local = paidOnly.where((m) => charged.hasMatch(m.label)).lastOrNull?.currency ??
      (headline.currency == home ? home : null) ??
      found.where((m) => _isRate.hasMatch(m.label) && m.value != 1).firstOrNull?.currency ??
      (paidOnly.any((m) => m.currency == home) ? home : headline.currency);
  final mine = paidOnly.where((m) => m.currency == local).toList();
  // A "total" in small print does not beat a much larger figure.
  final biggest = mine.isEmpty ? 0.0 : mine.map(size).reduce(max);
  final total = mine.where((m) => charged.hasMatch(m.label) && size(m) * 1.3 >= biggest).lastOrNull ??
      (mine.isEmpty ? headline : mine.reduce((a, b) => size(b) > size(a) * 1.15 ? b : a));
  final foreign = paidOnly.where((m) => m.currency != local).firstOrNull;

  double? tax;
  var estimated = false;
  if (foreign != null && total.currency == local) {
    final rate = found.where((m) => m.currency == local && m.value != 1 && _isRate.hasMatch(m.label)).firstOrNull?.value;
    // The price in the account's money, before anything was added.
    var base = mine.where((m) => m.label.contains('amount') && !m.label.contains('total') && m.value < total.value).firstOrNull?.value;
    base ??= rate == null ? null : foreign.value * rate;
    if (base == null) {
      // Only the total is printed: compare it with today's rate.
      final theirs = foreign.currency == home ? 1.0 : rates[foreign.currency];
      final ours = local == home ? 1.0 : rates[local];
      if (theirs != null && ours != null) {
        base = foreign.value * theirs / ours;
        estimated = true;
      }
    }
    if (base != null) {
      final percent = ((total.value / base - 1) * 10000).round() / 100;
      // More than half again is not a bank's cut: something was misread.
      if (percent > 0 && percent <= min(50, maxTax)) tax = percent;
    }
  }

  final price = foreign ?? total;
  final card = RegExp(r'(visa|master ?card|amex|unionpay|paypak)\D{0,12}(\d{4})(?!\d)', caseSensitive: false);
  final paid = rows.map((r) => card.firstMatch(r.text)).nonNulls.firstOrNull;
  return (
    name: _name(rows, headline.row),
    amount: price.value,
    currency: price.currency,
    charged: total.value,
    chargedIn: total.currency,
    // Dollars are written month first.
    date: _day(rows, monthFirst: price.currency == 'USD' && foreign == null, today: today),
    tax: tax,
    estimated: tax != null && estimated,
    card: paid == null ? null : '${paid[1]![0].toUpperCase()}${paid[1]!.substring(1).toLowerCase()} ••${paid[2]}',
  );
}

/// Words a plan's name may add to the service's own.
const _planWords = {'premium', 'family', 'plus', 'pro', 'basic', 'standard', 'individual', 'student', 'duo', 'monthly', 'annual', 'yearly', 'plan', 'subscription', 'membership', 'com', 'inc'};

/// The subscription this receipt pays for, when it can only be one.
Subscription? paidBy(Receipt got, Iterable<Subscription> have) {
  List<String> words(String v) => [
    for (final w in v.toLowerCase().split(RegExp(r'[^\p{L}\p{N}]+', unicode: true)))
      if (w.isNotEmpty) w,
  ];
  final name = words(got.name);
  if (name.join().length < 3) return null;
  final live = have.where((s) => s.cancelled == null);
  var found = live.where((s) => words(s.name).join() == name.join()).toList();
  if (found.isEmpty) {
    // "Netflix" for "Netflix Premium", or the other way round. Any other extra
    // word names something else: Apple is not Apple Music.
    bool extends_(List<String> long, List<String> short) =>
        short.join().length >= 4 && long.length > short.length && long.take(short.length).join() == short.join() && long.skip(short.length).every(_planWords.contains);
    found = live.where((s) => extends_(words(s.name), name) || extends_(name, words(s.name))).toList();
  }
  if (found.length > 1) found = found.where((s) => s.currency == got.currency).toList();
  return found.length == 1 ? found.single : null;
}

/// The charge of [s] that a payment on [paid] is for; null when none is near.
/// The last one due by then, however late it was paid; failing that, one a few
/// days ahead.
DateTime? chargeFor(Subscription s, DateTime paid) {
  final (late, early) = switch (s.cycle) {
    Cycle.once => (31, 5),
    Cycle.yearly => (45, 5),
    Cycle.monthly => (27, 5),
    Cycle.custom => (max(1, s.everyDays ~/ 2), min(5, max(1, s.everyDays ~/ 2))),
  };
  final near = s.chargesBetween(DateTime(paid.year, paid.month, paid.day - late), DateTime(paid.year, paid.month, paid.day + early));
  final due = near.where((d) => !d.isAfter(paid));
  return due.lastOrNull ?? near.firstOrNull;
}

/// The plan's price, when the receipt for the charge on [day] shows another one.
/// Bank charges on a price at home can't be told from a rise, so those are left
/// alone, and so is a receipt from before the price was last changed.
double? newPrice(Subscription s, Receipt got, DateTime day) {
  if (got.currency != s.currency || (got.currency == home && s.tax > 0)) return null;
  if (s.earlier.isNotEmpty && day.isBefore(s.earlier.last.until)) return null;
  return (got.amount - s.amount).abs() > (whole.contains(s.currency) ? .5 : mils.contains(s.currency) ? .0004 : .004) ? got.amount : null;
}

/// What this person's part of the payment came to.
({double amount, String currency}) paidPart(Subscription s, Receipt got) {
  // A foreign alert shows the price only: the bank's charges come on top.
  final more = got.chargedIn == s.currency && got.chargedIn != home ? 1 + s.tax / 100 : 1;
  return (amount: got.charged * more / s.people, currency: got.chargedIn);
}
