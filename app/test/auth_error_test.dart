import 'package:chrisma_chris/core/data/auth_error.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

void main() {
  for (final entry in {
    'over_request_rate_limit': 'auth_limit',
    'anonymous_provider_disabled': 'anonymous_disabled',
    'signup_disabled': 'signup_disabled',
  }.entries) {
    test('Handles ${entry.key} without disclosing server text', () {
      final result = mapAuthError(AuthException('private input', code: entry.key, statusCode: '422'));
      expect(result.code, entry.value);
      expect(result.message, contains('HTTP 422 / ${entry.key}'));
      expect(result.message, isNot(contains('private input')));
    });
  }
  test('Reports profile errors without exposing provider text', () {
    expect(mapAuthError(const AuthException('Database error saving new user', statusCode: '500')).code, 'profile_creation');
    expect(mapAuthError(const AuthException('private', code: 'a@b.com', statusCode: 'invalid')).detail, 'HTTP unknown / unknown');
  });
}
