import 'package:flutter/material.dart';
import 'package:personal_todo/domain/category.dart';
import 'package:personal_todo/domain/enums.dart';
import 'package:personal_todo/domain/tag.dart';
import 'package:personal_todo/domain/task_filter.dart';

Future<TaskFilter?> showTaskFilterSheet({
  required BuildContext context,
  required TaskFilter current,
  required List<Category> categories,
  required List<Tag> tags,
}) {
  return showModalBottomSheet<TaskFilter>(
    context: context,
    isScrollControlled: true,
    showDragHandle: true,
    builder: (context) => _TaskFilterSheet(
      initial: current,
      categories: categories,
      tags: tags,
    ),
  );
}

class _TaskFilterSheet extends StatefulWidget {
  const _TaskFilterSheet({
    required this.initial,
    required this.categories,
    required this.tags,
  });

  final TaskFilter initial;
  final List<Category> categories;
  final List<Tag> tags;

  @override
  State<_TaskFilterSheet> createState() => _TaskFilterSheetState();
}

class _TaskFilterSheetState extends State<_TaskFilterSheet> {
  late TaskFilter _filter = widget.initial;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    return SafeArea(
      child: Padding(
        padding: EdgeInsets.only(
          left: 16,
          right: 16,
          bottom: MediaQuery.of(context).viewInsets.bottom + 16,
        ),
        child: SingleChildScrollView(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            mainAxisSize: MainAxisSize.min,
            children: [
              Row(
                children: [
                  Expanded(
                    child: Text(
                      'Filter & sort',
                      style: theme.textTheme.titleLarge,
                    ),
                  ),
                  TextButton(
                    onPressed: _filter.hasFilters
                        ? () => setState(() {
                              _filter = TaskFilter(sort: _filter.sort);
                            })
                        : null,
                    child: const Text('Reset'),
                  ),
                ],
              ),
              const SizedBox(height: 8),
              Text('Status', style: theme.textTheme.labelLarge),
              const SizedBox(height: 6),
              Wrap(
                spacing: 8,
                runSpacing: 6,
                children: TaskStatusFilter.values
                    .map(
                      (status) => ChoiceChip(
                        label: Text(status.label),
                        selected: _filter.status == status,
                        onSelected: (_) => setState(
                          () => _filter = _filter.copyWith(status: status),
                        ),
                      ),
                    )
                    .toList(),
              ),
              const SizedBox(height: 14),
              Text('Priority', style: theme.textTheme.labelLarge),
              const SizedBox(height: 6),
              Wrap(
                spacing: 8,
                runSpacing: 6,
                children: [
                  ChoiceChip(
                    label: const Text('Any'),
                    selected: _filter.priority == null,
                    onSelected: (_) => setState(
                      () => _filter = _filter.copyWith(clearPriority: true),
                    ),
                  ),
                  ...TaskPriority.values.map(
                    (p) => ChoiceChip(
                      label: Text(p.label),
                      selected: _filter.priority == p,
                      onSelected: (_) => setState(
                        () => _filter = _filter.copyWith(priority: p),
                      ),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 14),
              Text('Category', style: theme.textTheme.labelLarge),
              const SizedBox(height: 6),
              Wrap(
                spacing: 8,
                runSpacing: 6,
                children: [
                  ChoiceChip(
                    label: const Text('Any'),
                    selected: _filter.categoryId == null,
                    onSelected: (_) => setState(
                      () => _filter = _filter.copyWith(clearCategory: true),
                    ),
                  ),
                  ChoiceChip(
                    label: const Text('Uncategorized'),
                    selected: _filter.categoryId == noCategoryFilter,
                    onSelected: (_) => setState(
                      () => _filter =
                          _filter.copyWith(categoryId: noCategoryFilter),
                    ),
                  ),
                  ...widget.categories.map(
                    (c) => ChoiceChip(
                      avatar: CircleAvatar(
                        backgroundColor: Color(c.colorValue),
                        radius: 6,
                      ),
                      label: Text(c.name),
                      selected: _filter.categoryId == c.id,
                      onSelected: (_) => setState(
                        () => _filter = _filter.copyWith(categoryId: c.id),
                      ),
                    ),
                  ),
                ],
              ),
              if (widget.tags.isNotEmpty) ...[
                const SizedBox(height: 14),
                Text('Tag', style: theme.textTheme.labelLarge),
                const SizedBox(height: 6),
                Wrap(
                  spacing: 8,
                  runSpacing: 6,
                  children: [
                    ChoiceChip(
                      label: const Text('Any'),
                      selected: _filter.tagId == null,
                      onSelected: (_) => setState(
                        () => _filter = _filter.copyWith(clearTag: true),
                      ),
                    ),
                    ...widget.tags.map(
                      (t) => ChoiceChip(
                        label: Text('#${t.name}'),
                        selected: _filter.tagId == t.id,
                        onSelected: (_) => setState(
                          () => _filter = _filter.copyWith(tagId: t.id),
                        ),
                      ),
                    ),
                  ],
                ),
              ],
              const SizedBox(height: 14),
              Text('Recurring', style: theme.textTheme.labelLarge),
              const SizedBox(height: 6),
              Wrap(
                spacing: 8,
                children: [
                  ChoiceChip(
                    label: const Text('Any'),
                    selected: _filter.recurring == null,
                    onSelected: (_) => setState(
                      () => _filter = _filter.copyWith(clearRecurring: true),
                    ),
                  ),
                  ChoiceChip(
                    label: const Text('Recurring only'),
                    selected: _filter.recurring == true,
                    onSelected: (_) => setState(
                      () => _filter = _filter.copyWith(recurring: true),
                    ),
                  ),
                  ChoiceChip(
                    label: const Text('One-time only'),
                    selected: _filter.recurring == false,
                    onSelected: (_) => setState(
                      () => _filter = _filter.copyWith(recurring: false),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 14),
              DropdownButtonFormField<TaskSortOption>(
                initialValue: _filter.sort,
                decoration: const InputDecoration(labelText: 'Sort by'),
                items: TaskSortOption.values
                    .map(
                      (s) => DropdownMenuItem(value: s, child: Text(s.label)),
                    )
                    .toList(),
                onChanged: (v) => setState(
                  () => _filter = _filter.copyWith(
                    sort: v ?? TaskSortOption.dateAsc,
                  ),
                ),
              ),
              const SizedBox(height: 16),
              FilledButton.icon(
                style: FilledButton.styleFrom(
                  minimumSize: const Size.fromHeight(46),
                  backgroundColor: scheme.primary,
                ),
                onPressed: () => Navigator.pop(context, _filter),
                icon: const Icon(Icons.check),
                label: const Text('Apply'),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
