/// An icon of your own: an emoji, a letter or a photo, kept as a small PNG in
/// the place of a fetched logo, so backups carry it.
library;

import 'dart:convert';
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../puff/puff.dart';
export '../data/store.dart' show ownIcon;
import 'feel.dart';
import 'kit.dart';
import 'lock.dart';
import 'parts.dart';
import 'service_icon.dart';
import 'theme.dart';

/// The most a chosen picture may take once written as text.
const maxIconText = 150000;

/// Nothing chosen is null; a null [png] goes back to automatic.
typedef IconChoice = ({String? png});

Future<IconChoice?> chooseIcon(BuildContext context, {required bool own}) => showPuffDialog<IconChoice>(context, (_) => _IconDialog(own: own));

Future<String> _png(ui.Picture picture, int side) async {
  final image = await picture.toImage(side, side);
  final data = await image.toByteData(format: ui.ImageByteFormat.png);
  image.dispose();
  picture.dispose();
  return base64Encode(data!.buffer.asUint8List());
}

/// [text], an emoji or a letter, drawn as a tile.
Future<String> drawnIcon(String text) {
  // Wider than a fetched logo that is due to be sharpened.
  const side = 192;
  final letter = RegExp(r'[\p{L}\p{N}]', unicode: true).hasMatch(text);
  final shown = letter ? text.toUpperCase() : text;
  final recorder = ui.PictureRecorder();
  final canvas = Canvas(recorder);
  canvas.drawRect(const Rect.fromLTWH(0, 0, 192, 192), Paint()..color = letter ? letterTile(shown) : const Color(0xFF2C303A));
  final painter = TextPainter(
    text: TextSpan(text: shown, style: TextStyle(fontFamily: font, fontWeight: FontWeight.w600, fontSize: side * (letter ? .5 : .6), color: Colors.white)),
    textDirection: TextDirection.ltr,
  )..layout();
  painter.paint(canvas, Offset((side - painter.width) / 2, (side - painter.height) / 2));
  painter.dispose();
  return _png(recorder.endRecording(), side);
}

/// The middle square of a photo, made small. Throws if it isn't a picture.
Future<String> shrunkPhoto(Uint8List bytes) async {
  var out = '';
  // Smaller again only if it would take too much room.
  for (final side in const [192, 144, 112]) {
    final codec = await ui.instantiateImageCodecWithSize(
      await ui.ImmutableBuffer.fromUint8List(bytes),
      getTargetSize: (w, h) => w <= h ? ui.TargetImageSize(width: side) : ui.TargetImageSize(height: side),
    );
    final image = (await codec.getNextFrame()).image;
    codec.dispose();
    final short = (image.width < image.height ? image.width : image.height).toDouble();
    final recorder = ui.PictureRecorder();
    Canvas(recorder).drawImageRect(
      image,
      Rect.fromLTWH((image.width - short) / 2, (image.height - short) / 2, short, short),
      Rect.fromLTWH(0, 0, side.toDouble(), side.toDouble()),
      Paint()..filterQuality = FilterQuality.medium,
    );
    out = await _png(recorder.endRecording(), side);
    image.dispose();
    if (out.length <= maxIconText) break;
  }
  return out;
}

class _IconDialog extends StatefulWidget {
  const _IconDialog({required this.own});

  final bool own;

  @override
  State<_IconDialog> createState() => _IconDialogState();
}

class _IconDialogState extends State<_IconDialog> {
  final _typed = TextEditingController();
  String? _problem;
  var _busy = false;

  @override
  void dispose() {
    _typed.dispose();
    super.dispose();
  }

  void _answer(String? png) {
    // Dismissed while the picture was being made: the pop would take the
    // screen behind it.
    if (mounted && (ModalRoute.of(context)?.isCurrent ?? false)) Navigator.pop<IconChoice>(context, (png: png));
  }

  Future<void> _use() async {
    final text = _typed.text.trim();
    // The first that shows, as a letter tile has it: not an invisible mark.
    final first = text.characters.where((c) => letterOf(c).isNotEmpty).firstOrNull;
    if (first == null) return setState(() => _problem = 'Type an emoji or a letter.');
    if (_busy) return;
    _busy = true;
    Buzz.pick();
    _answer(await drawnIcon(first));
  }

  Future<void> _photo() async {
    if (_busy) return;
    _busy = true;
    String? problem;
    try {
      Uint8List? bytes;
      // Picking leaves the app, which must not lock it.
      steppingOut = true;
      try {
        bytes = await const MethodChannel('subie/files').invokeMethod<Uint8List>('photo');
      } finally {
        steppingOut = false;
      }
      if (bytes != null) return _answer(await shrunkPhoto(bytes));
    } on PlatformException catch (e) {
      problem = e.message ?? "Couldn't read that picture.";
    } on MissingPluginException {
      problem = 'Photos can be chosen on the phone only.';
    } catch (e) {
      problem = "Couldn't read that picture.";
    }
    _busy = false;
    if (mounted) setState(() => _problem = problem);
  }

  @override
  Widget build(BuildContext context) => PuffDialog(
    title: 'Icon',
    content: Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        TextField(
          controller: _typed,
          style: bold.copyWith(fontSize: 16, color: ink),
          contextMenuBuilder: fieldMenu,
          decoration: field(hint: 'An emoji or a letter', error: _problem),
          onSubmitted: (_) => _use(),
        ),
        const SizedBox(height: 12),
        ActionRows(radius: 8, [
          ('Choose a photo', _photo, ink),
          if (widget.own) ('Back to automatic', () => _answer(null), ink),
        ]),
      ],
    ),
    actions: [
      ('Cancel', () => Navigator.pop(context), Kind.plain),
      ('Use it', _use, Kind.main),
    ],
  );
}
