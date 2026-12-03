import '../../tour/tour.dart';
import 'dart:async';
import 'dart:convert';
import 'package:drift/drift.dart' show Value;
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:image_picker/image_picker.dart';
import '../../../data/local/database.dart';
import '../providers/notes_provider.dart';
import 'auto_save_scheduler.dart';
import 'widgets/note_page_editor.dart';
import 'widgets/note_lock_screen.dart';
import 'widgets/note_options_sheet.dart';
import '../../scan/scan_panel.dart';
import '../../money/money_block.dart';
import '../../money/money_dialogs.dart';
import '../../voice/server_voice_api.dart';
import '../../voice/voice_content.dart';
import '../../voice/voice_recorder.dart';
import '../../voice/voice_store.dart';
import 'package:uuid/uuid.dart';
import '../../../data/remote/api_client.dart';
import '../data/image_size.dart';

class NoteEditorScreen extends ConsumerStatefulWidget {
  final int? noteId;
  final int? initialNotebookId;

  const NoteEditorScreen({super.key, this.noteId, this.initialNotebookId});

  @override
  ConsumerState<NoteEditorScreen> createState() => _NoteEditorScreenState();
}

class _NoteEditorScreenState extends ConsumerState<NoteEditorScreen> with WidgetsBindingObserver {
  Note? _note;
  final _titleCtrl = TextEditingController();
  Map<String, dynamic> _content = {};
  var _editorKey = GlobalKey<NotePageEditorState>(); // a new one when the note is reloaded
  bool _scanning = false;
  /// Saves at most once per minute while editing, and right away when leaving the editor or the app.
  static const _saveInterval = Duration(seconds: 60);
  late final AutoSaveScheduler _saver = AutoSaveScheduler(interval: _saveInterval, save: _persist, snapshot: _snapshot);
  String _saveStatus = 'saved';
  bool _loading = true;
  bool _unlocked = false;
  List<Tag> _tags = [];

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _load();
  }

  /// Everything a save would write. If this equals what was last saved, nothing has really changed
  /// (e.g. text typed and then undone), so the note is not rewritten and its modified time stays put.
  String _snapshot() => jsonEncode({
        't': _titleCtrl.text,
        'c': _editorKey.currentState?.currentContent() ?? _content,
        'g': (_tags.map((t) => t.id).toList()..sort()),
      });

  /// Leaving the app (home, app switch, screen off) saves right away, because the system may kill it.
  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state != AppLifecycleState.resumed) {
      _saver.flush();
    } else {
      _reloadIfChangedElsewhere();
    }
  }

  /// The Money widget's window writes to the note while this screen is in the background: show what it saved,
  /// so that the next save here does not undo it. Unsaved edits made here are never thrown away.
  Future<void> _reloadIfChangedElsewhere() async {
    final old = _note;
    if (old == null || _loading || _saver.dirty) return;
    final db = ref.read(databaseProvider);
    final fresh = await db.getNoteById(old.id);
    if (!mounted || fresh == null || _saver.dirty) return;
    if (fresh.updatedAt == old.updatedAt && fresh.content == old.content) return;
    final content = migrateNoteContent(fresh.content);
    if (jsonEncode(content) == jsonEncode(_editorKey.currentState?.currentContent() ?? _content)) {
      _note = fresh;
      return;
    }
    setState(() {
      _note = fresh;
      _titleCtrl.text = fresh.title;
      _content = content;
      _editorKey = GlobalKey<NotePageEditorState>();
    });
    _setBaselineWhenReady();
  }

  Future<void> _load() async {
    if (widget.noteId == null) {
      // New note
      final repo = ref.read(notesRepoProvider);
      _note = await repo.createNote(notebookId: widget.initialNotebookId);
      _content = migrateNoteContent('');
      setState(() => _loading = false);
      _setBaselineWhenReady();
      return;
    }

    final db = ref.read(databaseProvider);
    _note = await db.getNoteById(widget.noteId!);
    if (_note == null) {
      if (mounted) context.pop();
      return;
    }

    _titleCtrl.text = _note!.title;
    _tags = await db.getTagsForNote(_note!.id);
    _content = migrateNoteContent(_note!.content);

    setState(() {
      _loading = false;
      _unlocked = !(_note?.isLocked ?? false);
    });
    _setBaselineWhenReady();
  }

  /// Once the editor has been built, remember its content as the saved version.
  void _setBaselineWhenReady() {
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) _saver.setBaseline();
    });
  }

  @override
  Widget build(BuildContext context) {
    if (_loading) {
      return const Scaffold(body: Center(child: CircularProgressIndicator()));
    }

    // Show lock screen if note is locked and not yet unlocked
    if (_note?.isLocked == true && !_unlocked) {
      return NoteLockScreen(
        note: _note!,
        onUnlocked: () => setState(() => _unlocked = true),
      );
    }

    final noteColor = _parseColor(_note?.color);

    // The phone's back button / gesture must save the note too, exactly like the arrow in the app bar.
    return PopScope(
      canPop: false,
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop) _leave();
      },
      child: Scaffold(
      // While scanning the keyboard must stay away: it would squeeze the note and cover the camera.
      resizeToAvoidBottomInset: !_scanning,
      backgroundColor: noteColor?.withOpacity(0.08) ?? Theme.of(context).scaffoldBackgroundColor,
      appBar: AppBar(
        backgroundColor: noteColor?.withOpacity(0.12) ?? Theme.of(context).appBarTheme.backgroundColor,
        leading: IconButton(
          icon: const Icon(Icons.arrow_back),
          onPressed: _leave,
        ),
        title: _SaveStatusIndicator(status: _saveStatus),
        actions: [
          IconButton(
            key: _tSave,
            icon: Icon(
              _saveStatus == 'saved' ? Icons.cloud_done_outlined : Icons.save_outlined,
              color: _saveStatus == 'saved' ? null : Theme.of(context).colorScheme.primary,
            ),
            tooltip: 'Save now',
            onPressed: _saver.flush,
          ),
          IconButton(
            key: _tAttach,
            icon: const Icon(Icons.add_circle_outline),
            tooltip: 'Attach',
            onPressed: _showAttachSheet,
          ),
          TextButton(
            key: _tTag,
            onPressed: _addTag,
            child: const Text('+ Tag'),
          ),
          IconButton(
            key: _tOptions,
            icon: const Icon(Icons.more_vert),
            onPressed: () => _showOptions(context),
          ),
        ],
      ),
      body: Stack(
        children: [
          TourOnFirstVisit(id: 'editor', enabled: !_scanning, steps: _editorTour, child: const SizedBox.shrink()),
          Column(
            children: [
              // ── Title ──────────────────────────────────────────────────────
              Padding(
                padding: const EdgeInsets.fromLTRB(20, 16, 20, 8),
                child: ExcludeFocus(
                  excluding: _scanning,
                  child: TextField(
                  key: _tTitle,
                  controller: _titleCtrl,
                  textDirection: TextDirection.ltr,
                  style: const TextStyle(fontSize: 22, fontWeight: FontWeight.w700),
                  decoration: const InputDecoration(
                    hintText: 'Title',
                    border: InputBorder.none,
                    enabledBorder: InputBorder.none,
                    focusedBorder: InputBorder.none,
                    fillColor: Colors.transparent,
                    filled: false,
                    contentPadding: EdgeInsets.zero,
                  ),
                  onChanged: (_) => _markChanged(),
                ),
                ),
              ),

              // ── Samsung Notes–style page editor ────────────────────────────
              Expanded(
                child: ExcludeFocus(
                  excluding: _scanning,
                  child: NotePageEditor(
                    key: _editorKey,
                    content: _content,
                    onVoiceDownload: _downloadVoice,
                    onChanged: (content) {
                      _content = content;
                      _markChanged();
                    },
                  ),
                ),
              ),

              // ── Scan: the camera takes the bottom half ─────────────────────
              if (_scanning)
                SizedBox(
                  height: MediaQuery.sizeOf(context).height * 0.45,
                  child: ScanPanel(
                    onText: (t) => _editorKey.currentState?.insertText(t),
                    onClose: () => setState(() => _scanning = false),
                  ),
                ),
            ],
          ),

          // ── Tag pills — top-right overlay ──────────────────────────────────
          if (_tags.isNotEmpty)
            Positioned(
              top: 8,
              right: 8,
              child: _buildTagColumn(),
            ),
        ],
      ),
      ),
    );
  }

  // ── Tag column ─────────────────────────────────────────────────────────────

  Widget _buildTagColumn() {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.end,
      mainAxisSize: MainAxisSize.min,
      children: _tags.map((tag) {
        Color? c;
        if (tag.color != null) {
          try {
            c = Color(int.parse(tag.color!.replaceAll('#', 'FF'), radix: 16));
          } catch (_) {}
        }
        return Container(
          margin: const EdgeInsets.only(bottom: 4),
          padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
          decoration: BoxDecoration(
            color: (c ?? Colors.blue).withOpacity(0.12),
            borderRadius: BorderRadius.circular(999),
            border: Border.all(color: (c ?? Colors.blue).withOpacity(0.3)),
          ),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Text(tag.name,
                  style: TextStyle(
                      fontSize: 11,
                      color: c ?? Colors.blue,
                      fontWeight: FontWeight.w500)),
              const SizedBox(width: 4),
              GestureDetector(
                onTap: () => _removeTag(tag),
                child: Icon(Icons.close, size: 11, color: c ?? Colors.blue),
              ),
            ],
          ),
        );
      }).toList(),
    );
  }

  // ── Attachment sheet ────────────────────────────────────────────────────────

  // ── Guided tour ─────────────────────────────────────────────────────────────
  final _tTitle = GlobalKey(), _tSave = GlobalKey(), _tAttach = GlobalKey(), _tTag = GlobalKey(), _tOptions = GlobalKey();
  final _aImage = GlobalKey(), _aCamera = GlobalKey(), _aVoice = GlobalKey(), _aScan = GlobalKey(), _aMoney = GlobalKey();

  List<TourStep> _editorTour() => [
        TourStep(_tTitle, 'Title', 'Give the note a name. The first lines of the text show on its card.'),
        TourStep(NotePageEditorState.tourMode, 'Write or draw',
            'Switch between typing and drawing on the page with your finger or a pen.'),
        TourStep(NotePageEditorState.tourFormat, 'Formatting',
            'Undo and redo, bold, italic, underline, text size and colour, lists and checklists.'),
        TourStep(_tAttach, 'Add to the note', 'Pictures, the camera, voice notes, text from the camera and Money blocks.'),
        TourStep(_tTag, 'Tags', 'Add tags to find related notes from the side menu.'),
        TourStep(_tSave, 'Saving',
            'Notes save by themselves and sync with your Nextcloud. The cloud tick means saved; tap it to save right now.'),
        TourStep(_tOptions, 'Note options', 'Colour, move to a notebook, lock with a PIN, share, or move to the trash.'),
      ];

  List<TourStep> _attachTour() => [
        TourStep(_aImage, 'Picture', 'Add a picture from your gallery. Drag its corners to resize it.'),
        TourStep(_aCamera, 'Camera', 'Take a photo straight into the note.'),
        TourStep(_aVoice, 'Voice note',
            'Record a voice note with live sound waves. In the note, play it, rename it, or hold it to drag it between lines.'),
        TourStep(_aScan, 'Scan text',
            'Point the camera at printed text. Live adds each line as it reads it; Snap takes one photo so you can check the text first.'),
        TourStep(_aMoney, 'Money block',
            'A small cash book in the note: a starting amount, money taken out or added, and the balance. Type the lines or say them.'),
      ];

  void _showAttachSheet() {
    showModalBottomSheet(
      context: context,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
      ),
      builder: (ctx) => SafeArea(
        child: Padding(
          padding: const EdgeInsets.symmetric(vertical: 16),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Container(width: 36, height: 4,
                  decoration: BoxDecoration(color: Colors.grey.shade300, borderRadius: BorderRadius.circular(2))),
              const SizedBox(height: 16),
              TourOnFirstVisit(id: 'attach', steps: _attachTour, child: const SizedBox.shrink()),
              _attachRow([
                _AttachOption(key: _aImage, Icons.photo_library_outlined, 'Image',       () { Navigator.pop(ctx); _pickImage(ImageSource.gallery); }),
                _AttachOption(key: _aCamera, Icons.camera_alt_outlined,    'Camera',      () { Navigator.pop(ctx); _pickImage(ImageSource.camera);  }),
                _AttachOption(key: _aVoice, Icons.mic_outlined,           'Voice',       () { Navigator.pop(ctx); _addVoice(); }),
              ]),
              const SizedBox(height: 8),
              _attachRow([
                _AttachOption(Icons.picture_as_pdf_outlined,'PDF',         () { Navigator.pop(ctx); _comingSoon('PDF viewer');        }),
                _AttachOption(key: _aScan, Icons.document_scanner_outlined,'Scan',      () { Navigator.pop(ctx); _startScan(); }),
                _AttachOption(Icons.table_chart_outlined,   'Table',       () { Navigator.pop(ctx); _comingSoon('Table');             }),
              ]),
              const SizedBox(height: 8),
              _attachRow([
                _AttachOption(key: _aMoney, Icons.account_balance_wallet_outlined, 'Money', () { Navigator.pop(ctx); _addMoneyBlock(); }),
              ]),
            ],
          ),
        ),
      ),
    );
  }

  Widget _attachRow(List<_AttachOption> opts) => Row(
    mainAxisAlignment: MainAxisAlignment.spaceEvenly,
    children: opts.map((o) => InkWell(
      key: o.key,
      onTap: o.onTap,
      borderRadius: BorderRadius.circular(12),
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Container(
              width: 56, height: 56,
              decoration: BoxDecoration(
                color: Theme.of(context).colorScheme.primaryContainer,
                borderRadius: BorderRadius.circular(16),
              ),
              child: Icon(o.icon, size: 26, color: Theme.of(context).colorScheme.primary),
            ),
            const SizedBox(height: 6),
            Text(o.label, style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w500)),
          ],
        ),
      ),
    )).toList(),
  );

  Future<void> _pickImage(ImageSource source) async {
    final picker = ImagePicker();
    // A phone photo is 12 megapixels; a note needs far less. Shrinking it here keeps the note small and quick.
    final file = await picker.pickImage(source: source, imageQuality: 80, maxWidth: 1600, maxHeight: 1600);
    if (file == null || !mounted) return;
    final bytes = await file.readAsBytes();
    final dataUrl = 'data:${file.mimeType ?? 'image/jpeg'};base64,${base64Encode(bytes)}';
    _editorKey.currentState?.addImage(dataUrl, aspect: await imageAspect(bytes));
    _markChanged();
  }

  /// Asks for the name and starting amount, then adds a Money block at the cursor.
  Future<void> _addMoneyBlock() async {
    FocusManager.instance.primaryFocus?.unfocus();
    final block = await showMoneySettings(context);
    if (block == null || !mounted) return;
    _editorKey.currentState?.addMoneyBlock(newEntryId(), block.toMap());
    _markChanged();
  }

  /// Records a voice note and adds it to the note at the cursor.
  Future<void> _addVoice() async {
    FocusManager.instance.primaryFocus?.unfocus();
    final rec = await showVoiceRecorder(context);
    if (rec == null || !mounted) return;
    final id = const Uuid().v4();
    final store = await VoiceStore.shared();
    await store.adopt(rec.file, id, rec.mime);
    _editorKey.currentState?.addVoice(id, newVoiceMeta(durationMs: rec.durationMs, mime: rec.mime, wave: rec.wave));
    _markChanged();
  }

  /// A recording this phone does not have yet: fetch it from the server. True when it arrived.
  Future<bool> _downloadVoice(String id, String mime) async {
    try {
      final bytes = await ServerVoiceApi(ref.read(apiClientProvider)).download(id);
      if (bytes == null) return false;
      await (await VoiceStore.shared()).saveDownloaded(id, mime, bytes);
      return true;
    } catch (_) {
      return false;
    }
  }

  /// Opens the camera on the bottom half of the screen to scan text into the note.
  void _startScan() {
    FocusManager.instance.primaryFocus?.unfocus();
    _editorKey.currentState?.moveCursorToEnd(); // scanned text is added at the end of the note
    setState(() => _scanning = true);
  }

  void _comingSoon(String feature) {
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(content: Text('$feature — coming soon'), duration: const Duration(seconds: 2)),
    );
  }

  // ── Tags ───────────────────────────────────────────────────────────────────

  Future<void> _addTag() async {
    final allTags =
        await ref.read(databaseProvider).select(ref.read(databaseProvider).tags).get();
    final existing = _tags.map((t) => t.id).toSet();
    final available = allTags.where((t) => !existing.contains(t.id)).toList();

    if (!mounted) return;
    final selected = await showModalBottomSheet<Tag>(
      context: context,
      builder: (_) => _TagPicker(tags: available),
    );
    if (selected != null) {
      setState(() => _tags.add(selected));
      _markChanged();
    }
  }

  void _removeTag(Tag tag) {
    setState(() => _tags.removeWhere((t) => t.id == tag.id));
    _markChanged();
  }

  // ── Options sheet ──────────────────────────────────────────────────────────

  /// Saves any pending edit, then closes the editor. Used by the arrow and by the system back button.
  Future<void> _leave() async {
    try {
      await _saver.flush();
    } catch (_) {
      // The scheduler keeps the change dirty and dispose() tries once more.
    }
    if (mounted) context.pop();
  }

  void _showOptions(BuildContext context) {
    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      builder: (_) => NoteOptionsSheet(
        onTrashed: () {
          if (mounted) context.pop();
        },
        note: _note!,
        onChanged: (updatedNote) {
          setState(() => _note = updatedNote);
        },
      ),
    );
  }

  // ── Save ───────────────────────────────────────────────────────────────────

  /// Called on every edit. Nothing is written here: the scheduler saves within [_saveInterval].
  void _markChanged() {
    if (!mounted) return;
    if (_saveStatus != 'unsaved') setState(() => _saveStatus = 'unsaved');
    _saver.markDirty();
  }

  /// Writes the note. Throws on failure so the scheduler keeps it unsaved and retries.
  Future<void> _persist() async {
    if (_note == null) return;
    // Read everything from `ref` now, before the first await: this also runs while the screen is closing.
    final repo = ref.read(notesRepoProvider);
    final db = ref.read(databaseProvider);
    final note = _note!;
    final contentStr = jsonEncode(_content);
    final preview = _extractPreview(_content);
    final title = _titleCtrl.text;
    final tagIds = _tags.map((t) => t.id).toList();
    if (mounted) setState(() => _saveStatus = 'saving');
    try {
      await repo.updateNote(note, title: title, content: contentStr, tagIds: tagIds);
      // Write preview separately (not part of notesRepo.updateNote)
      await (db.update(db.notes)..where((n) => n.id.equals(note.id))).write(NotesCompanion(preview: Value(preview)));
      if (mounted) setState(() => _saveStatus = _saver.dirty ? 'unsaved' : 'saved');
    } catch (e) {
      if (mounted) setState(() => _saveStatus = 'error');
      rethrow;
    }
  }

  /// Extracts a short plain-text preview from quill-1.0 or v2.0 content.
  String _extractPreview(Map<String, dynamic> content) {
    final buf = StringBuffer();
    if (content['version'] == 'quill-1.0') {
      final delta = content['delta'] as List? ?? [];
      for (final op in delta) {
        final insert = (op as Map)['insert'];
        if (insert is String) buf.write(insert.replaceAll('\n', ' '));
        if (buf.length > 300) break;
      }
    } else {
      final paras = content['paragraphs'] as List? ?? [];
      for (final p in paras) {
        final text = (p as Map)['text'] as String? ?? '';
        if (text.isNotEmpty) { buf.write(text); buf.write(' '); }
        if (buf.length > 300) break;
      }
    }
    final text = buf.toString().trim();
    return text.substring(0, text.length.clamp(0, 300));
  }

  Color? _parseColor(String? hex) {
    if (hex == null) return null;
    try {
      return Color(int.parse(hex.replaceAll('#', 'FF'), radix: 16));
    } catch (_) {
      return null;
    }
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    // Save whatever is still unsaved (the scheduler only writes when something changed).
    _saver.flush();
    _saver.dispose();
    _titleCtrl.dispose();
    super.dispose();
  }
}

// ─────────────────────────────────────────────────────────────────────────────
// Save status indicator
// ─────────────────────────────────────────────────────────────────────────────

class _SaveStatusIndicator extends StatelessWidget {
  final String status;
  const _SaveStatusIndicator({required this.status});

  @override
  Widget build(BuildContext context) {
    switch (status) {
      case 'saving':
        return Row(mainAxisSize: MainAxisSize.min, children: [
          const SizedBox(
              width: 14,
              height: 14,
              child: CircularProgressIndicator(strokeWidth: 2)),
          const SizedBox(width: 8),
          Text('Saving...',
              style: TextStyle(fontSize: 13, color: Colors.orange.shade400)),
        ]);
      case 'unsaved':
        return Row(mainAxisSize: MainAxisSize.min, children: [
          Icon(Icons.edit_note_rounded, size: 18, color: Colors.orange.shade400),
          const SizedBox(width: 4),
          Text('Unsaved',
              style: TextStyle(fontSize: 13, color: Colors.orange.shade400)),
        ]);
      case 'error':
        return Row(mainAxisSize: MainAxisSize.min, children: [
          Icon(Icons.error_outline, size: 16, color: Colors.red.shade400),
          const SizedBox(width: 4),
          Text('Save failed',
              style: TextStyle(fontSize: 13, color: Colors.red.shade400)),
        ]);
      default:
        return Row(mainAxisSize: MainAxisSize.min, children: [
          Icon(Icons.cloud_done_outlined, size: 16, color: Colors.green.shade400),
          const SizedBox(width: 4),
          Text('Saved',
              style: TextStyle(fontSize: 13, color: Colors.green.shade400)),
        ]);
    }
  }
}

// ─────────────────────────────────────────────────────────────────────────────
// Tag picker bottom sheet
// ─────────────────────────────────────────────────────────────────────────────

class _AttachOption {
  final IconData icon;
  final String label;
  final VoidCallback onTap;
  final Key? key; // for the attach tour
  const _AttachOption(this.icon, this.label, this.onTap, {this.key});
}

class _TagPicker extends StatelessWidget {
  final List<Tag> tags;
  const _TagPicker({required this.tags});

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(16),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Text('Select a tag',
              style: TextStyle(fontWeight: FontWeight.w600, fontSize: 16)),
          const SizedBox(height: 12),
          if (tags.isEmpty)
            const Text('No tags available. Create tags from the sidebar.')
          else
            Flexible(
              child: ListView(
                shrinkWrap: true,
                children: tags
                    .map((tag) => ListTile(
                          title: Text(tag.name),
                          onTap: () => Navigator.pop(context, tag),
                        ))
                    .toList(),
              ),
            ),
        ],
      ),
    );
  }
}
