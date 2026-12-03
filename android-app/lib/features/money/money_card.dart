import '../tour/tour.dart';
import 'package:flutter/material.dart';

import 'money_block.dart';
import 'money_dialogs.dart';
import 'speak_sheet.dart';

/// A Money block inside a note: its name, the latest lines, the balance, and buttons to take or add money.
class MoneyCard extends StatefulWidget {
  final MoneyBlock block;
  final ValueChanged<MoneyBlock> onChanged;
  final VoidCallback onDelete;
  /// The voice window (replaced in tests). Returns the confirmed line, or null.
  final Future<MoneyEntry?> Function(BuildContext context, MoneyBlock block)? speak;
  const MoneyCard({super.key, required this.block, required this.onChanged, required this.onDelete, this.speak});

  /// How many lines show before "Show all".
  static const shortList = 5;

  @override
  State<MoneyCard> createState() => _MoneyCardState();
}

class _MoneyCardState extends State<MoneyCard> {
  bool _all = false;

  MoneyBlock get _b => widget.block;

  Future<void> _newLine({required bool isOut}) async {
    final r = await showMoneyEntry(context, isOut: isOut);
    if (r?.entry != null) widget.onChanged(_b.add(r!.entry!));
  }

  Future<void> _speak() async {
    final line = await (widget.speak ?? showSpeakSheet)(context, _b);
    // The block may have changed while the window was open: add to what it is now.
    if (line != null && mounted) widget.onChanged(_b.add(line));
  }

  Future<void> _editLine(MoneyEntry e) async {
    final r = await showMoneyEntry(context, existing: e, isOut: e.isOut);
    if (r == null) return;
    widget.onChanged(r.delete ? _b.remove(e.id) : _b.update(r.entry!));
  }

  Future<void> _settings() async {
    final b = await showMoneySettings(context, existing: _b);
    if (b != null) widget.onChanged(b);
  }

  Future<void> _remove() async {
    final yes = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text('Remove "${_b.name}"?', maxLines: 2, overflow: TextOverflow.ellipsis),
        content: const Text('The block and all its lines leave this note. Undo can bring it back while the note is open.'),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('Cancel')),
          FilledButton(onPressed: () => Navigator.pop(ctx, true), child: const Text('Remove')),
        ],
      ),
    );
    if (yes == true) widget.onDelete();
  }

  // ── Guided tour ─────────────────────────────────────────────────────────────
  final _tName = GlobalKey(), _tBalance = GlobalKey(), _tSpeak = GlobalKey(), _tType = GlobalKey();

  List<TourStep> _moneyTour() => [
        TourStep(_tName, 'Money block', 'Tap the name to rename it, or change the currency and the starting amount.'),
        TourStep(_tSpeak, 'Speak',
            'Say a line, like "I took 20 dollars for fuel". The phone\'s own AI writes it and you check it before it is saved. English, works offline.'),
        TourStep(_tType, 'Take or add', 'Type a line yourself. Tap a line in the list to change or delete it.'),
        TourStep(_tBalance, 'Balance',
            'Always worked out by the app. Tip: the Money widget on your home screen adds lines without opening PriNotes.'),
      ];

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final faint = scheme.onSurface.withOpacity(0.65);
    final entries = _b.entries;
    final shown = _all || entries.length <= MoneyCard.shortList ? entries : entries.sublist(entries.length - MoneyCard.shortList);
    final balance = _b.balanceCents;

    return Container(
      margin: const EdgeInsets.symmetric(vertical: 6),
      padding: const EdgeInsets.fromLTRB(12, 4, 12, 8),
      decoration: BoxDecoration(
        color: scheme.onSurface.withOpacity(0.07),
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: scheme.onSurface.withOpacity(0.16)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        mainAxisSize: MainAxisSize.min,
        children: [
          Row(children: [
            Icon(Icons.account_balance_wallet_outlined, size: 20, color: faint),
            const SizedBox(width: 8),
            Expanded(
              child: InkWell(
                key: _tName,
                onTap: _settings,
                child: Padding(
                  padding: const EdgeInsets.symmetric(vertical: 8),
                  child: Text(_b.name, maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w600)),
                ),
              ),
            ),
            IconButton(
              key: const ValueKey('money-delete'),
              tooltip: 'Remove block',
              visualDensity: VisualDensity.compact,
              icon: Icon(Icons.delete_outline_rounded, size: 20, color: faint),
              onPressed: _remove,
            ),
          ]),
          _row('Start', formatCents(_b.startCents), faint),
          if (entries.length > MoneyCard.shortList)
            Align(
              alignment: Alignment.centerLeft,
              child: TextButton(
                style: TextButton.styleFrom(visualDensity: VisualDensity.compact, padding: EdgeInsets.zero),
                onPressed: () => setState(() => _all = !_all),
                child: Text(_all ? 'Show fewer' : 'Show all ${entries.length} lines'),
              ),
            ),
          for (final e in shown)
            InkWell(
              onTap: () => _editLine(e),
              child: Padding(
                padding: const EdgeInsets.symmetric(vertical: 6),
                child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  SizedBox(width: 46, child: Text(_shortDate(e.date), style: TextStyle(fontSize: 12, color: faint))),
                  Expanded(
                    child: Text(e.description.isEmpty ? (e.isOut ? 'Taken' : 'Added') : e.description,
                        maxLines: 2, overflow: TextOverflow.ellipsis, style: const TextStyle(fontSize: 14)),
                  ),
                  const SizedBox(width: 8),
                  ConstrainedBox(
                    constraints: const BoxConstraints(maxWidth: 140),
                    child: FittedBox(
                      fit: BoxFit.scaleDown,
                      child: Text('${e.isOut ? '−' : '+'}${formatCents(e.cents)}',
                          style: TextStyle(fontSize: 14, color: e.isOut ? Colors.redAccent : Colors.greenAccent.shade400)),
                    ),
                  ),
                ]),
              ),
            ),
          Divider(height: 12, color: scheme.onSurface.withOpacity(0.18)),
          Row(key: _tBalance, children: [
            const Text('Balance', style: TextStyle(fontWeight: FontWeight.w600)),
            const SizedBox(width: 8),
            Expanded(
              child: Align(
                alignment: Alignment.centerRight,
                child: FittedBox(
                  fit: BoxFit.scaleDown,
                  child: Text('${formatCents(balance)}${_b.currency.isEmpty ? '' : ' ${_b.currency}'}',
                      style: TextStyle(fontSize: 18, fontWeight: FontWeight.w700, color: balance < 0 ? Colors.redAccent : null)),
                ),
              ),
            ),
          ]),
          const SizedBox(height: 6),
          TourOnFirstVisit(id: 'money', steps: _moneyTour, child: const SizedBox.shrink()),
          KeyedSubtree(key: _tSpeak, child: FilledButton.tonalIcon(
            key: const ValueKey('money-speak'),
            onPressed: _speak,
            icon: const Icon(Icons.mic_rounded, size: 18),
            label: const Text('Speak'),
          )),
          Row(key: _tType, children: [
            Expanded(
              child: OutlinedButton.icon(
                key: const ValueKey('money-take'),
                onPressed: () => _newLine(isOut: true),
                icon: const Icon(Icons.remove_rounded, size: 18),
                label: const Text('Take'),
              ),
            ),
            const SizedBox(width: 8),
            Expanded(
              child: OutlinedButton.icon(
                key: const ValueKey('money-add'),
                onPressed: () => _newLine(isOut: false),
                icon: const Icon(Icons.add_rounded, size: 18),
                label: const Text('Add'),
              ),
            ),
          ]),
        ],
      ),
    );
  }

  Widget _row(String label, String value, Color color) => Padding(
        padding: const EdgeInsets.symmetric(vertical: 2),
        child: Row(children: [
          Text(label, style: TextStyle(fontSize: 13, color: color)),
          const SizedBox(width: 8),
          Expanded(
            child: Align(
              alignment: Alignment.centerRight,
              child: FittedBox(fit: BoxFit.scaleDown, child: Text(value, style: TextStyle(fontSize: 13, color: color))),
            ),
          ),
        ]),
      );

  /// "2026-11-28" shown as "28 Nov".
  static String _shortDate(String date) {
    final d = DateTime.tryParse(date);
    if (d == null) return '';
    const months = ['Jan', 'Feb', 'Mar', 'Apr', 'May', 'Jun', 'Jul', 'Aug', 'Sep', 'Oct', 'Nov', 'Dec'];
    return '${d.day} ${months[d.month - 1]}';
  }
}
