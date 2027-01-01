/// Notifications, what a new subscription starts with, and logo lookup.
library;

import 'package:flutter/material.dart';

import '../data/store.dart';
import '../data/subscription.dart';
import '../puff/puff.dart';
import 'backup_controls.dart';
import 'controls.dart';
import 'extras.dart';
import 'glyph.dart';
import 'currency_controls.dart';
import 'groups.dart';
import 'lock.dart';
import 'looks.dart';
import 'onboarding.dart';
import 'parts.dart';
import 'kit.dart';
import 'support.dart';
import 'theme.dart';

class SettingsScreen extends StatelessWidget {
  const SettingsScreen({super.key, required this.store});

  final Store store;

  /// Proved both ways: whoever turns it off has to be able to open it.
  Future<void> _lock(BuildContext context, bool on) async {
    final answer = await unlock();
    if (answer == Unlock.no) return;
    if (on && answer == Unlock.none) {
      if (!context.mounted) return;
      await showPuffDialog<void>(
        context,
        (context) => PuffDialog(
          title: 'No screen lock',
          content: const Text('Set a screen lock on your phone first.'),
          actions: [('OK', () => Navigator.pop(context), Kind.main)],
        ),
      );
      return;
    }
    await store.setLock(on);
    await hideFromRecents(on);
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    body: SafeArea(
      child: Column(
        children: [
          const TopBar('Settings', back: 'Back'),
          Expanded(
            child: FadeTop(child: ListenableBuilder(
              listenable: store,
              // Not a lazy list: what a group remembers, like the way to
              // undo a restore, must outlast being scrolled past.
              builder: (context, _) => SingleChildScrollView(
                padding: const EdgeInsets.fromLTRB(16, 16, 16, 16),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                  Reveal(
                    index: 0,
                    child: Padding(
                      padding: const EdgeInsets.only(bottom: 16),
                      child: ActionRows(radius: 10, [
                        ('Appearance', () => Navigator.push(context, MaterialPageRoute<void>(builder: (_) => LookScreen(store: store))), ink),
                      ]),
                    ),
                  ),
                  settingsGroup(1, 'Reminders', [NotificationControls(store: store, words: true)]),
                  settingsGroup(2, 'New subscriptions', [
                    Transform.translate(
                      offset: const Offset(-16, 0),
                      child: ReminderChips(
                        store.defaultReminders.toSet(),
                        onToggle: (d) {
                          final next = store.defaultReminders.toSet();
                          if (!next.remove(d)) next.add(d);
                          store.setDefaultReminders(next.toList()..sort());
                        },
                      ),
                    ),
                    SettingLine(
                      'Pay with',
                      Builder(
                        builder: (pill) => Pill(
                          label: 'Pay with, ${store.defaultPay}',
                          color: const Color(0x1FFFFFFF),
                          onTap: () async {
                            final v = await pickFrom<String>(pill, {for (final p in payments) p: p});
                            if (v != null) await store.setDefaultPay(v);
                          },
                          child: Row(
                            children: [
                              Text(store.defaultPay, style: bold.copyWith(fontSize: 14)),
                              const SizedBox(width: 8),
                              const Glyph(Glyph.upDown, size: 14),
                            ],
                          ),
                        ),
                      ),
                    ),
                  ]),
                  settingsGroup(3, 'Spending', [
                    SettingLine(
                      'Monthly budget',
                      Builder(
                        builder: (context) => Pill(
                          label: 'Monthly budget, ${store.budget == 0 ? 'off' : homeMoney(store.budget)}',
                          color: const Color(0x1FFFFFFF),
                          onTap: () async {
                            final v = await showPuffDialog<num>(context, (_) => NumberDialog(title: 'Monthly budget', value: store.budget, prefix: '${currencies[home]!.$1} ', hint: 'No budget', decimal: !whole.contains(home), percent: false));
                            // Saved untouched, it stays in the currency it was typed in.
                            if (v != null && v != store.budget) await store.setBudget(inUnits(v));
                          },
                          child: Text(store.budget == 0 ? 'Off' : homeMoney(store.budget), style: bold.copyWith(fontSize: 14)),
                        ),
                      ),
                    ),
                    SettingLine(
                      'Bank charges',
                      Builder(
                        builder: (context) => Pill(
                          label: 'Bank charges, ${percent(store.bankTax)}',
                          color: const Color(0x1FFFFFFF),
                          onTap: () async {
                            final v = await showPuffDialog<num>(context, (_) => NumberDialog(title: 'Bank charges', value: store.bankTax, suffix: '%', hint: '0', decimal: true));
                            if (v != null) await store.setBankTax(v.toDouble());
                          },
                          child: Text(percent(store.bankTax), style: bold.copyWith(fontSize: 14)),
                        ),
                      ),
                    ),
                    const Text('Added to new foreign-currency prices. Your bank statement shows what it takes.', style: dim),
                    MergeSemantics(
                      child: SettingLine('Ask if I still use them', Toggle(value: store.askUse, onChanged: store.setAskUse)),
                    ),
                    const Text('Every 3 months, and before a yearly renewal.', style: dim),
                  ]),
                  settingsGroup(3, 'Sorting', [for (final g in Group.values) GroupControls(store: store, group: g)]),
                  settingsGroup(4, 'Currencies', [CurrencyControls(store: store)]),
                  settingsGroup(5, 'App logos', [
                    MergeSemantics(
                      child: SettingLine('Find logos online', Toggle(value: store.findLogos, onChanged: store.setFindLogos)),
                    ),
                    const Text("The name you type is sent to Apple's App Store search.", style: dim),
                  ]),
                  settingsGroup(6, 'Privacy', [
                    MergeSemantics(
                      child: SettingLine('Lock with fingerprint', Toggle(value: store.lockOn, onChanged: (v) => _lock(context, v))),
                    ),
                    const Text("Asks for your fingerprint or the phone's PIN when you open Subie.", style: dim),
                  ]),
                  settingsGroup(7, 'Backup', [BackupControls(store: store)]),
                  settingsGroup(8, 'Support Subie', [const SupportCard()]),
                  Reveal(
                    index: 9,
                    child: ActionRows(radius: 10, [
                      (
                        'Show the intro again',
                        () => Navigator.push(
                          context,
                          MaterialPageRoute<void>(builder: (intro) => Onboarding(store: store, onDone: () => Navigator.pop(intro))),
                        ),
                        ink,
                      ),
                    ]),
                  ),
                ],
                ),
              ),
            )),
          ),
        ],
      ),
    ),
  );
}

/// A titled card of settings, arriving in its turn.
Widget settingsGroup(int index, String title, List<Widget> children) => Reveal(
  index: index,
  child: Padding(
    padding: const EdgeInsets.only(bottom: 16),
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Padding(
          padding: const EdgeInsets.only(left: 8, bottom: 8),
          child: Text(title, style: bold.copyWith(fontSize: 16)),
        ),
        Material(
          color: card,
          borderRadius: corner(10),
          child: Padding(
            padding: const EdgeInsets.fromLTRB(12, 8, 12, 12),
            child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: children),
          ),
        ),
      ],
    ),
  ),
);
