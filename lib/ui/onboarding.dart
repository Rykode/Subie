/// Three pages on the first run: what it shows, how to add, and reminders.
library;

import 'package:flutter/material.dart';

import '../data/store.dart';
import '../puff/puff.dart';
import 'controls.dart';
import 'glyph.dart';
import 'parts.dart';
import 'service_icon.dart';
import 'theme.dart';

class Onboarding extends StatefulWidget {
  const Onboarding({super.key, required this.store, required this.onDone});

  final Store store;
  final VoidCallback onDone;

  @override
  State<Onboarding> createState() => _OnboardingState();
}

class _OnboardingState extends State<Onboarding> {
  final _pages = PageController();
  var _page = 0;
  String? _said;
  var _allowed = false;

  static const _text = [
    ('Your charges on a calendar', 'Each subscription sits on the day it takes your money.'),
    ('Type a name, get its icon', 'Add one in a few taps. The logo is found for you.'),
    ('Know before you pay', 'Get a reminder before a charge or the end of a free trial.'),
  ];

  @override
  void dispose() {
    _pages.dispose();
    super.dispose();
  }

  Future<void> _done() async {
    await widget.store.finishIntro();
    if (mounted) widget.onDone();
  }

  void _next() {
    // A second tap would skip the page that is arriving.
    holdTaps();
    if (_page == _text.length - 1) {
      _done();
    } else if (Puff.off(context)) {
      _pages.jumpToPage(_page + 1);
    } else {
      _pages.nextPage(duration: Puff.month, curve: Puff.glideCurve);
    }
  }

  Future<void> _allow() async {
    String? said;
    try {
      said = widget.store.onAllow == null ? phoneOnly : await widget.store.onAllow!();
    } catch (e) {
      said = 'Could not ask for notifications.';
    }
    if (mounted) {
      setState(() {
        _allowed = said == null;
        _said = said;
      });
    }
  }

  /// The icons swing in, one after another.
  Widget _art(int page) {
    Widget tile(int i, Widget child) => Reveal(index: i * 3, turn: -.6, scale: .5, child: Transform.rotate(angle: i.isEven ? -.14 : .12, child: child));
    if (page == 2) {
      return tile(
        0,
        Container(
          width: 120,
          height: 120,
          alignment: Alignment.center,
          decoration: BoxDecoration(color: accent, borderRadius: BorderRadius.circular(32)),
          child: const Glyph(Glyph.bell, size: 60, color: onAccent),
        ),
      );
    }
    final icons = page == 0 ? const ['netflix', 'spotify', 'youtube'] : const ['ai', 'cloud', 'gym'];
    return Row(
      mainAxisAlignment: MainAxisAlignment.center,
      children: [
        for (var i = 0; i < icons.length; i++)
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 8),
            child: tile(
              i,
              page == 0
                  // A calendar card with the day it charges on.
                  ? Column(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        ServiceIcon(icons[i], size: 72),
                        const SizedBox(height: 8),
                        Container(
                          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 2),
                          decoration: BoxDecoration(color: Colors.white, borderRadius: BorderRadius.circular(8)),
                          child: Text(const ['6', '14', '22'][i], style: bold.copyWith(fontSize: 13, color: const Color(0xFF111111))),
                        ),
                      ],
                    )
                  : ServiceIcon(icons[i], size: 72),
            ),
          ),
      ],
    );
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    body: SafeArea(
      child: Column(
        children: [
          SizedBox(
            height: 56,
            child: Align(
              alignment: Alignment.centerRight,
              child: TextButton(
                onPressed: _done,
                style: TextButton.styleFrom(foregroundColor: soft, minimumSize: const Size(64, 48)),
                child: const Text('Skip'),
              ),
            ),
          ),
          Expanded(
            child: PageView(
              controller: _pages,
              onPageChanged: (p) => setState(() => _page = p),
              children: [
                for (var i = 0; i < _text.length; i++)
                  Center(
                    child: SingleChildScrollView(
                      padding: const EdgeInsets.symmetric(horizontal: 28),
                      child: Column(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          SizedBox(height: 140, child: Center(child: FittedBox(fit: BoxFit.scaleDown, child: _art(i)))),
                          const SizedBox(height: 40),
                          Reveal(index: 6, child: Text(_text[i].$1, style: bold.copyWith(fontSize: 28), textAlign: TextAlign.center)),
                          const SizedBox(height: 12),
                          Reveal(index: 9, child: Text(_text[i].$2, style: dim.copyWith(fontSize: 16), textAlign: TextAlign.center)),
                          if (i == 2) ...[
                            const SizedBox(height: 24),
                            Reveal(
                              index: 12,
                              child: _allowed
                                  ? Text('Reminders are allowed.', style: bold.copyWith(color: accent))
                                  : Pill(
                                      label: 'Allow notifications',
                                      color: raised,
                                      onTap: _allow,
                                      child: Text('Allow notifications', style: bold.copyWith(fontSize: 14)),
                                    ),
                            ),
                            if (_said != null)
                              Padding(
                                padding: const EdgeInsets.only(top: 12),
                                child: Semantics(liveRegion: true, child: Text(_said!, style: dim, textAlign: TextAlign.center)),
                              ),
                          ],
                        ],
                      ),
                    ),
                  ),
              ],
            ),
          ),
          Semantics(
            label: 'Page ${_page + 1} of ${_text.length}',
            child: Row(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                for (var i = 0; i < _text.length; i++)
                  AnimatedContainer(
                    duration: Puff.off(context) ? Duration.zero : Puff.glide,
                    curve: Puff.glideCurve,
                    margin: const EdgeInsets.symmetric(horizontal: 4),
                    width: i == _page ? 24 : 8,
                    height: 8,
                    decoration: BoxDecoration(color: i == _page ? accent : raised, borderRadius: BorderRadius.circular(4)),
                  ),
              ],
            ),
          ),
          Padding(
            padding: const EdgeInsets.fromLTRB(20, 20, 20, 20),
            child: BigButton(_page == _text.length - 1 ? 'Get started' : 'Next', onTap: _next),
          ),
        ],
      ),
    ),
  );
}
