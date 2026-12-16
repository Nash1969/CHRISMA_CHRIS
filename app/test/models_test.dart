import 'package:chrisma_chris/core/data/app_exception.dart';
import 'package:chrisma_chris/core/data/models.dart';
import 'package:chrisma_chris/core/router/app_router.dart';
import 'package:chrisma_chris/core/utils/format.dart';
import 'package:flutter_test/flutter_test.dart';

/// Shape of public.get_round_view() for a child whose Chris is NOT revealed (copied from the backend tests).
Map<String, dynamic> roundViewJson({bool revealed = false}) => {
      'group': {
        'id': 'g1', 'name': 'Test', 'status': 'active', 'starts_at': '2026-12-15T12:30:00Z', 'ends_at': '2026-12-24T06:30:00Z',
        'reveal_at': '2026-12-24T13:30:00Z', 'paused_at': null, 'timezone': 'Asia/Kolkata', 'is_organizer': false, 'round_count': 9,
      },
      'settings': {
        'round_count': 9, 'round_hours': 24, 'task_limit': 3, 'reveal_policy': 'task_optional', 'points_task': 10, 'points_guess': 5,
        'guess_attempts': 1, 'guessing_enabled': true, 'leaderboard_enabled': true, 'requires_approval': true,
        'review_after_deadline': true, 'final_history_visibility': 'involved', 'achievements_enabled': true,
      },
      'server_time': '2026-12-18T10:00:00Z',
      'round': {'id': 'r4', 'round_no': 4, 'status': 'active', 'starts_at': '2026-12-18T12:30:00Z', 'ends_at': '2026-12-19T12:30:00Z'},
      'as_chris': {
        'assignment_id': 'a1', 'status': 'active', 'my_alias': 'Midnight Star', 'conversation_id': 'c1',
        'child': {'id': 'p3', 'display_name': 'Karthik Subramanian', 'avatar_path': null}, 'revealed_to_child': false, 'tasks': [],
      },
      'as_child': {
        'status': 'active', 'chris_alias': 'Frosted Raven', 'conversation_id': 'c2', 'revealed': revealed,
        'chris': revealed ? {'id': 'p2', 'display_name': 'Arjun Prakash', 'avatar_path': null} : null,
        'guess': {'attempts_used': 1, 'attempts_allowed': 1, 'enabled': true, 'guessed_user_id': 'p2', 'is_correct': revealed ? true : null},
        'tasks': [
          {
            'id': 't1', 'round_id': 'r4', 'title': 'Hum a song', 'instructions': 'Voice note', 'category': 'Music', 'evidence_type': 'voice',
            'status': 'sent', 'reveals_identity': false, 'decline_reason': null, 'feedback': null, 'created_at': '2026-12-18T09:00:00Z',
            'submitted_at': null, 'reviewed_at': null, 'hidden': false, 'direction': 'received', 'submission': null,
          }
        ],
      },
      'my_points': 45,
    };

void main() {
  group('RoundView parsing', () {
    test('hidden Chris: alias only, no person, correctness unknown', () {
      final v = RoundView.fromJson(roundViewJson());
      expect(v.asChild!.chrisAlias, 'Frosted Raven');
      expect(v.asChild!.chris, isNull);
      expect(v.asChild!.revealed, isFalse);
      expect(v.asChild!.guess.isCorrect, isNull);
      expect(v.asChris!.child.displayName, 'Karthik Subramanian');
      expect(v.receivedTasks.single.sent, isFalse);
      expect(v.receivedTasks.single.status, TaskStatus.sent);
      expect(v.myPoints, 45);
    });

    test('revealed Chris exposes the person and the guess result', () {
      final v = RoundView.fromJson(roundViewJson(revealed: true));
      expect(v.asChild!.chris!.displayName, 'Arjun Prakash');
      expect(v.asChild!.guess.isCorrect, isTrue);
    });

    test('unknown enum values fall back safely', () {
      final j = roundViewJson();
      (j['round'] as Map)['status'] = 'something_new';
      expect(RoundView.fromJson(j).round!.status, RoundStatus.scheduled);
    });
  });

  group('Person', () {
    test('initials', () {
      expect(const Person(id: '1', displayName: 'Divya Raghavan').initials, 'DR');
      expect(const Person(id: '1', displayName: 'Madonna').initials, 'M');
      expect(const Person(id: '1', displayName: '  ').initials, '?');
    });
  });

  group('Formatting', () {
    test('competition ranks read naturally', () {
      expect([1, 2, 3, 4, 11, 12, 13, 21, 22, 101].map(Fmt.rank).toList(),
          ['1st', '2nd', '3rd', '4th', '11th', '12th', '13th', '21st', '22nd', '101st']);
    });
    test('durations', () {
      expect(Fmt.duration(const Duration(days: 2, hours: 3)), '2d 3h');
      expect(Fmt.duration(const Duration(hours: 1, minutes: 5)), '1h 05m');
      expect(Fmt.duration(const Duration(minutes: 9)), '9m');
      expect(Fmt.duration(const Duration(seconds: -5)), '0m');
      expect(Fmt.clock(const Duration(hours: 26, minutes: 3, seconds: 9)), '26:03:09');
    });
  });

  group('Deep links', () {
    test('only internal routes are followed', () {
      expect(isSafeRoute('/g/00000000-0000-4000-8000-000000000001/tasks/abc'), isTrue);
      expect(isSafeRoute('/g/abc/reveal/countdown'), isTrue);
      expect(isSafeRoute('/notifications'), isTrue);
      expect(isSafeRoute('/join?code=SNOW-4827'), isTrue);
      expect(isSafeRoute('https://evil.example/phish'), isFalse);
      expect(isSafeRoute('//evil.example'), isFalse);
      expect(isSafeRoute('/g/x/../../settings'), isFalse);
      expect(isSafeRoute(null), isFalse);
    });
  });

  group('Errors', () {
    test('every server code used by the backend has friendly copy', () {
      const codes = ['not_member', 'game_paused', 'task_limit_reached', 'cancel_after_acceptance', 'no_guesses_left', 'already_revealed',
        'chat_closed', 'rate_limited', 'invalid_code', 'game_started', 'not_enough_players', 'evidence_required', 'reveal_not_allowed'];
      for (final c in codes) {
        expect(AppException(c).message, isNot(contains('Something went wrong')), reason: c);
      }
    });
  });
}
