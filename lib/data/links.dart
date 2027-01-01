/// Where to cancel: a web address, opened in the phone's browser.
library;

import 'package:flutter/services.dart';

/// What was typed as a web page's address, or null if it isn't one. Only web
/// pages: nothing that could call a number or start another app.
Uri? webLink(String typed) {
  var text = typed.trim();
  if (text.isEmpty || text.contains(RegExp(r'\s'))) return null;
  if (!RegExp(r'^[a-zA-Z][a-zA-Z0-9+.-]*://').hasMatch(text)) text = 'https://$text';
  final uri = Uri.tryParse(text);
  // A name before the host is an email address, or a disguise.
  if (uri == null || !const ['http', 'https'].contains(uri.scheme) || uri.userInfo.isNotEmpty) return null;
  // Two names at least, the last not just a number.
  final names = uri.host.split('.');
  if (names.length < 2 || names.any((n) => n.isEmpty) || !names.last.contains(RegExp(r'[^0-9]'))) return null;
  return uri;
}

/// The site's name as people write it.
String siteName(Uri link) {
  var host = link.host;
  try {
    host = Uri.decodeComponent(host);
  } catch (_) {
    // A stray percent sign: shown as it is.
  }
  return host.replaceFirst(RegExp(r'^www\.'), '');
}

/// The same channel as the backup files (SubieActivity.kt).
const _phone = MethodChannel('subie/files');

/// Which icon shortcut opened the app, once: "add", "month",
/// "share" or null.
Future<String?> takeShortcut() async {
  try {
    return await const MethodChannel('subie/files').invokeMethod<String>('shortcut');
  } catch (_) {
    return null;
  }
}

Future<void> openLink(Uri link) => _phone.invokeMethod<bool>('link', {'url': '$link'});
