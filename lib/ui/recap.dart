/// A year of subscriptions on one card, to share as a picture.
library;

import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';

import '../data/backup.dart';
import '../data/store.dart';
import '../data/subscription.dart';
import '../puff/puff.dart';
import 'kit.dart';
import 'lock.dart';
import 'service_icon.dart';
import 'theme.dart';

Future<void> showRecap(BuildContext context, Store store, int year) =>
    showPuffDialog<void>(context, (_) => _RecapDialog(store: store, year: year));

class _RecapDialog extends StatefulWidget {
  const _RecapDialog({required this.store, required this.year});

  final Store store;
  final int year;

  @override
  State<_RecapDialog> createState() => _RecapDialogState();
}

class _RecapDialogState extends State<_RecapDialog> {
  final _picture = GlobalKey();
  String? _problem;
  var _sharing = false;

  Future<void> _share() async {
    if (_sharing) return;
    _sharing = true;
    try {
      final card = _picture.currentContext!.findRenderObject()! as RenderRepaintBoundary;
      final image = await card.toImage(pixelRatio: 3);
      final data = await image.toByteData(format: ui.ImageByteFormat.png);
      image.dispose();
      steppingOut = true;
      try {
        await shareImage(data!.buffer.asUint8List());
      } finally {
        steppingOut = false;
      }
      if (mounted) Navigator.pop(context);
    } on PlatformException catch (e) {
      if (mounted) setState(() => _problem = e.message ?? "Couldn't share that picture.");
    } on MissingPluginException {
      if (mounted) setState(() => _problem = 'Sharing works on the phone only.');
    }
    _sharing = false;
  }

  @override
  Widget build(BuildContext context) => PuffDialog(
    title: 'Your ${widget.year} recap',
    content: Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        FittedBox(fit: BoxFit.scaleDown, child: RepaintBoundary(key: _picture, child: RecapCard(store: widget.store, year: widget.year))),
        if (_problem != null) Padding(padding: const EdgeInsets.only(top: 8), child: Text(_problem!, style: dim)),
      ],
    ),
    actions: [
      ('Close', () => Navigator.pop(context), Kind.plain),
      ('Share', _share, Kind.main),
    ],
  );
}

/// The picture itself: the same whatever the phone's text size.
class RecapCard extends StatelessWidget {
  const RecapCard({super.key, required this.store, required this.year});

  final Store store;
  final int year;

  @override
  Widget build(BuildContext context) {
    final today = store.today;
    final current = year == today.year;
    final from = DateTime(year);
    final to = current ? today : DateTime(year, 12, 31);
    final each = [
      for (final s in store.shown)
        if (store.homeBetween(s, from, to) case final t when t > 0) (s: s, total: t),
    ]..sort((a, b) => b.total.compareTo(a.total));
    final total = each.fold<num>(0, (sum, e) => sum + e.total);
    final saved = <String, double>{};
    // Only what was saved within this year.
    final end = current ? today : DateTime(year + 1);
    for (final s in store.cancelled) {
      final earlier = s.saved(from);
      s.saved(end).forEach((code, v) {
        final within = v - (earlier[code] ?? 0);
        if (within > 0) saved[code] = (saved[code] ?? 0) + within;
      });
    }
    Widget line(String label, String value) => Padding(
      padding: const EdgeInsets.only(top: 8),
      // A value too long to sit beside its label goes under it.
      child: SizedBox(
        width: double.infinity,
        child: Wrap(
          alignment: WrapAlignment.spaceBetween,
          crossAxisAlignment: WrapCrossAlignment.center,
          spacing: 8,
          children: [
            Text(label, style: dim.copyWith(fontSize: 13)),
            Text(value, style: bold.copyWith(fontSize: 14, color: ink, fontFeatures: figures)),
          ],
        ),
      ),
    );
    return MediaQuery(
      data: MediaQuery.of(context).copyWith(textScaler: TextScaler.noScaling),
      child: Container(
        width: 320,
        padding: const EdgeInsets.all(24),
        decoration: BoxDecoration(color: bg, borderRadius: corner(14), border: Border.all(color: raised)),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text('Subie', style: bold.copyWith(fontSize: 14, color: accent)),
            const SizedBox(height: 16),
            Text(current ? '$year so far' : '$year', style: dim.copyWith(fontSize: 14)),
            FittedBox(fit: BoxFit.scaleDown, child: Text(homeMoney(total), style: bold.copyWith(fontSize: 40, color: ink, fontFeatures: figures))),
            if (store.missingRate) Text('Some prices have no rate yet and are left out', style: dim.copyWith(fontSize: 12)),
            line('A month, on average', homeMoney(total / (current ? today.month : 12))),
            line('Subscriptions paid for', '${each.length}'),
            if (saved.isNotEmpty) line('Saved by cancelling', totalsText(saved, store.rates)),
            if (each.isNotEmpty) ...[
              const SizedBox(height: 16),
              Text('Biggest', style: dim.copyWith(fontSize: 13)),
              for (final e in each.take(3))
                Padding(
                  padding: const EdgeInsets.only(top: 12),
                  child: Row(
                    children: [
                      ServiceIcon(e.s.icon, logo: e.s.logo, name: e.s.name, size: 32),
                      const SizedBox(width: 12),
                      Expanded(child: Text(e.s.name, maxLines: 1, overflow: TextOverflow.ellipsis, style: bold.copyWith(fontSize: 14, color: ink))),
                      Text(homeMoney(e.total), style: bold.copyWith(fontSize: 14, color: ink, fontFeatures: figures)),
                    ],
                  ),
                ),
            ],
          ],
        ),
      ),
    );
  }
}
