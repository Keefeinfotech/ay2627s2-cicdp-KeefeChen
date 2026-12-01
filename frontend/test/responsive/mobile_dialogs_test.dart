import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:frontend/features/calendar/presentation/widgets/calendar_event_editor.dart';
import 'package:frontend/features/groups/models/group.dart';
import 'package:frontend/features/groups/presentation/widgets/group_dialogs.dart';
import 'package:frontend/features/home/models/task.dart';
import 'package:frontend/features/projects/presentation/widgets/project_editor_dialog.dart';
import 'package:frontend/features/task_management/presentation/widgets/quick_add_task_sheet.dart';

/// Dialogs and sheets are easy to forget in responsive audits: they use their
/// own constraints and are rendered above the page. Verify the main forms
/// remain usable at the narrowest supported phone width.
void main() {
  void setViewport(WidgetTester tester) {
    tester.view.physicalSize = const Size(320, 720);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
  }

  Widget host(Future<void> Function(BuildContext) open) {
    return MaterialApp(
      home: Scaffold(
        body: Builder(
          builder: (context) => ElevatedButton(
            onPressed: () => open(context),
            child: const Text('open'),
          ),
        ),
      ),
    );
  }

  final StudyGroup group = StudyGroup(
    id: 'g1',
    name: 'Study',
    description: 'd',
    visibility: 'PRIVATE',
    ownerId: 'u',
    createdAt: DateTime(2026, 1, 1),
    updatedAt: DateTime(2026, 1, 1),
    role: 'OWNER',
  );

  testWidgets('group form dialog fits 320px and validates', (tester) async {
    setViewport(tester);
    await tester.pumpWidget(
      host((context) async => showGroupFormDialog(context)),
    );
    await tester.tap(find.text('open'));
    await tester.pumpAndSettle();

    expect(find.byType(AlertDialog), findsOneWidget);
    expect(find.byType(TextFormField), findsNWidgets(2));
    expect(tester.takeException(), isNull);

    await tester.tap(find.text('Create group'));
    await tester.pump();
    expect(find.textContaining('at least 2 characters'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('invite dialog fits 320px and validates', (tester) async {
    setViewport(tester);
    await tester.pumpWidget(
      host((context) async => showInviteMemberDialog(context, group: group)),
    );
    await tester.tap(find.text('open'));
    await tester.pumpAndSettle();

    expect(find.textContaining('Invite to Study'), findsOneWidget);
    expect(tester.takeException(), isNull);

    await tester.tap(find.text('Create invitation'));
    await tester.pump();
    expect(tester.takeException(), isNull);
  });

  testWidgets('project editor dialog fits 320px', (tester) async {
    setViewport(tester);
    await tester.pumpWidget(
      host((context) async => showProjectEditorDialog(context)),
    );
    await tester.tap(find.text('open'));
    await tester.pumpAndSettle();

    expect(find.byType(AlertDialog), findsOneWidget);
    expect(find.byType(TextFormField), findsWidgets);
    expect(tester.takeException(), isNull);
  });

  testWidgets('quick add sheet fits 320px and submits', (tester) async {
    setViewport(tester);
    await tester.pumpWidget(
      host((context) async {
        await showModalBottomSheet<bool>(
          context: context,
          isScrollControlled: true,
          builder: (_) => QuickAddTaskSheet(
            onSubmit: (TaskDraft draft) async => true,
            projects: const <String>['COMP 2101'],
            initialTitle: 'Submit lab report tomorrow high priority',
          ),
        );
      }),
    );
    await tester.tap(find.text('open'));
    await tester.pumpAndSettle();

    expect(find.text('Quick add'), findsOneWidget);
    expect(find.text('Create task'), findsOneWidget);
    expect(tester.takeException(), isNull);

    await tester.tap(find.text('Create task'));
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);
  });

  testWidgets('calendar event editor fits 320px and validates', (tester) async {
    setViewport(tester);
    await tester.pumpWidget(
      host((context) async {
        await showModalBottomSheet(
          context: context,
          isScrollControlled: true,
          builder: (_) => CalendarEventEditor(
            initialDate: DateTime(2026, 1, 1),
            projects: const <String>['P1'],
          ),
        );
      }),
    );
    await tester.tap(find.text('open'));
    await tester.pumpAndSettle();

    expect(find.text('Add event'), findsOneWidget);
    expect(tester.takeException(), isNull);

    await tester.ensureVisible(find.text('Add event'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Add event'));
    await tester.pump();
    expect(find.text('Give the event a short title.'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });
}
