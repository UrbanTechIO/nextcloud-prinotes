import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:workmanager/workmanager.dart';

import '../../core/constants/app_constants.dart';
import '../../data/local/database.dart';
import 'money_action_screen.dart';
import 'money_actions.dart';
import 'money_widget_bridge.dart';

/// The small see-through app the Money widget opens over the home screen (see MoneyOverlayActivity.kt): only
/// the voice window or the line form, no note list and no app lock. It can only add a line to a block the
/// widget shows, which is never one from a locked or hidden note.
class MoneyOverlayApp extends StatelessWidget {
  final MoneyAction? action;

  /// Sends the new line to the server soon, even though this window is about to close.
  final Future<void> Function() requestSync;

  const MoneyOverlayApp({super.key, required this.action, required this.requestSync});

  @override
  Widget build(BuildContext context) {
    final a = action;
    return ProviderScope(
      child: MaterialApp(
        debugShowCheckedModeBanner: false,
        color: Colors.transparent,
        theme: ThemeData(useMaterial3: true, colorScheme: ColorScheme.fromSeed(seedColor: const Color(0xFF3B82F6), brightness: Brightness.dark)),
        home: a == null
            ? const _CloseAtOnce()
            : MoneyActionScreen(
                kind: a.kind,
                noteId: a.noteId,
                blockId: a.blockId,
                overlay: true,
                onClose: (_) => SystemNavigator.pop(),
                sync: (AppDatabase db) async {
                  await MoneyWidgetBridge.publish(db); // the widget shows the new balance at once
                  try {
                    await requestSync();
                  } catch (_) {
                    // the regular background sync sends it later
                  }
                },
              ),
      ),
    );
  }
}

class _CloseAtOnce extends StatefulWidget {
  const _CloseAtOnce();

  @override
  State<_CloseAtOnce> createState() => _CloseAtOnceState();
}

class _CloseAtOnceState extends State<_CloseAtOnce> {
  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) => SystemNavigator.pop());
  }

  @override
  Widget build(BuildContext context) => const SizedBox.shrink();
}

/// A one-off background sync, run by Android as soon as there is a connection.
Future<void> scheduleSyncSoon() => Workmanager().registerOneOffTask(
      '${AppConstants.syncTaskName}.money',
      AppConstants.syncTaskName,
      constraints: Constraints(networkType: NetworkType.connected),
      existingWorkPolicy: ExistingWorkPolicy.replace,
    );
