import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';

/// The guided tour: the first time a page opens, the screen dims except for one control at a time and a
/// bubble explains it (Skip tour, dots, Next / Done). Each page's tour shows once; Settings → About →
/// Replay app tour shows them all again.

/// One stop of a tour: the control to point at ([target] is a GlobalKey on it) and what to say.
class TourStep {
  final GlobalKey target;
  final String title;
  final String body;

  /// Another tour this step already explains (a card that also has a tour of its own).
  final String? covers;
  const TourStep(this.target, this.title, this.body, {this.covers});
}

const _store = FlutterSecureStorage();
const _seenPrefix = 'tour_seen_';
const _kReady = 'tours_ready';

/// The tours that cover what was already in the app before tours existed.
const kBasicTours = {'notes', 'todo', 'editor'};

/// Read in main() before the first frame, so a seen tour never flashes.
Future<Set<String>> loadSeenTours() async {
  try {
    final all = await _store.readAll();
    return {for (final e in all.entries) if (e.key.startsWith(_seenPrefix) && e.value == 'true') e.key.substring(_seenPrefix.length)};
  } catch (_) {
    return {};
  }
}

/// Run once per install. Someone who used the app before tours existed already knows the basics, so
/// only the tours for new things are left for them. Returns the seen tours.
Future<Set<String>> prepareTours({required bool loggedInBefore}) async {
  try {
    if (await _store.read(key: _kReady) != 'true') {
      if (loggedInBefore) {
        for (final id in kBasicTours) {
          await _store.write(key: '$_seenPrefix$id', value: 'true');
        }
      }
      await _store.write(key: _kReady, value: 'true');
    }
  } catch (_) {}
  return loadSeenTours();
}

/// The tours already seen, read in main(). Null (tests, the widget window) means: no tours at all.
final tourSeenInitialProvider = Provider<Set<String>?>((_) => null);

class TourSeen extends StateNotifier<Set<String>?> {
  TourSeen(super.state);

  Future<void> markSeen(String id) async {
    if (state == null) return;
    state = {...state!, id};
    try {
      await _store.write(key: '$_seenPrefix$id', value: 'true');
    } catch (_) {}
  }

  /// Settings → About → Replay app tour.
  Future<void> replayAll() async {
    try {
      final all = await _store.readAll();
      for (final k in all.keys.where((k) => k.startsWith(_seenPrefix))) {
        await _store.delete(key: k);
      }
    } catch (_) {}
    state = state == null ? null : {};
  }
}

final tourSeenProvider = StateNotifierProvider<TourSeen, Set<String>?>((ref) => TourSeen(ref.watch(tourSeenInitialProvider)));

/// Marks where the round + button sits, for the tours. The button itself cannot carry the key: it
/// animates out and back in when selecting, and for a moment two copies of it exist.
class FabTourMarker extends StatelessWidget {
  final GlobalKey tourKey;
  const FabTourMarker(this.tourKey, {super.key});

  @override
  Widget build(BuildContext context) => Positioned(
        right: 16,
        bottom: 16 + MediaQuery.paddingOf(context).bottom,
        child: IgnorePointer(child: SizedBox(key: tourKey, width: 56, height: 56)),
      );
}

/// Only one tour at a time (a page and a card on it may both want one).
bool _tourRunning = false;

/// Shows tour [id] the first time [child] is on screen, once its page has settled.
class TourOnFirstVisit extends StatefulWidget {
  final String id;

  /// Built when the tour starts, so it can leave out what is not shown right now.
  final List<TourStep> Function() steps;

  /// When false the tour waits (for example while selecting notes).
  final bool enabled;
  final Widget child;

  /// Other tours this one counts as done once it has run (a page tour that already showed a card).
  final Set<String> alsoMarks;
  const TourOnFirstVisit({
    super.key,
    required this.id,
    required this.steps,
    required this.child,
    this.enabled = true,
    this.alsoMarks = const {},
  });

  @override
  State<TourOnFirstVisit> createState() => _TourOnFirstVisitState();
}

class _TourOnFirstVisitState extends State<TourOnFirstVisit> {
  Timer? _wait;
  ProviderContainer? _c; // null outside a ProviderScope (some tests): then no tours
  ProviderSubscription<Set<String>?>? _sub;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    ProviderContainer? c;
    try {
      c = ProviderScope.containerOf(context, listen: false);
    } catch (_) {
      c = null;
    }
    if (!identical(c, _c)) {
      _sub?.close();
      _c = c;
      // Replay app tour: start again while the page is open.
      _sub = c?.listen<Set<String>?>(tourSeenProvider, (_, __) => _schedule());
    }
    _schedule();
  }

  @override
  void didUpdateWidget(TourOnFirstVisit old) {
    super.didUpdateWidget(old);
    _schedule();
  }

  @override
  void dispose() {
    _wait?.cancel();
    _sub?.close();
    super.dispose();
  }

  // Waits for the page to finish its opening animation before looking for the controls.
  void _schedule() {
    if (_wait?.isActive ?? false) return;
    final seen = _c?.read(tourSeenProvider);
    if (seen == null || seen.contains(widget.id) || !widget.enabled) return;
    _wait = Timer(const Duration(milliseconds: 700), _start);
  }

  Future<void> _start() async {
    if (!mounted || !widget.enabled) return;
    final seenNow = _c?.read(tourSeenProvider);
    if (seenNow == null || seenNow.contains(widget.id)) return;
    if (_tourRunning) return _schedule(); // another tour is on; try again after it
    if (!(ModalRoute.of(context)?.isCurrent ?? true)) return; // another page or a sheet is on top
    final opening = ModalRoute.of(context)?.animation?.status;
    if (opening != null && opening != AnimationStatus.completed) return _schedule(); // still sliding in
    final screen = Offset.zero & MediaQuery.sizeOf(context);
    final steps = widget.steps().where((s) {
      final r = _rectOf(s.target);
      // only what is really on the screen (not scrolled away or off the side)
      return r != null && screen.contains(r.center) && (s.covers == null || !seenNow.contains(s.covers));
    }).toList();
    if (steps.isEmpty) return; // nothing to point at yet; try again on a later visit
    _tourRunning = true;
    try {
      await runTour(context, steps);
    } finally {
      _tourRunning = false;
    }
    final seen = _c?.read(tourSeenProvider.notifier);
    if (seen == null) return;
    await seen.markSeen(widget.id);
    for (final other in {...widget.alsoMarks, for (final s in steps) if (s.covers != null) s.covers!}) {
      await seen.markSeen(other);
    }
  }

  @override
  Widget build(BuildContext context) => widget.child;
}

Rect? _rectOf(GlobalKey key) {
  final box = key.currentContext?.findRenderObject();
  if (box is! RenderBox || !box.attached || !box.hasSize) return null;
  final r = box.localToGlobal(Offset.zero) & box.size;
  return r.isEmpty ? null : r;
}

/// Shows [steps] over the whole app; completes when the tour ends (Done or Skip).
Future<void> runTour(BuildContext context, List<TourStep> steps) {
  final done = Completer<void>();
  late OverlayEntry entry;
  entry = OverlayEntry(
    builder: (_) => _TourOverlay(
      steps: steps,
      onEnd: () {
        entry.remove();
        if (!done.isCompleted) done.complete();
      },
    ),
  );
  Overlay.of(context, rootOverlay: true).insert(entry);
  return done.future;
}

class _TourOverlay extends StatefulWidget {
  final List<TourStep> steps;
  final VoidCallback onEnd;
  const _TourOverlay({required this.steps, required this.onEnd});

  @override
  State<_TourOverlay> createState() => _TourOverlayState();
}

class _TourOverlayState extends State<_TourOverlay> {
  int _i = 0;

  void _next() {
    if (_i < widget.steps.length - 1) {
      setState(() => _i++);
    } else {
      widget.onEnd();
    }
  }

  @override
  Widget build(BuildContext context) {
    final step = widget.steps[_i];
    final screen = MediaQuery.sizeOf(context);
    final target = _rectOf(step.target) ?? Rect.fromCenter(center: screen.center(Offset.zero), width: 0, height: 0);
    final hole = target.inflate(8);
    final below = hole.center.dy < screen.height / 2; // bubble under the control in the top half, above it lower down
    final last = _i == widget.steps.length - 1;
    const ink = Color(0xFF0F172A);

    final bubble = Material(
      color: const Color(0xFFF8FAFC),
      borderRadius: BorderRadius.circular(14),
      elevation: 6,
      child: Padding(
        padding: const EdgeInsets.fromLTRB(16, 14, 12, 8),
        child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.start, children: [
          Text(step.title, key: const ValueKey('tour-title'), style: const TextStyle(color: ink, fontSize: 16, fontWeight: FontWeight.w600)),
          const SizedBox(height: 4),
          Text(step.body, style: const TextStyle(color: Color(0xFF334155), fontSize: 14, height: 1.35)),
          const SizedBox(height: 6),
          Row(children: [
            TextButton(
              onPressed: widget.onEnd,
              style: TextButton.styleFrom(foregroundColor: const Color(0xFF64748B)),
              child: const Text('Skip tour'),
            ),
            const Spacer(),
            for (var k = 0; k < widget.steps.length; k++)
              AnimatedContainer(
                key: ValueKey('tour-dot-$k'),
                duration: const Duration(milliseconds: 200),
                margin: const EdgeInsets.symmetric(horizontal: 2.5),
                width: k == _i ? 14 : 6,
                height: 6,
                decoration: BoxDecoration(
                  color: k == _i ? const Color(0xFF2563EB) : const Color(0xFFCBD5E1),
                  borderRadius: BorderRadius.circular(3),
                ),
              ),
            const Spacer(),
            FilledButton(onPressed: _next, child: Text(last ? 'Done' : 'Next')),
          ]),
        ]),
      ),
    );

    return Stack(children: [
      // The dimmed screen with a lit ring around the control; taps on it are held back.
      Positioned.fill(
        child: GestureDetector(
          behavior: HitTestBehavior.opaque,
          onTap: () {},
          child: TweenAnimationBuilder<Rect?>(
            tween: RectTween(end: hole),
            duration: const Duration(milliseconds: 300),
            curve: Curves.easeOutCubic,
            builder: (_, r, __) => CustomPaint(painter: _DimPainter(r ?? hole)),
          ),
        ),
      ),
      Positioned(
        left: 16,
        right: 16,
        top: below ? (hole.bottom + 14).clamp(0.0, screen.height - 200) : null,
        bottom: below ? null : (screen.height - hole.top + 14).clamp(0.0, screen.height - 200),
        child: SafeArea(top: !below, bottom: below, child: bubble),
      ),
    ]);
  }
}

class _DimPainter extends CustomPainter {
  final Rect hole;
  _DimPainter(this.hole);

  @override
  void paint(Canvas canvas, Size size) {
    final radius = Radius.circular((hole.shortestSide / 2).clamp(8.0, 24.0));
    final rr = RRect.fromRectAndRadius(hole, radius);
    final path = Path()
      ..fillType = PathFillType.evenOdd
      ..addRect(Offset.zero & size)
      ..addRRect(rr);
    canvas.drawPath(path, Paint()..color = const Color(0xC7020617));
    canvas.drawRRect(
        rr,
        Paint()
          ..style = PaintingStyle.stroke
          ..strokeWidth = 2
          ..color = Colors.white.withOpacity(0.7));
  }

  @override
  bool shouldRepaint(_DimPainter old) => old.hole != hole;
}
