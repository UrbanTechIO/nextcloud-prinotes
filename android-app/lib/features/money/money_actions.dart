import 'dart:convert';

import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/router/app_router.dart';
import '../../data/local/database.dart';
import '../auth/providers/auth_provider.dart';
import 'money_block.dart';

/// What a tap on the home-screen Money widget asks for (`money://speak?note=12&block=abc`).
class MoneyAction {
  /// 'open' (show the note), 'speak' or 'add'.
  final String kind;
  final int noteId;
  final String blockId;
  const MoneyAction(this.kind, this.noteId, this.blockId);

  static MoneyAction? fromUri(Uri? uri) {
    if (uri == null || uri.scheme != 'money') return null;
    final kind = uri.host;
    final note = int.tryParse(uri.queryParameters['note'] ?? '');
    final block = uri.queryParameters['block'] ?? '';
    if (!const {'open', 'speak', 'add'}.contains(kind) || note == null || note <= 0) return null;
    if (!RegExp(r'^[A-Za-z0-9_-]{1,40}$').hasMatch(block)) return null;
    return MoneyAction(kind, note, block);
  }

  /// The same request as the widget's window receives it: [kind, note id, block id]. 'speak' or 'add' only.
  static MoneyAction? fromArgs(List<String> args) {
    if (args.length != 3 || (args[0] != 'speak' && args[0] != 'add')) return null;
    final note = int.tryParse(args[1]);
    if (note == null || note <= 0 || !RegExp(r'^[A-Za-z0-9_-]{1,40}$').hasMatch(args[2])) return null;
    return MoneyAction(args[0], note, args[2]);
  }

  /// The page that carries it out.
  String get route => kind == 'open' ? '/note/$noteId' : '/money/$kind/$noteId/$blockId';
}

/// Goes to the widget's page; when the app is locked, after the PIN.
void openMoneyFromTap(ProviderContainer c, MoneyAction action) {
  if (!c.read(authStateProvider).isAuthenticated) {
    c.read(pendingRouteProvider).value = action.route;
  }
  c.read(appRouterProvider).go(action.route);
}

Map<String, dynamic>? _decode(String content) {
  try {
    final c = jsonDecode(content);
    return c is Map<String, dynamic> ? c : null;
  } catch (_) {
    return null;
  }
}

/// The ids of the money blocks that are in the note's text.
List<String> _blockIdsInText(Map<String, dynamic> content) => [
      for (final op in (content['delta'] is List ? content['delta'] as List : const []))
        if (op is Map && op['insert'] is Map && (op['insert'] as Map)['money'] is String)
          (op['insert'] as Map)['money'] as String,
    ];

/// The block [blockId] of a note, or null when it is not in the note.
MoneyBlock? blockInContent(String content, String blockId) {
  final c = _decode(content);
  if (c == null || !_blockIdsInText(c).contains(blockId)) return null;
  final raw = (c['money'] is Map) ? (c['money'] as Map)[blockId] : null;
  return raw is Map ? MoneyBlock.fromMap(raw) : null;
}

/// The note's content with [entry] added to a block. Null when the block is not in the note.
String? addEntryToContent(String content, String blockId, MoneyEntry entry) {
  final block = blockInContent(content, blockId);
  if (block == null) return null;
  final c = _decode(content)!;
  (c['money'] as Map)[blockId] = block.add(entry).toMap();
  return jsonEncode(c);
}

/// One block as the widget shows it.
class WidgetBlock {
  final int noteId;
  final String blockId;
  final String noteTitle;
  final MoneyBlock block;
  const WidgetBlock(this.noteId, this.blockId, this.noteTitle, this.block);

  Map<String, dynamic> toJson() => {
        'noteId': noteId,
        'blockId': blockId,
        'note': noteTitle,
        'name': block.name,
        'balance': '${formatCents(block.balanceCents)} ${block.currency}'.trim(),
        'negative': block.balanceCents < 0,
      };
}

/// A note the widget may show and change: not locked, hidden or in the trash.
bool widgetMayUse(Note n) => !n.isLocked && !n.isHidden && !n.isTrashed;

/// Every money block a widget could show.
List<WidgetBlock> moneyBlocksIn(List<Note> notes) {
  final out = <WidgetBlock>[];
  for (final n in notes.where(widgetMayUse)) {
    final c = _decode(n.content);
    if (c == null) continue;
    for (final id in _blockIdsInText(c)) {
      final block = blockInContent(n.content, id);
      if (block != null) out.add(WidgetBlock(n.id, id, n.title.isEmpty ? 'Untitled' : n.title, block));
    }
  }
  return out;
}
