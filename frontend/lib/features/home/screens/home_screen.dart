import 'package:flutter/material.dart';

import '../../../core/routing/app_router.dart';
import '../../../core/theme/app_spacing.dart';
import '../../../core/widgets/app_button.dart';
import '../../../core/widgets/app_card.dart';
import '../../../core/widgets/app_dialog.dart';
import '../../../core/widgets/app_empty_state.dart';
import '../../../core/widgets/app_error_state.dart';
import '../../../core/widgets/app_loading.dart';
import '../../../core/widgets/app_section_header.dart';
import '../../../core/widgets/app_snackbar.dart';
import '../../../core/widgets/app_text_field.dart';
import '../../../core/widgets/level_up_toast.dart';
import '../../../core/widgets/toast_box.dart';
import '../../authentication/data/auth_service.dart';
import '../../authentication/data/session_store.dart';
import '../../profile/data/avatar_store.dart';
import '../../profile/widgets/profile_sheet.dart';
import '../../reminders/widgets/reminder_host.dart';
import '../data/api_task_repository.dart';
import '../data/gamification.dart';
import '../data/task_store.dart';
import '../data/task_validation.dart';
import '../models/task.dart';
import '../widgets/achievements_dialog.dart';
import '../widgets/dashboard_header.dart';
import '../widgets/task_card.dart';
import '../widgets/task_editor.dart';
import '../widgets/task_filter_bar.dart';

class HomeScreen extends StatefulWidget {
  const HomeScreen({
    super.key,
    required this.ownerId,
    this.displayName,
    this.session,
    this.store,
    this.avatarStore,
    this.onOpenAssistant,
    this.onOpenProfile,
  });

  final String ownerId;
  final String? displayName;
  final Session? session;
  final TaskStore? store;
  final AvatarStore? avatarStore;
  final VoidCallback? onOpenAssistant;
  final VoidCallback? onOpenProfile;

  @override
  State<HomeScreen> createState() => _HomeScreenState();
}

class _HomeScreenState extends State<HomeScreen> {
  final TextEditingController _search = TextEditingController();
  late final TaskStore _store;
  late final bool _ownsStore;

  @override
  void initState() {
    super.initState();
    _ownsStore = widget.store == null;
    _store = widget.store ??
        TaskStore(
          repository: ApiTaskRepository(token: widget.session?.token ?? ''),
          ownerId: widget.ownerId,
        );
    _store.addListener(_handleStoreChanged);
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) _store.load();
    });
  }

  @override
  void dispose() {
    _store.removeListener(_handleStoreChanged);
    if (_ownsStore) _store.dispose();
    _search.dispose();
    super.dispose();
  }

  void _handleStoreChanged() {
    if (mounted) setState(() {});
  }

  void _showSnack(
    String message, {
    AppSnackType type = AppSnackType.info,
    SnackBarAction? action,
  }) {
    AppSnackBar.show(context, message, type: type, action: action);
  }

  Future<void> _createTask() async {
    final draft = await showModalBottomSheet<TaskDraft>(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      builder: (_) => TaskEditor(
        existingTags: _store.allTags,
        existingCourses: _store.allCourses,
      ),
    );
    if (draft == null || !mounted) return;

    try {
      final saved = await _store.addTask(draft);
      if (!mounted) return;
      if (saved) {
        _showSnack('Task created.', type: AppSnackType.success);
      } else {
        _showSnack(
          _store.error ?? 'Could not create the task.',
          type: AppSnackType.error,
        );
      }
    } on TaskValidationException catch (err) {
      if (mounted) _showSnack(err.message, type: AppSnackType.error);
    }
  }

  Future<void> _editTask(Task task) async {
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
      if (saved) {
        _showSnack('Task updated.', type: AppSnackType.success);
      } else {
        _showSnack(
          _store.error ?? 'Could not update the task.',
          type: AppSnackType.error,
        );
      }
    } on TaskValidationException catch (err) {
      if (mounted) _showSnack(err.message, type: AppSnackType.error);
    }
  }

  Future<void> _toggleTask(Task task) async {
    final xpGain = !task.isCompleted && !task.xpAwarded
        ? Gamification.xpByPriority[task.priority] ?? 0
        : 0;
    final wasCompleted = task.isCompleted;

    final oldLevel = _store.levelProgress.level;
    final oldAchievements = _store.achievements.toSet();

    final saved = await _store.toggleCompletion(task.id);
    if (!mounted) return;

    if (!saved) {
      _showSnack(
        _store.error ?? 'Could not update the task.',
        type: AppSnackType.error,
      );
      return;
    }

    if (wasCompleted) {
      _showSnack('Task reopened. Earned XP is kept.', type: AppSnackType.info);
      return;
    }

    final newLevel = Gamification.levelForXp(
      Gamification.totalXp(_store.tasks),
    );
    final newAchievements = _store.achievements.toSet();
    final newUnlocked = newAchievements.difference(oldAchievements);
    final leveledUp = newLevel > oldLevel;

    if (leveledUp) {
      LevelUpToast.show(context, level: newLevel);
    }

    for (final achievement in newUnlocked) {
      ToastBox.success(
        context,
        message: 'Achievement unlocked: ${achievement.title}',
        duration: const Duration(seconds: 5),
      );
    }

    _showSnack(
      xpGain > 0 ? 'Task completed · +$xpGain XP' : 'Task completed.',
      type: AppSnackType.success,
      action: SnackBarAction(
        label: 'Undo',
        onPressed: () async {
          final restored = await _store.toggleCompletion(task.id);
          if (!mounted) return;
          _showSnack(
            restored
                ? 'Completion undone. Earned XP is kept.'
                : _store.error ?? 'Could not undo the change.',
            type: restored ? AppSnackType.info : AppSnackType.error,
          );
        },
      ),
    );
  }

  Future<void> _deleteTask(Task task) async {
    final confirmed = await showAppConfirmDialog(
      context,
      title: 'Delete task?',
      message: '"${task.title}" will be removed from this device.',
      confirmLabel: 'Delete',
      destructive: true,
      icon: Icons.delete_outline_rounded,
    );
    if (!confirmed || !mounted) return;

    final saved = await _store.deleteTask(task.id);
    if (!mounted) return;
    if (!saved) {
      _showSnack(
        _store.error ?? 'Could not delete the task.',
        type: AppSnackType.error,
      );
      return;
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
  }

  Future<void> _clearAllTasks() async {
    final confirmed = await showAppConfirmDialog(
      context,
      title: 'Remove all local tasks?',
      message:
          'Every task stored on this device will be permanently deleted. '
          'This cannot be undone.',
      confirmLabel: 'Remove all',
      destructive: true,
      icon: Icons.delete_sweep_outlined,
    );
    if (!confirmed || !mounted) return;

    final cleared = await _store.clearAll();
    if (!mounted) return;
    _showSnack(
      cleared
          ? 'All local tasks were removed.'
          : _store.error ?? 'Could not remove local tasks.',
      type: cleared ? AppSnackType.success : AppSnackType.error,
    );
  }

  Future<void> _signOut() async {
    try {
      await AuthService().logout();
    } on SessionException catch (err) {
      if (mounted) _showSnack(err.message, type: AppSnackType.error);
      return;
    }
    if (!mounted) return;
    Navigator.of(context)
        .pushNamedAndRemoveUntil(AppRoutes.login, (route) => false);
  }

  void _openLogin() {
    Navigator.pushNamed(context, AppRoutes.login);
  }

  void _openAssistant() {
    if (widget.onOpenAssistant != null) {
      widget.onOpenAssistant!();
      return;
    }
    final session = widget.session;
    if (session == null) {
      _showSnack(
        'Sign in to use the AI assistant.',
        action: SnackBarAction(label: 'Sign in', onPressed: _openLogin),
      );
      return;
    }
    Navigator.pushNamed(
      context,
      AppRoutes.assistant,
      arguments: AssistantArgs(session: session),
    );
  }

  void _showAchievements() {
    showAchievementsDialog(context, achievements: _store.achievements);
  }

  void _showProfile() {
    if (widget.onOpenProfile != null) {
      widget.onOpenProfile!();
      return;
    }
    showProfileSheet(
      context,
      store: _store,
      session: widget.session,
      displayName: widget.displayName,
      onAchievements: _showAchievements,
      onAssistant: _openAssistant,
      onClearTasks: _clearAllTasks,
      onSignOut: _signOut,
      onSignIn: _openLogin,
    );
  }

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final bool isWide = MediaQuery.sizeOf(context).width >= 1040;

    return Scaffold(
      backgroundColor: scheme.surfaceContainerLowest,
      floatingActionButton: isWide
          ? null
          : FloatingActionButton.extended(
              heroTag: 'home-new-task-fab',
              onPressed: _createTask,
              icon: const Icon(Icons.add_rounded, size: 20),
              label: const Text(
                'New task',
                style: TextStyle(fontWeight: FontWeight.w600),
              ),
            ),
      body: SafeArea(
        bottom: false,
        child: _buildBody(context, isWide: isWide),
      ),
    );
  }

  Widget _buildBody(BuildContext context, {required bool isWide}) {
    if (_store.isLoading && !_store.hasLoaded) {
      return const SingleChildScrollView(
        padding: EdgeInsets.all(AppSpacing.xl),
        child: DashboardSkeleton(),
      );
    }

    final int totalCount = _store.tasks.length;
    final int completedCount =
        _store.tasks.where((t) => t.isCompleted).length;
    final int pendingCount = totalCount - completedCount;
    final int overdueCount = _store.tasks
        .where(
          (t) =>
              !t.isCompleted &&
              t.dueDate != null &&
              t.dueDate!.isBefore(DateTime.now()),
        )
        .length;
    final double completionRate =
        totalCount == 0 ? 0.0 : completedCount / totalCount;

    return SingleChildScrollView(
      padding: EdgeInsets.fromLTRB(
        isWide ? 28 : AppSpacing.lg,
        isWide ? 24 : AppSpacing.md,
        isWide ? 28 : AppSpacing.lg,
        96,
      ),
      child: Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 1280),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: <Widget>[
              if (isWide) ...<Widget>[
                _buildDesktopHeader(context),
                const SizedBox(height: 20),
                Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: <Widget>[
                    // MAIN COLUMN
                    Expanded(
                      flex: 7,
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: <Widget>[
                          _buildSummaryBanner(
                            context,
                            pendingCount: pendingCount,
                            completionRate: completionRate,
                          ),
                          const SizedBox(height: 16),
                          _buildKpiRow(
                            context,
                            pendingCount: pendingCount,
                            overdueCount: overdueCount,
                            completedCount: completedCount,
                            completionRate: completionRate,
                          ),
                          const SizedBox(height: 20),
                          _buildTaskWorkspaceCard(context),
                        ],
                      ),
                    ),
                    const SizedBox(width: 24),

                    // RIGHT RAIL
                    SizedBox(
                      width: 320,
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: <Widget>[
                          _buildMomentumCard(
                            context,
                            completedCount: completedCount,
                            totalCount: totalCount,
                          ),
                          if (_store.upcomingReminders.isNotEmpty) ...<Widget>[
                            const SizedBox(height: 16),
                            ReminderSection(
                              store: _store,
                              onOpenTask: _editTask,
                              onViewAll: () =>
                                  Navigator.of(context).pushNamed(
                                AppRoutes.reminders,
                                arguments: RemindersArgs(
                                  store: _store,
                                  session: widget.session,
                                ),
                              ),
                            ),
                          ],
                          const SizedBox(height: 16),
                          _buildQuickActionsCard(context),
                        ],
                      ),
                    ),
                  ],
                ),
              ] else ...<Widget>[
                DashboardHeader(
                  store: _store,
                  displayName: widget.displayName,
                  avatarStore: widget.avatarStore,
                  onAchievements: _showAchievements,
                  onProfile: _showProfile,
                ),
                if (_store.upcomingReminders.isNotEmpty) ...<Widget>[
                  const SizedBox(height: AppSpacing.lg),
                  ReminderSection(
                    store: _store,
                    onOpenTask: _editTask,
                    onViewAll: () => Navigator.of(context).pushNamed(
                      AppRoutes.reminders,
                      arguments: RemindersArgs(
                        store: _store,
                        session: widget.session,
                      ),
                    ),
                  ),
                ],
                const SizedBox(height: AppSpacing.lg),
                _buildTaskWorkspaceCard(context),
              ],
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildDesktopHeader(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final String name = (widget.displayName != null &&
            widget.displayName!.trim().isNotEmpty)
        ? widget.displayName!.trim()
        : (widget.session == null ? 'Guest' : widget.ownerId.split('@').first);

    return Row(
      children: <Widget>[
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: <Widget>[
              Text(
                'Good evening, $name',
                style: theme.textTheme.headlineSmall?.copyWith(
                  fontWeight: FontWeight.w700,
                  letterSpacing: -0.4,
                ),
              ),
              const SizedBox(height: 3),
              Text(
                'Track your coursework, deadlines, and local progress.',
                style: theme.textTheme.bodyMedium?.copyWith(
                  color: scheme.onSurfaceVariant,
                ),
              ),
            ],
          ),
        ),
        _HeaderIconButton(
          tooltip: 'Achievements',
          icon: Icons.emoji_events_outlined,
          onPressed: _showAchievements,
        ),
        const SizedBox(width: 8),
        _HeaderIconButton(
          tooltip: 'Profile',
          icon: Icons.person_outline_rounded,
          onPressed: _showProfile,
        ),
        const SizedBox(width: 12),
        FilledButton.icon(
          onPressed: _createTask,
          icon: const Icon(Icons.add_rounded, size: 18),
          label: const Text('New task'),
        ),
      ],
    );
  }

  Widget _buildSummaryBanner(
    BuildContext context, {
    required int pendingCount,
    required double completionRate,
  }) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final int percent = (completionRate * 100).round();

    return AppCard(
      padding: const EdgeInsets.all(20),
      child: Row(
        children: <Widget>[
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: <Widget>[
                Text(
                  'FOCUS SUMMARY',
                  style: theme.textTheme.labelSmall?.copyWith(
                    color: scheme.onSurfaceVariant,
                    fontWeight: FontWeight.w600,
                    letterSpacing: 0.9,
                  ),
                ),
                const SizedBox(height: 6),
                Text(
                  pendingCount == 0
                      ? 'All tasks completed.'
                      : '$pendingCount active task${pendingCount == 1 ? '' : 's'} remaining',
                  style: theme.textTheme.titleMedium?.copyWith(
                    fontWeight: FontWeight.w700,
                  ),
                ),
                const SizedBox(height: 4),
                Text(
                  '$percent% completion rate across your workspace',
                  style: theme.textTheme.bodySmall?.copyWith(
                    color: scheme.onSurfaceVariant,
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(width: 16),
          OutlinedButton.icon(
            onPressed: _openAssistant,
            icon: Icon(
              Icons.auto_awesome_outlined,
              size: 16,
              color: scheme.primary,
            ),
            label: const Text('Plan with AI'),
          ),
        ],
      ),
    );
  }

  Widget _buildKpiRow(
    BuildContext context, {
    required int pendingCount,
    required int overdueCount,
    required int completedCount,
    required double completionRate,
  }) {
    final scheme = Theme.of(context).colorScheme;
    return Row(
      children: <Widget>[
        Expanded(
          child: _MetricCard(
            label: 'To do',
            value: '$pendingCount',
            subtext: 'Active',
            dotColor: scheme.primary,
          ),
        ),
        const SizedBox(width: 12),
        Expanded(
          child: _MetricCard(
            label: 'Overdue',
            value: '$overdueCount',
            subtext: overdueCount > 0 ? 'Needs attention' : 'On schedule',
            dotColor: overdueCount > 0 ? scheme.error : scheme.outline,
          ),
        ),
        const SizedBox(width: 12),
        Expanded(
          child: _MetricCard(
            label: 'Completed',
            value: '$completedCount',
            subtext: '${(completionRate * 100).round()}% done',
            dotColor: const Color(0xFF10B981),
          ),
        ),
      ],
    );
  }

  Widget _buildTaskWorkspaceCard(BuildContext context) {
    return AppCard(
      padding: const EdgeInsets.all(20),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: <Widget>[
          AppSectionHeader(
            title: 'Your tasks',
            subtitle: '${_store.filteredCount} shown',
          ),
          const SizedBox(height: AppSpacing.md),
          _toolbar(context),
          if (_store.pageCount > 1) ...<Widget>[
            const SizedBox(height: AppSpacing.md),
            _pagination(context),
          ],
          if (_store.isLoading && _store.hasLoaded) ...<Widget>[
            const SizedBox(height: AppSpacing.md),
            const LinearProgressIndicator(minHeight: 2),
          ],
          if (_store.error != null) ...<Widget>[
            const SizedBox(height: AppSpacing.md),
            AppErrorBanner(
              message: _store.error!,
              onRetry: _store.retry,
              onDismiss: _store.clearError,
            ),
          ],
          const SizedBox(height: AppSpacing.md),
          ..._taskSection(context),
        ],
      ),
    );
  }

  Widget _buildMomentumCard(
    BuildContext context, {
    required int completedCount,
    required int totalCount,
  }) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final progress = _store.levelProgress;

    return AppCard(
      padding: const EdgeInsets.all(18),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: <Widget>[
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: <Widget>[
              Text(
                'Progress',
                style: theme.textTheme.titleSmall?.copyWith(
                  fontWeight: FontWeight.w600,
                ),
              ),
              Text(
                'Level ${progress.level}',
                style: theme.textTheme.labelMedium?.copyWith(
                  color: scheme.primary,
                  fontWeight: FontWeight.w600,
                ),
              ),
            ],
          ),
          const SizedBox(height: 12),
          ClipRRect(
            borderRadius: BorderRadius.circular(999),
            child: LinearProgressIndicator(
              value: progress.progress,
              minHeight: 6,
            ),
          ),
          const SizedBox(height: 8),
          Text(
            '${progress.xpIntoLevel} / ${progress.xpForNextLevel} XP to Level ${progress.level + 1}',
            style: theme.textTheme.bodySmall?.copyWith(
              color: scheme.onSurfaceVariant,
            ),
          ),
          const Divider(height: 24),
          _StatKeyValueRow(
            label: 'Completed',
            value: '$completedCount of $totalCount',
          ),
          const SizedBox(height: 8),
          _StatKeyValueRow(
            label: 'Achievements',
            value: '${_store.achievements.length} unlocked',
          ),
        ],
      ),
    );
  }

  Widget _buildQuickActionsCard(BuildContext context) {
    final theme = Theme.of(context);
    return AppCard(
      padding: const EdgeInsets.all(18),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: <Widget>[
          Text(
            'Shortcuts',
            style: theme.textTheme.titleSmall?.copyWith(
              fontWeight: FontWeight.w600,
            ),
          ),
          const SizedBox(height: 12),
          _ShortcutRow(
            icon: Icons.add_task_rounded,
            title: 'Create task',
            subtitle: 'Add deadline, course & tags',
            onTap: _createTask,
          ),
          const SizedBox(height: 8),
          _ShortcutRow(
            icon: Icons.auto_awesome_outlined,
            title: 'AI study planner',
            subtitle: 'Break down assignments',
            onTap: _openAssistant,
          ),
          const SizedBox(height: 8),
          _ShortcutRow(
            icon: Icons.notifications_none_rounded,
            title: 'Reminders',
            subtitle: '${_store.upcomingReminders.length} scheduled',
            onTap: () => Navigator.of(context).pushNamed(
              AppRoutes.reminders,
              arguments: RemindersArgs(
                store: _store,
                session: widget.session,
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _toolbar(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: <Widget>[
        AppTextField(
          controller: _search,
          onChanged: _store.setQuery,
          useFormField: false,
          hintText: 'Search tasks',
          prefixIcon: Icons.search_rounded,
          textInputAction: TextInputAction.search,
          suffixIcon: _store.query.isEmpty
              ? null
              : IconButton(
                  tooltip: 'Clear search',
                  onPressed: () {
                    _search.clear();
                    _store.setQuery('');
                  },
                  icon: const Icon(Icons.clear_rounded),
                ),
        ),
        const SizedBox(height: AppSpacing.md),
        TaskFilterBar(store: _store),
      ],
    );
  }

  List<Widget> _taskSection(BuildContext context) {
    if (_store.tasks.isEmpty) {
      return <Widget>[
        AppEmptyState(
          icon: Icons.checklist_rounded,
          title: 'No tasks yet',
          message:
              'Create your first task to start tracking progress and '
              'earning XP.',
          action: AppButton(
            label: 'Create your first task',
            icon: Icons.add_rounded,
            onPressed: _createTask,
            expand: true,
          ),
        ),
      ];
    }

    if (_store.filteredCount == 0) {
      return <Widget>[
        AppEmptyState(
          compact: true,
          icon: Icons.filter_alt_off_outlined,
          title: 'No matching tasks',
          message: 'No tasks match your search or filter.',
          action: AppButton(
            label: 'Clear filters',
            icon: Icons.filter_alt_off_rounded,
            variant: AppButtonVariant.outline,
            onPressed: () {
              _search.clear();
              _store.setQuery('');
              _store.setFilter(TaskFilter.all);
            },
          ),
        ),
      ];
    }

    final cards = _store.visibleTasks
        .map(
          (task) => TaskCard(
            task: task,
            onToggle: () => _toggleTask(task),
            onEdit: () => _editTask(task),
            onDelete: () => _deleteTask(task),
          ),
        )
        .toList(growable: false);

    return <Widget>[
      Container(
        clipBehavior: Clip.antiAlias,
        decoration: BoxDecoration(
          color: Theme.of(context).colorScheme.surface,
          borderRadius: BorderRadius.circular(AppRadius.lg),
          border: Border.all(
            color: Theme.of(context).colorScheme.outlineVariant,
          ),
        ),
        child: Column(
          children: <Widget>[
            for (var index = 0; index < cards.length; index++) ...<Widget>[
              if (index > 0)
                Divider(
                  height: 1,
                  color: Theme.of(context).colorScheme.outlineVariant,
                ),
              cards[index],
            ],
          ],
        ),
      ),
    ];
  }

  Widget _pagination(BuildContext context) {
    final theme = Theme.of(context);

    return Row(
      mainAxisAlignment: MainAxisAlignment.center,
      children: <Widget>[
        IconButton(
          tooltip: 'Previous page',
          onPressed: _store.canGoToPreviousPage ? _store.previousPage : null,
          icon: const Icon(Icons.chevron_left_rounded),
        ),
        Flexible(
          child: Text(
            'Page ${_store.page + 1} of ${_store.pageCount}',
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            textAlign: TextAlign.center,
            style: theme.textTheme.bodySmall?.copyWith(
              fontWeight: FontWeight.w600,
            ),
          ),
        ),
        IconButton(
          tooltip: 'Next page',
          onPressed: _store.canGoToNextPage ? _store.nextPage : null,
          icon: const Icon(Icons.chevron_right_rounded),
        ),
      ],
    );
  }
}

class _HeaderIconButton extends StatelessWidget {
  const _HeaderIconButton({
    required this.tooltip,
    required this.icon,
    required this.onPressed,
  });

  final String tooltip;
  final IconData icon;
  final VoidCallback onPressed;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return IconButton(
      tooltip: tooltip,
      onPressed: onPressed,
      style: IconButton.styleFrom(
        backgroundColor: scheme.surface,
        foregroundColor: scheme.onSurfaceVariant,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(8),
          side: BorderSide(color: scheme.outlineVariant),
        ),
      ),
      icon: Icon(icon, size: 19),
    );
  }
}

class _MetricCard extends StatelessWidget {
  const _MetricCard({
    required this.label,
    required this.value,
    required this.subtext,
    required this.dotColor,
  });

  final String label;
  final String value;
  final String subtext;
  final Color dotColor;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;

    return AppCard(
      padding: const EdgeInsets.all(16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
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
                label,
                style: theme.textTheme.labelMedium?.copyWith(
                  color: scheme.onSurfaceVariant,
                ),
              ),
            ],
          ),
          const SizedBox(height: 10),
          Row(
            crossAxisAlignment: CrossAxisAlignment.baseline,
            textBaseline: TextBaseline.alphabetic,
            children: <Widget>[
              Text(
                value,
                style: theme.textTheme.headlineSmall?.copyWith(
                  fontWeight: FontWeight.w700,
                ),
              ),
              const SizedBox(width: 8),
              Flexible(
                child: Text(
                  subtext,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: theme.textTheme.bodySmall?.copyWith(
                    color: scheme.onSurfaceVariant,
                  ),
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }
}

class _StatKeyValueRow extends StatelessWidget {
  const _StatKeyValueRow({
    required this.label,
    required this.value,
  });

  final String label;
  final String value;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Row(
      mainAxisAlignment: MainAxisAlignment.spaceBetween,
      children: <Widget>[
        Text(
          label,
          style: theme.textTheme.bodySmall?.copyWith(
            color: theme.colorScheme.onSurfaceVariant,
          ),
        ),
        Text(
          value,
          style: theme.textTheme.bodySmall?.copyWith(
            fontWeight: FontWeight.w600,
          ),
        ),
      ],
    );
  }
}

class _ShortcutRow extends StatelessWidget {
  const _ShortcutRow({
    required this.icon,
    required this.title,
    required this.subtitle,
    required this.onTap,
  });

  final IconData icon;
  final String title;
  final String subtitle;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;

    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(8),
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
        decoration: BoxDecoration(
          color: scheme.surfaceContainerLow,
          borderRadius: BorderRadius.circular(8),
          border: Border.all(color: scheme.outlineVariant),
        ),
        child: Row(
          children: <Widget>[
            Icon(icon, size: 18, color: scheme.onSurfaceVariant),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: <Widget>[
                  Text(
                    title,
                    style: theme.textTheme.bodyMedium?.copyWith(
                      fontWeight: FontWeight.w500,
                    ),
                  ),
                  Text(
                    subtitle,
                    style: theme.textTheme.bodySmall?.copyWith(
                      color: scheme.onSurfaceVariant,
                    ),
                  ),
                ],
              ),
            ),
            Icon(
              Icons.chevron_right_rounded,
              size: 17,
              color: scheme.onSurfaceVariant,
            ),
          ],
        ),
      ),
    );
  }
}