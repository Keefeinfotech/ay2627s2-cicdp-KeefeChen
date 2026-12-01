import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:frontend/features/admin/data/admin_repository.dart';
import 'package:frontend/features/admin/data/models.dart';
import 'package:frontend/features/admin/presentation/pages/admin_dashboard_page.dart';
import 'package:frontend/features/admin/presentation/pages/admin_users_page.dart';
import 'package:frontend/features/authentication/models/session.dart';
import 'package:frontend/features/calendar/data/calendar_preferences_store.dart';
import 'package:frontend/features/calendar/presentation/pages/calendar_page.dart';
import 'package:frontend/features/groups/data/groups_repository.dart';
import 'package:frontend/features/groups/models/group.dart';
import 'package:frontend/features/groups/presentation/pages/groups_page.dart';
import 'package:frontend/features/home/data/task_repository.dart';
import 'package:frontend/features/home/data/task_store.dart';
import 'package:frontend/features/home/models/task.dart';
import 'package:frontend/features/home/screens/home_screen.dart';
import 'package:frontend/features/profile/pages/profile_page.dart';
import 'package:frontend/features/projects/presentation/pages/projects_page.dart';
import 'package:frontend/features/reports/presentation/pages/reports_page.dart';
import 'package:frontend/features/task_management/presentation/pages/task_management_page.dart';

import '../helpers.dart';

/// Mobile viewports that must stay usable.
const Size _phone320 = Size(320, 720);
const Size _phone375 = Size(375, 812);
const Size _phone390 = Size(390, 844);
const Size _phone430 = Size(430, 932);

/// Tablet / small-desktop viewports.
const Size _tablet600 = Size(600, 960);
const Size _tablet768 = Size(768, 1024);
const Size _tablet1024 = Size(1024, 768);

/// Desktop sanity check so mobile fixes never regress wide layouts.
const Size _desktop = Size(1280, 900);

const List<Size> _mobileSizes = <Size>[
  _phone320,
  _phone375,
  _phone390,
  _phone430,
];

const List<Size> _tabletSizes = <Size>[_tablet600, _tablet768, _tablet1024];

Future<TaskStore> _seededStore() async {
  final now = DateTime.now();
  final store = TaskStore(
    repository: InMemoryTaskRepository(
      seed: <String, List<Task>>{
        'u': <Task>[
          for (var i = 0; i < 12; i++)
            makeTask(
              id: 'task-$i',
              title: i.isEven
                  ? 'Task $i: a deliberately long title that will not fit '
                        'inside a single line on a narrow phone'
                  : 'Task $i',
              course: 'COMP 2101',
              tags: <String>['exam', 'lab'],
              priority: i.isEven ? TaskPriority.high : TaskPriority.low,
              status: i % 3 == 0 ? TaskStatus.completed : TaskStatus.pending,
              dueDate: i.isEven
                  ? now.subtract(const Duration(days: 2))
                  : now.add(const Duration(days: 3)),
            ),
        ],
      },
    ),
    ownerId: 'u',
    pageSize: 20,
  );
  await store.load();
  return store;
}

/// Drains layout/overflow exceptions reported while pumping a screen.
List<String> _drainExceptions(WidgetTester tester) {
  final issues = <String>[];
  while (true) {
    Object? exception;
    try {
      exception = tester.takeException();
    } catch (_) {
      break;
    }
    if (exception == null) break;
    issues.add(exception.toString());
  }
  return issues;
}

Future<void> _setViewport(WidgetTester tester, Size size) async {
  tester.view.physicalSize = size;
  tester.view.devicePixelRatio = 1.0;
  addTearDown(tester.view.resetPhysicalSize);
  addTearDown(tester.view.resetDevicePixelRatio);
}

/// Scrolls every scrollable on screen so lazily built content renders too.
Future<void> _scrollThrough(WidgetTester tester) async {
  for (var pass = 0; pass < 6; pass++) {
    if (find.byType(Scrollable).evaluate().isEmpty) break;
    var moved = false;
    for (final element in find.byType(Scrollable).evaluate()) {
      final state = element is StatefulElement ? element.state : null;
      if (state is! ScrollableState) continue;
      final position = state.position;
      if (position.maxScrollExtent <= position.minScrollExtent) continue;
      if (state.context.mounted) {
        final render = state.context.findRenderObject();
        final viewport = Offset.zero & tester.getSize(find.byType(MaterialApp));
        if (render is RenderBox && render.attached && render.hasSize) {
          final origin = render.localToGlobal(Offset.zero);
          if (!(origin & render.size).overlaps(viewport)) continue;
        }
      }
      final bool horizontal =
          state.axisDirection == AxisDirection.right ||
          state.axisDirection == AxisDirection.left;
      final delta = horizontal ? const Offset(-200, 0) : const Offset(0, -260);
      try {
        await tester.drag(
          find.byWidget(element.widget),
          delta,
          warnIfMissed: false,
        );
        await tester.pumpAndSettle();
        moved = true;
      } catch (_) {
        // A scrollable may disappear mid-drag; ignore and continue.
      }
    }
    if (!moved) break;
  }
}

/// Pumps [page], scrolls through it and reports anything that overflowed.
Future<List<String>> _audit(
  WidgetTester tester, {
  required Size size,
  required Widget page,
  bool scroll = true,
}) async {
  await _setViewport(tester, size);
  await tester.pumpWidget(wrapApp(page));
  await tester.pumpAndSettle();
  var issues = <String>[
    ..._drainExceptions(tester),
    ..._structuralIssues(tester, size),
  ];
  if (scroll) {
    await _scrollThrough(tester);
    issues = <String>[
      ...issues,
      ..._drainExceptions(tester),
      ..._structuralIssues(tester, size),
    ];
  }
  // de-duplicate: the same widget is inspected twice.
  return issues.toSet().toList(growable: false);
}

/// Fails with a readable summary of every layout problem found.
void _expectClean(String name, Size size, List<String> issues) {
  final label = '${size.width.toInt()}x${size.height.toInt()}';
  expect(
    issues,
    isEmpty,
    reason:
        '$name at $label px produced layout errors:\n'
        '${issues.join('\n')}',
  );
}

/// True when some ancestor scrolls horizontally, so content may legitimately
/// start outside the viewport.
bool _insideHorizontalScrollable(Element element) {
  var found = false;
  element.visitAncestorElements((ancestor) {
    if (ancestor.widget is Scrollable) {
      final scrollable = ancestor.widget as Scrollable;
      final bool horizontal =
          scrollable.axisDirection == AxisDirection.right ||
          scrollable.axisDirection == AxisDirection.left;
      if (horizontal) {
        found = true;
      }
    }
    // Keep walking so the nearest horizontal scroller is respected.
    return true;
  });
  return found;
}

/// True when [element] sits inside an [IconButton], whose own minimum size we
/// already validate at the button level.
bool _insideIconButton(Element element) {
  var found = false;
  element.visitAncestorElements((ancestor) {
    if (ancestor.widget is IconButton) {
      found = true;
      return true;
    }
    return true;
  });
  return found;
}

/// True when [element] sits inside a Material chip, which enforces its own
/// minimum interactive size (kMinInteractiveDimension).
bool _insideChip(Element element) {
  var found = false;
  element.visitAncestorElements((ancestor) {
    if (ancestor.widget is Chip ||
        ancestor.widget is FilterChip ||
        ancestor.widget is ChoiceChip ||
        ancestor.widget is ActionChip ||
        ancestor.widget is InputChip) {
      found = true;
      return true;
    }
    return true;
  });
  return found;
}

bool _isInteractive(Widget widget) =>
    widget is ButtonStyleButton ||
    widget is IconButton ||
    widget is InkResponse ||
    widget is DropdownButton;

/// Short human-readable label for an interactive widget, used in touch-target
/// flags so the exact control can be identified from the failure output.
String _describeWidget(Widget widget) {
  if (widget is Text) {
    final data = widget.data;
    if (data != null)
      return data.length > 30 ? '${data.substring(0, 30)}…' : data;
    return widget.textSpan?.toPlainText() ?? 'text';
  }
  if (widget is RichText) return widget.text.toPlainText();
  if (widget is Icon) return widget.icon.toString();
  if (widget is Tooltip) return widget.message ?? '';
  if (widget is InkWell) {
    final child = widget.child;
    if (child is Text) {
      final data = child.data;
      if (data != null) return data;
    }
    if (child is RichText) return child.text.toPlainText();
    if (child is Icon) return child.icon.toString();
    if (child != null) return child.runtimeType.toString();
    return widget.runtimeType.toString();
  }
  if (widget is InkResponse) {
    final child = widget.child;
    if (child is Text) {
      final data = child.data;
      if (data != null) return data;
    }
    if (child is RichText) return child.text.toPlainText();
    if (child is Icon) return child.icon.toString();
    if (child != null) return child.runtimeType.toString();
    return widget.runtimeType.toString();
  }
  if (widget is ButtonStyleButton) return widget.runtimeType.toString();
  return widget.runtimeType.toString();
}

/// Structural checks that RenderFlex overflow reporting cannot catch:
/// content painted outside the viewport and touch targets below 44 px.
List<String> _structuralIssues(WidgetTester tester, Size size) {
  final issues = <String>[];
  final viewport = size;

  Element? elementRoot;
  for (final element in find.byType(MaterialApp).evaluate()) {
    elementRoot = element;
    break;
  }

  void visit(Element element) {
    final renderObject = element.renderObject;
    if (renderObject is RenderBox && renderObject.attached) {
      // --- Touch targets -------------------------------------------------
      // IconButtons apply their own minimum size (min 44x44 on phones), and
      // the inner InkWell may report a smaller box than the button itself.
      // Validate the button instead of its descendant InkWell.
      // Chips enforce their own minimum interactive size, so their internal
      // InkWells do not need a separate check here.
      if (_isInteractive(element.widget) &&
          !_insideIconButton(element) &&
          !_insideChip(element)) {
        final w = renderObject.size.width;
        final h = renderObject.size.height;
        if (h < 44 || w < 44) {
          final chain = <String>[];
          element.visitAncestorElements((ancestor) {
            chain.add(ancestor.widget.runtimeType.toString());
            return true;
          });
          issues.add(
            'Touch target ${w.toStringAsFixed(0)}x${h.toStringAsFixed(0)} '
            '(${element.widget.runtimeType} "${_describeWidget(element.widget)}") '
            'is smaller than 44x44; chain: ${chain.join(' > ')}. '
            'at ${renderObject.localToGlobal(Offset.zero).dx.toStringAsFixed(0)},'
            '${renderObject.localToGlobal(Offset.zero).dy.toStringAsFixed(0)}',
          );
        }
      }

      // --- Horizontally clipped content ---------------------------------
      if (element.widget is Text || element.widget is RichText) {
        if (renderObject is RenderParagraph) {
          if (!_insideHorizontalScrollable(element) &&
              renderObject.size.width > 0) {
            final topLeft = renderObject.localToGlobal(Offset.zero);
            final right = topLeft.dx + renderObject.size.width;
            if (topLeft.dx < -0.5 || right > viewport.width + 0.5) {
              issues.add(
                'Text "${_describe(element.widget)}" spans '
                '${topLeft.dx.toStringAsFixed(0)}..${right.toStringAsFixed(0)} '
                'in a ${viewport.width.toStringAsFixed(0)}px viewport.',
              );
            }
          }
        }
      }
    }
    element.visitChildren(visit);
  }

  if (elementRoot != null) visit(elementRoot);
  return issues;
}

String _describe(Widget widget) {
  if (widget is Text) {
    final data = widget.data;
    if (data != null) {
      return data.length > 40 ? '${data.substring(0, 40)}…' : data;
    }
    final plain = widget.textSpan?.toPlainText() ?? '';
    return plain.length > 40 ? '${plain.substring(0, 40)}…' : plain;
  }
  if (widget is RichText) {
    final plain = widget.text.toPlainText();
    return plain.length > 40 ? '${plain.substring(0, 40)}…' : plain;
  }
  return 'rich text';
}

class _FakeGroupsRepo extends GroupsRepository {
  _FakeGroupsRepo() : super(token: 't');
  @override
  Future<List<StudyGroup>> list({int page = 1, int limit = 50}) async =>
      <StudyGroup>[
        StudyGroup(
          id: 'g1',
          name: 'Algorithms study circle that meets every week',
          description: 'Weekly problem sets and past-paper walkthroughs.',
          visibility: 'PRIVATE',
          ownerId: 'u',
          createdAt: DateTime(2026, 1, 1),
          updatedAt: DateTime(2026, 1, 1),
          role: 'OWNER',
        ),
      ];
}

class _FakeAdminRepository extends AdminRepository {
  _FakeAdminRepository() : super(token: 'demo-token');

  @override
  Future<AdminStats> fetchStats() async => const AdminStats(
    users: AdminUserStats(
      total: 42,
      active: 30,
      disabled: 10,
      pending: 2,
      newLast7Days: 5,
    ),
    tasks: AdminTaskStats(
      total: 130,
      todo: 40,
      inProgress: 20,
      completed: 60,
      archived: 10,
      completionRate: 0.5,
      createdLast7Days: 12,
      completedLast7Days: 9,
    ),
    taskCreationTrend: <AdminTrendPoint>[
      AdminTrendPoint(date: '2026-11-01', count: 3),
      AdminTrendPoint(date: '2026-11-02', count: 4),
    ],
    taskCompletionTrend: <AdminTrendPoint>[
      AdminTrendPoint(date: '2026-11-01', count: 2),
      AdminTrendPoint(date: '2026-11-02', count: 1),
    ],
  );
}

class _FakeAdminUsersRepo extends AdminRepository {
  _FakeAdminUsersRepo() : super(token: 'demo-token');

  @override
  Future<AdminUsersPageData> fetchUsers({
    String? search,
    String? status,
    int page = 1,
    int limit = 10,
  }) async => AdminUsersPageData(
    items: <AdminUserSummary>[
      for (var i = 0; i < 6; i++)
        AdminUserSummary(
          id: 'u$i',
          name: 'A student with a long name $i',
          email: 'student.$i@university.example.edu',
          role: i.isEven ? 'user' : 'admin',
          status: i.isEven ? 'active' : 'pending',
          createdAt: DateTime(2026, 1, 5),
          lastLoginAt: DateTime(2026, 11, 1),
        ),
    ],
    total: 6,
    page: page,
    limit: limit,
    totalPages: 3,
  );
}

const Session _adminSession = Session(
  token: 'demo-token',
  email: 'admin@auxilia.demo',
  name: 'Demo Admin',
  role: 'admin',
);

void main() {
  setUp(() => SharedPreferences.setMockInitialValues({}));

  for (final size in <Size>[..._mobileSizes, ..._tabletSizes]) {
    testWidgets('Dashboard is usable at ${size.width.toInt()}px', (
      tester,
    ) async {
      final store = await _seededStore();
      final issues = await _audit(
        tester,
        size: size,
        page: HomeScreen(ownerId: 'u', store: store, displayName: 'Chen Li'),
      );
      _expectClean('Dashboard', size, issues);
      store.dispose();
    });

    testWidgets('Task list is usable at ${size.width.toInt()}px', (
      tester,
    ) async {
      final store = await _seededStore();
      final issues = await _audit(
        tester,
        size: size,
        page: TaskManagementPage(ownerId: 'u', store: store),
      );
      _expectClean('Task list', size, issues);
      store.dispose();
    });

    testWidgets('Reports is usable at ${size.width.toInt()}px', (tester) async {
      final store = await _seededStore();
      final issues = await _audit(
        tester,
        size: size,
        page: ReportsPage(ownerId: 'u', store: store),
      );
      _expectClean('Reports', size, issues);
      store.dispose();
    });

    testWidgets('Calendar is usable at ${size.width.toInt()}px', (
      tester,
    ) async {
      final store = await _seededStore();
      final prefs = CalendarPreferencesStore(ownerId: 'u');
      await prefs.load();
      final issues = await _audit(
        tester,
        size: size,
        page: CalendarPage(ownerId: 'u', store: store, preferencesStore: prefs),
      );
      _expectClean('Calendar', size, issues);
      store.dispose();
    });

    testWidgets('Projects is usable at ${size.width.toInt()}px', (
      tester,
    ) async {
      final store = await _seededStore();
      final issues = await _audit(
        tester,
        size: size,
        page: ProjectsPage(ownerId: 'u', store: store),
      );
      _expectClean('Projects', size, issues);
      store.dispose();
    });

    testWidgets('Groups is usable at ${size.width.toInt()}px', (tester) async {
      final store = await _seededStore();
      const session = Session(token: 't', email: 'a@b.com');
      final issues = await _audit(
        tester,
        size: size,
        page: GroupsPage(
          store: store,
          session: session,
          repository: _FakeGroupsRepo(),
        ),
      );
      _expectClean('Groups', size, issues);
      store.dispose();
    });

    testWidgets('Profile is usable at ${size.width.toInt()}px', (tester) async {
      final store = await _seededStore();
      final issues = await _audit(
        tester,
        size: size,
        page: ProfilePage(
          store: store,
          displayName: 'Chen Li',
          onOpenAssistant: () {},
        ),
      );
      _expectClean('Profile', size, issues);
      store.dispose();
    });

    testWidgets('Admin dashboard is usable at ${size.width.toInt()}px', (
      tester,
    ) async {
      final issues = await _audit(
        tester,
        size: size,
        page: AdminDashboardPage(
          session: _adminSession,
          repository: _FakeAdminRepository(),
        ),
      );
      _expectClean('Admin dashboard', size, issues);
    });

    testWidgets('Admin user list is usable at ${size.width.toInt()}px', (
      tester,
    ) async {
      final issues = await _audit(
        tester,
        size: size,
        page: AdminUsersPage(
          session: _adminSession,
          repository: _FakeAdminUsersRepo(),
        ),
      );
      _expectClean('Admin users', size, issues);
    });
  }

  testWidgets('Dashboard keeps its desktop layout at 1280px', (tester) async {
    final store = await _seededStore();
    final issues = await _audit(
      tester,
      size: _desktop,
      page: HomeScreen(ownerId: 'u', store: store, displayName: 'Chen Li'),
    );
    _expectClean('Dashboard', _desktop, issues);
    store.dispose();
  });

  testWidgets('Reports keeps its desktop layout at 1280px', (tester) async {
    final store = await _seededStore();
    final issues = await _audit(
      tester,
      size: _desktop,
      page: ReportsPage(ownerId: 'u', store: store),
    );
    _expectClean('Reports', _desktop, issues);
    store.dispose();
  });

  testWidgets('Task list keeps its desktop layout at 1280px', (tester) async {
    final store = await _seededStore();
    final issues = await _audit(
      tester,
      size: _desktop,
      page: TaskManagementPage(ownerId: 'u', store: store),
    );
    _expectClean('Task list', _desktop, issues);
    store.dispose();
  });
}
