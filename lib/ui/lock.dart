/// The app lock: the phone's own fingerprint (or PIN) prompt, over everything.
library;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../data/store.dart';
import '../puff/puff.dart';
import 'parts.dart';
import 'theme.dart';

/// The same channel as the backup files (SubieActivity.kt).
const _phone = MethodChannel('subie/files');

/// Which of the launcher icons shows; the phone swaps it once Subie is left.
Future<void> setAppIcon(String name) async {
  try {
    await _phone.invokeMethod<void>('icon', {'name': name});
  } catch (e) {
    debugPrint('The icon was left as it was: $e');
  }
}

enum Unlock {
  ok,
  no,

  /// The phone has no screen lock to check against.
  none,
}

/// Whether the phone's prompt is up: on older phones it is a screen of its
/// own, and going to it must not count as leaving.
var _prompting = false;

/// Whether the app was left while the prompt was up.
var _leftMeanwhile = false;

/// Says to lock after all.
final _lockNow = ValueNotifier(0);

/// Also [Unlock.none] where there is no phone.
Future<Unlock> unlock() async {
  _prompting = true;
  _leftMeanwhile = false;
  var answer = Unlock.no;
  try {
    answer = Unlock.values.byName(await _phone.invokeMethod<String>('unlock') ?? 'no');
  } on MissingPluginException {
    answer = Unlock.none;
  } on PlatformException {
    answer = Unlock.no;
  } finally {
    _prompting = false;
  }
  // Left, and whoever did never proved who they are.
  if (answer == Unlock.no && _leftMeanwhile) _lockNow.value++;
  return answer;
}

/// Keeps the app's picture out of the recent apps list.
Future<void> hideFromRecents(bool hide) async {
  try {
    await _phone.invokeMethod<void>('hide', {'on': hide});
  } catch (_) {}
}

/// Makes back only leave the app, for the newer kind of swipe that never
/// reaches the app's own back handling.
Future<void> guardBack(bool on) async {
  try {
    await _phone.invokeMethod<void>('guard', {'on': on});
  } catch (_) {}
}

/// Set while a screen of our own choosing (the file picker) is up, so coming
/// back from it doesn't ask again.
var steppingOut = false;

/// Whether the lock is up: nothing behind it may be moved about meanwhile.
final appLocked = ValueNotifier(false);

/// Sits round the whole app, so it also hears the back button first.
class LockGate extends StatefulWidget {
  const LockGate({super.key, required this.store, required this.child});

  final Store store;
  final Widget child;

  @override
  State<LockGate> createState() => _LockGateState();
}

class _LockGateState extends State<LockGate> with WidgetsBindingObserver {
  late var _locked = widget.store.lockOn;
  var _asking = false;

  /// Ask by itself once each time the app comes up locked, never in a loop.
  late var _due = _locked;

  AppLifecycleState? _last;

  /// When a file picker took over, and how long it may before asking again.
  DateTime? _outAt;
  static const _patience = Duration(minutes: 2);

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _lockNow.addListener(_asked);
    appLocked.value = _locked;
    if (_locked) {
      hideFromRecents(true);
      guardBack(true);
      WidgetsBinding.instance.addPostFrameCallback((_) => _ask());
    }
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _lockNow.removeListener(_asked);
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    // "Hidden" comes on the way back too; only the way out follows "inactive".
    final leaving = state == AppLifecycleState.hidden && _last == AppLifecycleState.inactive;
    _last = state;
    if (leaving && _prompting) _leftMeanwhile = true;
    if (leaving && widget.store.lockOn && !_prompting) {
      if (steppingOut) {
        _outAt = widget.store.now;
      } else {
        _shut();
      }
    } else if (state == AppLifecycleState.resumed) {
      final out = _outAt;
      _outAt = null;
      if (out != null && widget.store.now.difference(out) > _patience) _shut();
      if (_due) _ask();
    }
  }

  /// From the prompt Settings shows; the lock's own stays up as it is.
  void _asked() {
    if (!_locked && widget.store.lockOn) _shut();
  }

  void _shut() {
    setState(() => _locked = _due = true);
    appLocked.value = true;
    guardBack(true);
  }

  @override
  Future<bool> didPopRoute() async {
    if (!_locked) return false;
    // Back leaves the app; it must not move about behind the lock.
    await SystemNavigator.pop();
    return true;
  }

  Future<void> _ask() async {
    if (!_locked || _asking) return;
    _asking = true;
    _due = false;
    final answer = await unlock();
    _asking = false;
    // With the screen lock gone there is nothing to check; don't shut them out.
    if (mounted && answer != Unlock.no) {
      setState(() => _locked = false);
      guardBack(false);
      // Last, so what waited for it finds the lock gone.
      appLocked.value = false;
    }
  }

  @override
  Widget build(BuildContext context) => Directionality(
    textDirection: TextDirection.ltr,
    child: Stack(
      children: [
        ExcludeSemantics(excluding: _locked, child: ExcludeFocus(excluding: _locked, child: widget.child)),
        Positioned.fill(
          child: AnimatedSwitcher(
            // Up at once, so nothing shows first; away with a fade.
            duration: Duration.zero,
            reverseDuration: MediaQueryData.fromView(View.of(context)).disableAnimations ? Duration.zero : Puff.glide,
            child: _locked
                ? MediaQuery.fromView(
                    view: View.of(context),
                    child: Theme(
                      data: theme,
                      child: Material(
                        color: bg,
                        child: SafeArea(
                          child: Center(
                            child: SingleChildScrollView(
                              padding: const EdgeInsets.all(32),
                              child: Reveal(
                                child: Column(
                                  mainAxisSize: MainAxisSize.min,
                                  crossAxisAlignment: CrossAxisAlignment.stretch,
                                  children: [
                                    Text('Subie is locked', textAlign: TextAlign.center, style: bold.copyWith(fontSize: 20)),
                                    const SizedBox(height: 20),
                                    BigButton('Unlock', onTap: _ask, height: 52, radius: 14),
                                  ],
                                ),
                              ),
                            ),
                          ),
                        ),
                      ),
                    ),
                  )
                : const SizedBox.shrink(),
          ),
        ),
      ],
    ),
  );
}
