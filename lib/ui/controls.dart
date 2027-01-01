/// Settings controls used on more than one screen.
library;

import 'package:flutter/material.dart';

import '../data/store.dart';
import '../data/subscription.dart';
import '../puff/puff.dart';
import 'glyph.dart';
import 'parts.dart';
import 'kit.dart';
import 'feel.dart';
import 'theme.dart';

/// Any number of reminders; none means never.
class ReminderChips extends StatelessWidget {
  const ReminderChips(this.picked, {super.key, required this.onToggle});

  final Set<int> picked;
  final ValueChanged<int> onToggle;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.fromLTRB(16, 12, 16, 16),
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Text(
          picked.isEmpty ? 'Reminders off' : 'Remind me',
          style: const TextStyle(color: pale, fontSize: 14, fontWeight: FontWeight.w500),
        ),
        const SizedBox(height: 12),
        Wrap(
          spacing: 8,
          runSpacing: 8,
          children: [
            for (final d in {...reminderNames.keys, ...picked})
              Semantics(
                selected: picked.contains(d),
                child: Press(
                  onTap: () {
                    Buzz.pick();
                    onToggle(d);
                  },
                  label: reminderName(d),
                  radius: 12,
                  child: AnimatedContainer(
                    duration: Puff.off(context) ? Duration.zero : Puff.glide,
                    curve: Puff.glideCurve,
                    constraints: const BoxConstraints(minHeight: 44),
                    padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
                    decoration: BoxDecoration(
                      color: picked.contains(d) ? accent : raised,
                      borderRadius: corner(12),
                    ),
                    child: ExcludeSemantics(
                      child: Text(reminderName(d), style: bold.copyWith(fontSize: 13, color: picked.contains(d) ? onAccent : ink)),
                    ),
                  ),
                ),
              ),
          ],
        ),
      ],
    ),
  );
}

/// On or off, the time of day, and a test.
class NotificationControls extends StatefulWidget {
  const NotificationControls({super.key, required this.store, this.radius = 8, this.words = false});

  final Store store;

  /// Whether the sound and what reminders say are chosen here too.
  final bool words;

  /// Of the test button: what nests in where this is shown.
  final double radius;

  @override
  State<NotificationControls> createState() => _NotificationControlsState();
}

class _NotificationControlsState extends State<NotificationControls> {
  String? _said;
  var _blocked = false;

  /// It may have been allowed, or not, in the phone's settings meanwhile.
  late final _back = AppLifecycleListener(onResume: _look);

  Store get store => widget.store;

  @override
  void initState() {
    super.initState();
    _back;
    _look();
  }

  @override
  void dispose() {
    _back.dispose();
    super.dispose();
  }

  Future<void> _look() async {
    var blocked = false;
    try {
      blocked = await store.onBlocked?.call() ?? false;
    } catch (_) {}
    if (mounted && blocked != _blocked) setState(() => _blocked = blocked);
  }

  Future<void> _pickTime() async {
    final at = store.remindAt;
    final picked = await showPuffDialog<int>(context, (_) => TimeDialog(minute: at));
    if (picked != null) await store.setReminders(at: picked);
  }

  Future<void> _test() async {
    String? said;
    try {
      said = store.onTest == null ? phoneOnly : await store.onTest!();
    } catch (e) {
      said = 'Could not send it.';
    }
    if (mounted) setState(() => _said = said ?? 'Sent. Check your notifications.');
    await _look();
  }

  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: store,
    builder: (context, _) {
      final time = timeOf(store.remindAt).format(context);
      return Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          MergeSemantics(
            child: SettingLine('Notifications', Toggle(value: store.remindersOn, onChanged: (v) async {
              await store.setReminders(on: v);
              await _look();
            })),
          ),
          if (_blocked && store.remindersOn)
            const Padding(
              padding: EdgeInsets.only(bottom: 8),
              child: Text("Android is blocking them. Allow Subie's notifications in the phone's settings.", style: TextStyle(fontFamily: font, color: danger, fontSize: 13, fontWeight: FontWeight.w500)),
            ),
          SettingLine(
            'Time',
            Pill(
              label: 'Time, $time',
              color: const Color(0x1FFFFFFF),
              onTap: _pickTime,
              child: Text(time, style: bold.copyWith(fontSize: 14)),
            ),
          ),
          if (widget.words) ...[
          SettingLine(
            'Sound',
            Builder(
              builder: (pill) => Pill(
                label: 'Sound, ${Store.sounds[store.reminderSound]}',
                color: const Color(0x1FFFFFFF),
                onTap: () async {
                  final v = await pickFrom<String>(pill, Store.sounds);
                  if (v != null) await store.setReminderWords(sound: v);
                },
                child: Row(
                  children: [
                    Text(Store.sounds[store.reminderSound]!, style: bold.copyWith(fontSize: 14)),
                    const SizedBox(width: 8),
                    const Glyph(Glyph.upDown, size: 14),
                  ],
                ),
              ),
            ),
          ),
          MergeSemantics(
            child: SettingLine('Show the price', Toggle(value: store.priceInReminders, onChanged: (v) => store.setReminderWords(price: v))),
          ),
          MergeSemantics(
            child: SettingLine('Free trial countdown', Toggle(value: store.trialCountdown, onChanged: (v) => store.setReminderWords(countdown: v))),
          ),
          const Text('Louder reminders 3 days and 1 day before a trial ends.', style: dim),
          ],
          const SizedBox(height: 8),
          ActionRows(radius: widget.radius, [('Send a test', _test, ink)]),
          if (_said != null) Said(_said!),
        ],
      );
    },
  );
}

const phoneOnly = 'Notifications only work on your phone.';

TimeOfDay timeOf(int minute) => TimeOfDay(hour: minute ~/ 60, minute: minute % 60);

/// A name on the left, its control on the right.
class SettingLine extends StatelessWidget {
  const SettingLine(this.label, this.control, {super.key});

  final String label;
  final Widget control;

  @override
  Widget build(BuildContext context) => ConstrainedBox(
    constraints: const BoxConstraints(minHeight: 56),
    child: Row(
      children: [
        Expanded(child: Text(label, style: bold.copyWith(fontSize: 16))),
        const SizedBox(width: 8),
        // A long value shrinks before it squeezes the name.
        ConstrainedBox(
          constraints: BoxConstraints(maxWidth: MediaQuery.sizeOf(context).width * .4),
          child: FittedBox(fit: BoxFit.scaleDown, child: control),
        ),
      ],
    ),
  );
}
