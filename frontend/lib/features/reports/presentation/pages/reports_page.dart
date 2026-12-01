import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:frontend/core/widgets/app_error_state.dart';
import 'package:frontend/core/widgets/app_loading.dart';
import 'package:frontend/features/home/data/api_task_repository.dart';
import 'package:frontend/features/home/data/task_store.dart';
import 'package:frontend/features/reports/data/models/report_snapshot.dart';
import 'package:frontend/features/reports/presentation/controllers/reports_controller.dart';

import '../../../../core/theme/app_colors.dart';
import '../../../../core/theme/app_spacing.dart';
import '../../../../core/widgets/app_button.dart';
import '../../../../core/widgets/app_empty_state.dart';
import '../../../../core/widgets/app_snackbar.dart';
import '../../../../core/widgets/app_status_badge.dart';
import '../../../../core/widgets/progress_ring.dart';
import '../widgets/report_charts.dart';

/// Progress reporting surface built from live task data.
class ReportsPage extends StatefulWidget {
  const ReportsPage({super.key, required this.ownerId, this.store});

  final String ownerId;
  final TaskStore? store;

  @override
  State<ReportsPage> createState() => _ReportsPageState();
}

class _ReportsPageState extends State<ReportsPage> {
  late final TaskStore _store;
  late final bool _ownsStore;
  late final ReportsController _controller;

  @override
  void initState() {
    super.initState();
    _ownsStore = widget.store == null;
    _store =
        widget.store ??
        TaskStore(repository: ApiTaskRepository(), ownerId: widget.ownerId);
    _controller = ReportsController(store: _store);
    _controller.initialize();
  }

  @override
  void dispose() {
    _controller.dispose();
    if (_ownsStore) _store.dispose();
    super.dispose();
  }

  Future<void> _exportReport(ReportSnapshot snapshot) async {
    final buffer = StringBuffer()
      ..writeln('# Productivity Report (${_controller.period.label})')
      ..writeln('Generated: ${_formatDateOnly(snapshot.generatedAt)}')
      ..writeln()
      ..writeln('- Total Tasks: ${snapshot.totalTasks}')
      ..writeln(
        '- Completed: ${snapshot.completedTasks} (${(snapshot.completionRate * 100).round()}%)',
      )
      ..writeln('- Still Open: ${snapshot.pendingTasks}')
      ..writeln('- Overdue: ${snapshot.overdueTasks}')
      ..writeln('- Focus Days: ${snapshot.focusDays}')
      ..writeln('- Current Streak: ${snapshot.currentStreak} days')
      ..writeln()
      ..writeln('## Summary')
      ..writeln(snapshot.insight);

    await Clipboard.setData(ClipboardData(text: buffer.toString()));
    if (!mounted) return;
    AppSnackBar.show(
      context,
      'Report summary copied to clipboard.',
      type: AppSnackType.success,
    );
  }

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;

    return AnimatedBuilder(
      animation: _controller,
      builder: (context, _) {
        final bool isInitialError =
            !_controller.hasLoaded && _controller.error != null;

        return Scaffold(
          backgroundColor: scheme.surfaceContainerLowest,
          body: SafeArea(
            bottom: false,
            child: Center(
              child: ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 1180),
                child: LayoutBuilder(
                  builder: (context, constraints) {
                    // Available content width inside horizontal padding (24 * 2)
                    final double contentWidth = (constraints.maxWidth - 48)
                        .clamp(0, double.infinity);

                    return RefreshIndicator(
                      onRefresh: _controller.refresh,
                      child: ListView(
                        physics: const AlwaysScrollableScrollPhysics(),
                        padding: const EdgeInsets.fromLTRB(24, 22, 24, 40),
                        children: <Widget>[
                          _heading(context, contentWidth),
                          const SizedBox(height: 20),
                          if (_controller.error != null &&
                              !isInitialError) ...<Widget>[
                            AppErrorBanner(
                              message: _controller.error!,
                              onRetry: _controller.refresh,
                              onDismiss: _controller.clearError,
                            ),
                            const SizedBox(height: 16),
                          ],
                          if (_controller.isLoading)
                            const TaskListSkeleton(itemCount: 4)
                          else if (isInitialError)
                            _errorState(context)
                          else if (_controller.snapshot.isEmpty)
                            _emptyState(context)
                          else
                            ..._reportBody(
                              context,
                              _controller.snapshot,
                              contentWidth,
                            ),
                        ],
                      ),
                    );
                  },
                ),
              ),
            ),
          ),
        );
      },
    );
  }

  Widget _heading(BuildContext context, double contentWidth) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;

    final periodPills = Container(
      padding: const EdgeInsets.all(4),
      decoration: BoxDecoration(
        color: scheme.surface,
        borderRadius: BorderRadius.circular(999),
        border: Border.all(color: scheme.outlineVariant),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: ReportPeriod.values
            .map((period) {
              final selected = _controller.period == period;
              return GestureDetector(
                onTap: () => _controller.setPeriod(period),
                child: AnimatedContainer(
                  duration: const Duration(milliseconds: 160),
                  padding: const EdgeInsets.symmetric(
                    horizontal: 14,
                    vertical: 6,
                  ),
                  decoration: BoxDecoration(
                    color: selected
                        ? scheme.primary.withValues(alpha: 0.12)
                        : Colors.transparent,
                    borderRadius: BorderRadius.circular(999),
                  ),
                  child: Text(
                    period.shortLabel,
                    style: TextStyle(
                      fontSize: 13,
                      fontWeight: selected ? FontWeight.w600 : FontWeight.w500,
                      color: selected
                          ? scheme.primary
                          : scheme.onSurfaceVariant,
                    ),
                  ),
                ),
              );
            })
            .toList(growable: false),
      ),
    );

    final exportButton = OutlinedButton.icon(
      onPressed: _controller.snapshot.isEmpty
          ? null
          : () => _exportReport(_controller.snapshot),
      style: OutlinedButton.styleFrom(
        backgroundColor: scheme.surface,
        foregroundColor: scheme.onSurface,
        side: BorderSide(color: scheme.outlineVariant),
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
      ),
      icon: const Icon(Icons.download_rounded, size: 17),
      label: const Text(
        'Export Report',
        style: TextStyle(fontSize: 13, fontWeight: FontWeight.w500),
      ),
    );

    final title = Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: <Widget>[
        Text(
          'Productivity Overview',
          style: theme.textTheme.headlineSmall?.copyWith(
            fontWeight: FontWeight.w700,
            letterSpacing: -0.5,
          ),
        ),
        const SizedBox(height: 3),
        Text(
          '${_controller.period.label} · updated ${_formatDateOnly(_controller.snapshot.generatedAt)}',
          style: theme.textTheme.bodySmall?.copyWith(
            color: scheme.onSurfaceVariant,
          ),
        ),
      ],
    );

    if (contentWidth < 720) {
      return Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: <Widget>[
          title,
          const SizedBox(height: 14),
          Wrap(
            spacing: 10,
            runSpacing: 10,
            crossAxisAlignment: WrapCrossAlignment.center,
            children: <Widget>[periodPills, exportButton],
          ),
        ],
      );
    }

    return Row(
      children: <Widget>[
        Expanded(child: title),
        periodPills,
        const SizedBox(width: 12),
        exportButton,
      ],
    );
  }

  List<Widget> _reportBody(
    BuildContext context,
    ReportSnapshot snapshot,
    double contentWidth,
  ) {
    final bool isStacked = contentWidth < 900;
    final activity = _activityCard(context, snapshot);
    final priority = _priorityCard(context, snapshot);
    final projects = _projectCard(context, snapshot);
    final performance = _focusPerformanceCard(context, snapshot);

    return <Widget>[
      _kpiStrip(context, snapshot, contentWidth),
      const SizedBox(height: 20),
      if (isStacked) ...<Widget>[
        activity,
        const SizedBox(height: 16),
        priority,
      ] else
        Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: <Widget>[
            Expanded(flex: 7, child: activity),
            const SizedBox(width: 16),
            Expanded(flex: 5, child: priority),
          ],
        ),
      const SizedBox(height: 16),
      if (isStacked) ...<Widget>[
        projects,
        const SizedBox(height: 16),
        performance,
      ] else
        Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: <Widget>[
            Expanded(flex: 7, child: projects),
            const SizedBox(width: 16),
            Expanded(flex: 5, child: performance),
          ],
        ),
    ];
  }

  Widget _kpiStrip(
    BuildContext context,
    ReportSnapshot snapshot,
    double contentWidth,
  ) {
    final scheme = Theme.of(context).colorScheme;
    final int ratePercent = (snapshot.completionRate * 100).round();

    final items = <_KpiMetric>[
      _KpiMetric(
        label: 'Total Tasks',
        value: '${snapshot.totalTasks}',
        delta: '+${snapshot.createdInPeriod} new',
        positive: true,
      ),
      _KpiMetric(
        label: 'Completed',
        value: '${snapshot.completedTasks}',
        delta: '+${snapshot.completedInPeriod} done',
        positive: snapshot.completedInPeriod > 0,
      ),
      _KpiMetric(
        label: 'Completion Rate',
        value: '$ratePercent%',
        delta: snapshot.overdueTasks == 0
            ? 'On track'
            : '${snapshot.overdueTasks} overdue',
        positive: snapshot.overdueTasks == 0,
      ),
      _KpiMetric(
        label: 'Current Streak',
        value: '${snapshot.currentStreak}d',
        delta: '${snapshot.focusDays} focus days',
        positive: snapshot.currentStreak > 0,
      ),
    ];

    if (contentWidth < 720) {
      return GridView.builder(
        shrinkWrap: true,
        physics: const NeverScrollableScrollPhysics(),
        itemCount: items.length,
        gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
          crossAxisCount: 2,
          mainAxisSpacing: 12,
          crossAxisSpacing: 12,
          mainAxisExtent: 98,
        ),
        itemBuilder: (context, index) => Container(
          padding: const EdgeInsets.all(14),
          decoration: BoxDecoration(
            color: scheme.surface,
            borderRadius: BorderRadius.circular(14),
            border: Border.all(color: scheme.outlineVariant),
          ),
          child: _KpiCell(metric: items[index]),
        ),
      );
    }

    return Container(
      padding: const EdgeInsets.symmetric(vertical: 18, horizontal: 8),
      decoration: BoxDecoration(
        color: scheme.surface,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: scheme.outlineVariant),
      ),
      child: IntrinsicHeight(
        child: Row(
          children: <Widget>[
            for (var i = 0; i < items.length; i++) ...<Widget>[
              if (i > 0)
                VerticalDivider(
                  width: 1,
                  thickness: 1,
                  color: scheme.outlineVariant,
                ),
              Expanded(
                child: Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 18),
                  child: _KpiCell(metric: items[i]),
                ),
              ),
            ],
          ],
        ),
      ),
    );
  }

  Widget _activityCard(BuildContext context, ReportSnapshot snapshot) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;

    return Container(
      padding: const EdgeInsets.all(20),
      decoration: BoxDecoration(
        color: scheme.surface,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: scheme.outlineVariant),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: <Widget>[
          Row(
            children: <Widget>[
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: <Widget>[
                    Text(
                      'Task Activity Over Time',
                      style: theme.textTheme.titleMedium?.copyWith(
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      'Track tasks created and completed daily across the period.',
                      style: theme.textTheme.bodySmall?.copyWith(
                        color: scheme.onSurfaceVariant,
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(width: 8),
              StatusBadge(
                label:
                    '${snapshot.focusDays} active ${snapshot.focusDays == 1 ? 'day' : 'days'}',
                color: scheme.primary,
                icon: Icons.timeline_rounded,
              ),
            ],
          ),
          const SizedBox(height: 24),
          if (snapshot.maxSeriesValue == 0)
            Padding(
              padding: const EdgeInsets.symmetric(vertical: 36),
              child: Center(
                child: Column(
                  children: <Widget>[
                    Icon(
                      Icons.bar_chart_outlined,
                      size: 36,
                      color: scheme.onSurfaceVariant,
                    ),
                    const SizedBox(height: 8),
                    Text(
                      'No created or completed tasks in this window.',
                      textAlign: TextAlign.center,
                      style: theme.textTheme.bodySmall?.copyWith(
                        color: scheme.onSurfaceVariant,
                      ),
                    ),
                  ],
                ),
              ),
            )
          else
            ReportActivityChart(
              points: snapshot.series,
              maxValue: snapshot.maxSeriesValue,
            ),
        ],
      ),
    );
  }

  Widget _priorityCard(BuildContext context, ReportSnapshot snapshot) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;

    return Container(
      padding: const EdgeInsets.all(20),
      decoration: BoxDecoration(
        color: scheme.surface,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: scheme.outlineVariant),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: <Widget>[
          Text(
            'Workload Distribution',
            style: theme.textTheme.titleMedium?.copyWith(
              fontWeight: FontWeight.w700,
            ),
          ),
          const SizedBox(height: 2),
          Text(
            'Breakdown by task priority and completion status.',
            style: theme.textTheme.bodySmall?.copyWith(
              color: scheme.onSurfaceVariant,
            ),
          ),
          const SizedBox(height: 24),
          ReportPriorityDonut(slices: snapshot.priorities),
        ],
      ),
    );
  }

  Widget _projectCard(BuildContext context, ReportSnapshot snapshot) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;

    return Container(
      padding: const EdgeInsets.all(20),
      decoration: BoxDecoration(
        color: scheme.surface,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: scheme.outlineVariant),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: <Widget>[
          Row(
            children: <Widget>[
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: <Widget>[
                    Text(
                      'Courses & Projects',
                      style: theme.textTheme.titleMedium?.copyWith(
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      'Completion progress grouped by course or project.',
                      style: theme.textTheme.bodySmall?.copyWith(
                        color: scheme.onSurfaceVariant,
                      ),
                    ),
                  ],
                ),
              ),
              StatusBadge(
                label:
                    '${snapshot.projects.length} ${snapshot.projects.length == 1 ? 'course' : 'courses'}',
                color: scheme.onSurfaceVariant,
                icon: Icons.workspaces_outline,
              ),
            ],
          ),
          const SizedBox(height: 16),
          if (snapshot.projects.isEmpty)
            Padding(
              padding: const EdgeInsets.symmetric(vertical: 16),
              child: Text(
                'No course grouping yet. Assign a course or project to a task to track progress here.',
                style: theme.textTheme.bodySmall?.copyWith(
                  color: scheme.onSurfaceVariant,
                ),
              ),
            )
          else ...<Widget>[
            Padding(
              padding: const EdgeInsets.only(bottom: 10),
              child: Row(
                children: <Widget>[
                  Expanded(
                    flex: 5,
                    child: Text(
                      'Course / Project',
                      style: theme.textTheme.labelSmall?.copyWith(
                        color: scheme.onSurfaceVariant,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                  ),
                  Expanded(
                    flex: 2,
                    child: Text(
                      'Tasks',
                      style: theme.textTheme.labelSmall?.copyWith(
                        color: scheme.onSurfaceVariant,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                  ),
                  Expanded(
                    flex: 2,
                    child: Text(
                      'Rate',
                      style: theme.textTheme.labelSmall?.copyWith(
                        color: scheme.onSurfaceVariant,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                  ),
                  Expanded(
                    flex: 3,
                    child: Text(
                      'Progress',
                      textAlign: TextAlign.end,
                      style: theme.textTheme.labelSmall?.copyWith(
                        color: scheme.onSurfaceVariant,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                  ),
                ],
              ),
            ),
            Divider(height: 1, color: scheme.outlineVariant),
            for (var index = 0; index < snapshot.projects.length; index++) ...[
              if (index > 0) Divider(height: 1, color: scheme.outlineVariant),
              _ProjectTableRow(project: snapshot.projects[index]),
            ],
          ],
        ],
      ),
    );
  }

  Widget _focusPerformanceCard(BuildContext context, ReportSnapshot snapshot) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final bool healthy = snapshot.overdueTasks == 0;

    return Container(
      padding: const EdgeInsets.all(20),
      decoration: BoxDecoration(
        color: scheme.surface,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: scheme.outlineVariant),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: <Widget>[
          Row(
            children: <Widget>[
              Expanded(
                child: Text(
                  'Focus Performance',
                  style: theme.textTheme.titleMedium?.copyWith(
                    fontWeight: FontWeight.w700,
                  ),
                ),
              ),
              Container(
                padding: const EdgeInsets.symmetric(
                  horizontal: 10,
                  vertical: 4,
                ),
                decoration: BoxDecoration(
                  color:
                      (healthy
                              ? AppColors.successGreen
                              : AppColors.warningAmber)
                          .withValues(alpha: 0.14),
                  borderRadius: BorderRadius.circular(999),
                ),
                child: Text(
                  healthy ? 'On Track' : 'Needs Review',
                  style: TextStyle(
                    fontSize: 11.5,
                    fontWeight: FontWeight.w600,
                    color: healthy
                        ? AppColors.successGreen
                        : AppColors.warningAmber,
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 16),
          Row(
            children: <Widget>[
              Expanded(
                child: _MiniStat(
                  value: '${snapshot.focusDays}',
                  label: 'Focus Days',
                ),
              ),
              Expanded(
                child: _MiniStat(
                  value: '${snapshot.pendingTasks}',
                  label: 'Open Tasks',
                ),
              ),
              Expanded(
                child: _MiniStat(
                  value: '${(snapshot.completionRate * 100).round()}%',
                  label: 'Efficiency',
                ),
              ),
            ],
          ),
          Divider(height: 28, color: scheme.outlineVariant),
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: <Widget>[
              Icon(
                Icons.auto_awesome_outlined,
                size: 18,
                color: scheme.primary,
              ),
              const SizedBox(width: 10),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: <Widget>[
                    Text(
                      'Study Insight',
                      style: theme.textTheme.labelLarge?.copyWith(
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                    const SizedBox(height: 4),
                    Text(
                      snapshot.insight,
                      style: theme.textTheme.bodySmall?.copyWith(
                        color: scheme.onSurfaceVariant,
                        height: 1.4,
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }

  Widget _emptyState(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.all(AppSpacing.lg),
      child: AppEmptyState(
        icon: Icons.insights_outlined,
        title: 'No progress to report yet',
        message:
            'Complete or create a task and reports will summarise your '
            'completion rate, workload and focus streaks.',
        action: AppButton(
          label: 'Refresh reports',
          icon: Icons.refresh_rounded,
          variant: AppButtonVariant.outline,
          onPressed: _controller.refresh,
        ),
      ),
    );
  }

  Widget _errorState(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.all(AppSpacing.lg),
      child: AppErrorState(
        title: 'Reports could not be loaded',
        message: _controller.error ?? 'An unexpected error occurred.',
        onRetry: _controller.refresh,
      ),
    );
  }

  String _formatDateOnly(DateTime date) =>
      '${date.year}-${date.month.toString().padLeft(2, '0')}-${date.day.toString().padLeft(2, '0')}';
}

class _KpiMetric {
  const _KpiMetric({
    required this.label,
    required this.value,
    required this.delta,
    required this.positive,
  });

  final String label;
  final String value;
  final String delta;
  final bool positive;
}

class _KpiCell extends StatelessWidget {
  const _KpiCell({required this.metric});

  final _KpiMetric metric;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final Color pillColor = metric.positive
        ? const Color(0xFF16A34A)
        : const Color(0xFFDC2626);

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      mainAxisAlignment: MainAxisAlignment.center,
      children: <Widget>[
        Text(
          metric.label,
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
          style: theme.textTheme.bodySmall?.copyWith(
            color: scheme.onSurfaceVariant,
            fontWeight: FontWeight.w500,
          ),
        ),
        const SizedBox(height: 8),
        Row(
          crossAxisAlignment: CrossAxisAlignment.center,
          children: <Widget>[
            Text(
              metric.value,
              style: theme.textTheme.headlineSmall?.copyWith(
                fontWeight: FontWeight.w700,
                letterSpacing: -0.5,
              ),
            ),
            const SizedBox(width: 8),
            Flexible(
              child: Container(
                padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 3),
                decoration: BoxDecoration(
                  color: pillColor.withValues(alpha: 0.12),
                  borderRadius: BorderRadius.circular(6),
                ),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: <Widget>[
                    Icon(
                      metric.positive
                          ? Icons.trending_up_rounded
                          : Icons.trending_down_rounded,
                      size: 12,
                      color: pillColor,
                    ),
                    const SizedBox(width: 3),
                    Flexible(
                      child: Text(
                        metric.delta,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                          fontSize: 11,
                          fontWeight: FontWeight.w600,
                          color: pillColor,
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ],
        ),
      ],
    );
  }
}

class _ProjectTableRow extends StatelessWidget {
  const _ProjectTableRow({required this.project});

  final ReportProjectSlice project;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final Color accent = project.overdue > 0
        ? scheme.error
        : project.rate >= 1
        ? AppColors.successGreen
        : scheme.primary;

    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 12),
      child: Row(
        children: <Widget>[
          Expanded(
            flex: 5,
            child: Row(
              children: <Widget>[
                Expanded(
                  child: Text(
                    project.name,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: theme.textTheme.bodyMedium?.copyWith(
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                ),
                if (project.overdue > 0) ...<Widget>[
                  const SizedBox(width: 6),
                  Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 6,
                      vertical: 2,
                    ),
                    decoration: BoxDecoration(
                      color: scheme.error.withValues(alpha: 0.12),
                      borderRadius: BorderRadius.circular(6),
                    ),
                    child: Text(
                      '${project.overdue} due',
                      style: TextStyle(
                        fontSize: 10.5,
                        fontWeight: FontWeight.w600,
                        color: scheme.error,
                      ),
                    ),
                  ),
                ],
              ],
            ),
          ),
          Expanded(
            flex: 2,
            child: Text(
              '${project.completed}/${project.total}',
              style: theme.textTheme.bodySmall?.copyWith(
                color: scheme.onSurfaceVariant,
                fontWeight: FontWeight.w500,
              ),
            ),
          ),
          Expanded(
            flex: 2,
            child: Text(
              '${(project.rate * 100).round()}%',
              style: theme.textTheme.bodySmall?.copyWith(
                color: accent,
                fontWeight: FontWeight.w700,
              ),
            ),
          ),
          Expanded(
            flex: 3,
            child: Align(
              alignment: Alignment.centerRight,
              child: ProgressRing(
                value: project.rate,
                diameter: 32,
                strokeWidth: 5,
                color: accent,
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _MiniStat extends StatelessWidget {
  const _MiniStat({required this.value, required this.label});

  final String value;
  final String label;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: <Widget>[
        Text(
          value,
          style: theme.textTheme.titleLarge?.copyWith(
            fontWeight: FontWeight.w700,
          ),
        ),
        const SizedBox(height: 2),
        Text(
          label,
          style: theme.textTheme.bodySmall?.copyWith(
            color: scheme.onSurfaceVariant,
          ),
        ),
      ],
    );
  }
}
