import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:frontend/features/admin/data/admin_repository.dart';
import 'package:frontend/features/admin/data/models.dart';
import 'package:frontend/features/admin/presentation/pages/admin_dashboard_page.dart';
import 'package:frontend/features/admin/presentation/pages/admin_users_page.dart';
import 'package:frontend/features/authentication/models/session.dart';
import 'package:frontend/features/calendar/data/calendar_preferences_store.dart';
import 'package:frontend/features/calendar/presentation/pages/calendar_page.dart';
import 'package:frontend/features/home/data/task_repository.dart';
import 'package:frontend/features/home/data/task_store.dart';
import 'package:frontend/features/home/models/task.dart';
import 'package:frontend/features/home/screens/home_screen.dart';
import 'package:frontend/features/projects/presentation/pages/projects_page.dart';
import 'package:frontend/features/reports/presentation/pages/reports_page.dart';
import 'package:frontend/features/task_management/presentation/pages/task_management_page.dart';

import '../helpers.dart';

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

Future<TaskStore> _seededStore() async {
  final now = DateTime.now();
  final store = TaskStore(
    repository: InMemoryTaskRepository(
      seed: <String, List<Task>>{
        'u': <Task>[
          for (var i = 0; i < 6; i++)
            makeTask(
              id: 'task-$i',
              title: i.isEven
                  ? 'Task $i: a deliberately long task title that will not fit '
                        'on a single line'
                  : 'Task $i',
              course: 'COMP 2101',
              tags: <String>['exam', 'lab'],
              priority: i.isEven ? TaskPriority.high : TaskPriority.low,
              status: i % 2 == 0 ? TaskStatus.completed : TaskStatus.pending,
              dueDate: i.isEven ? now.subtract(const Duration(days: 2)) : now,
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

Future<void> _setViewport(WidgetTester tester, Size size) async {
  tester.view.physicalSize = size;
  tester.view.devicePixelRatio = 1.0;
  addTearDown(tester.view.resetPhysicalSize);
  addTearDown(tester.view.resetDevicePixelRatio);
}

void main() {
  setUp(() => SharedPreferences.setMockInitialValues({}));

  for (final size in <Size>[const Size(375, 812), const Size(390, 844)]) {
    group('golden ${size.width.toInt()}px', () {
      testWidgets('dashboard golden', (tester) async {
        final store = await _seededStore();
        await _setViewport(tester, size);
        await tester.pumpWidget(
          wrapApp(
            HomeScreen(ownerId: 'u', store: store, displayName: 'Chen Li'),
          ),
        );
        await tester.pumpAndSettle();
        await expectLater(
          find.byType(HomeScreen),
          matchesGoldenFile('goldens/mobile_home_${size.width.toInt()}.png'),
        );
        store.dispose();
      });

      testWidgets('task list golden', (tester) async {
        final store = await _seededStore();
        await _setViewport(tester, size);
        await tester.pumpWidget(
          wrapApp(TaskManagementPage(ownerId: 'u', store: store)),
        );
        await tester.pumpAndSettle();
        await expectLater(
          find.byType(TaskManagementPage),
          matchesGoldenFile('goldens/mobile_tasks_${size.width.toInt()}.png'),
        );
        store.dispose();
      });

      testWidgets('reports golden', (tester) async {
        final store = await _seededStore();
        await _setViewport(tester, size);
        await tester.pumpWidget(
          wrapApp(ReportsPage(ownerId: 'u', store: store)),
        );
        await tester.pumpAndSettle();
        await expectLater(
          find.byType(ReportsPage),
          matchesGoldenFile('goldens/mobile_reports_${size.width.toInt()}.png'),
        );
        store.dispose();
      });

      testWidgets('calendar golden', (tester) async {
        final store = await _seededStore();
        final prefs = CalendarPreferencesStore(ownerId: 'u');
        await prefs.load();
        await _setViewport(tester, size);
        await tester.pumpWidget(
          wrapApp(
            CalendarPage(ownerId: 'u', store: store, preferencesStore: prefs),
          ),
        );
        await tester.pumpAndSettle();
        await expectLater(
          find.byType(CalendarPage),
          matchesGoldenFile(
            'goldens/mobile_calendar_${size.width.toInt()}.png',
          ),
        );
        store.dispose();
      });

      testWidgets('projects golden', (tester) async {
        final store = await _seededStore();
        await _setViewport(tester, size);
        await tester.pumpWidget(
          wrapApp(ProjectsPage(ownerId: 'u', store: store)),
        );
        await tester.pumpAndSettle();
        await expectLater(
          find.byType(ProjectsPage),
          matchesGoldenFile(
            'goldens/mobile_projects_${size.width.toInt()}.png',
          ),
        );
        store.dispose();
      });

      testWidgets('admin users golden', (tester) async {
        await _setViewport(tester, size);
        await tester.pumpWidget(
          wrapApp(
            AdminUsersPage(
              session: _adminSession,
              repository: _FakeAdminUsersRepo(),
            ),
          ),
        );
        await tester.pumpAndSettle();
        await expectLater(
          find.byType(AdminUsersPage),
          matchesGoldenFile(
            'goldens/mobile_admin_users_${size.width.toInt()}.png',
          ),
        );
      });

      testWidgets('admin dashboard golden', (tester) async {
        await _setViewport(tester, size);
        await tester.pumpWidget(
          wrapApp(
            AdminDashboardPage(
              session: _adminSession,
              repository: _FakeAdminRepository(),
            ),
          ),
        );
        await tester.pumpAndSettle();
        await expectLater(
          find.byType(AdminDashboardPage),
          matchesGoldenFile(
            'goldens/mobile_admin_dashboard_${size.width.toInt()}.png',
          ),
        );
      });
    });
  }
}
