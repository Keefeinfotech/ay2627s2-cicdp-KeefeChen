import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:frontend/core/network/api_client.dart';
import 'package:frontend/features/home/data/api_task_repository.dart';
import 'package:frontend/features/home/models/task.dart';
import 'package:frontend/features/sync/models/sync_operation.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../helpers.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  setUp(() {
    SharedPreferences.setMockInitialValues(<String, Object>{});
  });

  test('offline clear keeps the delete queued for later sync', () async {
    final client = MockClient(
      (_) async => http.Response(
        jsonEncode(<String, dynamic>{}),
        200,
        headers: <String, String>{'content-type': 'application/json'},
      ),
    );
    final repository = ApiTaskRepository(
      token: '', // offline / guest: no token available
      api: ApiClient(baseUrl: 'https://auxilia.test', client: client),
    );

    await repository.save('owner', <Task>[
      makeTask(id: 'task-1', title: 'Offline task'),
    ]);
    expect(repository.operations, hasLength(1));
    expect(repository.operations.single.type, SyncOperationType.create);

    await repository.clear('owner');

    // Clearing while offline must keep the delete so it replays when the
    // device reconnects; otherwise the remote task reappears on next load.
    expect(
      repository.operations,
      hasLength(1),
      reason: 'offline clear must retain a queued delete operation',
    );
    expect(repository.operations.single.type, SyncOperationType.delete);
    expect(await repository.load('owner'), isEmpty);
  });
}
