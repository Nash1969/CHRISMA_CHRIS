/// A failure the UI can explain. `code` is the stable server code (see backend public.fail()).
class AppException implements Exception {
  const AppException(this.code, [this.detail]);
  final String code;
  final String? detail;

  bool get isNetwork => code == 'network';
  bool get isAuth => code == 'not_authenticated' || code == 'session_expired';

  String get message {
    final label = _messages[code] ?? 'Something went wrong. Please try again.';
    if (detail != null && RegExp(r'^HTTP (?:[1-5][0-9]{2}|unknown) / [a-z][a-z0-9_]{1,63}$').hasMatch(detail!)) {
      return '$label ($detail)';
    }
    return label;
  }

  @override
  String toString() => 'AppException($code${detail == null ? '' : ': $detail'})';

  static const _messages = <String, String>{
    'identity_locked': 'Reconnect and reopen the app to restore your saved player.',
    'invalid_name': 'Enter a name with 2 to 40 characters.',
    'anonymous_disabled': 'New players are temporarily unavailable. Contact the organizer.',
    'network': "You're offline. We'll show what we saved and retry when you're back.",
    'not_authenticated': 'Reconnect and reopen the app to resume your player.',
    'session_expired': 'Your session expired. Reconnect and reopen the app to resume your player.',
    'auth_limit': 'Too many attempts. This network has reached its player limit. Try again later.',
    'signup_disabled': 'New players are temporarily disabled. Contact the organizer.',
    'profile_creation': 'The server could not create your profile. Contact the organizer before retrying.',
    'auth_network': 'Check your internet connection and try again.',
    'auth_failure': 'Authentication failed. Share the error code with the organizer. Your saved player has not been replaced.',
    'profile_missing': 'Your profile could not be found. Reconnect and reopen the app to resume your player.',
    'not_member': "You're not a member of this group.",
    'rpc_unavailable': 'This feature is not available on the server yet. No changes were made.',
    'not_organizer': 'Only the organizer can do that.',
    'invalid_code': "This invitation doesn't exist, has expired or was revoked. Ask your organizer for a new code.",
    'round_not_available': 'This round is no longer available to you. Your history from earlier rounds is still here.',
    'game_started': 'There are no more rounds to join.',
    'round_changing': 'The round is changing. Refresh participants and try again.',
    'late_pairing_unavailable': 'No safe pairing was found. Try again or wait until the next round.',
    'group_full': 'This group is full.',
    'removed_from_group': 'The organizer removed you from this group.',
    'already_decided': 'This request was already handled.',
    'start_in_past': 'Pick a start time in the future.',
    'reveal_before_end': 'The Grand Reveal must be after the last round ends.',
    'invalid_settings': 'Some settings are out of range.',
    'settings_locked': 'Settings are locked once the game starts.',
    'too_many_open_groups': 'You already organize 5 open games.',
    'not_enough_players': 'At least 3 players are needed to start.',
    'too_many_rounds': 'There are more rounds than players allow.',
    'invalid_state': "That can't be done right now.",
    'game_paused': 'The organizer paused the game. Actions resume when it continues.',
    'game_not_active': 'The game is not running right now.',
    'round_not_active': 'This round is closed.',
    'no_child_this_round': "You don't have a Chris Child in this round.",
    'no_chris_this_round': "You don't have a Chris in this round.",
    'invalid_category': 'Choose one of the listed categories.',
    'task_limit_reached': 'You have reached the task limit for this round.',
    'rate_limited': "You're going a little fast. Wait a moment and try again.",
    'reveal_not_allowed': 'This group only reveals identities at the Grand Reveal.',
    'reveal_task_exists': 'You already have an open reveal task.',
    'cancel_after_acceptance': 'A task can only be withdrawn before it is accepted.',
    'evidence_required': 'Add the proof this task asks for.',
    'invalid_evidence': 'That proof could not be attached.',
    'invalid_evidence_path': 'That proof could not be attached.',
    'evidence_too_large': 'That file is too large. Try a shorter video or smaller photo.',
    'too_many_attempts': 'This task has reached its submission limit.',
    'guessing_disabled': 'Guessing is turned off in this group.',
    'already_revealed': 'Your Chris has already been revealed for this round.',
    'invalid_guess': 'Pick another player from this round.',
    'no_guesses_left': "You've used all your guesses for this round.",
    'chat_closed': 'This chat is read-only now.',
    'empty_message': 'Type a message first.',
    'message_too_long': 'That message is too long.',
    'invalid_target': "That can't be reported.",
    'invalid_report': 'Choose a reason for the report.',
    'invalid_action': "That action isn't available.",
    'not_found': "We couldn't find that. It may have been removed.",
    'leaderboard_hidden': 'The organizer hid the leaderboard until the Grand Reveal.',
    'not_revealed': 'The Grand Reveal has not happened yet.',
    'organizer_cannot_leave': 'Organizers cannot leave their own game.',
    'cannot_remove_organizer': 'The organizer cannot be removed.',
    'organizer_of_open_group': 'Finish or end the games you organize before deleting your account.',
    'game_finished': 'This game is finished.',
    'permission_denied': "You don't have permission to do that.",
    'alias_pool_exhausted': 'This game is too large for the secret-name list. Use fewer rounds.',
    'invite_code_exhausted': 'Could not create an invitation code. Please try again.',
    'not_configured': 'This build is not connected to a server yet.',
    'server': 'The server had a problem. Please try again.',
  };
}
