import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';

import 'package:frontend/core/network/api_client.dart';
import 'package:frontend/core/network/api_endpoints.dart';
import 'package:frontend/features/authentication/data/auth_service.dart';
import 'package:frontend/features/authentication/data/session_store.dart';
import 'package:frontend/features/authentication/models/session.dart';

http.Response _json(Object body, {int statusCode = 200}) {
  return http.Response(
    jsonEncode(body),
    statusCode,
    headers: <String, String>{'content-type': 'application/json'},
  );
}

class _FakeSessionStore extends SessionStore {
  Session? current;

  @override
  Future<Session?> read() async => current;

  @override
  Future<void> write(Session session) async => current = session;

  @override
  Future<void> clear() async => current = null;
}

void main() {
  setUp(() {
    ApiClient.resetTokenCache();
    ApiClient.tokenRefresher = null;
  });

  tearDown(() {
    ApiClient.tokenRefresher = null;
    ApiClient.resetTokenCache();
  });

  test(
    'validateSession returns the rotated session after a silent refresh',
    () async {
      final store = _FakeSessionStore()
        ..current = const Session(
          token: 'old-token',
          email: 'ada@example.com',
          name: 'Ada',
          refreshToken: 'old-refresh',
        );
      final auth = AuthService(
        api: ApiClient(
          baseUrl: 'https://auxilia.test',
          client: MockClient((request) async {
            if (request.url.path == ApiEndpoints.authMe) {
              if (request.headers['Authorization'] == 'Bearer old-token') {
                return _json(<String, dynamic>{
                  'error': 'expired',
                }, statusCode: 401);
              }
              return _json(<String, dynamic>{
                'user': <String, dynamic>{'email': 'ada@example.com'},
              });
            }
            if (request.url.path == ApiEndpoints.authRefresh) {
              return _json(<String, dynamic>{
                'token': 'new-token',
                'refreshToken': 'new-refresh',
                'user': <String, dynamic>{
                  'email': 'ada@example.com',
                  'name': 'Ada',
                },
              });
            }
            return _json(<String, dynamic>{});
          }),
        ),
        sessions: store,
      );
      ApiClient.tokenRefresher = auth.refreshSilently;

      final restored = await auth.validateSession(
        const Session(
          token: 'old-token',
          email: 'ada@example.com',
          name: 'Ada',
          refreshToken: 'old-refresh',
        ),
      );

      expect(store.current?.token, 'new-token');
      expect(
        restored?.token,
        'new-token',
        reason:
            'a silently refreshed session must be returned so callers do not '
            'keep using the expired access token',
      );
    },
  );
}
