import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:frontend/core/layout/app_shell.dart';
import 'package:frontend/core/routing/app_router.dart';
import 'package:frontend/core/theme/app_theme.dart';
import 'package:frontend/core/widgets/app_navigation.dart';
import 'package:frontend/features/home/data/task_repository.dart';
import 'package:frontend/features/home/data/task_store.dart';

/// The full shell must stay navigable on every supported phone width: the
/// bottom bar exposes the primary destinations and the drawer exposes the
/// secondary ones that do not fit in the bar.
void main() {
  setUp(() => SharedPreferences.setMockInitialValues(<String, Object>{}));

  for (final width in <double>[320, 375, 390, 430]) {
    testWidgets('shell navigation works at ${width.toInt()}px', (tester) async {
      tester.view.physicalSize = Size(width, 800);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);

      final store = TaskStore(
        repository: InMemoryTaskRepository(),
        ownerId: 'owner',
      );
      await tester.pumpWidget(
        MaterialApp(
          theme: AuxiliaTheme.light(),
          onGenerateRoute: AppRouter.onGenerateRoute,
          home: AppShell(ownerId: 'owner', store: store),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.byType(NavigationBar), findsOneWidget);
      expect(find.byType(AppNavigationRail), findsNothing);
      expect(tester.takeException(), isNull);

      // Bottom bar: tapping the second destination opens the task list.
      final nav = find.byType(NavigationBar);
      final destinations = find.descendant(
        of: nav,
        matching: find.byType(NavigationDestination),
      );
      expect(destinations, findsNWidgets(5));
      await tester.tap(destinations.at(1));
      await tester.pumpAndSettle();
      expect(find.text('New task'), findsOneWidget);
      expect(tester.takeException(), isNull);

      // Drawer: the overflow menu exposes the secondary sections.
      await tester.tap(find.byTooltip('All sections'));
      await tester.pumpAndSettle();
      final drawer = find.byType(Drawer);
      expect(drawer, findsOneWidget);
      for (final label in <String>['Projects', 'Groups', 'Reports']) {
        expect(
          find.descendant(of: drawer, matching: find.text(label)),
          findsOneWidget,
        );
      }
      expect(tester.takeException(), isNull);

      // Navigating from the drawer actually switches the visible page.
      await tester.tap(
        find.descendant(of: drawer, matching: find.text('Groups')),
      );
      await tester.pumpAndSettle();
      expect(find.byType(Drawer), findsNothing);
      expect(find.text('Sign in to use groups'), findsOneWidget);
      expect(tester.takeException(), isNull);

      store.dispose();
    });
  }
}
