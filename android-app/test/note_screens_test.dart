import 'dart:convert';
import 'package:crypto/crypto.dart';
import 'package:drift/drift.dart' hide isNull, isNotNull;
import 'package:drift/native.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:prinotes/core/constants/app_constants.dart';
import 'package:prinotes/data/local/database.dart';
import 'package:prinotes/data/remote/api_client.dart';
import 'package:prinotes/features/notes/presentation/note_editor_screen.dart';
import 'package:prinotes/features/notes/presentation/note_list_screen.dart';
import 'package:prinotes/features/notes/presentation/widgets/note_options_sheet.dart';
import 'package:prinotes/features/notes/providers/notes_provider.dart';
import 'package:prinotes/features/tour/tour.dart';

import 'tour_walk.dart';

/// Answers every call with an empty map: enough for the screens, which only sync in the background.
class _QuietApi extends Fake implements ApiClient {
  @override
  dynamic noSuchMethod(Invocation invocation) => Future<dynamic>.value(<String, dynamic>{});
}

final _secure = <String, String>{};
final _platformCalls = <String>[];

void _mockPlatform() {
  final messenger = TestDefaultBinaryMessenger;
  TestWidgetsFlutterBinding.ensureInitialized();
  TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger.setMockMethodCallHandler(
    const MethodChannel('plugins.it_nomads.com/flutter_secure_storage'),
    (call) async {
      final key = (call.arguments as Map?)?['key'] as String?;
      switch (call.method) {
        case 'read':
          return _secure[key];
        case 'write':
          _secure[key!] = (call.arguments as Map)['value'] as String;
          return null;
        case 'delete':
          _secure.remove(key);
          return null;
        case 'containsKey':
          return _secure.containsKey(key);
        default:
          return null;
      }
    },
  );
  TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger.setMockMethodCallHandler(SystemChannels.platform, (call) async {
    _platformCalls.add(call.method);
    return null;
  });
  // ignore: unused_local_variable
  final _ = messenger;
}

Future<int> _addNote(AppDatabase db, String title, {bool hidden = false}) async {
  final id = await db.into(db.notes).insert(NotesCompanion.insert(
        title: Value(title),
        content: const Value('{}'),
        createdAt: 1,
        updatedAt: 1,
      ));
  if (hidden) await db.setNoteHidden(id, hidden: true);
  return id;
}

void main() {
  late AppDatabase db;

  setUp(() {
    _secure.clear();
    _platformCalls.clear();
    _mockPlatform();
    db = AppDatabase.forTesting(NativeDatabase.memory());
  });
  tearDown(() => db.close());

  List<Override> overrides() => [
        databaseProvider.overrideWithValue(db),
        apiClientProvider.overrideWithValue(_QuietApi()),
      ];

  Future<void> finish(WidgetTester tester) async {
    await tester.pumpWidget(const SizedBox());
    await tester.pump(const Duration(seconds: 1));
  }

  group('note options: Move to trash', () {
    testWidgets('confirming trashes the note and reports it (the dialog used to never appear)', (tester) async {
      final id = await _addNote(db, 'To delete');
      final note = (await db.getNoteById(id))!;
      var trashed = 0;
      await tester.pumpWidget(ProviderScope(
        overrides: overrides(),
        child: MaterialApp(
          home: Builder(
            builder: (ctx) => Scaffold(
              body: TextButton(
                onPressed: () => showModalBottomSheet(
                  context: ctx,
                  builder: (_) => NoteOptionsSheet(note: note, onChanged: (_) {}, onTrashed: () => trashed++),
                ),
                child: const Text('open'),
              ),
            ),
          ),
        ),
      ));
      await tester.tap(find.text('open'));
      await tester.pumpAndSettle();
      await tester.ensureVisible(find.text('Move to trash'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Move to trash'));
      await tester.pumpAndSettle();
      expect(find.text('Move to trash?'), findsOneWidget, reason: 'confirmation dialog must show');
      await tester.tap(find.widgetWithText(ElevatedButton, 'Move to trash'));
      await tester.pumpAndSettle();
      expect((await db.getNoteById(id))!.isTrashed, isTrue);
      expect(trashed, 1);
      await finish(tester);
    });
  });

  group('editor: system back button', () {
    testWidgets('saves the edit before leaving', (tester) async {
      final id = await _addNote(db, 'Old title');
      final router = GoRouter(routes: [
        GoRoute(path: '/', builder: (_, __) => const Scaffold(body: Text('home'))),
        GoRoute(path: '/e', builder: (_, __) => NoteEditorScreen(noteId: id)),
      ]);
      await tester.pumpWidget(ProviderScope(overrides: overrides(), child: MaterialApp.router(routerConfig: router)));
      router.push('/e');
      await tester.pumpAndSettle();
      await tester.enterText(find.widgetWithText(TextField, 'Old title'), 'New title');
      await tester.pump();
      await tester.binding.handlePopRoute(); // the phone's back button / gesture
      await tester.pumpAndSettle();
      expect(find.text('home'), findsOneWidget);
      expect((await db.getNoteById(id))!.title, 'New title');
      await finish(tester);
    });
  });

  group('guided tour', () {
    Future<List<String>> walk(WidgetTester tester) => walkTour(tester);

    testWidgets('the Notes page explains every control the first time', (tester) async {
      await _addNote(db, 'Alpha');
      await tester.pumpWidget(ProviderScope(
        overrides: [...overrides(), tourSeenInitialProvider.overrideWithValue(<String>{})],
        child: const MaterialApp(home: NoteListScreen()),
      ));
      final titles = await walk(tester);
      expect(titles, ['New note', 'Your notes', 'Side menu', 'Search', 'Grid or list', 'Sync', 'More']);
      await finish(tester);
    });

    testWidgets('the editor explains every control the first time', (tester) async {
      tester.view.physicalSize = const Size(1080, 2340);
      tester.view.devicePixelRatio = 2.4; // a phone, upright (the editor's top bar needs ~412 dp)
      addTearDown(tester.view.reset);
      final id = await _addNote(db, 'Alpha');
      final router = GoRouter(initialLocation: '/e', routes: [
        GoRoute(path: '/', builder: (_, __) => const Text('home')),
        GoRoute(path: '/e', builder: (_, __) => NoteEditorScreen(noteId: id)),
      ]);
      await tester.pumpWidget(ProviderScope(
        overrides: [...overrides(), tourSeenInitialProvider.overrideWithValue(<String>{})],
        child: MaterialApp.router(routerConfig: router),
      ));
      await tester.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 200)));
      final titles = await walk(tester);
      expect(titles, ['Title', 'Write or draw', 'Formatting', 'Add to the note', 'Tags', 'Saving', 'Note options']);

      await tester.tap(find.byTooltip('Attach'));
      final attach = await walk(tester);
      expect(attach, ['Picture', 'Camera', 'Voice note', 'Scan text', 'Money block']);
      await finish(tester);
    });

    testWidgets('drawing explains its tools the first time', (tester) async {
      tester.view.physicalSize = const Size(1080, 2340);
      tester.view.devicePixelRatio = 2.4;
      addTearDown(tester.view.reset);
      final id = await _addNote(db, 'Alpha');
      final router = GoRouter(initialLocation: '/e', routes: [
        GoRoute(path: '/', builder: (_, __) => const Text('home')),
        GoRoute(path: '/e', builder: (_, __) => NoteEditorScreen(noteId: id)),
      ]);
      await tester.pumpWidget(ProviderScope(
        overrides: [...overrides(), tourSeenInitialProvider.overrideWithValue(<String>{'editor'})],
        child: MaterialApp.router(routerConfig: router),
      ));
      await tester.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 200)));
      await tester.pump();
      await tester.tap(find.text('Draw'));
      expect(await walk(tester), ['Pen', 'Eraser', 'Colour', 'Undo', 'Clear']);
      await finish(tester);
    });
  });

  group('note list', () {
    Future<void> pumpList(WidgetTester tester) async {
      await tester.pumpWidget(ProviderScope(overrides: overrides(), child: const MaterialApp(home: NoteListScreen())));
      await tester.pump(const Duration(milliseconds: 300));
    }

    testWidgets('first selected note vibrates once; more selections do not', (tester) async {
      await _addNote(db, 'Alpha');
      await _addNote(db, 'Beta');
      await pumpList(tester);
      await tester.longPress(find.text('Alpha'));
      await tester.pump();
      expect(_platformCalls.where((c) => c.startsWith('HapticFeedback')).length, 1);
      await tester.tap(find.text('Beta'));
      await tester.pump();
      expect(_platformCalls.where((c) => c.startsWith('HapticFeedback')).length, 1, reason: 'only the first selection');
      await finish(tester);
    });

    testWidgets('back button with notes selected clears the selection instead of closing the app', (tester) async {
      await _addNote(db, 'Alpha');
      await pumpList(tester);
      await tester.longPress(find.text('Alpha'));
      await tester.pump();
      expect(find.text('1 selected'), findsOneWidget);
      _platformCalls.clear();
      await tester.binding.handlePopRoute();
      await tester.pump();
      expect(find.text('1 selected'), findsNothing);
      expect(_platformCalls, isNot(contains('SystemNavigator.pop')));
      await finish(tester);
    });

    testWidgets('typing ::vault in the search bar opens the vault setup', (tester) async {
      await _addNote(db, 'Visible note');
      await pumpList(tester);
      await tester.tap(find.byIcon(Icons.search));
      await tester.pumpAndSettle();
      await tester.enterText(find.byType(TextField), '::vault');
      await tester.pumpAndSettle();
      expect(find.text('Set Vault Password'), findsOneWidget);
      await finish(tester);
    });

    testWidgets('typing the vault password in the search bar reveals hidden notes', (tester) async {
      _secure[AppConstants.vaultPasswordKey] = sha256.convert(utf8.encode('secret:prinotes-vault')).toString();
      await _addNote(db, 'Visible note');
      await _addNote(db, 'Secret note', hidden: true);
      await pumpList(tester);
      expect(find.text('Secret note'), findsNothing);
      await tester.tap(find.byIcon(Icons.search));
      await tester.pumpAndSettle();
      await tester.enterText(find.byType(TextField), 'secret');
      await tester.pumpAndSettle();
      expect(find.text('Secret note'), findsOneWidget);
      await finish(tester);
    });
  });
}
