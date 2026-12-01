import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:frontend/core/theme/app_theme.dart';
import 'package:frontend/features/assistant/presentation/pages/assistant_page.dart';
import 'package:frontend/features/home/data/task_repository.dart';
import 'package:frontend/features/home/data/task_store.dart';
import 'package:frontend/features/home/models/task.dart';

import '../../helpers.dart';

/// Store that fails on every add, simulating a local-storage outage.
class _FailingStore extends TaskStore {
  _FailingStore()
    : super(repository: InMemoryTaskRepository(), ownerId: 'owner');

  @override
  Future<bool> addTask(TaskDraft draft) async {
    throw StateError('storage unavailable');
  }
}

void main() {
  testWidgets(
    'an unexpected save failure is shown in the conversation and the card '
    'stays retryable',
    (tester) async {
      tester.view.physicalSize = const Size(900, 1800);
      tester.view.devicePixelRatio = 2;
      addTearDown(tester.view.reset);

      final store = _FailingStore();
      await store.load();
      await tester.pumpWidget(
        MaterialApp(
          theme: AuxiliaTheme.light(),
          home: AssistantPage(ownerId: 'owner', store: store),
        ),
      );
      await tester.pumpAndSettle();

      await tester.enterText(
        find.byType(TextField),
        'Create a task to buy milk',
      );
      await tester.tap(find.byTooltip('Send message'));
      await tester.pump(const Duration(milliseconds: 400));
      await tester.pumpAndSettle();

      expect(find.text('Confirm'), findsOneWidget);
      await tester.tap(find.text('Confirm'));
      await tester.pumpAndSettle();

      // The unexpected StateError must be reported, not escape unhandled.
      expect(tester.takeException(), isNull);
      expect(
        find.textContaining('Your tasks were not changed'),
        findsOneWidget,
      );
      // The card returns to pending so the user can retry.
      expect(find.text('Confirm'), findsOneWidget);
    },
  );
}
