/// The Appearance screen, off Settings.
library;

import 'package:flutter/material.dart';

import '../data/store.dart';
import '../puff/puff.dart';
import 'feel.dart';
import 'glyph.dart';
import 'kit.dart';
import 'controls.dart';
import 'parts.dart';
import 'settings_screen.dart';
import 'theme.dart';

class LookScreen extends StatelessWidget {
  const LookScreen({super.key, required this.store});

  final Store store;

  @override
  Widget build(BuildContext context) => Scaffold(
    body: SafeArea(
      child: Column(
        children: [
          const TopBar('Appearance', back: 'Back'),
          Expanded(
            child: FadeTop(child: ListenableBuilder(
              listenable: store,
              builder: (context, _) => SingleChildScrollView(
                padding: const EdgeInsets.all(16),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    settingsGroup(0, 'Colour and shape', [
                      const Padding(padding: EdgeInsets.only(top: 4), child: Text('Accent colour', style: dim)),
                      Wrap(children: [for (final e in Store.looks['accent']!.entries) _swatch(context, e.key, e.value)]),
                      _choice('Background', 'background'),
                      _choice('Corners', 'corners'),
                      _choice('App icon', 'icon'),
                      const Text('The new icon shows once you leave Subie.', style: dim),
                    ]),
                    settingsGroup(1, 'Calendar and list', [
                      _choice('Calendar', 'calendar'),
                      _choice('Week starts', 'weekStart'),
                      _choice('List', 'density'),
                    ]),
                    settingsGroup(2, 'Home screen', [
                      for (final (i, part) in store.homeOrder.indexed) _part(i, part),
                      _choice('Total shows', 'totalView'),
                      const Padding(padding: EdgeInsets.only(top: 8), child: Text('Figures under the total', style: dim)),
                      for (final e in Store.figureNames.entries)
                        MergeSemantics(
                          child: SettingLine(e.value, Toggle(value: !store.figuresHidden.contains(e.key), onChanged: (v) => store.showFigure(e.key, v))),
                        ),
                    ]),
                    settingsGroup(3, 'Dates and amounts', [
                      _choice('Date', 'dates'),
                      _choice('Amounts', 'amounts'),
                    ]),
                    settingsGroup(4, 'Swiping a row', [_swipes(context)]),
                    settingsGroup(5, 'Feel', [
                      _choice('Motion', 'motion'),
                      MergeSemantics(
                        child: SettingLine('Haptics', Toggle(value: store.look('haptics') == 'on', onChanged: (v) => store.setLook('haptics', v ? 'on' : 'off'))),
                      ),
                    ]),
                  ],
                ),
              ),
            )),
          ),
        ],
      ),
    ),
  );

  Widget _swatch(BuildContext context, String key, String name) {
    final (color, on) = accents[key]!;
    final picked = store.look('accent') == key;
    return Semantics(
      selected: picked,
      child: Press(
        onTap: () {
          Buzz.pick();
          store.setLook('accent', key);
        },
        label: '$name accent',
        radius: 24,
        child: SizedBox.square(
          dimension: 52,
          child: Center(
            child: AnimatedContainer(
              duration: Puff.off(context) ? Duration.zero : Puff.glide,
              curve: Puff.glideCurve,
              width: picked ? 40 : 32,
              height: picked ? 40 : 32,
              alignment: Alignment.center,
              decoration: BoxDecoration(color: color, shape: BoxShape.circle, border: Border.all(color: picked ? ink : Colors.transparent, width: 2)),
              child: picked ? Glyph(Glyph.check, size: 16, color: on) : null,
            ),
          ),
        ),
      ),
    );
  }

  /// One part of the home screen: moved up with the arrow, shown by the switch.
  Widget _part(int i, String part) {
    final name = Store.homeParts[part]!;
    return Reveal(
      key: ValueKey(part),
      rise: 8,
      child: SettingLine(
        name,
        Row(
          children: [
            Opacity(
              opacity: i == 0 ? .3 : 1,
              child: Press(
                onTap: () {
                  if (i == 0) return;
                  Buzz.pick();
                  store.moveUp(part);
                },
                label: 'Move $name up',
                radius: 8,
                child: const SizedBox.square(dimension: 44, child: Center(child: RotatedBox(quarterTurns: 2, child: Glyph(Glyph.down, size: 16)))),
              ),
            ),
            const SizedBox(width: 4),
            Semantics(
              label: 'Show $name',
              child: Toggle(value: !store.homeHidden.contains(part), onChanged: (v) => store.showPart(part, v)),
            ),
          ],
        ),
      ),
    );
  }

  /// Which actions a swipe uncovers: at least one, three at most.
  Widget _swipes(BuildContext context) {
    final picked = store.swipe;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        const SizedBox(height: 8),
        Wrap(
          spacing: 8,
          runSpacing: 8,
          children: [
            for (final e in Store.swipeNames.entries)
              Semantics(
                selected: picked.contains(e.key),
                child: Press(
                  onTap: () async {
                    if (await store.setSwipe(e.key, !picked.contains(e.key))) Buzz.pick();
                  },
                  label: 'Swipe action ${e.value}',
                  radius: 12,
                  child: AnimatedContainer(
                    duration: Puff.off(context) ? Duration.zero : Puff.glide,
                    curve: Puff.glideCurve,
                    constraints: const BoxConstraints(minHeight: 44),
                    padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
                    decoration: BoxDecoration(color: picked.contains(e.key) ? accent : raised, borderRadius: corner(12)),
                    child: ExcludeSemantics(child: Text(e.value, style: bold.copyWith(fontSize: 13, color: picked.contains(e.key) ? onAccent : ink))),
                  ),
                ),
              ),
          ],
        ),
        const SizedBox(height: 8),
        const Text('One to three: turn one off to add another. Paid shows only when a charge is near. Delete is also in the edit screen and when several are selected.', style: dim),
        if (!store.swipeChosen) const Text('Until you change it, Pause stands in when Paid does not apply.', style: dim),
      ],
    );
  }

  Widget _choice(String title, String key) {
    final options = Store.looks[key]!;
    return SettingLine(
      title,
      Builder(
        builder: (pill) => Pill(
          label: '$title, ${options[store.look(key)]}',
          color: const Color(0x1FFFFFFF),
          onTap: () async {
            final v = await pickFrom<String>(pill, options, current: store.look(key));
            if (v != null) await store.setLook(key, v);
          },
          child: Row(
            children: [
              Text(options[store.look(key)]!, style: bold.copyWith(fontSize: 14)),
              const SizedBox(width: 8),
              const Glyph(Glyph.upDown, size: 14),
            ],
          ),
        ),
      ),
    );
  }
}
