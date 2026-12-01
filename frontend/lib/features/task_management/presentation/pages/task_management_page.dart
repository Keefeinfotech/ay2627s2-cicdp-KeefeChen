import 'package:flutter/material.dart';

import '../../../../core/design_system/ds_tokens.dart';
import '../../../../core/theme/app_spacing.dart';
import '../../../../core/utils/formatters.dart';
import '../../../../core/widgets/app_button.dart';
import '../../../../core/widgets/app_dialog.dart';
import '../../../../core/widgets/app_empty_state.dart';
import '../../../../core/widgets/app_error_state.dart';
import '../../../../core/widgets/app_loading.dart';
import '../../../../core/widgets/app_snackbar.dart';
import '../../../../core/widgets/app_status_badge.dart';

import 'package:frontend/features/home/data/api_task_repository.dart';
import 'package:frontend/features/home/data/task_store.dart';
import 'package:frontend/features/home/data/task_validation.dart';
import 'package:frontend/features/home/models/task.dart';
import 'package:frontend/features/home/widgets/task_editor.dart';
import 'package:frontend/features/task_management/data/models/task_breakdown.dart';
import 'package:frontend/features/task_management/data/repositories/task_management_repository.dart';
import 'package:frontend/features/task_management/presentation/widgets/quick_add_task_sheet.dart';
import 'package:frontend/features/task_management/presentation/widgets/task_breakdown_sheet.dart';

enum _BoardStage { todo, inProgress, done }

enum _TaskSort { dueDate, priority, title }

enum _TaskGrouping { status, priority, course }

/// Full task-management surface with natural-language quick add, filtering,
/// interactive drag-and-drop Kanban board, grouped table, and AI breakdowns.
class TaskManagementPage extends StatefulWidget {
  const TaskManagementPage({super.key, required this.ownerId, this.store});

  final String ownerId;
  final TaskStore? store;

  @override
  State<TaskManagementPage> createState() => _TaskManagementPageState();
}

class _TaskManagementPageState extends State<TaskManagementPage> {
  static const String _inProgressTag = 'in_progress';

  final TextEditingController _search = TextEditingController();
  late final TaskStore _store;
  late final bool _ownsStore;
  late final TaskManagementRepository _repository;

  String _view = 'table';
  _TaskSort _sortBy = _TaskSort.dueDate;
  _TaskGrouping _groupBy = _TaskGrouping.status;
  final Set<String> _collapsed = <String>{};

  @override
  void initState() {
    super.initState();
    _ownsStore = widget.store == null;
    _store =
        widget.store ??
        TaskStore(repository: ApiTaskRepository(), ownerId: widget.ownerId);
    _repository = TaskManagementRepository(_store);
    _store.addListener(_changed);
    if (!_store.hasLoaded && !_store.isLoading) _store.load();
  }

  @override
  void dispose() {
    _store.removeListener(_changed);
    if (_ownsStore) _store.dispose();
    _search.dispose();
    super.dispose();
  }

  void _changed() {
    if (mounted) setState(() {});
  }

  void _showSnack(
    String message, {
    AppSnackType type = AppSnackType.info,
    SnackBarAction? action,
  }) {
    AppSnackBar.show(context, message, type: type, action: action);
  }

  bool _isInProgress(Task task) {
    return !task.isCompleted &&
        task.tags.any((t) => t.toLowerCase() == _inProgressTag);
  }

  _BoardStage _stageFor(Task task) {
    if (task.isCompleted) return _BoardStage.done;
    if (_isInProgress(task)) return _BoardStage.inProgress;
    return _BoardStage.todo;
  }

  Future<void> _moveTaskToStage(Task task, _BoardStage targetStage) async {
    final currentStage = _stageFor(task);
    if (currentStage == targetStage) return;

    final updatedTags = task.tags
        .where((t) => t.toLowerCase() != _inProgressTag)
        .toList(growable: true);

    if (targetStage == _BoardStage.inProgress) {
      updatedTags.add(_inProgressTag);
    }

    if (targetStage == _BoardStage.inProgress ||
        currentStage == _BoardStage.inProgress) {
      final saved = await _store.updateTask(
        task.id,
        TaskDraft(
          title: task.title,
          notes: task.notes,
          course: task.course,
          priority: task.priority,
          dueDate: task.dueDate,
          reminderAt: task.reminderAt,
          tags: updatedTags,
        ),
      );
      if (!saved && mounted) {
        _showSnack(
          _store.error ?? 'Could not move task.',
          type: AppSnackType.error,
        );
        return;
      }
    }

    final shouldBeCompleted = targetStage == _BoardStage.done;
    if (task.isCompleted != shouldBeCompleted) {
      final toggled = await _store.toggleCompletion(task.id);
      if (!toggled && mounted) {
        _showSnack(
          _store.error ?? 'Could not update task status.',
          type: AppSnackType.error,
        );
        return;
      }
    }

    if (!mounted) return;
    final label = switch (targetStage) {
      _BoardStage.todo => 'To do',
      _BoardStage.inProgress => 'In Progress',
      _BoardStage.done => 'Done',
    };
    _showSnack('Moved "${task.title}" to $label.', type: AppSnackType.success);
  }

  Future<void> _quickAdd({_BoardStage? initialStage}) async {
    final created = await showModalBottomSheet<bool>(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      builder: (_) => QuickAddTaskSheet(
        projects: _repository.projects,
        onSubmit: (draft) async {
          if (initialStage == _BoardStage.inProgress) {
            final tags = <String>{...draft.tags, _inProgressTag}.toList();
            return _store.addTask(
              TaskDraft(
                title: draft.title,
                notes: draft.notes,
                course: draft.course,
                priority: draft.priority,
                dueDate: draft.dueDate,
                reminderAt: draft.reminderAt,
                tags: tags,
              ),
            );
          }
          return _store.addTask(draft);
        },
      ),
    );
    if (!mounted || created != true) return;
    _showSnack('Task created.', type: AppSnackType.success);
  }

  Future<void> _edit(Task task) async {
    final draft = await showModalBottomSheet<TaskDraft>(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      builder: (_) => TaskEditor(
        initial: task,
        existingTags: _store.allTags,
        existingCourses: _store.allCourses,
      ),
    );
    if (draft == null || !mounted) return;
    try {
      final saved = await _store.updateTask(task.id, draft);
      if (!mounted) return;
      _showSnack(
        saved ? 'Task updated.' : _store.error ?? 'Could not update the task.',
        type: saved ? AppSnackType.success : AppSnackType.error,
      );
    } on TaskValidationException catch (err) {
      if (mounted) _showSnack(err.message, type: AppSnackType.error);
    }
  }

  Future<void> _toggle(Task task) async {
    final wasCompleted = task.isCompleted;
    final saved = await _store.toggleCompletion(task.id);
    if (!mounted) return;
    _showSnack(
      saved
          ? wasCompleted
                ? 'Task reopened.'
                : 'Task completed.'
          : _store.error ?? 'Could not update the task.',
      type: saved ? AppSnackType.success : AppSnackType.error,
    );
  }

  Future<bool> _confirmDelete(Task task) async {
    final confirmed = await showAppConfirmDialog(
      context,
      title: 'Delete task?',
      message: '"${task.title}" will be removed from this device.',
      confirmLabel: 'Delete',
      destructive: true,
      icon: Icons.delete_outline_rounded,
    );
    if (!confirmed || !mounted) return false;

    final saved = await _store.deleteTask(task.id);
    if (!mounted) return false;
    if (!saved) {
      _showSnack(
        _store.error ?? 'Could not delete the task.',
        type: AppSnackType.error,
      );
      return false;
    }
    _showSnack(
      'Task deleted.',
      type: AppSnackType.success,
      action: SnackBarAction(
        label: 'Undo',
        onPressed: () async {
          final restored = await _store.restoreTask(task);
          if (!mounted) return;
          _showSnack(
            restored
                ? 'Task restored.'
                : _store.error ?? 'Could not restore the task.',
            type: restored ? AppSnackType.success : AppSnackType.error,
          );
        },
      ),
    );
    return false;
  }

  Future<void> _breakDown(Task task) async {
    await showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      builder: (_) => TaskBreakdownSheet(
        taskTitle: task.title,
        project: task.course.isEmpty ? null : task.course,
        onApprove: (subtasks) => _addBreakdown(task, subtasks),
      ),
    );
  }

  Future<int> _addBreakdown(
    Task parent,
    List<SubtaskSuggestion> subtasks,
  ) async {
    var created = 0;
    for (final subtask in subtasks) {
      final due = DateTime.now().add(Duration(days: subtask.order));
      final saved = await _store.addTask(
        TaskDraft(
          title: subtask.title,
          notes: '${subtask.description}\n\nPart of: ${parent.title}',
          course: parent.course,
          priority: parent.priority,
          dueDate: due,
        ),
      );
      if (saved) created += 1;
    }
    if (mounted && created > 0) {
      _showSnack(
        '$created breakdown ${created == 1 ? 'step' : 'steps'} added.',
        type: AppSnackType.success,
      );
    }
    return created;
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;

    return Scaffold(
      body: SafeArea(
        bottom: false,
        child: Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(
              maxWidth: AppSizes.maxContentWidth,
            ),
            child: RefreshIndicator(
              onRefresh: _store.load,
              child: ListView(
                physics: const AlwaysScrollableScrollPhysics(),
                padding: const EdgeInsets.fromLTRB(20, 16, 20, 32),
                children: <Widget>[
                  _buildHeader(context),
                  const SizedBox(height: 14),
                  _buildViewSwitcher(context),
                  const SizedBox(height: 14),
                  _buildActionToolbar(context),
                  const SizedBox(height: 16),
                  if (_store.isLoading && !_store.hasLoaded)
                    const TaskListSkeleton(itemCount: 5)
                  else if (_store.error != null && _store.tasks.isEmpty)
                    Container(
                      decoration: BoxDecoration(
                        color: scheme.surface,
                        borderRadius: BorderRadius.circular(12),
                        border: Border.all(color: scheme.outlineVariant),
                      ),
                      child: AppErrorState(
                        title: 'Tasks could not be loaded',
                        message: _store.error!,
                        onRetry: _store.retry,
                      ),
                    )
                  else if (_view == 'board')
                    _buildBoardView(context)
                  else if (_view == 'calendar')
                    _buildCalendarView(context)
                  else
                    ..._buildGroupedTasks(context),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildHeader(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    return Row(
      children: <Widget>[
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: <Widget>[
              Text(
                'Tasks',
                style: theme.textTheme.headlineSmall?.copyWith(
                  fontWeight: FontWeight.w700,
                  letterSpacing: -0.4,
                ),
              ),
              const SizedBox(height: 2),
              Text(
                'Organise coursework across list, interactive board, and calendar views.',
                style: theme.textTheme.bodySmall?.copyWith(
                  color: scheme.onSurfaceVariant,
                ),
              ),
            ],
          ),
        ),
        const SizedBox(width: 12),
        AppButton(
          label: 'New task',
          icon: Icons.add_rounded,
          onPressed: _quickAdd,
        ),
      ],
    );
  }

  Widget _buildViewSwitcher(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final isDark = scheme.brightness == Brightness.dark;
    final border = isDark ? Ds.borderDark : scheme.outlineVariant;

    Widget tab(String id, String label, IconData icon) {
      final sel = _view == id;
      return InkWell(
        onTap: () => setState(() => _view = id),
        borderRadius: const BorderRadius.vertical(top: Radius.circular(8)),
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
          decoration: BoxDecoration(
            border: Border(
              bottom: BorderSide(
                color: sel ? scheme.primary : Colors.transparent,
                width: 2.2,
              ),
            ),
          ),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: <Widget>[
              Icon(
                icon,
                size: 16,
                color: sel ? scheme.primary : scheme.onSurfaceVariant,
              ),
              const SizedBox(width: 6),
              Text(
                label,
                style: TextStyle(
                  fontSize: 13.5,
                  fontWeight: sel ? FontWeight.w600 : FontWeight.w500,
                  color: sel ? scheme.primary : scheme.onSurfaceVariant,
                ),
              ),
            ],
          ),
        ),
      );
    }

    return Container(
      decoration: BoxDecoration(
        border: Border(bottom: BorderSide(color: border)),
      ),
      child: Wrap(
        spacing: 8,
        runSpacing: 8,
        children: <Widget>[
          tab('board', 'Board', Icons.view_kanban_outlined),
          tab('table', 'List', Icons.format_list_bulleted_rounded),
          tab('calendar', 'Calendar', Icons.calendar_month_outlined),
        ],
      ),
    );
  }

  Widget _buildActionToolbar(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final isDark = scheme.brightness == Brightness.dark;
    final border = isDark ? Ds.borderDark : scheme.outlineVariant;

    return Wrap(
      spacing: 8,
      runSpacing: 8,
      crossAxisAlignment: WrapCrossAlignment.center,
      children: [
        SizedBox(
          width: 230,
          height: AppSizes.buttonHeight,
          child: TextField(
            controller: _search,
            onChanged: (v) {
              _store.setQuery(v);
              setState(() {});
            },
            decoration: InputDecoration(
              hintText: 'Search tasks...',
              prefixIcon: const Icon(Icons.search_rounded, size: 18),
              isDense: true,
              filled: true,
              fillColor: isDark ? Ds.surfaceDark : scheme.surface,
              contentPadding: const EdgeInsets.symmetric(
                horizontal: 12,
                vertical: 10,
              ),
              border: OutlineInputBorder(
                borderRadius: BorderRadius.circular(10),
                borderSide: BorderSide(color: border),
              ),
              enabledBorder: OutlineInputBorder(
                borderRadius: BorderRadius.circular(10),
                borderSide: BorderSide(color: border),
              ),
            ),
          ),
        ),
        _ghostBtn(
          context,
          Icons.filter_list_rounded,
          _store.filter == TaskFilter.all ? 'Filter' : 'Filtered',
          () => _showFilterSheet(context),
        ),
        PopupMenuButton<_TaskSort>(
          tooltip: 'Sort tasks',
          onSelected: (value) => setState(() => _sortBy = value),
          itemBuilder: (_) => const [
            PopupMenuItem(
              value: _TaskSort.dueDate,
              child: Text('Sort by Due Date'),
            ),
            PopupMenuItem(
              value: _TaskSort.priority,
              child: Text('Sort by Priority'),
            ),
            PopupMenuItem(
              value: _TaskSort.title,
              child: Text('Sort Alphabetically'),
            ),
          ],
          child: _ghostChip(context, Icons.swap_vert_rounded, switch (_sortBy) {
            _TaskSort.dueDate => 'Sort: Due date',
            _TaskSort.priority => 'Sort: Priority',
            _TaskSort.title => 'Sort: Name',
          }),
        ),
        if (_view == 'table')
          PopupMenuButton<_TaskGrouping>(
            tooltip: 'Group tasks',
            onSelected: (value) => setState(() => _groupBy = value),
            itemBuilder: (_) => const [
              PopupMenuItem(
                value: _TaskGrouping.status,
                child: Text('Group by Status'),
              ),
              PopupMenuItem(
                value: _TaskGrouping.priority,
                child: Text('Group by Priority'),
              ),
              PopupMenuItem(
                value: _TaskGrouping.course,
                child: Text('Group by Course'),
              ),
            ],
            child: _ghostChip(
              context,
              Icons.layers_outlined,
              switch (_groupBy) {
                _TaskGrouping.status => 'Group: Status',
                _TaskGrouping.priority => 'Group: Priority',
                _TaskGrouping.course => 'Group: Course',
              },
            ),
          ),
        if (_store.query.isNotEmpty ||
            _store.filter != TaskFilter.all ||
            _store.tagFilter != null)
          TextButton(
            onPressed: () {
              _search.clear();
              _store.clearFilters();
              setState(() {});
            },
            child: const Text('Clear'),
          ),
      ],
    );
  }

  Widget _ghostChip(BuildContext context, IconData icon, String label) {
    final scheme = Theme.of(context).colorScheme;
    final isDark = scheme.brightness == Brightness.dark;
    final border = isDark ? Ds.borderDark : scheme.outlineVariant;
    return Container(
      height: AppSizes.buttonHeight,
      padding: const EdgeInsets.symmetric(horizontal: AppSpacing.md),
      decoration: BoxDecoration(
        color: isDark ? Ds.surfaceDark : scheme.surface,
        borderRadius: BorderRadius.circular(Ds.rMd),
        border: Border.all(color: border),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(icon, size: AppSizes.iconMd, color: scheme.onSurfaceVariant),
          const SizedBox(width: 6),
          Text(
            label,
            style: TextStyle(
              fontWeight: FontWeight.w500,
              color: scheme.onSurfaceVariant,
            ),
          ),
        ],
      ),
    );
  }

  Widget _ghostBtn(
    BuildContext context,
    IconData icon,
    String label,
    VoidCallback onTap,
  ) {
    final scheme = Theme.of(context).colorScheme;
    final isDark = scheme.brightness == Brightness.dark;
    final border = isDark ? Ds.borderDark : scheme.outlineVariant;
    return OutlinedButton.icon(
      onPressed: onTap,
      icon: Icon(icon, size: AppSizes.iconMd),
      label: Text(label),
      style: OutlinedButton.styleFrom(
        foregroundColor: scheme.onSurfaceVariant,
        side: BorderSide(color: border),
        minimumSize: const Size(0, AppSizes.buttonHeight),
        padding: const EdgeInsets.symmetric(horizontal: AppSpacing.md),
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(Ds.rMd),
        ),
        textStyle: const TextStyle(fontWeight: FontWeight.w500),
      ),
    );
  }

  void _showFilterSheet(BuildContext context) {
    showModalBottomSheet<void>(
      context: context,
      builder: (ctx) => SafeArea(
        child: Padding(
          padding: const EdgeInsets.all(16),
          child: Wrap(
            spacing: 8,
            runSpacing: 8,
            children: [
              ChoiceChip(
                label: Text('All (${_store.tasks.length})'),
                selected: _store.filter == TaskFilter.all,
                onSelected: (_) {
                  _store.setFilter(TaskFilter.all);
                  Navigator.pop(ctx);
                  setState(() {});
                },
              ),
              ChoiceChip(
                label: Text('To do (${_store.pendingCount})'),
                selected: _store.filter == TaskFilter.pending,
                onSelected: (_) {
                  _store.setFilter(TaskFilter.pending);
                  Navigator.pop(ctx);
                  setState(() {});
                },
              ),
              ChoiceChip(
                label: Text('Overdue (${_store.overdueCount})'),
                selected: _store.filter == TaskFilter.overdue,
                onSelected: (_) {
                  _store.setFilter(TaskFilter.overdue);
                  Navigator.pop(ctx);
                  setState(() {});
                },
              ),
              ChoiceChip(
                label: Text('Done (${_store.completedCount})'),
                selected: _store.filter == TaskFilter.completed,
                onSelected: (_) {
                  _store.setFilter(TaskFilter.completed);
                  Navigator.pop(ctx);
                  setState(() {});
                },
              ),
            ],
          ),
        ),
      ),
    );
  }

  List<Task> _sortedVisibleTasks() {
    final list = _store.visibleTasks.toList();
    list.sort((a, b) {
      switch (_sortBy) {
        case _TaskSort.dueDate:
          if (a.dueDate == null && b.dueDate == null) return 0;
          if (a.dueDate == null) return 1;
          if (b.dueDate == null) return -1;
          return a.dueDate!.compareTo(b.dueDate!);
        case _TaskSort.priority:
          return b.priority.index.compareTo(a.priority.index);
        case _TaskSort.title:
          return a.title.toLowerCase().compareTo(b.title.toLowerCase());
      }
    });
    return list;
  }

  Widget _buildBoardView(BuildContext context) {
    final tasks = _sortedVisibleTasks();
    final todo = tasks.where((t) => _stageFor(t) == _BoardStage.todo).toList();
    final inProgress = tasks
        .where((t) => _stageFor(t) == _BoardStage.inProgress)
        .toList();
    final done = tasks.where((t) => _stageFor(t) == _BoardStage.done).toList();

    return LayoutBuilder(
      builder: (context, constraints) {
        final isWide = constraints.maxWidth >= 900;
        final columnWidth = isWide ? (constraints.maxWidth - 24) / 3 : 300.0;

        final columns = <Widget>[
          SizedBox(
            width: columnWidth,
            child: _buildKanbanColumn(
              context,
              stage: _BoardStage.todo,
              title: 'To do',
              dotColor: const Color(0xFFF59E0B),
              badgeColor: const Color(0xFF4F46E5),
              items: todo,
            ),
          ),
          const SizedBox(width: 12),
          SizedBox(
            width: columnWidth,
            child: _buildKanbanColumn(
              context,
              stage: _BoardStage.inProgress,
              title: 'In Progress',
              dotColor: const Color(0xFF3B82F6),
              badgeColor: const Color(0xFF4F46E5),
              items: inProgress,
            ),
          ),
          const SizedBox(width: 12),
          SizedBox(
            width: columnWidth,
            child: _buildKanbanColumn(
              context,
              stage: _BoardStage.done,
              title: 'Done',
              dotColor: const Color(0xFFEC4899),
              badgeColor: const Color(0xFF4F46E5),
              items: done,
            ),
          ),
        ];

        if (isWide) {
          return Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: columns,
          );
        }

        return SingleChildScrollView(
          scrollDirection: Axis.horizontal,
          padding: const EdgeInsets.only(bottom: 8),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: columns,
          ),
        );
      },
    );
  }

  Widget _buildKanbanColumn(
    BuildContext context, {
    required _BoardStage stage,
    required String title,
    required Color dotColor,
    required Color badgeColor,
    required List<Task> items,
  }) {
    final scheme = Theme.of(context).colorScheme;
    final isDark = scheme.brightness == Brightness.dark;
    final columnBg = isDark
        ? const Color(0xFF12161F)
        : scheme.surfaceContainerLow.withValues(alpha: 0.75);
    final border = isDark ? Ds.borderDark : scheme.outlineVariant;

    return DragTarget<Task>(
      onWillAcceptWithDetails: (details) => _stageFor(details.data) != stage,
      onAcceptWithDetails: (details) => _moveTaskToStage(details.data, stage),
      builder: (context, candidateData, rejectedData) {
        final isHovered = candidateData.isNotEmpty;

        return AnimatedContainer(
          duration: const Duration(milliseconds: 160),
          padding: const EdgeInsets.all(12),
          decoration: BoxDecoration(
            color: isHovered
                ? scheme.primary.withValues(alpha: isDark ? 0.14 : 0.08)
                : columnBg,
            borderRadius: BorderRadius.circular(14),
            border: Border.all(
              color: isHovered ? scheme.primary : border,
              width: isHovered ? 1.8 : 1.0,
            ),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: <Widget>[
              Row(
                children: <Widget>[
                  Container(
                    width: 7,
                    height: 7,
                    decoration: BoxDecoration(
                      color: dotColor,
                      shape: BoxShape.circle,
                    ),
                  ),
                  const SizedBox(width: 8),
                  Text(
                    title,
                    style: Theme.of(context).textTheme.titleSmall
                        ?.copyWith(fontWeight: FontWeight.w700),
                  ),
                  const SizedBox(width: 8),
                  Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 7,
                      vertical: 2,
                    ),
                    decoration: BoxDecoration(
                      color: badgeColor,
                      shape: BoxShape.circle,
                    ),
                    child: Text(
                      '${items.length}',
                      style: const TextStyle(
                        color: Colors.white,
                        fontSize: 11,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                  ),
                  const Spacer(),
                  IconButton(
                    tooltip: 'Add to $title',
                    visualDensity: VisualDensity.compact,
                    icon: Icon(
                      Icons.add_rounded,
                      size: 18,
                      color: scheme.onSurfaceVariant,
                    ),
                    onPressed: () => _quickAdd(initialStage: stage),
                  ),
                ],
              ),
              const SizedBox(height: 10),
              if (items.isEmpty)
                Container(
                  height: 92,
                  alignment: Alignment.center,
                  decoration: BoxDecoration(
                    borderRadius: BorderRadius.circular(10),
                    border: Border.all(
                      color: isHovered
                          ? scheme.primary
                          : border.withValues(alpha: 0.7),
                      style: BorderStyle.solid,
                    ),
                  ),
                  child: Text(
                    isHovered ? 'Drop task here' : 'Drag a task here',
                    style: Theme.of(context).textTheme.bodySmall?.copyWith(
                      color: isHovered
                          ? scheme.primary
                          : scheme.onSurfaceVariant,
                      fontWeight: isHovered ? FontWeight.w600 : FontWeight.w400,
                    ),
                  ),
                )
              else
                for (final task in items)
                  _draggableBoardCard(context, task, stage),
            ],
          ),
        );
      },
    );
  }

  Widget _draggableBoardCard(
    BuildContext context,
    Task task,
    _BoardStage stage,
  ) {
    final card = _boardCard(context, task, stage);
    return Draggable<Task>(
      data: task,
      feedback: Material(
        color: Colors.transparent,
        child: SizedBox(width: 280, child: Opacity(opacity: 0.92, child: card)),
      ),
      childWhenDragging: Opacity(opacity: 0.35, child: card),
      child: card,
    );
  }

  Widget _boardCard(BuildContext context, Task task, _BoardStage stage) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final isDark = scheme.brightness == Brightness.dark;
    final cardBg = isDark ? const Color(0xFF181E29) : scheme.surface;
    final border = isDark ? Ds.borderDark : scheme.outlineVariant;

    final (String pillLabel, Color pillColor) = switch (stage) {
      _BoardStage.todo => (
        task.isOverdue ? 'Overdue' : 'Not Started',
        task.isOverdue ? const Color(0xFFEF4444) : const Color(0xFF4F46E5),
      ),
      _BoardStage.inProgress => ('In Progress', const Color(0xFFF59E0B)),
      _BoardStage.done => ('Complete', const Color(0xFF10B981)),
    };

    final (String prioLabel, Color prioColor) = switch (task.priority) {
      TaskPriority.low => ('Low', const Color(0xFF3B82F6)),
      TaskPriority.medium => ('Medium', const Color(0xFFF59E0B)),
      TaskPriority.high => ('High', const Color(0xFFEF4444)),
    };

    return Container(
      margin: const EdgeInsets.only(bottom: 10),
      decoration: BoxDecoration(
        color: cardBg,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: border),
        boxShadow: <BoxShadow>[
          BoxShadow(
            color: Colors.black.withValues(alpha: isDark ? 0.2 : 0.04),
            blurRadius: 8,
            offset: const Offset(0, 2),
          ),
        ],
      ),
      child: InkWell(
        borderRadius: BorderRadius.circular(12),
        onTap: () => _edit(task),
        child: Padding(
          padding: const EdgeInsets.all(14),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: <Widget>[
              Row(
                children: <Widget>[
                  Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 9,
                      vertical: 4,
                    ),
                    decoration: BoxDecoration(
                      color: pillColor.withValues(alpha: 0.14),
                      borderRadius: BorderRadius.circular(999),
                    ),
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: <Widget>[
                        Container(
                          width: 6,
                          height: 6,
                          decoration: BoxDecoration(
                            color: pillColor,
                            shape: BoxShape.circle,
                          ),
                        ),
                        const SizedBox(width: 6),
                        Text(
                          pillLabel,
                          style: TextStyle(
                            color: pillColor,
                            fontSize: 11.5,
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                      ],
                    ),
                  ),
                  const Spacer(),
                  PopupMenuButton<String>(
                    tooltip: 'Card actions',
                    padding: EdgeInsets.zero,
                    icon: Icon(
                      Icons.more_horiz_rounded,
                      size: 18,
                      color: scheme.onSurfaceVariant,
                    ),
                    onSelected: (value) {
                      if (value == 'todo') {
                        _moveTaskToStage(task, _BoardStage.todo);
                      } else if (value == 'progress') {
                        _moveTaskToStage(task, _BoardStage.inProgress);
                      } else if (value == 'done') {
                        _moveTaskToStage(task, _BoardStage.done);
                      } else if (value == 'breakdown') {
                        _breakDown(task);
                      } else if (value == 'edit') {
                        _edit(task);
                      } else if (value == 'delete') {
                        _confirmDelete(task);
                      }
                    },
                    itemBuilder: (_) => <PopupMenuEntry<String>>[
                      if (stage != _BoardStage.todo)
                        const PopupMenuItem(
                          value: 'todo',
                          child: Text('Move to To do'),
                        ),
                      if (stage != _BoardStage.inProgress)
                        const PopupMenuItem(
                          value: 'progress',
                          child: Text('Move to In Progress'),
                        ),
                      if (stage != _BoardStage.done)
                        const PopupMenuItem(
                          value: 'done',
                          child: Text('Move to Done'),
                        ),
                      const PopupMenuDivider(),
                      const PopupMenuItem(
                        value: 'breakdown',
                        child: Text('Break down with AI'),
                      ),
                      const PopupMenuItem(
                        value: 'edit',
                        child: Text('Edit task'),
                      ),
                      const PopupMenuItem(
                        value: 'delete',
                        child: Text('Delete'),
                      ),
                    ],
                  ),
                ],
              ),
              const SizedBox(height: 10),
              Text(
                task.title,
                maxLines: 2,
                overflow: TextOverflow.ellipsis,
                style: theme.textTheme.titleSmall?.copyWith(
                  fontWeight: FontWeight.w700,
                  decoration: task.isCompleted
                      ? TextDecoration.lineThrough
                      : null,
                ),
              ),
              if (task.notes.trim().isNotEmpty) ...<Widget>[
                const SizedBox(height: 4),
                Text(
                  task.notes.trim(),
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                  style: theme.textTheme.bodySmall?.copyWith(
                    color: scheme.onSurfaceVariant,
                  ),
                ),
              ],
              if (task.course.trim().isNotEmpty) ...<Widget>[
                const SizedBox(height: 10),
                Row(
                  children: <Widget>[
                    Icon(
                      Icons.folder_outlined,
                      size: 14,
                      color: scheme.onSurfaceVariant,
                    ),
                    const SizedBox(width: 5),
                    Expanded(
                      child: Text(
                        task.course.trim(),
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: theme.textTheme.labelSmall?.copyWith(
                          color: scheme.onSurfaceVariant,
                          fontWeight: FontWeight.w500,
                        ),
                      ),
                    ),
                  ],
                ),
              ],
              const SizedBox(height: 12),
              Row(
                children: <Widget>[
                  Icon(
                    Icons.flag_outlined,
                    size: 14,
                    color: task.isOverdue
                        ? scheme.error
                        : scheme.onSurfaceVariant,
                  ),
                  const SizedBox(width: 5),
                  Text(
                    task.dueDate == null
                        ? 'No date'
                        : formatTaskDate(task.dueDate!),
                    style: theme.textTheme.labelSmall?.copyWith(
                      color: task.isOverdue
                          ? scheme.error
                          : scheme.onSurfaceVariant,
                      fontWeight: FontWeight.w500,
                    ),
                  ),
                  const Spacer(),
                  Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 8,
                      vertical: 3,
                    ),
                    decoration: BoxDecoration(
                      color: prioColor.withValues(alpha: 0.14),
                      borderRadius: BorderRadius.circular(6),
                    ),
                    child: Text(
                      prioLabel,
                      style: TextStyle(
                        color: prioColor,
                        fontSize: 11,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                  ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildCalendarView(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final tasks = _sortedVisibleTasks();
    final undated = tasks.where((t) => t.dueDate == null).toList();
    final dated = tasks.where((t) => t.dueDate != null).toList();

    final groups = <String, List<Task>>{};
    for (final task in dated) {
      final d = task.dueDate!.toLocal();
      final key =
          '${d.year}-${d.month.toString().padLeft(2, '0')}-${d.day.toString().padLeft(2, '0')}';
      (groups[key] ??= <Task>[]).add(task);
    }
    final keys = groups.keys.toList()..sort();

    return Container(
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: scheme.surface,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: scheme.outlineVariant),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: <Widget>[
          if (tasks.isEmpty)
            Padding(
              padding: const EdgeInsets.all(24),
              child: Text(
                'No tasks to show on the calendar.',
                style: Theme.of(context).textTheme.bodySmall
                    ?.copyWith(color: scheme.onSurfaceVariant),
              ),
            ),
          for (final key in keys) ...[
            Padding(
              padding: const EdgeInsets.symmetric(vertical: 8),
              child: Text(
                key,
                style: Theme.of(context).textTheme.titleSmall?.copyWith(
                  fontWeight: FontWeight.w700,
                  color: scheme.primary,
                ),
              ),
            ),
            for (final task in groups[key]!) _calendarTile(context, task),
          ],
          if (undated.isNotEmpty) ...[
            Padding(
              padding: const EdgeInsets.symmetric(vertical: 8),
              child: Text(
                'No due date',
                style: Theme.of(context).textTheme.titleSmall?.copyWith(
                  fontWeight: FontWeight.w700,
                  color: scheme.onSurfaceVariant,
                ),
              ),
            ),
            for (final task in undated) _calendarTile(context, task),
          ],
        ],
      ),
    );
  }

  Widget _calendarTile(BuildContext context, Task task) {
    final scheme = Theme.of(context).colorScheme;
    return Card(
      margin: const EdgeInsets.only(bottom: 6),
      child: ListTile(
        leading: Checkbox(
          value: task.isCompleted,
          onChanged: (_) => _toggle(task),
        ),
        title: Text(
          task.title,
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
          style: TextStyle(
            decoration: task.isCompleted ? TextDecoration.lineThrough : null,
          ),
        ),
        subtitle: task.dueDate == null
            ? null
            : Text(
                formatTaskDate(task.dueDate!),
                style: TextStyle(color: task.isOverdue ? scheme.error : null),
              ),
        trailing: IconButton(
          tooltip: 'Edit',
          icon: const Icon(Icons.edit_outlined),
          onPressed: () => _edit(task),
        ),
        onTap: () => _edit(task),
      ),
    );
  }

  List<Widget> _buildGroupedTasks(BuildContext context) {
    final tasks = _sortedVisibleTasks();
    if (_store.tasks.isEmpty) {
      return [
        Container(
          padding: const EdgeInsets.all(24),
          decoration: BoxDecoration(
            color: Theme.of(context).colorScheme.surface,
            borderRadius: BorderRadius.circular(12),
            border: Border.all(
              color: Theme.of(context).colorScheme.outlineVariant,
            ),
          ),
          child: AppEmptyState(
            icon: Icons.task_alt_rounded,
            title: 'A clear task list',
            message: 'Use the New task button to capture something in plain language.',
            action: FilledButton.icon(
              onPressed: _quickAdd,
              icon: const Icon(Icons.add_rounded),
              label: const Text('Add your first task'),
            ),
          ),
        ),
      ];
    }
    if (tasks.isEmpty) {
      return [
        Container(
          padding: const EdgeInsets.all(24),
          decoration: BoxDecoration(
            color: Theme.of(context).colorScheme.surface,
            borderRadius: BorderRadius.circular(12),
            border: Border.all(
              color: Theme.of(context).colorScheme.outlineVariant,
            ),
          ),
          child: AppEmptyState(
            compact: true,
            icon: Icons.filter_alt_off_outlined,
            title: 'No matching tasks',
            message: 'Try a different search or clear the active filter.',
            action: OutlinedButton(
              onPressed: () {
                _search.clear();
                _store.clearFilters();
                setState(() {});
              },
              child: const Text('Clear filters'),
            ),
          ),
        ),
      ];
    }

    final groups = <String, List<Task>>{};
    final colors = <String, Color>{};

    if (_groupBy == _TaskGrouping.status) {
      groups['Pending'] = <Task>[];
      groups['In Progress'] = <Task>[];
      groups['Completed'] = <Task>[];
      colors['Pending'] = Ds.trustBlue;
      colors['In Progress'] = Ds.warningAmber;
      colors['Completed'] = Ds.accentGreen;

      for (final t in tasks) {
        switch (_stageFor(t)) {
          case _BoardStage.todo:
            groups['Pending']!.add(t);
          case _BoardStage.inProgress:
            groups['In Progress']!.add(t);
          case _BoardStage.done:
            groups['Completed']!.add(t);
        }
      }
    } else if (_groupBy == _TaskGrouping.priority) {
      groups['High Priority'] = <Task>[];
      groups['Medium Priority'] = <Task>[];
      groups['Low Priority'] = <Task>[];
      colors['High Priority'] = Ds.dangerRed;
      colors['Medium Priority'] = Ds.warningAmber;
      colors['Low Priority'] = Ds.trustBlue;

      for (final t in tasks) {
        switch (t.priority) {
          case TaskPriority.high:
            groups['High Priority']!.add(t);
          case TaskPriority.medium:
            groups['Medium Priority']!.add(t);
          case TaskPriority.low:
            groups['Low Priority']!.add(t);
        }
      }
    } else {
      for (final t in tasks) {
        final key = t.course.trim().isEmpty ? 'General' : t.course.trim();
        (groups[key] ??= <Task>[]).add(t);
        colors[key] = Ds.trustBlue;
      }
    }

    final out = <Widget>[];
    groups.forEach((name, items) {
      if (items.isEmpty) return;
      out.add(
        _buildTaskGroup(context, name, colors[name] ?? Ds.trustBlue, items),
      );
      out.add(const SizedBox(height: 16));
    });
    return out;
  }

  Widget _buildTaskGroup(
    BuildContext context,
    String name,
    Color accent,
    List<Task> items,
  ) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final isDark = scheme.brightness == Brightness.dark;
    final border = isDark ? Ds.borderDark : scheme.outlineVariant;
    final bg = isDark ? Ds.surfaceDark : scheme.surface;
    final collapsed = _collapsed.contains(name);

    final header = InkWell(
      onTap: () => setState(() {
        collapsed ? _collapsed.remove(name) : _collapsed.add(name);
      }),
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
        child: Row(
          children: [
            Icon(
              collapsed
                  ? Icons.chevron_right_rounded
                  : Icons.expand_more_rounded,
              size: 20,
              color: scheme.onSurfaceVariant,
            ),
            const SizedBox(width: 6),
            Text(
              name,
              style: theme.textTheme.titleSmall?.copyWith(
                fontWeight: FontWeight.w700,
              ),
            ),
            const SizedBox(width: 8),
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
              decoration: BoxDecoration(
                color: accent.withValues(alpha: 0.12),
                borderRadius: BorderRadius.circular(Ds.rLg),
              ),
              child: Text(
                '${items.length}',
                style: Ds.captionStrong.copyWith(color: accent),
              ),
            ),
          ],
        ),
      ),
    );

    final addTask = InkWell(
      onTap: _quickAdd,
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
        child: Row(
          children: [
            Icon(Icons.add_rounded, size: 20, color: scheme.onSurfaceVariant),
            const SizedBox(width: 8),
            Text(
              'Add task',
              style: theme.textTheme.bodyMedium?.copyWith(
                color: scheme.onSurfaceVariant,
              ),
            ),
          ],
        ),
      ),
    );

    return Container(
      decoration: BoxDecoration(
        color: bg,
        borderRadius: BorderRadius.circular(Ds.rXl),
        border: Border.all(color: border),
      ),
      clipBehavior: Clip.antiAlias,
      child: LayoutBuilder(
        builder: (context, constraints) {
          // Keep the table on one grid down to tablet widths; only phones drop
          // to stacked cards. Below the table's minimum width the whole table
          // scrolls horizontally instead of squeezing its columns.
          final compact =
              constraints.maxWidth < _TaskTableLayout.compactBreakpoint;
          final viewportWidth = constraints.maxWidth;

          final table = Column(
            children: [
              if (!compact) _tableHeader(),
              if (!compact) Divider(height: 1, color: border),
              for (var i = 0; i < items.length; i++) ...[
                compact
                    ? _compactTaskTile(context, items[i])
                    : _taskRow(context, items[i]),
                if (i < items.length - 1)
                  Divider(
                    height: 1,
                    indent: _TaskTableLayout.horizontalPadding,
                    endIndent: _TaskTableLayout.horizontalPadding,
                    color: border.withValues(alpha: 0.6),
                  ),
              ],
              Divider(height: 1, color: border),
              addTask,
            ],
          );

          return IntrinsicHeight(
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Container(width: _TaskTableLayout.rail, color: accent),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      header,
                      if (!collapsed) ...[
                        Divider(height: 1, color: border),
                        if (compact)
                          table
                        else
                          _TaskTableScroller(
                            viewportWidth: viewportWidth,
                            child: table,
                          ),
                      ],
                    ],
                  ),
                ),
              ],
            ),
          );
        },
      ),
    );
  }

  Widget _tableHeader() {
    return const _TaskTableGridRow(
      verticalPadding: 8,
      name: Text('Task Name', style: Ds.labelStrong),
      project: Text('Project', style: Ds.labelStrong),
      status: Text('Status', style: Ds.labelStrong),
      priority: Text('Priority', style: Ds.labelStrong),
      due: Text('Due Date', style: Ds.labelStrong),
      actions: SizedBox.shrink(),
    );
  }

  Widget _taskRow(BuildContext context, Task task) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final isDark = scheme.brightness == Brightness.dark;
    final overdue = task.isOverdue;
    final statusColor = _taskStatusColor(task, isDark);

    return InkWell(
      onTap: () => _edit(task),
      child: _TaskTableGridRow(
        leading: SizedBox(
          width: AppSizes.touchTarget,
          height: AppSizes.touchTarget,
          child: Checkbox(
            value: task.isCompleted,
            onChanged: (_) => _toggle(task),
            side: BorderSide(color: scheme.outlineVariant),
          ),
        ),
        name: Text(
          task.title,
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
          style: theme.textTheme.bodyMedium?.copyWith(
            fontWeight: FontWeight.w500,
            decoration: task.isCompleted ? TextDecoration.lineThrough : null,
            color: task.isCompleted
                ? scheme.onSurfaceVariant
                : scheme.onSurface,
          ),
        ),
        project: Text(
          task.course.isEmpty ? '—' : task.course,
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
          style: Ds.small.copyWith(color: scheme.onSurfaceVariant),
        ),
        status: Align(
          alignment: Alignment.centerLeft,
          child: StatusBadge(
            label: _taskStatusLabel(task),
            color: _taskStatusFillColor(task),
            icon: _taskStatusIcon(task),
            filled: true,
          ),
        ),
        priority: Align(
          alignment: Alignment.centerLeft,
          child: PriorityBadge.task(
            label: task.priority.label,
            color: _taskPriorityColor(task.priority, isDark),
          ),
        ),
        due: Text(
          task.dueDate == null ? '—' : _fmtDate(task.dueDate!),
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
          style: Ds.captionStrong.copyWith(
            color: overdue ? statusColor : scheme.onSurfaceVariant,
            fontFeatures: const [FontFeature.tabularFigures()],
          ),
        ),
        actions: _taskMenu(context, task),
      ),
    );
  }

  String _taskStatusLabel(Task task) {
    if (task.isCompleted) return 'Done';
    if (task.isOverdue) return 'Overdue';
    if (_isInProgress(task)) return 'In Progress';
    return 'To do';
  }

  IconData _taskStatusIcon(Task task) {
    if (task.isCompleted) return Icons.check_circle_outline_rounded;
    if (task.isOverdue) return Icons.warning_amber_rounded;
    if (_isInProgress(task)) return Icons.timelapse_rounded;
    return Icons.radio_button_unchecked_rounded;
  }

  Color _taskStatusColor(Task task, bool isDark) {
    if (task.isCompleted) {
      return isDark ? Ds.successOnDark : Ds.accentGreen;
    }
    if (task.isOverdue) {
      return isDark ? Ds.dangerOnDark : Ds.dangerRed;
    }
    if (_isInProgress(task)) {
      return isDark ? Ds.warningOnDark : Ds.warningAmber;
    }
    return isDark ? Ds.primaryOnDark : Ds.trustBlue;
  }

  Color _taskStatusFillColor(Task task) {
    if (task.isCompleted) return Ds.accentGreen;
    if (task.isOverdue) return Ds.dangerRed;
    if (_isInProgress(task)) return Ds.warningAmber;
    return Ds.trustBlue;
  }

  Color _taskPriorityColor(TaskPriority priority, bool isDark) {
    return switch (priority) {
      TaskPriority.low => isDark ? Ds.primaryOnDark : Ds.trustBlue,
      TaskPriority.medium => isDark ? Ds.warningOnDark : Ds.warningAmber,
      TaskPriority.high => isDark ? Ds.dangerOnDark : Ds.dangerRed,
    };
  }

  Widget _metaText(
    BuildContext context, {
    required IconData icon,
    required String text,
    required Color color,
    bool emphasize = false,
  }) {
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: <Widget>[
        Icon(icon, size: AppSizes.iconSm, color: color),
        const SizedBox(width: AppSpacing.xxs),
        Flexible(
          child: Text(
            text,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: Ds.small.copyWith(
              color: color,
              fontWeight: emphasize ? FontWeight.w600 : FontWeight.w400,
            ),
          ),
        ),
      ],
    );
  }

  Widget _taskMenu(BuildContext context, Task task) {
    final scheme = Theme.of(context).colorScheme;
    final stage = _stageFor(task);
    return PopupMenuButton<String>(
      iconSize: AppSizes.iconMd,
      padding: const EdgeInsets.all(AppSpacing.md),
      icon: Icon(Icons.more_horiz_rounded, color: scheme.onSurfaceVariant),
      onSelected: (v) {
        if (v == 'edit') _edit(task);
        if (v == 'delete') _confirmDelete(task);
        if (v == 'breakdown') _breakDown(task);
        if (v == 'progress') _moveTaskToStage(task, _BoardStage.inProgress);
        if (v == 'todo') _moveTaskToStage(task, _BoardStage.todo);
      },
      itemBuilder: (_) => [
        if (stage != _BoardStage.inProgress)
          const PopupMenuItem(
            value: 'progress',
            child: Text('Move to In Progress'),
          ),
        if (stage != _BoardStage.todo)
          const PopupMenuItem(value: 'todo', child: Text('Move to To do')),
        const PopupMenuItem(value: 'edit', child: Text('Edit')),
        const PopupMenuItem(value: 'breakdown', child: Text('Break down')),
        const PopupMenuItem(value: 'delete', child: Text('Delete')),
      ],
    );
  }

  Widget _compactTaskTile(BuildContext context, Task task) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final isDark = scheme.brightness == Brightness.dark;
    final overdue = task.isOverdue;
    final statusColor = _taskStatusColor(task, isDark);

    return InkWell(
      onTap: () => _edit(task),
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 12),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            SizedBox(
              width: AppSizes.touchTarget,
              height: AppSizes.touchTarget,
              child: Checkbox(
                value: task.isCompleted,
                onChanged: (_) => _toggle(task),
                side: BorderSide(color: scheme.outlineVariant),
              ),
            ),
            const SizedBox(width: AppSpacing.xs),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    task.title,
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                    style: theme.textTheme.titleSmall?.copyWith(
                      color: task.isCompleted
                          ? scheme.onSurfaceVariant
                          : scheme.onSurface,
                      decoration: task.isCompleted
                          ? TextDecoration.lineThrough
                          : null,
                    ),
                  ),
                  if (task.course.isNotEmpty) ...[
                    const SizedBox(height: AppSpacing.xxs),
                    _metaText(
                      context,
                      icon: Icons.school_outlined,
                      text: task.course,
                      color: scheme.onSurfaceVariant,
                    ),
                  ],
                  const SizedBox(height: AppSpacing.sm),
                  Wrap(
                    alignment: WrapAlignment.spaceBetween,
                    spacing: AppSpacing.md,
                    runSpacing: AppSpacing.xs,
                    crossAxisAlignment: WrapCrossAlignment.center,
                    children: [
                      StatusBadge(
                        label: _taskStatusLabel(task),
                        color: _taskStatusFillColor(task),
                        icon: _taskStatusIcon(task),
                        filled: true,
                      ),
                      PriorityBadge.task(
                        label: task.priority.label,
                        color: _taskPriorityColor(task.priority, isDark),
                      ),
                      if (task.dueDate != null)
                        _metaText(
                          context,
                          icon: Icons.event_outlined,
                          text: _fmtDate(task.dueDate!),
                          color: overdue
                              ? statusColor
                              : scheme.onSurfaceVariant,
                          emphasize: overdue,
                        ),
                    ],
                  ),
                ],
              ),
            ),
            _taskMenu(context, task),
          ],
        ),
      ),
    );
  }

  String _fmtDate(DateTime d) {
    const m = [
      'Jan',
      'Feb',
      'Mar',
      'Apr',
      'May',
      'Jun',
      'Jul',
      'Aug',
      'Sep',
      'Oct',
      'Nov',
      'Dec',
    ];
    return '${m[d.month - 1]} ${d.day}';
  }
}

abstract final class _TaskTableLayout {
  static const double rail = 4;
  static const double horizontalPadding = 14;
  static const double checkboxWidth = AppSizes.touchTarget;
  static const double statusWidth = 128;
  static const double priorityWidth = 80;
  static const double dueWidth = 88;
  static const double actionsWidth = AppSizes.touchTarget;
  static const double tightGap = AppSpacing.sm;
  static const double columnGap = AppSpacing.lg;
  static const int nameFlex = 4;
  static const int projectFlex = 2;

  /// Below this width the table scrolls horizontally instead of squeezing the
  /// fixed status, priority and due-date columns.
  static const double minWidth = 860;

  /// Phones use stacked task cards; tablets keep the table. The value is the
  /// content width after the group's 1px borders, not the screen width.
  static const double compactBreakpoint = 700;
}

class _TaskTableGridRow extends StatelessWidget {
  const _TaskTableGridRow({
    required this.name,
    required this.project,
    required this.status,
    required this.priority,
    required this.due,
    required this.actions,
    this.leading = const SizedBox.shrink(),
    this.verticalPadding = 10,
  });

  final Widget leading;
  final Widget name;
  final Widget project;
  final Widget status;
  final Widget priority;
  final Widget due;
  final Widget actions;
  final double verticalPadding;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: EdgeInsets.symmetric(
        horizontal: _TaskTableLayout.horizontalPadding,
        vertical: verticalPadding,
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.center,
        children: <Widget>[
          SizedBox(width: _TaskTableLayout.checkboxWidth, child: leading),
          const SizedBox(width: _TaskTableLayout.tightGap),
          Expanded(flex: _TaskTableLayout.nameFlex, child: name),
          const SizedBox(width: _TaskTableLayout.columnGap),
          Expanded(flex: _TaskTableLayout.projectFlex, child: project),
          const SizedBox(width: _TaskTableLayout.columnGap),
          SizedBox(width: _TaskTableLayout.statusWidth, child: status),
          const SizedBox(width: _TaskTableLayout.columnGap),
          SizedBox(width: _TaskTableLayout.priorityWidth, child: priority),
          const SizedBox(width: _TaskTableLayout.columnGap),
          SizedBox(width: _TaskTableLayout.dueWidth, child: due),
          const SizedBox(width: _TaskTableLayout.tightGap),
          SizedBox(width: _TaskTableLayout.actionsWidth, child: actions),
        ],
      ),
    );
  }
}

/// Horizontal fallback for tablets: keeps every column at its designed width
/// and exposes a scrollbar instead of allowing cells to overlap.
class _TaskTableScroller extends StatefulWidget {
  const _TaskTableScroller({required this.viewportWidth, required this.child});

  final double viewportWidth;
  final Widget child;

  @override
  State<_TaskTableScroller> createState() => _TaskTableScrollerState();
}

class _TaskTableScrollerState extends State<_TaskTableScroller> {
  final ScrollController _controller = ScrollController();

  bool get _overflows => widget.viewportWidth < _TaskTableLayout.minWidth;

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final width = _overflows ? _TaskTableLayout.minWidth : widget.viewportWidth;
    return Scrollbar(
      controller: _controller,
      thumbVisibility: _overflows,
      thickness: 6,
      radius: const Radius.circular(3),
      scrollbarOrientation: ScrollbarOrientation.bottom,
      child: SingleChildScrollView(
        controller: _controller,
        scrollDirection: Axis.horizontal,
        padding: EdgeInsets.only(bottom: _overflows ? 8 : 0),
        child: SizedBox(width: width, child: widget.child),
      ),
    );
  }
}

