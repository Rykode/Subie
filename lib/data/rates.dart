/// Today's exchange rates, from a free public list (CC0, no key). Nothing
/// about the user is sent.
library;

import 'dart:convert';
import 'dart:io';

import 'subscription.dart';

const _sources = [
  'https://cdn.jsdelivr.net/npm/@fawazahmed0/currency-api@latest/v1/currencies/usd.json',
  'https://latest.currency-api.pages.dev/v1/currencies/usd.json',
];

/// Rupees for one of each currency, from the list's dollar prices. They are
/// read into whatever currency is chosen.
Rates parseRates(String body) {
  final usd = (jsonDecode(body) as Map)['usd'] as Map;
  final pkr = (usd['pkr'] as num).toDouble();
  return {
    for (final code in currencies.keys)
      if (code != 'PKR')
        if (usd[code.toLowerCase()] case final num v when v > 0) code: pkr / v,
  };
}

/// Throws when neither address answers.
Future<Rates> fetchRates() async {
  final client = HttpClient()..connectionTimeout = const Duration(seconds: 8);
  try {
    Object? failed;
    for (final url in _sources) {
      try {
        final res = await (await client.getUrl(Uri.parse(url))).close().timeout(const Duration(seconds: 10));
        if (res.statusCode != 200) throw HttpException('${res.statusCode}');
        return parseRates(await res.transform(utf8.decoder).join().timeout(const Duration(seconds: 10)));
      } catch (e) {
        failed = e;
      }
    }
    throw failed!;
  } finally {
    client.close(force: true);
  }
}
