import 'package:flutter/material.dart';

import '../data/todo_repository.dart';

/// A task's steps, one row each with its own round check. Shown inside the task card (and the missed tasks
/// card) when the circle is tapped on a task that still has two or more unfinished steps.
class StepsChecklist extends StatelessWidget {
  final List<TodoStep> steps;
  final void Function(String stepId) onToggle;

  /// Space on the left, so the rows line up under the task's title.
  final double indent;
  const StepsChecklist({super.key, required this.steps, required this.onToggle, this.indent = 56});

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return Padding(
      padding: EdgeInsets.only(left: indent - 14, right: 12, bottom: 8),
      child: Column(children: [
        for (final s in steps)
          InkWell(
            key: ValueKey('step-${s.id}'),
            borderRadius: BorderRadius.circular(8),
            onTap: () => onToggle(s.id),
            child: Padding(
              padding: const EdgeInsets.symmetric(vertical: 8, horizontal: 14),
              child: Row(children: [
                Container(
                  width: 18,
                  height: 18,
                  decoration: BoxDecoration(
                    shape: BoxShape.circle,
                    color: s.done ? scheme.primary : Colors.transparent,
                    border: Border.all(color: s.done ? scheme.primary : scheme.outline, width: 2),
                  ),
                  child: s.done ? const Icon(Icons.check, size: 12, color: Colors.white) : null,
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Text(
                    s.text,
                    style: TextStyle(
                      fontSize: 14,
                      decoration: s.done ? TextDecoration.lineThrough : null,
                      color: s.done ? scheme.onSurfaceVariant : null,
                    ),
                  ),
                ),
              ]),
            ),
          ),
      ]),
    );
  }
}
