/// What has been cancelled: what it cost, and what is no longer being paid.
library;

import 'package:flutter/material.dart';

import '../data/store.dart';
import '../data/subscription.dart';
import '../puff/puff.dart';
import 'glyph.dart';
import 'parts.dart';
import 'service_icon.dart';
import 'sheets.dart';
import 'theme.dart';

/// The row under the home list that leads here.
class CancelledRow extends StatelessWidget {
  const CancelledRow({super.key, required this.store});

  final Store store;

  @override
  Widget build(BuildContext context) {
    final count = store.cancelled.length;
    final known = store.rates;
    final unknown = store.cancelled.any((s) => s.currency != home && !known.containsKey(s.currency));
    final saves = '${homeMoney(store.savedAYear)} a year saved${unknown ? ', some without a rate' : ''}';
    return Press(
      onTap: () => showPuffSheet<void>(context, (_) => CancelledSheet(store: store)),
      label: 'Cancelled, $count, $saves',
      radius: 10,
      child: Ink(
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 16),
        decoration: BoxDecoration(color: card, borderRadius: corner(10)),
        child: ExcludeSemantics(
          // The saving goes under the name when there is no room beside it.
          child: SizedBox(
            width: double.infinity,
            child: Wrap(
              alignment: WrapAlignment.spaceBetween,
              crossAxisAlignment: WrapCrossAlignment.center,
              spacing: 12,
              runSpacing: 4,
              children: [
                Text('Cancelled ($count)', style: bold.copyWith(fontSize: 16)),
                Text(saves, style: dim.copyWith(fontSize: 13)),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class CancelledSheet extends StatelessWidget {
  const CancelledSheet({super.key, required this.store});

  final Store store;

  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: store,
    builder: (context, _) {
      final gone = store.cancelled;
      final today = store.today;
      final known = store.rates;
      final unknown = gone.any((s) => s.currenciesUsed.any((c) => c != home && !known.containsKey(c)));
      return Floating(
        top: 96,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            const Grip(),
            const SizedBox(height: 8),
            Row(
              children: [
                Expanded(child: Text('Cancelled', style: bold.copyWith(fontSize: 20))),
                IconTap(Glyph.close, 'Close', () => Navigator.pop(context)),
              ],
            ),
            const SizedBox(height: 4),
            Text('You save ${homeMoney(store.savedAYear)} a year', style: bold.copyWith(fontSize: 16)),
            Text(
              '${homeMoney(store.savedSoFar)} saved so far, ${homeMoney(gone.fold<num>(0, (n, s) => n + sumHome(s.spent(today), known)))} spent before cancelling',
              style: dim.copyWith(fontSize: 13),
            ),
            if (unknown) const Text('Some prices have no rate yet and are left out', style: dim),
            const SizedBox(height: 16),
            if (gone.isEmpty) const Text('Nothing cancelled', style: dim),
            for (var i = 0; i < gone.length; i++)
              Reveal(
                key: ValueKey(gone[i].id),
                index: i,
                rise: 8,
                child: _row(context, gone[i]),
              ),
          ],
        ),
      );
    },
  );

  Widget _row(BuildContext context, Subscription s) {
    final d = s.cancelled!;
    final spent = totalsText(s.spent(store.today), store.rates);
    final saves = totalsText({s.currency: s.yearly}, store.rates);
    final note = 'Cancelled ${shortDate(d)} ${d.year}\nSpent $spent, saves $saves a year';
    return Padding(
      padding: const EdgeInsets.only(bottom: 8),
      child: Press(
        onTap: () => showPuffSheet<void>(context, (_) => SubSheet(store: store, id: s.id)),
        label: '${s.name}, ${s.about.isEmpty ? '' : '${s.about}, '}$note',
        radius: 8,
        child: Ink(
          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
          decoration: BoxDecoration(color: const Color(0x12FFFFFF), borderRadius: corner(8)),
          child: ExcludeSemantics(
            child: Row(
              children: [
                ServiceIcon(s.icon, logo: s.logo, name: s.name, size: 40),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(s.name, style: bold.copyWith(fontSize: 16), overflow: TextOverflow.ellipsis),
                      if (s.about.isNotEmpty) Text(s.about, maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(color: pale, fontSize: 13, fontWeight: FontWeight.w500)),
                      Text(note, style: dim.copyWith(fontSize: 13)),
                    ],
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
