
import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../data/local/database.dart';
import '../notes/providers/notes_provider.dart';
import '../todo/providers/todo_provider.dart';
import 'money_actions.dart';
import 'money_block.dart';
import 'money_dialogs.dart';
import 'speak_sheet.dart';

/// Opened by the home-screen widget's mic or + button: asks for the line (by voice or typing), saves it in
/// the note, and goes back to the home screen.
class MoneyActionScreen extends ConsumerStatefulWidget {
  final String kind; // 'speak' or 'add'
  final int noteId;
  final String blockId;

  /// Replaced in tests.
  final Future<MoneyEntry?> Function(BuildContext context, MoneyBlock block)? speak;
  final void Function(BuildContext context)? onClose;

  /// Waited for before closing: the widget's own window is gone as soon as it closes.
  final FutureOr<void> Function(AppDatabase db)? sync;

  /// Shown see-through over the home screen (the widget's own window).
  final bool overlay;

  const MoneyActionScreen({super.key, required this.kind, required this.noteId, required this.blockId, this.speak, this.onClose, this.sync, this.overlay = false});

  @override
  ConsumerState<MoneyActionScreen> createState() => _MoneyActionScreenState();
}

class _MoneyActionScreenState extends ConsumerState<MoneyActionScreen> {
  String? _problem;
  MoneyBlock? _block;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) => _run());
  }

  void _close() {
    if (widget.onClose != null) return widget.onClose!(context);
    context.go('/');
    SystemNavigator.pop(); // back to the home screen
  }

  Future<void> _run() async {
    final db = ref.read(databaseProvider);
    // A moment for a note editor that was just closed to finish saving.
    await Future<void>.delayed(const Duration(milliseconds: 100));
    final note = await db.getNoteById(widget.noteId);
    final block = note == null || !widgetMayUse(note) ? null : blockInContent(note.content, widget.blockId);
    if (!mounted) return;
    if (block == null) {
      setState(() => _problem = 'This money block is not available any more. Set the widget again.');
      return;
    }
    setState(() => _block = block);

    final MoneyEntry? entry = widget.kind == 'speak'
        ? await (widget.speak ?? showSpeakSheet)(context, block)
        : (await showMoneyEntry(context, isOut: true))?.entry;
    if (!mounted) return;
    if (entry != null) {
      // Read again: the note may have changed while the window was open.
      final fresh = await db.getNoteById(widget.noteId);
      final content = fresh == null || !widgetMayUse(fresh) ? null : addEntryToContent(fresh.content, widget.blockId, entry);
      if (!mounted) return;
      if (content == null) {
        setState(() => _problem = 'This money block is not available any more. Nothing was saved.');
        return;
      }
      await ref.read(notesRepoProvider).updateNote(fresh!, content: content);
      final sync = widget.sync;
      if (sync == null) {
        TodoEffects.syncSoon(db);
      } else {
        await sync(db);
      }
      if (!mounted) return;
    }
    _close();
  }

  @override
  Widget build(BuildContext context) => PopScope(
        canPop: false,
        onPopInvokedWithResult: (didPop, _) {
          if (!didPop) _close();
        },
        child: Scaffold(
          backgroundColor: widget.overlay ? Colors.transparent : null,
          body: widget.overlay && _problem == null ? const SizedBox.expand() : Center(
            child: Container(
              margin: const EdgeInsets.all(16),
              padding: const EdgeInsets.all(24),
              decoration: widget.overlay
                  ? BoxDecoration(color: Theme.of(context).colorScheme.surface, borderRadius: BorderRadius.circular(20))
                  : null,
              child: _problem != null
                  ? Column(mainAxisSize: MainAxisSize.min, children: [
                      Text(_problem!, textAlign: TextAlign.center),
                      const SizedBox(height: 16),
                      FilledButton(onPressed: _close, child: const Text('Close')),
                    ])
                  : Text(_block?.name ?? '', style: const TextStyle(fontSize: 20)),
            ),
          ),
        ),
      );
}
