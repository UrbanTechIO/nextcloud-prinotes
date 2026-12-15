import '../../tour/tour.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/theme/glass.dart';
import '../../../data/local/database.dart';
import '../data/todo_repository.dart';
import '../providers/todo_provider.dart';
import 'steps_checklist.dart';
import 'todo_detail_sheet.dart';

/// Open tasks whose due date has passed, in the order they were made.
List<Todo> missedTodos(List<Todo> all, String today) => all
    .where((t) => !t.isDone && t.dueDate != null && t.dueDate!.compareTo(today) < 0)
    .toList()
  ..sort((a, b) {
    final c = a.createdAt.compareTo(b.createdAt);
    return c != 0 ? c : a.id.compareTo(b.id);
  });

/// "3 days late · Home"
String missedText(String due, String today, String category) {
  final days = DateTime.parse(today).difference(DateTime.parse(due)).inDays;
  final late = days == 1 ? '1 day late' : '$days days late';
  return category.isEmpty ? late : '$late · $category';
}

/// One glowing card for the tasks whose due date has passed, at the top of the Notes and To-Do pages.
/// A swipe swaps it in place for the next one; the dots show how many there are. The circle finishes
/// the task, a tap anywhere else on the card opens it.
class MissedTasksCard extends ConsumerStatefulWidget {
  /// The page tour points at the card through this key.
  final GlobalKey? tourKey;
  const MissedTasksCard({super.key, this.tourKey});

  @override
  ConsumerState<MissedTasksCard> createState() => _MissedTasksCardState();
}

class _MissedTasksCardState extends ConsumerState<MissedTasksCard> with SingleTickerProviderStateMixin {
  late final AnimationController _glow;
  double _drag = 0;

  @override
  void initState() {
    super.initState();
    _glow = AnimationController(vsync: this, duration: const Duration(milliseconds: 1100));
  }
  final _tour = GlobalKey();
  int? _stepsOpenFor; // the task whose steps are open inside the card
  int? _currentId; // the task shown; kept by id so a finished or changed task does not shift the others
  int _index = 0;

  @override
  void dispose() {
    _glow.dispose();
    super.dispose();
  }

  void _step(int by, int count) => setState(() {
        _index = (_index + by) % count;
        if (_index < 0) _index += count;
        _currentId = null;
      });

  @override
  Widget build(BuildContext context) {
    final todos = ref.watch(todosProvider).valueOrNull ?? const <Todo>[];
    final lists = ref.watch(todoListsProvider).valueOrNull ?? const <TodoList>[];
    final today = localDateString();
    final missed = ref.watch(missedCardProvider) ? missedTodos(todos, today) : const <Todo>[];
    // The glow only runs while the card shows: a repeating animation redraws every frame.
    if (missed.isEmpty) {
      if (_glow.isAnimating) _glow.stop();
      return const SizedBox.shrink();
    }
    if (!_glow.isAnimating) _glow.repeat(reverse: true);

    final at = _currentId == null ? -1 : missed.indexWhere((t) => t.id == _currentId);
    if (at >= 0) _index = at;
    _index = _index.clamp(0, missed.length - 1);
    final todo = missed[_index];
    _currentId = todo.id;

    final glass = ref.watch(glassProvider);
    final scheme = Theme.of(context).colorScheme;
    final category = lists.where((l) => l.id == todo.listLocalId).firstOrNull?.title ?? '';
    const red = Color(0xFFF87171);

    final card = AnimatedBuilder(
      animation: _glow,
      builder: (context, child) => Container(
        key: const ValueKey('missed-card'),
        decoration: BoxDecoration(
          color: glass.glass ? const Color(0xFF1E293B).withOpacity(0.92) : scheme.surfaceContainerHighest,
          borderRadius: BorderRadius.circular(14),
          border: Border.all(color: red, width: 1.5),
          boxShadow: [
            BoxShadow(color: red.withOpacity(0.3 + 0.45 * _glow.value), blurRadius: 4 + 10 * _glow.value),
          ],
        ),
        child: child,
      ),
      child: Material(
        type: MaterialType.transparency,
        child: InkWell(
          borderRadius: BorderRadius.circular(14),
          onTap: () => showTodoDetailSheet(context, todo.id),
          child: Column(mainAxisSize: MainAxisSize.min, children: [
          Row(children: [
            // The circle and the space around it finish the task.
            GestureDetector(
              key: ValueKey('missed-check-${todo.id}'),
              behavior: HitTestBehavior.opaque,
              onTap: () async {
                final result = await ref.read(todoRepositoryProvider).tapCircle(todo.id);
                if (!mounted) return;
                setState(() => _stepsOpenFor =
                    result == CircleResult.stepsOpened && _stepsOpenFor != todo.id ? todo.id : null);
              },
              child: Padding(
                padding: const EdgeInsets.fromLTRB(14, 14, 12, 14),
                child: Container(
                  width: 22,
                  height: 22,
                  decoration: BoxDecoration(shape: BoxShape.circle, border: Border.all(color: scheme.outline, width: 2)),
                ),
              ),
            ),
            Expanded(
              child: Padding(
                padding: const EdgeInsets.fromLTRB(0, 10, 12, 10),
                child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  Text(todo.title, maxLines: 1, overflow: TextOverflow.ellipsis),
                  const SizedBox(height: 2),
                  Text(missedText(todo.dueDate!, today, category), style: const TextStyle(fontSize: 11, color: Color(0xFFFCA5A5))),
                ]),
              ),
            ),
          ]),
          AnimatedSize(
            duration: const Duration(milliseconds: 200),
            alignment: Alignment.topCenter,
            child: _stepsOpenFor == todo.id
                ? StepsChecklist(
                    steps: TodoStep.decode(todo.steps),
                    indent: 48,
                    onToggle: (id) => ref.read(todoRepositoryProvider).toggleStep(todo.id, id),
                  )
                : const SizedBox(width: double.infinity),
          ),
          ]),
        ),
      ),
    );

    final seen = ref.watch(tourSeenProvider) ?? const <String>{};
    return Padding(
      key: widget.tourKey,
      padding: const EdgeInsets.only(bottom: 8),
      child: Column(mainAxisSize: MainAxisSize.min, children: [
        // For someone who already knows the pages: this card alone.
        TourOnFirstVisit(
          id: 'missed',
          enabled: seen.contains('notes') && seen.contains('todo'),
          steps: () => [
            TourStep(_tour, 'Missed tasks',
                'Tasks past their due date show here. Swipe for the next one, tap the circle to finish it, or tap the card to open it. You can switch this card off in Settings, Tasks.'),
          ],
          child: const SizedBox.shrink(),
        ),
        GestureDetector(
          key: _tour,
          onHorizontalDragStart: missed.length < 2 ? null : (_) => _drag = 0,
          onHorizontalDragUpdate: missed.length < 2 ? null : (d) => _drag += d.delta.dx,
          onHorizontalDragEnd: missed.length < 2
              ? null
              : (d) {
                  // A short flick or a longer drag both count.
                  final v = d.primaryVelocity ?? 0;
                  final dir = v.abs() >= 300 ? v.sign : (_drag.abs() >= 40 ? _drag.sign : 0);
                  if (dir != 0) _step(dir < 0 ? 1 : -1, missed.length);
                },
          child: AnimatedSwitcher(
            duration: const Duration(milliseconds: 180),
            transitionBuilder: (child, a) => FadeTransition(
              opacity: a,
              child: ScaleTransition(scale: Tween(begin: 0.94, end: 1.0).animate(a), child: child),
            ),
            child: KeyedSubtree(key: ValueKey('missed-${todo.id}'), child: card),
          ),
        ),
        if (missed.length > 1)
          Padding(
            padding: const EdgeInsets.only(top: 8),
            child: Row(mainAxisAlignment: MainAxisAlignment.center, children: [
              for (var i = 0; i < missed.length; i++)
                AnimatedContainer(
                  key: ValueKey('missed-dot-$i'),
                  duration: const Duration(milliseconds: 200),
                  margin: const EdgeInsets.symmetric(horizontal: 3),
                  width: i == _index ? 16 : 6,
                  height: 6,
                  decoration: BoxDecoration(
                    color: i == _index ? red : scheme.outline.withOpacity(0.5),
                    borderRadius: BorderRadius.circular(3),
                  ),
                ),
            ]),
          ),
      ]),
    );
  }
}
