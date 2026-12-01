import 'package:flutter/material.dart';

import '../../features/admin/presentation/pages/admin_dashboard_page.dart';
import '../../features/assistant/presentation/pages/assistant_page.dart';
import '../../features/authentication/models/session.dart';
import '../../features/calendar/data/calendar_preferences_store.dart';
import '../../features/calendar/presentation/pages/calendar_page.dart';
import '../../features/groups/presentation/pages/groups_page.dart';
import '../../features/home/data/api_task_repository.dart';
import '../../features/home/data/task_store.dart';
import '../../features/home/screens/home_screen.dart';
import '../../features/profile/data/avatar_store.dart';
import '../../features/profile/pages/profile_page.dart';
import '../../features/projects/presentation/pages/projects_page.dart';
import '../../features/reminders/widgets/reminder_host.dart';
import '../../features/reports/presentation/pages/reports_page.dart';
import '../../features/sync/data/background_sync_handler.dart';
import '../../features/sync/widgets/sync_center_dialog.dart';
import '../../features/task_management/presentation/pages/task_management_page.dart';
import '../design_system/ds_tokens.dart';
import '../theme/app_spacing.dart';
import '../widgets/app_navigation.dart';

/// The primary destinations of the application shell.
enum ShellDestination {
  home(
    label: 'Home',
    icon: Icons.home_outlined,
    selectedIcon: Icons.home_rounded,
    mobile: true,
  ),
  tasks(
    label: 'Tasks',
    icon: Icons.checklist_outlined,
    selectedIcon: Icons.checklist_rounded,
    mobile: true,
  ),
  projects(
    label: 'Projects',
    icon: Icons.workspaces_outline,
    selectedIcon: Icons.workspaces_rounded,
  ),
  groups(
    label: 'Groups',
    icon: Icons.groups_outlined,
    selectedIcon: Icons.groups_rounded,
  ),
  calendar(
    label: 'Calendar',
    icon: Icons.calendar_today_outlined,
    selectedIcon: Icons.calendar_today_rounded,
    mobile: true,
  ),
  assistant(
    label: 'AI Assistant',
    icon: Icons.auto_awesome_outlined,
    selectedIcon: Icons.auto_awesome_rounded,
    mobile: true,
  ),
  reports(
    label: 'Reports',
    icon: Icons.insights_outlined,
    selectedIcon: Icons.insights_rounded,
  ),
  profile(
    label: 'Profile',
    icon: Icons.person_outline_rounded,
    selectedIcon: Icons.person_rounded,
    mobile: true,
  ),
  admin(
    label: 'Admin',
    icon: Icons.admin_panel_settings_outlined,
    selectedIcon: Icons.admin_panel_settings_rounded,
  );

  const ShellDestination({
    required this.label,
    required this.icon,
    required this.selectedIcon,
    this.mobile = false,
  });

  final String label;
  final IconData icon;
  final IconData selectedIcon;

  /// Whether the destination appears in the compact bottom navigation.
  final bool mobile;

  AppNavDestination get navDestination => AppNavDestination(
    label: label,
    icon: icon,
    selectedIcon: selectedIcon,
    desktopOnly: !mobile,
  );

  /// Mobile labels are kept short so five destinations fit at 360 px.
  String get mobileLabel => switch (this) {
    ShellDestination.assistant => 'Assistant',
    _ => label,
  };
}

/// Responsive application frame shared by every signed-in surface.
///
/// * Phones (< 600 px) use a five-destination bottom navigation.
/// * Tablets (600–1023 px) use a navigation rail so all destinations stay reachable.
/// * Desktops (>= 1024 px) use the full sidebar.
class AppShell extends StatefulWidget {
  const AppShell({
    super.key,
    required this.ownerId,
    this.displayName,
    this.session,
    this.store,
  });

  final String ownerId;
  final String? displayName;
  final Session? session;
  final TaskStore? store;

  @override
  State<AppShell> createState() => _AppShellState();
}

class _AppShellState extends State<AppShell> {
  static const double _railBreakpoint = 600;
  static const double _sidebarBreakpoint = 1024;
  static const double _compactPhoneBreakpoint = 360;

  final GlobalKey<ScaffoldState> _scaffoldKey = GlobalKey();

  late final TaskStore _store;
  late final bool _ownsStore;
  late final AvatarStore _avatarStore;
  late final CalendarPreferencesStore _calendarPreferences;
  late final BackgroundSyncHandler _backgroundSync;
  final Map<ShellDestination, Widget> _pages = <ShellDestination, Widget>{};
  ShellDestination _selected = ShellDestination.home;

  String? get _displayName {
    final name = widget.displayName?.trim();
    if (name != null && name.isNotEmpty) return name;
    final sessionName = widget.session?.name?.trim();
    if (sessionName != null && sessionName.isNotEmpty) return sessionName;
    return null;
  }

  @override
  void initState() {
    super.initState();
    _ownsStore = widget.store == null;
    _store =
        widget.store ??
        TaskStore(
          repository: ApiTaskRepository(token: widget.session?.token ?? ''),
          ownerId: widget.ownerId,
        );
    if (!_store.hasLoaded && !_store.isLoading) _store.load();
    _backgroundSync = BackgroundSyncHandler(store: _store)..start();
    _avatarStore = AvatarStore(ownerId: widget.ownerId);
    _avatarStore.load();
    _calendarPreferences = CalendarPreferencesStore(ownerId: widget.ownerId);
    _calendarPreferences.load();
    _pages[ShellDestination.home] = _buildPage(ShellDestination.home);
  }

  @override
  void dispose() {
    _backgroundSync.dispose();
    _avatarStore.dispose();
    _calendarPreferences.dispose();
    if (_ownsStore) _store.dispose();
    super.dispose();
  }

  Widget _buildPage(ShellDestination destination) {
    final displayName = _displayName;
    return switch (destination) {
      ShellDestination.home => HomeScreen(
        ownerId: widget.ownerId,
        displayName: displayName,
        session: widget.session,
        store: _store,
        avatarStore: _avatarStore,
        onOpenAssistant: () => _selectPage(ShellDestination.assistant),
        onOpenProfile: () => _selectPage(ShellDestination.profile),
      ),
      ShellDestination.tasks => TaskManagementPage(
        ownerId: widget.ownerId,
        store: _store,
      ),
      ShellDestination.projects => ProjectsPage(
        ownerId: widget.ownerId,
        store: _store,
      ),
      ShellDestination.groups => GroupsPage(
        store: _store,
        session: widget.session,
      ),
      ShellDestination.calendar => CalendarPage(
        ownerId: widget.ownerId,
        store: _store,
        session: widget.session,
        preferencesStore: _calendarPreferences,
      ),
      ShellDestination.assistant => AssistantPage(
        ownerId: widget.ownerId,
        session: widget.session,
        store: _store,
      ),
      ShellDestination.reports => ReportsPage(
        ownerId: widget.ownerId,
        store: _store,
      ),
      ShellDestination.profile => ProfilePage(
        store: _store,
        session: widget.session,
        displayName: displayName,
        avatarStore: _avatarStore,
        onOpenAssistant: () => _selectPage(ShellDestination.assistant),
        onOpenProjects: () => _selectPage(ShellDestination.projects),
        onOpenGroups: () => _selectPage(ShellDestination.groups),
        onOpenReports: () => _selectPage(ShellDestination.reports),
      ),
      ShellDestination.admin => _adminPage(),
    };
  }

  Widget _adminPage() {
    final session = widget.session;
    if (session == null || !session.isAdmin) {
      return Scaffold(
        appBar: AppBar(title: const Text('Administration')),
        body: const Center(
          child: Padding(
            padding: EdgeInsets.all(24),
            child: Text(
              'This console requires an administrator account.',
              textAlign: TextAlign.center,
            ),
          ),
        ),
      );
    }
    return AdminDashboardPage(session: session);
  }

  void _selectPage(ShellDestination destination) {
    if (_selected == destination) return;
    _pages[destination] ??= _buildPage(destination);
    setState(() => _selected = destination);
  }

  List<ShellDestination> get _visibleDestinations => ShellDestination.values
      .where(
        (destination) =>
            destination != ShellDestination.admin ||
            (widget.session?.isAdmin ?? false),
      )
      .toList(growable: false);

  List<AppNavDestination> get _sidebarDestinations => _visibleDestinations
      .map((destination) {
        final nav = destination.navDestination;
        return AppNavDestination(
          label: nav.label,
          icon: nav.icon,
          selectedIcon: nav.selectedIcon,
        );
      })
      .toList(growable: false);

  List<AppNavDestination> get _mobileDestinations => ShellDestination.values
      .where((destination) => destination.mobile)
      .map((destination) {
        final nav = destination.navDestination;
        return AppNavDestination(
          label: destination.mobileLabel,
          icon: nav.icon,
          selectedIcon: nav.selectedIcon,
        );
      })
      .toList(growable: false);

  int get _sidebarIndex => _visibleDestinations.indexOf(_selected);

  int get _mobileIndex {
    final mobile = _mobileDestinations;
    final label = _selected.mobileLabel;
    final index = mobile.indexWhere(
      (destination) => destination.label == label,
    );
    return index < 0 ? 0 : index;
  }

  void _onMobileSelected(int index) {
    final destinations = ShellDestination.values
        .where((destination) => destination.mobile)
        .toList(growable: false);
    if (index < 0 || index >= destinations.length) return;
    _selectPage(destinations[index]);
  }

  @override
  Widget build(BuildContext context) {
    final width = MediaQuery.sizeOf(context).width;
    final bool showSidebar = width >= _sidebarBreakpoint;
    final bool showRail = !showSidebar && width >= _railBreakpoint;
    final bool compactPhones = width < _compactPhoneBreakpoint;
    final bool isPhone = width < _railBreakpoint;

    final pages = Column(
      children: <Widget>[
        _CompactShellHeader(
          title: _selected.label,
          store: _store,
          onRefresh: () {
            _store.load();
            _store.retrySync();
          },
          destinations: _visibleDestinations,
          selected: _selected,
          onSelect: _selectPage,
          onMenuPressed: isPhone
              ? () => _scaffoldKey.currentState?.openDrawer()
              : null,
        ),
        Expanded(
          child: IndexedStack(
            index: _selected.index,
            children: <Widget>[
              for (final destination in ShellDestination.values)
                _pages[destination] ?? const SizedBox.shrink(),
            ],
          ),
        ),
      ],
    );

    return ReminderHost(
      store: _store,
      child: PopScope(
        canPop: _selected == ShellDestination.home,
        onPopInvokedWithResult: (didPop, _) {
          if (!didPop && _selected != ShellDestination.home) {
            _selectPage(ShellDestination.home);
          }
        },
        child: showSidebar
            ? _desktopFrame(pages)
            : showRail
            ? _tabletFrame(pages)
            : _phoneFrame(pages, compact: compactPhones),
      ),
    );
  }

  Widget _desktopFrame(Widget pages) {
    final theme = Theme.of(context);
    final bool isDark = theme.brightness == Brightness.dark;
    return Scaffold(
      backgroundColor: isDark ? const Color(0xFF0B0E14) : null,
      body: Row(
        children: <Widget>[
          AnimatedBuilder(
            animation: _avatarStore,
            builder: (context, _) => AppSidebar(
              destinations: _sidebarDestinations,
              selectedIndex: _sidebarIndex,
              onSelected: (index) {
                if (index < 0 || index >= _visibleDestinations.length) {
                  return;
                }
                _selectPage(_visibleDestinations[index]);
              },
              userName: _displayName,
              userEmail: widget.session?.email,
              avatarStyle: _avatarStore.style,
              onProfile: () => _selectPage(ShellDestination.profile),
            ),
          ),
          VerticalDivider(
            width: 1,
            thickness: 1,
            color: isDark
                ? const Color(0xFF222938)
                : theme.colorScheme.outlineVariant,
          ),
          Expanded(child: pages),
        ],
      ),
    );
  }

  Widget _tabletFrame(Widget pages) {
    final bool isDark = Theme.of(context).brightness == Brightness.dark;
    return Scaffold(
      backgroundColor: isDark ? const Color(0xFF0B0E14) : null,
      body: Row(
        children: <Widget>[
          AppNavigationRail(
            destinations: _sidebarDestinations,
            selectedIndex: _sidebarIndex,
            onSelected: (index) {
              if (index < 0 || index >= _visibleDestinations.length) {
                return;
              }
              _selectPage(_visibleDestinations[index]);
            },
          ),
          Expanded(child: pages),
        ],
      ),
    );
  }

  Widget _phoneFrame(Widget pages, {required bool compact}) {
    final bool isDark = Theme.of(context).brightness == Brightness.dark;
    return Scaffold(
      key: _scaffoldKey,
      backgroundColor: isDark ? const Color(0xFF0B0E14) : null,
      body: pages,
      bottomNavigationBar: AppBottomNavigation(
        destinations: _mobileDestinations,
        selectedIndex: _mobileIndex,
        labelBehavior: compact
            ? NavigationDestinationLabelBehavior.onlyShowSelected
            : NavigationDestinationLabelBehavior.alwaysShow,
        onSelected: _onMobileSelected,
      ),
      drawer: _buildMobileDrawer(context),
    );
  }

  Widget _buildMobileDrawer(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final bool isDark = scheme.brightness == Brightness.dark;
    final secondary = _visibleDestinations
        .where((destination) => !destination.mobile)
        .toList(growable: false);

    return Drawer(
      backgroundColor: isDark ? const Color(0xFF12161F) : null,
      child: SafeArea(
        child: SingleChildScrollView(
          padding: const EdgeInsets.symmetric(vertical: 12),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: <Widget>[
              Text(
                'Sections',
                style: theme.textTheme.titleSmall?.copyWith(
                  fontWeight: FontWeight.w700,
                ),
              ),
              const SizedBox(height: 8),
              for (final destination in secondary)
                ListTile(
                  visualDensity: VisualDensity.compact,
                  leading: Icon(
                    destination == _selected
                        ? destination.selectedIcon
                        : destination.icon,
                    color: destination == _selected
                        ? const Color(0xFF3B82F6)
                        : scheme.onSurfaceVariant,
                  ),
                  title: Text(destination.label),
                  selected: destination == _selected,
                  onTap: () {
                    Navigator.of(context).pop();
                    _selectPage(destination);
                  },
                ),
            ],
          ),
        ),
      ),
    );
  }
}

class _CompactShellHeader extends StatelessWidget {
  const _CompactShellHeader({
    required this.title,
    required this.store,
    required this.onRefresh,
    required this.destinations,
    required this.selected,
    required this.onSelect,
    this.onMenuPressed,
  });

  final String title;
  final TaskStore store;
  final VoidCallback onRefresh;
  final List<ShellDestination> destinations;
  final ShellDestination selected;
  final ValueChanged<ShellDestination> onSelect;
  final VoidCallback? onMenuPressed;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final isDark = scheme.brightness == Brightness.dark;
    final borderColor = isDark
        ? const Color(0xFF222938)
        : scheme.outlineVariant;

    return AnimatedBuilder(
      animation: store,
      builder: (context, _) {
        final snapshot = store.syncSnapshot;
        final pending = snapshot?.pendingCount ?? 0;
        final hasConflict = snapshot?.phase.name == 'conflict';
        final hasSyncIssue =
            snapshot != null &&
            snapshot.phase.name != 'synced' &&
            snapshot.phase.name != 'localOnly';
        final reminders = store.dueReminders();
        final reminderCount = reminders.length;

        return Container(
          height: 52,
          padding: EdgeInsets.symmetric(
            horizontal: MediaQuery.sizeOf(context).width < 600 ? 12 : 20,
          ),
          decoration: BoxDecoration(
            color: isDark ? const Color(0xFF0B0E14) : scheme.surface,
            border: Border(bottom: BorderSide(color: borderColor)),
          ),
          child: Row(
            children: <Widget>[
              _HeaderIconButton(
                icon: Icons.menu_rounded,
                tooltip: 'All sections',
                onPressed: onMenuPressed ?? () => _showMenu(context),
              ),
              const SizedBox(width: 4),
              Expanded(
                child: Text(
                  title,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: theme.textTheme.titleMedium?.copyWith(
                    fontWeight: FontWeight.w700,
                    letterSpacing: -0.2,
                  ),
                ),
              ),
              if (reminderCount > 0)
                _HeaderIconBadge(
                  icon: Icons.notifications_rounded,
                  tooltip:
                      '$reminderCount reminder${reminderCount == 1 ? '' : 's'}',
                  badge: '$reminderCount',
                  color: Ds.warningAmber,
                  onPressed: () => _showReminders(context),
                )
              else
                _HeaderIconButton(
                  icon: Icons.notifications_none_rounded,
                  tooltip: 'Notifications',
                  onPressed: () => _showReminders(context),
                ),
              const SizedBox(width: 4),
              _SyncIndicator(
                pending: pending,
                hasIssue: hasSyncIssue,
                hasConflict: hasConflict,
                onTap: () => showSyncCenterDialog(context, store),
              ),
              const SizedBox(width: 4),
              _HeaderIconButton(
                icon: Icons.refresh_rounded,
                tooltip: 'Refresh',
                onPressed: onRefresh,
              ),
            ],
          ),
        );
      },
    );
  }

  void _showMenu(BuildContext context) {
    final bool isDark = Theme.of(context).brightness == Brightness.dark;
    showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      backgroundColor: isDark ? const Color(0xFF12161F) : null,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(16)),
      ),
      builder: (ctx) {
        final theme = Theme.of(ctx);
        final scheme = theme.colorScheme;
        return ConstrainedBox(
          constraints: BoxConstraints(
            maxHeight: MediaQuery.sizeOf(ctx).height * 0.85,
          ),
          child: SingleChildScrollView(
            padding: const EdgeInsets.symmetric(vertical: 12),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: <Widget>[
                Container(
                  width: 36,
                  height: 4,
                  margin: const EdgeInsets.only(bottom: 12),
                  decoration: BoxDecoration(
                    color: isDark ? const Color(0xFF222938) : Colors.black26,
                    borderRadius: BorderRadius.circular(999),
                  ),
                ),
                Text(
                  'Sections',
                  style: theme.textTheme.titleSmall?.copyWith(
                    fontWeight: FontWeight.w700,
                  ),
                ),
                const SizedBox(height: 8),
                for (final destination in destinations)
                  ListTile(
                    visualDensity: VisualDensity.compact,
                    leading: Icon(
                      destination == selected
                          ? destination.selectedIcon
                          : destination.icon,
                      color: destination == selected
                          ? const Color(0xFF3B82F6)
                          : scheme.onSurfaceVariant,
                    ),
                    title: Text(destination.label),
                    selected: destination == selected,
                    onTap: () {
                      Navigator.of(ctx).pop();
                      onSelect(destination);
                    },
                  ),
              ],
            ),
          ),
        );
      },
    );
  }

  void _showReminders(BuildContext context) {
    final bool isWide = MediaQuery.sizeOf(context).width >= 600;
    if (isWide) {
      showDialog<void>(
        context: context,
        barrierColor: Colors.black54,
        builder: (ctx) => Align(
          alignment: Alignment.topRight,
          child: Padding(
            padding: const EdgeInsets.only(top: 60, right: 20, left: 20),
            child: Material(
              color: Colors.transparent,
              child: _NotificationPanel(
                store: store,
                onSelectTask: (task) {
                  Navigator.of(ctx).pop();
                  onSelect(ShellDestination.tasks);
                },
              ),
            ),
          ),
        ),
      );
    } else {
      showModalBottomSheet<void>(
        context: context,
        isScrollControlled: true,
        useSafeArea: true,
        backgroundColor: Colors.transparent,
        builder: (ctx) => _NotificationPanel(
          store: store,
          isBottomSheet: true,
          onSelectTask: (task) {
            Navigator.of(ctx).pop();
            onSelect(ShellDestination.tasks);
          },
        ),
      );
    }
  }
}

class _NotificationPanel extends StatelessWidget {
  const _NotificationPanel({
    required this.store,
    required this.onSelectTask,
    this.isBottomSheet = false,
  });

  final TaskStore store;
  final ValueChanged<dynamic> onSelectTask;
  final bool isBottomSheet;

  String _formatStamp(DateTime dt) {
    const months = <String>[
      'January',
      'February',
      'March',
      'April',
      'May',
      'June',
      'July',
      'August',
      'September',
      'October',
      'November',
      'December',
    ];
    final local = dt.toLocal();
    final hour = local.hour % 12 == 0 ? 12 : local.hour % 12;
    final min = local.minute.toString().padLeft(2, '0');
    final period = local.hour >= 12 ? 'PM' : 'AM';
    return '${local.day} ${months[local.month - 1]}, ${local.year}  •  $hour:$min $period';
  }

  @override
  Widget build(BuildContext context) {
    final bool isDark = Theme.of(context).brightness == Brightness.dark;
    final Color surface = isDark ? const Color(0xFF12161F) : Colors.white;
    final Color border = isDark
        ? const Color(0xFF222938)
        : Colors.black.withValues(alpha: 0.08);
    final Color titleColor = isDark
        ? const Color(0xFFF3F4F6)
        : const Color(0xFF111827);
    final Color subColor = isDark
        ? const Color(0xFF9CA3AF)
        : const Color(0xFF6B7280);
    final Color mutedColor = isDark
        ? const Color(0xFF6B7280)
        : const Color(0xFF9CA3AF);

    final reminders = store.upcomingReminders;
    final now = DateTime.now();
    final todayStart = DateTime(now.year, now.month, now.day);
    final tomorrowStart = todayStart.add(const Duration(days: 1));

    final todayItems = reminders
        .where((t) {
          final dt = (t.reminderAt ?? t.dueDate)?.toLocal();
          if (dt == null) return t.isReminderDue();
          return (!dt.isBefore(todayStart) && dt.isBefore(tomorrowStart)) ||
              t.isReminderDue();
        })
        .toList(growable: false);

    final otherItems = reminders
        .where((t) => !todayItems.contains(t))
        .toList(growable: false);

    return Container(
      width: isBottomSheet ? double.infinity : 390,
      constraints: BoxConstraints(
        maxHeight: MediaQuery.sizeOf(context).height * 0.78,
      ),
      decoration: BoxDecoration(
        color: surface,
        borderRadius: isBottomSheet
            ? const BorderRadius.vertical(top: Radius.circular(20))
            : BorderRadius.circular(18),
        border: Border.all(color: border),
        boxShadow: <BoxShadow>[
          BoxShadow(
            color: Colors.black.withValues(alpha: isDark ? 0.45 : 0.12),
            blurRadius: 28,
            offset: const Offset(0, 12),
          ),
        ],
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: <Widget>[
          Padding(
            padding: const EdgeInsets.fromLTRB(20, 18, 14, 14),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: <Widget>[
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: <Widget>[
                      Text(
                        'Notification',
                        style: TextStyle(
                          fontSize: 17,
                          fontWeight: FontWeight.w600,
                          color: titleColor,
                          letterSpacing: -0.2,
                        ),
                      ),
                      const SizedBox(height: 3),
                      Text(
                        todayItems.isEmpty
                            ? 'You have ${reminders.length} scheduled reminder${reminders.length == 1 ? '' : 's'}.'
                            : 'You have ${todayItems.length} notification${todayItems.length == 1 ? '' : 's'} today.',
                        style: TextStyle(fontSize: 12.5, color: subColor),
                      ),
                    ],
                  ),
                ),
                IconButton(
                  tooltip: 'Close',
                  onPressed: () => Navigator.of(context).pop(),
                  icon: Icon(Icons.close_rounded, size: 20, color: subColor),
                ),
              ],
            ),
          ),
          Divider(height: 1, color: border),
          if (reminders.isEmpty)
            Padding(
              padding: const EdgeInsets.symmetric(vertical: 48, horizontal: 24),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: <Widget>[
                  Icon(
                    Icons.notifications_none_rounded,
                    size: 32,
                    color: mutedColor,
                  ),
                  const SizedBox(height: 10),
                  Text(
                    'All caught up',
                    style: TextStyle(
                      fontSize: 14,
                      fontWeight: FontWeight.w600,
                      color: titleColor,
                    ),
                  ),
                  const SizedBox(height: 4),
                  Text(
                    'No task reminders scheduled right now.',
                    textAlign: TextAlign.center,
                    style: TextStyle(fontSize: 12.5, color: subColor),
                  ),
                ],
              ),
            )
          else
            Flexible(
              child: SingleChildScrollView(
                padding: const EdgeInsets.fromLTRB(20, 16, 20, 20),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: <Widget>[
                    if (todayItems.isNotEmpty) ...<Widget>[
                      Text(
                        'Today',
                        style: TextStyle(
                          fontSize: 14.5,
                          fontWeight: FontWeight.w600,
                          color: titleColor,
                        ),
                      ),
                      const SizedBox(height: 10),
                      for (var i = 0; i < todayItems.length; i++) ...<Widget>[
                        _NotificationRow(
                          task: todayItems[i],
                          stamp: _formatStamp(
                            todayItems[i].reminderAt ??
                                todayItems[i].dueDate ??
                                DateTime.now(),
                          ),
                          titleColor: titleColor,
                          subColor: subColor,
                          mutedColor: mutedColor,
                          onTap: () => onSelectTask(todayItems[i]),
                        ),
                        if (i < todayItems.length - 1)
                          Divider(height: 22, color: border),
                      ],
                    ],
                    if (otherItems.isNotEmpty) ...<Widget>[
                      if (todayItems.isNotEmpty) const SizedBox(height: 20),
                      Text(
                        'Upcoming',
                        style: TextStyle(
                          fontSize: 14.5,
                          fontWeight: FontWeight.w600,
                          color: titleColor,
                        ),
                      ),
                      const SizedBox(height: 10),
                      for (var i = 0; i < otherItems.length; i++) ...<Widget>[
                        _NotificationRow(
                          task: otherItems[i],
                          stamp: _formatStamp(
                            otherItems[i].reminderAt ??
                                otherItems[i].dueDate ??
                                DateTime.now(),
                          ),
                          titleColor: titleColor,
                          subColor: subColor,
                          mutedColor: mutedColor,
                          onTap: () => onSelectTask(otherItems[i]),
                        ),
                        if (i < otherItems.length - 1)
                          Divider(height: 22, color: border),
                      ],
                    ],
                  ],
                ),
              ),
            ),
        ],
      ),
    );
  }
}

class _NotificationRow extends StatelessWidget {
  const _NotificationRow({
    required this.task,
    required this.stamp,
    required this.titleColor,
    required this.subColor,
    required this.mutedColor,
    required this.onTap,
  });

  final dynamic task;
  final String stamp;
  final Color titleColor;
  final Color subColor;
  final Color mutedColor;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final bool due = task.isReminderDue();
    final Color badgeColor = due
        ? const Color(0xFFEF4444)
        : const Color(0xFF2563EB);
    final String course = (task.course as String?)?.trim() ?? '';
    final String notes = (task.notes as String?)?.trim() ?? '';
    final String subtitle = notes.isNotEmpty
        ? notes
        : course.isNotEmpty
        ? 'Reminder scheduled for $course.'
        : (due
              ? 'This task reminder is due now.'
              : 'Upcoming scheduled task reminder.');

    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(10),
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: 2),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: <Widget>[
            Container(
              width: 38,
              height: 38,
              margin: const EdgeInsets.only(top: 2),
              decoration: BoxDecoration(
                color: badgeColor,
                shape: BoxShape.circle,
              ),
              child: Icon(
                due
                    ? Icons.notifications_active_rounded
                    : Icons.mark_email_unread_rounded,
                color: Colors.white,
                size: 18,
              ),
            ),
            const SizedBox(width: 14),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: <Widget>[
                  Text(
                    task.title as String,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      fontSize: 13.5,
                      fontWeight: FontWeight.w600,
                      color: titleColor,
                    ),
                  ),
                  const SizedBox(height: 3),
                  Text(
                    subtitle,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(fontSize: 12.5, color: subColor),
                  ),
                  const SizedBox(height: 5),
                  Text(
                    stamp,
                    style: TextStyle(fontSize: 11, color: mutedColor),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _HeaderIconButton extends StatelessWidget {
  const _HeaderIconButton({
    required this.icon,
    required this.tooltip,
    required this.onPressed,
  });
  final IconData icon;
  final String tooltip;
  final VoidCallback onPressed;

  @override
  Widget build(BuildContext context) {
    return IconButton(
      tooltip: tooltip,
      onPressed: onPressed,
      icon: Icon(icon, size: AppSizes.iconMd),
      constraints: const BoxConstraints(
        minWidth: AppSizes.touchTarget,
        minHeight: AppSizes.touchTarget,
      ),
      padding: const EdgeInsets.all(12),
    );
  }
}

class _HeaderIconBadge extends StatelessWidget {
  const _HeaderIconBadge({
    required this.icon,
    required this.tooltip,
    required this.badge,
    required this.color,
    required this.onPressed,
  });
  final IconData icon;
  final String tooltip;
  final String badge;
  final Color color;
  final VoidCallback onPressed;

  @override
  Widget build(BuildContext context) {
    return Stack(
      clipBehavior: Clip.none,
      children: [
        _HeaderIconButton(icon: icon, tooltip: tooltip, onPressed: onPressed),
        Positioned(
          right: 2,
          top: 2,
          child: Container(
            padding: const EdgeInsets.symmetric(horizontal: 5, vertical: 2),
            decoration: BoxDecoration(
              color: color,
              borderRadius: BorderRadius.circular(Ds.rSm),
            ),
            child: Text(
              badge,
              style: const TextStyle(
                color: Colors.white,
                fontSize: 12,
                fontWeight: FontWeight.w700,
              ),
            ),
          ),
        ),
      ],
    );
  }
}

class _SyncIndicator extends StatelessWidget {
  const _SyncIndicator({
    required this.pending,
    required this.hasIssue,
    required this.hasConflict,
    required this.onTap,
  });
  final int pending;
  final bool hasIssue;
  final bool hasConflict;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final Color color = hasConflict
        ? Ds.warningAmber
        : hasIssue
        ? scheme.primary
        : scheme.onSurfaceVariant;
    final label = pending > 0
        ? '$pending changes waiting'
        : (hasIssue ? 'Sync status' : 'Synced');

    return Tooltip(
      message: label,
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(Ds.rSm),
        child: ConstrainedBox(
          constraints: const BoxConstraints(
            minWidth: AppSizes.touchTarget,
            minHeight: AppSizes.touchTarget,
          ),
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: AppSpacing.sm),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                Icon(
                  hasConflict ? Icons.cloud_sync_rounded : Icons.cloud_outlined,
                  size: AppSizes.iconMd,
                  color: color,
                ),
                if (pending > 0) ...[
                  const SizedBox(width: 6),
                  const DecoratedBox(
                    decoration: BoxDecoration(
                      color: Ds.warningAmber,
                      shape: BoxShape.circle,
                    ),
                    child: SizedBox(width: 6, height: 6),
                  ),
                ],
              ],
            ),
          ),
        ),
      ),
    );
  }
}
