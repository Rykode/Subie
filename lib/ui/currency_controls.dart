/// The rates in Settings, and typing your own.
library;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../data/store.dart';
import '../data/subscription.dart';
import '../puff/puff.dart';
import 'controls.dart';
import 'parts.dart';
import 'kit.dart';
import 'theme.dart';

class CurrencyControls extends StatefulWidget {
  const CurrencyControls({super.key, required this.store});

  final Store store;

  @override
  State<CurrencyControls> createState() => _CurrencyControlsState();
}

class _CurrencyControlsState extends State<CurrencyControls> {
  String? _said;

  Store get store => widget.store;

  Future<void> _choose() async {
    final code = await showPuffDialog<String>(context, (_) => CurrencyDialog(current: home));
    if (code == null || !mounted) return;
    setState(() => _said = 'Changing…');
    final problem = await store.setHome(code);
    if (mounted) setState(() => _said = problem ?? 'Now counting in $home.');
  }

  Future<void> _update() async {
    setState(() => _said = 'Updating…');
    final problem = await store.refreshRates();
    if (mounted) setState(() => _said = problem ?? 'Up to date.');
  }

  @override
  Widget build(BuildContext context) {
    final used = {'USD', for (final s in store.items) ...s.currenciesUsed}..remove(home);
    final rates = store.rates;
    final own = store.ownRates;
    final at = store.ratesAt;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        SettingLine(
          'Main currency',
          Pill(
            label: 'Main currency, $home',
            color: const Color(0x1FFFFFFF),
            onTap: _choose,
            child: Text(home, style: bold.copyWith(fontSize: 14)),
          ),
        ),
        const Text('Totals and the budget are counted in it.', style: dim),
        for (final code in used)
          SettingLine(
            own.containsKey(code) ? '1 $code (yours)' : '1 $code',
            Pill(
              label: 'Rate for $code, ${rates[code] == null ? 'not set' : rateText(rates[code]!)}',
              color: const Color(0x1FFFFFFF),
              onTap: () => showPuffDialog<void>(context, (_) => _RateDialog(store: store, code: code)),
              child: Text(rates[code] == null ? 'Set' : rateText(rates[code]!), style: bold.copyWith(fontSize: 14)),
            ),
          ),
        const SizedBox(height: 8),
        ActionRows(radius: 8, [('Update rates', _update, ink)]),
        const SizedBox(height: 8),
        Text(
          '${at == null ? 'No online rates yet.' : 'Online rates from ${shortDate(at)} ${at.year}.'} '
          'Your bank may charge a little more: tap a rate to type your own.',
          style: dim,
        ),
        if (_said != null) Said(_said!),
      ],
    );
  }
}

class _RateDialog extends StatefulWidget {
  const _RateDialog({required this.store, required this.code});

  final Store store;
  final String code;

  @override
  State<_RateDialog> createState() => _RateDialogState();
}

class _RateDialogState extends State<_RateDialog> {
  late final _rate = TextEditingController(text: _written(widget.store.ownRates[widget.code]));

  /// As the field takes it: up to eight places, no tail of zeros.
  static String _written(double? v) => v == null ? '' : v.toStringAsFixed(12).replaceFirst(RegExp(r'\.?0+$'), '');

  String? _problem;

  @override
  void dispose() {
    _rate.dispose();
    super.dispose();
  }

  void _close(double? rate) {
    widget.store.setOwnRate(widget.code, rate);
    Navigator.pop(context);
  }

  void _save() {
    final v = double.tryParse(_rate.text);
    if (v != null && v > 0 && v <= maxRate) return _close(v);
    setState(() => _problem = 'Enter a rate above 0, or tap Use online.');
  }

  @override
  Widget build(BuildContext context) => PuffDialog(
    title: '$home for 1 ${widget.code}',
    content: TextField(
      controller: _rate,
      autofocus: true,
      keyboardType: const TextInputType.numberWithOptions(decimal: true),
      inputFormatters: [rateInput],
      style: bold.copyWith(fontSize: 16, color: ink),
      contextMenuBuilder: fieldMenu,
      decoration: field(hint: 'What your bank charges', error: _problem),
      onSubmitted: (_) => _save(),
    ),
    actions: [
      ('Cancel', () => Navigator.pop(context), Kind.plain),
      ('Use online', () => _close(null), Kind.plain),
      ('Save', _save, Kind.main),
    ],
  );
}

/// Whether it came in all at once, and so may be written with separators.
bool _pasted(TextEditingValue old, TextEditingValue next) => next.text.length - old.text.length > 1;

final _thousands = RegExp(r'^\d{1,3}(,\d{3})+(\.\d*)?$');

TextEditingValue _set(String text) => TextEditingValue(text: text, selection: TextSelection.collapsed(offset: text.length));

/// Digits with up to two decimals; a comma counts as the point, unless what was
/// pasted uses it between thousands.
final decimalInput = TextInputFormatter.withFunction((old, next) {
  var text = next.text.trim();
  final grouped = _pasted(old, next) && _thousands.hasMatch(text);
  text = text.replaceAll(',', grouped ? '' : '.');
  if (!RegExp(r'^\d{0,13}(\.\d{0,2})?$').hasMatch(text)) return old;
  return text.length == next.text.length ? next.copyWith(text: text) : _set(text);
});

/// A rate, which can be far below one; a comma counts as the point.
final rateInput = TextInputFormatter.withFunction((old, next) {
  var text = next.text.trim();
  final grouped = _pasted(old, next) && _thousands.hasMatch(text);
  text = text.replaceAll(',', grouped ? '' : '.');
  if (!RegExp(r'^\d{0,10}(\.\d{0,12})?$').hasMatch(text)) return old;
  return text.length == next.text.length ? next.copyWith(text: text) : _set(text);
});

/// A percentage a bank may add: no more than all of it again.
final percentInput = TextInputFormatter.withFunction((old, next) {
  final v = decimalInput.formatEditUpdate(old, next);
  return (double.tryParse(v.text) ?? 0) > maxTax ? old : v;
});

/// Whole rupees. A pasted "1,499.00" is 1499, not 149900.
final wholeInput = TextInputFormatter.withFunction((old, next) {
  var text = next.text.replaceAll(RegExp(r'[\s,]'), '');
  if (text.contains('.')) {
    final v = double.tryParse(text);
    if (v == null) return old;
    text = '${v.round()}';
  }
  if (!RegExp(r'^\d{0,13}$').hasMatch(text)) return old;
  return text == next.text ? next : _set(text);
});
