/// The budget, the spending bars, payment history and the "still using it?"
/// card.
library;

import 'package:flutter/material.dart';

import '../data/links.dart';
import '../data/store.dart';
import '../data/subscription.dart';
import '../puff/puff.dart';
import 'currency_controls.dart';
import 'parts.dart';
import 'theme.dart';

const _good = Color(0xFF86EFAC);
const _near = Color(0xFFFDBA74);
const _over = Color(0xFFFCA5A5);

/// How much of the month's budget is taken.
class BudgetLine extends StatelessWidget {
  const BudgetLine({super.key, required this.spent, required this.budget, this.allLists = false});

  /// Said when a single list is shown, which the budget is not for.
  final bool allLists;

  final int spent;
  final int budget;

  @override
  Widget build(BuildContext context) {
    final near = spent >= budget * .9;
    final color = spent > budget ? _over : near ? _near : _good;
    final said = spent > budget
        ? 'Over budget by ${rupees(spent - budget)}'
        : '${rupees(budget - spent)} of ${rupees(budget)} budget left';
    // An amount never breaks from its "Rs".
    final text = (allLists ? '$said, all lists' : said).replaceAll('Rs ', 'Rs\u00a0');
    return Padding(
      padding: const EdgeInsets.fromLTRB(40, 12, 40, 0),
      child: Column(
        children: [
          ClipRRect(
            borderRadius: BorderRadius.circular(4),
            child: SizedBox(
              width: double.infinity,
              height: 6,
              child: ColoredBox(
                color: const Color(0x1FFFFFFF),
                child: TweenAnimationBuilder<double>(
                  tween: Tween(end: (spent / budget).clamp(0, 1).toDouble()),
                  duration: Puff.off(context) ? Duration.zero : Puff.reveal,
                  curve: Puff.expo,
                  builder: (_, v, _) => FractionallySizedBox(alignment: Alignment.centerLeft, widthFactor: v, heightFactor: 1, child: ColoredBox(color: color)),
                ),
              ),
            ),
          ),
          const SizedBox(height: 8),
          Text(text, textAlign: TextAlign.center, style: TextStyle(color: spent > budget || near ? color : soft, fontSize: 13, fontWeight: FontWeight.w500)),
        ],
      ),
    );
  }
}

/// Asks about one subscription at a time. It folds away once answered.
class UseCard extends StatelessWidget {
  const UseCard({super.key, required this.store, required this.onNo});

  final Store store;

  /// Shows the subscription, to cancel it from.
  final ValueChanged<String> onNo;

  Future<void> _answer(BuildContext context, Subscription s, bool used) async {
    // The next question slides in where this one was, before the save is done.
    holdTaps();
    // Read again: a logo may have landed meanwhile.
    for (final now in store.items.where((e) => e.id == s.id)) {
      await store.save(now.markUsed(store.today));
    }
    if (used) return;
    onNo(s.id);
    final link = webLink(s.cancelUrl);
    if (link != null && context.mounted) await openOrCopy(context, link);
  }

  @override
  Widget build(BuildContext context) {
    final s = store.toAsk;
    return AnimatedSize(
      duration: Puff.off(context) ? Duration.zero : const Duration(milliseconds: 267),
      curve: Puff.expo,
      alignment: Alignment.topCenter,
      child: s == null
          ? const SizedBox(width: double.infinity)
          : Reveal(
              key: ValueKey('ask ${s.id}'),
              rise: 8,
              child: Container(
                width: double.infinity,
                margin: const EdgeInsets.only(top: 24),
                padding: const EdgeInsets.all(8),
                decoration: BoxDecoration(color: card, borderRadius: BorderRadius.circular(20)),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    // In line with what the rows say.
                    Padding(padding: const EdgeInsets.fromLTRB(16, 8, 16, 0), child: Text('Still using ${s.name}?', style: bold.copyWith(fontSize: 16))),
                    const SizedBox(height: 2),
                    Padding(padding: const EdgeInsets.symmetric(horizontal: 16), child: Text(_cost(s), style: dim)),
                    const SizedBox(height: 12),
                    ActionRows(radius: 12, [
                      ('Yes, keep it', () => _answer(context, s, true), ink),
                      (webLink(s.cancelUrl) == null ? 'No, show it' : 'No, cancel it', () => _answer(context, s, false), danger),
                    ]),
                  ],
                ),
              ),
            ),
    );
  }

  String _cost(Subscription s) {
    final year = inRupees({s.currency: s.yearly}, store.rates);
    final due = s.next(store.today);
    return '$year a year${s.cycle == Cycle.yearly && due != null ? ', renews ${shortDate(due)}' : ''}';
  }
}

/// A year's charges, a bar for each month. Tap one to read it.
class SpendBars extends StatefulWidget {
  const SpendBars({super.key, required this.amounts, required this.now});

  /// January to December, in rupees.
  final List<int> amounts;

  /// The month to mark, 1 to 12, or null in another year.
  final int? now;

  @override
  State<SpendBars> createState() => _SpendBarsState();
}

class _SpendBarsState extends State<SpendBars> {
  int? _picked;

  @override
  Widget build(BuildContext context) {
    final amounts = widget.amounts;
    final most = amounts.fold(1, (a, b) => b > a ? b : a);
    final at = _picked ?? (widget.now ?? 1) - 1;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Text('${months[at]}: ${rupees(amounts[at])}', style: bold.copyWith(fontSize: 14, fontFeatures: figures)),
        const SizedBox(height: 8),
        Row(
          crossAxisAlignment: CrossAxisAlignment.end,
          children: [
            for (var i = 0; i < 12; i++)
              Expanded(
                child: Semantics(
                  button: true,
                  selected: i == at,
                  label: '${months[i]}, ${rupees(amounts[i])}',
                  child: GestureDetector(
                    behavior: HitTestBehavior.opaque,
                    onTap: () => setState(() => _picked = i),
                    child: ExcludeSemantics(
                      child: Column(
                        children: [
                          SizedBox(
                            height: 72,
                            child: Align(
                              alignment: Alignment.bottomCenter,
                              child: TweenAnimationBuilder<double>(
                                tween: Tween(begin: 0, end: 4 + 68 * amounts[i] / most),
                                duration: Puff.off(context) ? Duration.zero : Puff.reveal,
                                curve: Puff.expo,
                                builder: (_, h, _) => Container(
                                  height: h,
                                  margin: const EdgeInsets.symmetric(horizontal: 4),
                                  decoration: BoxDecoration(
                                    color: i == at ? accent : const Color(0x33FFFFFF),
                                    borderRadius: BorderRadius.circular(4),
                                  ),
                                ),
                              ),
                            ),
                          ),
                          const SizedBox(height: 4),
                          Text(months[i][0], style: dim.copyWith(fontSize: 11)),
                        ],
                      ),
                    ),
                  ),
                ),
              ),
          ],
        ),
      ],
    );
  }
}

/// What each charge was, newest first; the ones marked paid say so.
class PaymentHistory extends StatefulWidget {
  const PaymentHistory(this.sub, {super.key, required this.today});

  final Subscription sub;
  final DateTime today;

  @override
  State<PaymentHistory> createState() => _PaymentHistoryState();
}

class _PaymentHistoryState extends State<PaymentHistory> {
  static const _few = 4;
  var _all = false;

  @override
  Widget build(BuildContext context) {
    final all = widget.sub.history(widget.today);
    if (all.isEmpty) return const SizedBox.shrink();
    return Container(
      margin: const EdgeInsets.only(top: 12),
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
      decoration: BoxDecoration(color: const Color(0x14FFFFFF), borderRadius: BorderRadius.circular(16)),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text('Payment history', style: bold.copyWith(fontSize: 14)),
          for (final (i, p) in (_all ? all.take(maxPayments) : all.take(_few)).indexed)
            Container(
              padding: const EdgeInsets.symmetric(vertical: 12),
              decoration: i == 0 ? null : const BoxDecoration(border: Border(top: BorderSide(color: Color(0x1AFFFFFF)))),
              child: Row(
                children: [
                  Expanded(
                    child: Text('${shortDate(p.charge)} ${p.charge.year}', style: const TextStyle(color: pale, fontSize: 14, fontWeight: FontWeight.w500)),
                  ),
                  if (p.paid) const Padding(padding: EdgeInsets.only(right: 8), child: Text('Paid', style: TextStyle(color: _good, fontSize: 13, fontWeight: FontWeight.w500))),
                  // Shrinks rather than overflows at large text sizes.
                  ConstrainedBox(
                    constraints: BoxConstraints(maxWidth: MediaQuery.sizeOf(context).width * .32),
                    child: FittedBox(fit: BoxFit.scaleDown, child: Text(money(p.amount, p.currency), style: bold.copyWith(fontSize: 14, fontFeatures: figures))),
                  ),
                ],
              ),
            ),
          if (all.length > _few)
            TextButton(
              onPressed: () => setState(() => _all = !_all),
              style: TextButton.styleFrom(minimumSize: const Size(48, 44)),
              child: Text(_all ? 'Show fewer' : 'Show all'),
            ),
        ],
      ),
    );
  }
}

/// Types in one number. Empty or 0 turns it off. Pops with the number.
class NumberDialog extends StatefulWidget {
  const NumberDialog({super.key, required this.title, required this.value, this.prefix, this.suffix, this.hint = '', this.decimal = false});

  final String title;
  final num value;
  final String? prefix;
  final String? suffix;
  final String hint;
  final bool decimal;

  @override
  State<NumberDialog> createState() => _NumberDialogState();
}

class _NumberDialogState extends State<NumberDialog> {
  late final _text = TextEditingController(text: widget.value == 0 ? '' : widget.value == widget.value.round() ? '${widget.value.round()}' : '${widget.value}');

  @override
  void dispose() {
    _text.dispose();
    super.dispose();
  }

  void _save() => Navigator.pop<num>(context, num.tryParse(_text.text) ?? 0);

  @override
  Widget build(BuildContext context) => AlertDialog(
    scrollable: true,
    title: dialogPart(0, Text(widget.title)),
    content: dialogPart(
      1,
      TextField(
        controller: _text,
        autofocus: true,
        keyboardType: TextInputType.numberWithOptions(decimal: widget.decimal),
        // The one decimal number asked for this way is a percentage.
        inputFormatters: [widget.decimal ? percentInput : wholeInput],
        decoration: InputDecoration(prefixText: widget.prefix, suffixText: widget.suffix, hintText: widget.hint),
        onSubmitted: (_) => _save(),
      ),
    ),
    actions: [
      dialogPart(2, TextButton(onPressed: () => Navigator.pop(context), child: const Text('Cancel'))),
      dialogPart(2, TextButton(onPressed: _save, child: const Text('Save'))),
    ],
  );
}
