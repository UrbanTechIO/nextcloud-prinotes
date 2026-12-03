import 'dart:async';
import 'dart:convert';

import 'package:drift/drift.dart';
import 'package:home_widget/home_widget.dart';

import '../../data/local/database.dart';
import 'money_actions.dart';

const _widgetClass = 'com.prinotes.app.money.MoneyWidget';

/// Flutter writes the list of money blocks and their balances; the home-screen widget only reads it.
class MoneyWidgetBridge {
  static String? _last;
  static StreamSubscription<List<Note>>? _watch;

  static SimpleSelectStatement<$NotesTable, Note> _moneyNotes(AppDatabase db) =>
      db.select(db.notes)..where((n) => n.content.like('%"money"%'));

  static Future<void> _write(List<Note> notes) async {
    final json = jsonEncode([for (final b in moneyBlocksIn(notes)) b.toJson()]);
    if (json == _last) return;
    try {
      await HomeWidget.saveWidgetData<String>('money_blocks', json);
      await HomeWidget.updateWidget(qualifiedAndroidName: _widgetClass);
      _last = json;
    } catch (_) {
      // no widget support (tests)
    }
  }

  /// Writes the widget's data once (used after a background sync).
  static Future<void> publish(AppDatabase db) async => _write(await _moneyNotes(db).get());

  /// Keeps the widget in step with the notes while the app runs.
  static void watch(AppDatabase db) {
    _watch?.cancel();
    _watch = _moneyNotes(db).watch().listen(_write);
  }
}
