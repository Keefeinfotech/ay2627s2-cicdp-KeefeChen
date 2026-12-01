import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:frontend/core/network/api_client.dart';
import 'package:frontend/features/home/data/api_task_repository.dart';
import 'package:frontend/features/home/models/task.dart';
import 'package:frontend/features/sync/models/sync_conflict.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../helpers.dart';

http.Response _json(Object body, {int statusCode = 200}) {
  return http.Response(
    jsonEncode(body),
    statusCode,
    headers: <String, String>{'content-type': 'application/json'},
  );
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  setUp(() {
    SharedPreferences.setMockInitialValues(<String, Object>{});
  });

  test('resolving a conflict with keepLocal preserves the local task in cache',
      () async {
    var postCount = 0;
    final client = MockClient((request) async {
      if (request.method == 'POST' &&
          request.url.path == '/api/tasks') {
        postCount += 1;
        if (postCount == 1) {
          // Force a create collision so a conflict is recorded.
          return _json(<String, dynamic>{
            'error': 'Already exists',
            'code': 'TASK_ALREADY_EXISTS',
          }, statusCode: 409);
        }
        // The conflict-resolution push succeeds.
        return _json(<String, dynamic>{
          'message': 'Task created',
          'task': <String, dynamic>{'_id': 'task-1', 'title': 'Local edit'},
        }, statusCode: 201);
      }
      if (request.method == 'GET' && request.url.path == '/api/tasks') {
        return _json(<String, dynamic>{
          'data': <dynamic>[],
          'pagination': <String, dynamic>{'hasNextPage': false},
        });
      }
      return _json(<String, dynamic>{});
    });
    final repository = ApiTaskRepository(
      token: 'token-1',
      api: ApiClient(baseUrl: 'https://auxilia.test', client: client),
    );

    final task = makeTask(id: 'task-1', title: 'Local edit');
    await repository.save('owner', <Task>[task]);

    // Flush processes the queued create, which collides and creates a conflict.
    await repository.retrySync();
    for (var i = 0; i < 20 && repository.conflicts.isEmpty; i++) {
      await Future<void>.delayed(const Duration(milliseconds: 10));
    }
    expect(repository.conflicts, hasLength(1));
    final conflict = repository.conflicts.single;

    final result = await repository.resolveConflict(
      conflict,
      ConflictResolution.keepLocal,
    );

    expect(result.success, isTrue);
    final cached = await repository.load('owner');
    expect(
      cached.any((t) => t.id == task.id),
      isTrue,
      reason: 'keep-local must keep the local task in the offline cache',
    );
  });
}
