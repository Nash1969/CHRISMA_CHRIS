import 'dart:convert';

import 'package:chrisma_chris/core/data/app_exception.dart';
import 'package:chrisma_chris/core/data/secure_session_storage.dart';
import 'package:chrisma_chris/core/data/supabase_game_repository.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:integration_test/integration_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

// No hosted traffic. Exercise the real SDK and Android encrypted storage with
// a test-only key, an isolated preferences store and a synthetic HTTP response.
void main() {
  IntegrationTestWidgetsFlutterBinding.ensureInitialized();
  testWidgets('Anonymous SDK request, Android persistence and lost-session guard', (tester) async {
    SharedPreferences.setMockInitialValues({});
    final prefs = await SharedPreferences.getInstance();
    final storage = SecureSessionStorage.forTesting();
    await storage.removePersistedSession();
    addTearDown(storage.removePersistedSession);
    var requests = 0;
    final transport = MockClient((request) async {
      requests++;
      expect(request.url.path, '/auth/v1/signup');
      final body = jsonDecode(request.body) as Map;
      expect(body['data'], {'display_name': 'Winter Player'});
      expect(body.containsKey('email') || body.containsKey('password'), isFalse);
      return http.Response(jsonEncode({
        'token_type': 'bearer',
        'access_token': 'offline-fixture',
        'refresh_token': 'offline-fixture',
        'user': {
          'id': '00000000-0000-4000-8000-000000000099',
          'aud': 'authenticated',
          'role': 'authenticated',
          'is_anonymous': true,
          'created_at': DateTime.now().toUtc().toIso8601String(),
          'app_metadata': {},
          'user_metadata': body['data'],
        },
      }), 200, headers: {'content-type': 'application/json'});
    });
    final sdk = await Supabase.initialize(
      url: 'https://session-test.invalid',
      publishableKey: 'offline-fixture',
      httpClient: transport,
      authOptions: FlutterAuthClientOptions(localStorage: storage, detectSessionInUri: false),
    );
    addTearDown(sdk.dispose);
    final repo = SupabaseGameRepository(sdk.client, prefs);
    await repo.startPlaying('  Winter Player  ');
    expect(sdk.client.auth.currentUser?.isAnonymous, isTrue);
    for (var i = 0; i < 30 && !await storage.hasAccessToken(); i++) {
      await tester.pump(const Duration(milliseconds: 100));
    }
    final persisted = await SecureSessionStorage.forTesting().accessToken();
    expect(persisted != null, isTrue);
    final fresh = SupabaseClient('https://session-test.invalid', 'offline-fixture', httpClient: transport);
    addTearDown(fresh.dispose);
    final restored = SupabaseGameRepository(fresh, prefs);
    await expectLater(restored.startPlaying('Replacement'), throwsA(isA<AppException>()));
    await fresh.auth.recoverSession(persisted!);
    expect(restored.currentUserId, repo.currentUserId);
    await restored.startPlaying('Ignored');
    expect(requests, 1);
  }, timeout: const Timeout(Duration(seconds: 60)));
}
