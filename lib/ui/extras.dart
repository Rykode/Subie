/// The budget, the spending bars, payment history and the "still using it?"
/// card.
library;

import 'package:flutter/material.dart';

import '../data/backup.dart';
import '../data/links.dart';
import '../data/store.dart';
import '../data/subscription.dart';
import '../puff/puff.dart';
import 'currency_controls.dart';
import 'glyph.dart';
import 'parts.dart';
import 'kit.dart';
import 'feel.dart';
import 'theme.dart';

const _good = Color(0xFF86EFAC);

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
    Widget sized(Widget child) => Puff.off(context)
        ? child
        : AnimatedSize(duration: Puff.unfold, curve: Puff.expo, alignment: Alignment.topCenter, child: child);
    return sized(
      s == null
          ? const SizedBox(width: double.infinity)
          : Reveal(
              key: ValueKey('ask ${s.id}'),
              rise: 8,
              child: Container(
                width: double.infinity,
                margin: const EdgeInsets.only(top: 24),
                padding: const EdgeInsets.all(8),
                decoration: BoxDecoration(color: card, borderRadius: corner(10)),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    // In line with what the rows say.
                    Padding(padding: const EdgeInsets.fromLTRB(16, 8, 16, 0), child: Text('Still using ${s.name}?', style: bold.copyWith(fontSize: 16))),
                    const SizedBox(height: 2),
                    Padding(padding: const EdgeInsets.symmetric(horizontal: 16), child: Text(_cost(s), style: dim)),
                    const SizedBox(height: 12),
                    ActionRows(radius: 8, [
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
    final year = totalsText({s.currency: s.yearly}, store.rates);
    final due = s.next(store.today);
    return '$year a year${s.cycle == Cycle.yearly && due != null ? ', renews ${shortDate(due)}' : ''}';
  }
}

/// A year's charges, a bar for each month. Tap one to read it.
class SpendBars extends StatefulWidget {
  const SpendBars({super.key, required this.amounts, required this.now});

  /// January to December, in rupees.
  final List<num> amounts;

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
    final most = amounts.fold<num>(1, (a, b) => b > a ? b : a);
    final at = _picked ?? (widget.now ?? 1) - 1;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Text('${months[at]}: ${homeMoney(amounts[at])}', style: bold.copyWith(fontSize: 14, fontFeatures: figures)),
        const SizedBox(height: 8),
        Row(
          crossAxisAlignment: CrossAxisAlignment.end,
          children: [
            for (var i = 0; i < 12; i++)
              Expanded(
                child: Semantics(
                  button: true,
                  selected: i == at,
                  label: '${months[i]}, ${homeMoney(amounts[i])}',
                  child: GestureDetector(
                    behavior: HitTestBehavior.opaque,
                    onTap: () {
                      Buzz.pick();
                      setState(() => _picked = i);
                    },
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
                                    borderRadius: corner(4),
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
  const PaymentHistory(this.sub, {super.key, required this.today, this.store});

  final Subscription sub;
  final DateTime today;

  /// Where the receipt pictures are looked up; without it none are offered.
  final Store? store;

  @override
  State<PaymentHistory> createState() => _PaymentHistoryState();
}

class _PaymentHistoryState extends State<PaymentHistory> {
  static const _few = 4;
  var _all = false;

  Future<void> _showReceipt(BuildContext context, DateTime charge, String file) async {
    final picture = await readReceiptPicture(file);
    if (!context.mounted) return;
    await showPuffDialog<void>(
      context,
      (context) => PuffDialog(
        title: 'Receipt, ${shortDate(charge)} ${charge.year}',
        content: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            if (picture == null)
              const Text("Couldn't find that picture.")
            else
              ConstrainedBox(
                constraints: BoxConstraints(maxHeight: MediaQuery.sizeOf(context).height * .55),
                child: ClipRRect(
                  borderRadius: corner(8),
                  // Pinch to read the small print.
                  child: InteractiveViewer(maxScale: 5, child: Image.memory(picture, fit: BoxFit.contain, semanticLabel: 'Receipt')),
                ),
              ),
            const SizedBox(height: 8),
            const Text('Kept on this phone only, not in backups.', style: dim),
          ],
        ),
        actions: [('Close', () => Navigator.pop(context), Kind.main)],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final all = widget.sub.history(widget.today);
    if (all.isEmpty) return const SizedBox.shrink();
    return Container(
      margin: const EdgeInsets.only(top: 12),
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
      decoration: BoxDecoration(color: const Color(0x14FFFFFF), borderRadius: corner(8)),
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
                  if (widget.store?.receiptFor(widget.sub.id, p.charge) case final file?)
                    IconTap(Glyph.scan, 'Receipt for ${shortDate(p.charge)} ${p.charge.year}', size: 18, () => _showReceipt(context, p.charge, file)),
                  if (p.paid) const Padding(padding: EdgeInsets.only(right: 8), child: Text('Paid', style: TextStyle(color: _good, fontSize: 13, fontWeight: FontWeight.w500))),
                  if (widget.sub.isSkipped(p.charge))
                    const Text('Skipped', style: TextStyle(color: soft, fontSize: 13, fontWeight: FontWeight.w500))
                  else
                    // Shrinks rather than overflows at large text sizes.
                    ConstrainedBox(
                      constraints: BoxConstraints(maxWidth: MediaQuery.sizeOf(context).width * .32),
                      child: FittedBox(fit: BoxFit.scaleDown, child: Text(money(p.amount, p.currency), style: bold.copyWith(fontSize: 14, fontFeatures: figures))),
                    ),
                ],
              ),
            ),
          if (all.length > _few)
            TextTap(_all ? 'Show fewer' : 'Show all', onTap: () => setState(() => _all = !_all)),
        ],
      ),
    );
  }
}

/// Types in one number. Empty or 0 turns it off. Pops with the number.
class NumberDialog extends StatefulWidget {
  const NumberDialog({super.key, required this.title, required this.value, this.prefix, this.suffix, this.hint = '', this.decimal = false, this.percent = true, this.code});

  /// The currency of an amount, when it isn't [home].
  final String? code;

  final String title;
  final num value;
  final String? prefix;
  final String? suffix;
  final String hint;
  final bool decimal;

  /// Whether a decimal one is a percentage, rather than an amount.
  final bool percent;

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
  Widget build(BuildContext context) => PuffDialog(
    title: widget.title,
    content: TextField(
      controller: _text,
      autofocus: true,
      keyboardType: TextInputType.numberWithOptions(decimal: widget.decimal),
      inputFormatters: [!widget.decimal ? wholeInput : widget.percent ? percentInput : mils.contains(widget.code ?? home) ? milsInput : decimalInput],
      style: bold.copyWith(fontSize: 16, color: ink),
      contextMenuBuilder: fieldMenu,
      decoration: field(prefix: widget.prefix, suffix: widget.suffix, hint: widget.hint),
      onSubmitted: (_) => _save(),
    ),
    actions: [
      ('Cancel', () => Navigator.pop(context), Kind.plain),
      ('Save', _save, Kind.main),
    ],
  );
}
