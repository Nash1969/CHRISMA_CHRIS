import 'package:flutter/foundation.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import 'app_exception.dart';

/// Never print AuthException.toString(), provider messages, or request data.
AppException mapAuthError(AuthException error) {
  final status = RegExp(r'^[1-5][0-9]{2}$').hasMatch(error.statusCode ?? '') ? error.statusCode! : 'unknown';
  final code = RegExp(r'^[a-z][a-z0-9_]{1,63}$').hasMatch(error.code ?? '') ? error.code! : 'unknown';
  final text = error.message.toLowerCase();
  final reason = switch (code) {
    'anonymous_provider_disabled' || 'anonymous_sign_ins_disabled' => 'anonymous_disabled',
    'over_request_rate_limit' => 'auth_limit',
    'signup_disabled' => 'signup_disabled',
    'session_expired' || 'refresh_token_not_found' => 'session_expired',
    _ when status == '429' => 'auth_limit',
    _ when text.contains('database error saving new user') => 'profile_creation',
    _ when text.contains('invalid api key') => 'not_configured',
    _ when text.contains('socketexception') || text.contains('clientexception') || text.contains('timed out') => 'auth_network',
    _ => 'auth_failure',
  };
  final reference = 'HTTP $status / $code';
  if (kDebugMode) debugPrint('AuthException $reference ($reason)');
  return AppException(reason, reference);
}
