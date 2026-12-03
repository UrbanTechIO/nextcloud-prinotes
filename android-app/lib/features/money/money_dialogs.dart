import 'package:flutter/material.dart';

import 'money_block.dart';

/// What the line window gives back: a saved line, or "delete this line".
class MoneyEntryResult {
  final MoneyEntry? entry;
  final bool delete;
  const MoneyEntryResult.save(this.entry) : delete = false;
  const MoneyEntryResult.delete()
      : entry = null,
        delete = true;
}

/// The window to add or edit one line. Null when cancelled.
Future<MoneyEntryResult?> showMoneyEntry(BuildContext context, {MoneyEntry? existing, required bool isOut}) =>
    showDialog<MoneyEntryResult>(context: context, builder: (_) => _EntryDialog(existing: existing, isOut: isOut));

/// The window for a block's name, currency and starting amount (also used for a new block). Null when cancelled.
Future<MoneyBlock?> showMoneySettings(BuildContext context, {MoneyBlock? existing}) =>
    showDialog<MoneyBlock>(context: context, builder: (_) => _SettingsDialog(existing: existing));

class _EntryDialog extends StatefulWidget {
  final MoneyEntry? existing;
  final bool isOut;
  const _EntryDialog({this.existing, required this.isOut});

  @override
  State<_EntryDialog> createState() => _EntryDialogState();
}

class _EntryDialogState extends State<_EntryDialog> {
  late bool _out = widget.isOut;
  late final _amount = TextEditingController(
      text: widget.existing == null ? '' : formatCents(widget.existing!.cents).replaceAll(',', ''));
  late final _desc = TextEditingController(text: widget.existing?.description ?? '');
  late String _date = widget.existing?.date ?? dateText(DateTime.now());
  String? _error;

  @override
  void dispose() {
    _amount.dispose();
    _desc.dispose();
    super.dispose();
  }

  void _save() {
    final cents = parseAmount(_amount.text);
    if (cents == null || cents <= 0) {
      setState(() => _error = 'Enter an amount above 0');
      return;
    }
    Navigator.pop(
      context,
      MoneyEntryResult.save(MoneyEntry(
        id: widget.existing?.id ?? newEntryId(),
        date: _date,
        description: _desc.text.trim(),
        cents: cents,
        isOut: _out,
      )),
    );
  }

  Future<void> _pickDate() async {
    final picked = await showDatePicker(
      context: context,
      initialDate: DateTime.tryParse(_date) ?? DateTime.now(),
      firstDate: DateTime(2000),
      lastDate: DateTime(2100),
    );
    if (picked != null) setState(() => _date = dateText(picked));
  }

  @override
  Widget build(BuildContext context) => AlertDialog(
        title: Text(widget.existing != null ? 'Edit line' : (_out ? 'Take money' : 'Add money')),
        content: SingleChildScrollView(
          child: Column(mainAxisSize: MainAxisSize.min, children: [
            SegmentedButton<bool>(
              showSelectedIcon: false,
              segments: const [
                ButtonSegment(value: true, label: Text('Out')),
                ButtonSegment(value: false, label: Text('In')),
              ],
              selected: {_out},
              onSelectionChanged: (s) => setState(() => _out = s.first),
            ),
            TextField(
              key: const ValueKey('money-amount'),
              controller: _amount,
              autofocus: true,
              keyboardType: const TextInputType.numberWithOptions(decimal: true),
              decoration: InputDecoration(labelText: 'Amount', errorText: _error),
              onSubmitted: (_) => _save(),
            ),
            TextField(
              key: const ValueKey('money-desc'),
              controller: _desc,
              maxLength: 120,
              textCapitalization: TextCapitalization.sentences,
              decoration: const InputDecoration(labelText: 'What for'),
              onSubmitted: (_) => _save(),
            ),
            Align(
              alignment: Alignment.centerLeft,
              child: TextButton.icon(onPressed: _pickDate, icon: const Icon(Icons.event_outlined, size: 18), label: Text(_date)),
            ),
          ]),
        ),
        actions: [
          if (widget.existing != null)
            TextButton(
              onPressed: () => Navigator.pop(context, const MoneyEntryResult.delete()),
              child: const Text('Delete', style: TextStyle(color: Colors.redAccent)),
            ),
          TextButton(onPressed: () => Navigator.pop(context), child: const Text('Cancel')),
          FilledButton(onPressed: _save, child: const Text('Save')),
        ],
      );
}

class _SettingsDialog extends StatefulWidget {
  final MoneyBlock? existing;
  const _SettingsDialog({this.existing});

  @override
  State<_SettingsDialog> createState() => _SettingsDialogState();
}

class _SettingsDialogState extends State<_SettingsDialog> {
  late final _name = TextEditingController(text: widget.existing?.name ?? 'Cash');
  late final _currency = TextEditingController(text: widget.existing?.currency ?? 'USD');
  late final _start = TextEditingController(
      text: widget.existing == null ? '' : formatCents(widget.existing!.startCents).replaceAll(',', ''));
  String? _error;

  @override
  void dispose() {
    _name.dispose();
    _currency.dispose();
    _start.dispose();
    super.dispose();
  }

  void _save() {
    final text = _start.text.trim();
    final negative = text.startsWith('-');
    final cents = text.isEmpty ? 0 : parseAmount(negative ? text.substring(1) : text);
    if (cents == null) {
      setState(() => _error = 'Enter a number, for example 1000');
      return;
    }
    final name = _name.text.trim().isEmpty ? 'Money' : _name.text.trim();
    Navigator.pop(
      context,
      MoneyBlock(
        name: name,
        currency: _currency.text.trim(),
        startCents: negative ? -cents : cents,
        entries: widget.existing?.entries ?? const [],
      ),
    );
  }

  @override
  Widget build(BuildContext context) => AlertDialog(
        title: Text(widget.existing == null ? 'New money block' : 'Money block'),
        content: SingleChildScrollView(
          child: Column(mainAxisSize: MainAxisSize.min, children: [
            TextField(
              key: const ValueKey('money-name'),
              controller: _name,
              maxLength: 40,
              textCapitalization: TextCapitalization.sentences,
              decoration: const InputDecoration(labelText: 'Name'),
            ),
            TextField(
              key: const ValueKey('money-currency'),
              controller: _currency,
              maxLength: 8,
              textCapitalization: TextCapitalization.characters,
              decoration: const InputDecoration(labelText: 'Currency'),
            ),
            TextField(
              key: const ValueKey('money-start'),
              controller: _start,
              autofocus: widget.existing == null,
              keyboardType: const TextInputType.numberWithOptions(decimal: true, signed: true),
              decoration: InputDecoration(labelText: 'Starting amount', errorText: _error),
              onSubmitted: (_) => _save(),
            ),
          ]),
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(context), child: const Text('Cancel')),
          FilledButton(onPressed: _save, child: const Text('Save')),
        ],
      );
}
