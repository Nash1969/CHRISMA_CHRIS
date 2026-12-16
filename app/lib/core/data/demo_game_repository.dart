import 'dart:async';

import 'package:flutter/foundation.dart';

import 'app_exception.dart';
import 'game_repository.dart';
import 'models.dart';

/// Which situation the demo shows. Used for walkthroughs and screenshot runs of every screen/state.
enum DemoScenario { active, organizer, empty, scheduled, paused, ended, revealed, offline, reconnecting, serverError, noGuessesLeft, guessRevealed }

/// DEBUG-ONLY fictional data (the Phase 1 sample cast). Every screen shows a "Demo data" ribbon while this is active.
/// It is never constructed in release builds: see bootstrap.dart.
class DemoGameRepository implements GameRepository {
  DemoGameRepository({this.scenario = DemoScenario.active, this.latency = const Duration(milliseconds: 250)}) {
    assert(!kReleaseMode, 'Demo data must never run in a release build');
    _seed();
  }

  DemoScenario scenario;
  final _deleted = <String>{};

  /// Simulated network latency (tests use a long one to capture loading states).
  final Duration latency;
  String? _user = 'p1';
  final _authCtrl = StreamController<String?>.broadcast();
  final _changes = StreamController<void>.broadcast();
  final _msgCtrls = <String, StreamController<List<ChatMessage>>>{};
  final _notifCtrl = StreamController<List<AppNotification>>.broadcast();

  @override
  bool get isDemo => true;

  static const groupId = '00000000-0000-4000-8000-000000000001';
  static const group2Id = '00000000-0000-4000-8000-000000000002';
  static String roundId(int n) => '00000000-0000-4000-8000-0000000001${n.toString().padLeft(2, '0')}';

  static const people = <String, String>{
    'p1': 'Divya Raghavan', 'p2': 'Arjun Prakash', 'p3': 'Karthik Subramanian', 'p4': 'Meera Iyer', 'p5': 'Nikhil Rao',
    'p6': 'Priya Sundaram', 'p7': 'Rahul Krishnan', 'p8': 'Sneha Pillai', 'p9': 'Vikram Natarajan', 'p10': 'Ananya Gopal',
    'p11': 'Aarav Menon', 'p12': 'Kavya Ramesh',
  };
  static Person person(String id) => Person(id: id, displayName: people[id]!);

  final DateTime _start = DateTime.now().subtract(const Duration(days: 3, hours: 5));
  DateTime _roundStart(int n) => _start.add(Duration(hours: 24 * (n - 1)));
  int get _current => 4;

  // Divya (p1): her Chris per round, her child per round, aliases.
  static const _chrisOf = {1: 'p8', 2: 'p5', 3: 'p7', 4: 'p2'};
  static const _childOf = {1: 'p11', 2: 'p8', 3: 'p9', 4: 'p3'};
  static const _myAlias = {1: 'Silent Aurora', 2: 'Golden Snowflake', 3: 'Crimson Holly', 4: 'Midnight Star'};
  static const _chrisAlias = {1: 'Velvet Owl', 2: 'Silver Moon', 3: 'Winter Phantom', 4: 'Frosted Raven'};
  final _revealedRounds = <int>{2};
  final _guesses = <int, String>{2: 'p5', 3: 'p4'};

  late List<TaskItem> _tasks;
  late Map<String, List<ChatMessage>> _messages;
  late List<AppNotification> _notifications;

  void _seed() {
    final now = DateTime.now();
    TaskItem t(String id, int round, String title, String text, String cat, EvidenceType ev, TaskStatus st, bool sent,
            {String? feedback, String? reason, Duration ago = const Duration(hours: 5), bool reveal = false, String? note}) =>
        TaskItem(id: id, roundId: roundId(round), title: title, instructions: text, category: cat, evidenceType: ev, status: st,
            revealsIdentity: reveal, createdAt: now.subtract(ago), hidden: false, sent: sent, feedback: feedback, declineReason: reason,
            submittedAt: st == TaskStatus.submitted || st == TaskStatus.approved ? now.subtract(const Duration(hours: 1)) : null,
            submission: note == null
                ? null
                : Submission(id: 's-$id', attemptNo: 1, note: note, status: st == TaskStatus.approved ? 'approved' : 'pending',
                    createdAt: now.subtract(const Duration(hours: 1)), evidence: const []));
    _tasks = [
      t('t1', 4, 'Hum a Ilaiyaraaja classic', 'Record a 20-second voice note humming any Ilaiyaraaja song. Your Chris will try to guess it.',
          'Music', EvidenceType.voice, TaskStatus.sent, false, ago: const Duration(minutes: 40)),
      t('t2', 4, 'Canteen chai portrait', 'Take an artistic photo of your chai at the canteen. Bonus for steam.', 'Photography',
          EvidenceType.photo, TaskStatus.accepted, false, ago: const Duration(hours: 6)),
      t('t3', 4, 'Compliment a classmate', 'Write one genuine compliment for someone in Section B and tell me who it was for.',
          'Kindness', EvidenceType.text, TaskStatus.approved, false, ago: const Duration(hours: 16),
          note: 'Told Ananya her lab demo was the clearest one this semester.'),
      t('t4', 4, 'Draw the lab assistant (kindly!)', 'A quick doodle of your favourite lab moment. Stick figures welcome.', 'Drawing',
          EvidenceType.photo, TaskStatus.submitted, true, ago: const Duration(hours: 10), note: 'Here is my masterpiece of the network lab!'),
      t('t5', 4, 'Movie dialogue in your best voice', 'Say a famous Tamil movie dialogue with full drama. Voice note, 15 seconds.',
          'Movies', EvidenceType.voice, TaskStatus.sent, true, ago: const Duration(hours: 2)),
      t('t6', 3, 'Puzzle of the day', 'Solve: what has keys but cannot open locks?', 'Puzzles', EvidenceType.text, TaskStatus.expired, false,
          ago: const Duration(hours: 40)),
      t('t7', 3, 'Dance step challenge', 'Teach your roommate one dance step.', 'Dancing', EvidenceType.video, TaskStatus.declined, false,
          ago: const Duration(hours: 44), reason: 'My roommate is away this week.'),
      t('t8', 4, 'Sing a jingle', 'Make up a 10-second jingle for the canteen samosa.', 'Singing', EvidenceType.voice, TaskStatus.cancelled,
          true, ago: const Duration(hours: 12)),
    ];
    ChatMessage m(String id, String conv, String role, String body, int minAgo, {String? sender}) => ChatMessage(id: id,
        conversationId: conv, senderRole: role, senderId: sender, body: body, createdAt: now.subtract(Duration(minutes: minAgo)));
    _messages = {
      'c-child': [
        m('m1', 'c-child', 'chris', 'Hello Divya! Your Chris for round 4 has arrived. Ready for some fun?', 300),
        m('m2', 'c-child', 'child', 'Always ready! Who are you though 👀', 290),
        m('m3', 'c-child', 'chris', "Nice try. Here's a hint: I sit near the window in the networks lab.", 280),
        m('m4', 'c-child', 'child', 'Half of Section B sits near that window 😂', 270),
        m('m5', 'c-child', 'chris', 'New task sent. Make it musical 🎵', 40),
      ],
      'c-chris': [
        m('m6', 'c-chris', 'chris', 'Hi Karthik! I am Midnight Star, your Chris this round ✨', 500),
        m('m7', 'c-chris', 'child', 'Midnight Star sounds mysterious. Are you from Section A?', 480),
        m('m8', 'c-chris', 'chris', 'A Chris never tells. Check your tasks!', 470),
      ],
      'c-r2': [
        m('m9', 'c-r2', 'chris', 'Round 2 greetings from Silver Moon 🌙', 3000),
        m('m10', 'c-r2', 'child', 'Is this Nikhil? The moon emoji gives it away.', 2950),
      ],
      'c-group': [
        m('m11', 'c-group', 'member', 'Round 4 has begun, everyone! Be kind, be creative 🎄', 330, sender: 'p4'),
        m('m12', 'c-group', 'member', 'Who sent me a task to sing in the corridor 😭', 200, sender: 'p6'),
      ],
    };
    AppNotification n(String id, String kind, String title, String body, int minAgo, {bool read = false, String? route}) =>
        AppNotification(id: id, kind: kind, title: title, body: body, route: route, groupId: groupId,
            createdAt: now.subtract(Duration(minutes: minAgo)), readAt: read ? now : null);
    _notifications = [
      n('n1', 'task_received', 'New task from your Chris', 'Open it to accept or decline.', 40, route: '/g/$groupId/tasks/t1'),
      n('n2', 'message', 'New message from your Chris', 'Tap to read it.', 41, route: '/g/$groupId/chats/c-child'),
      n('n3', 'task_updated', 'Task submitted', 'Your child submitted "Draw the lab assistant". Review it now.', 120,
          route: '/g/$groupId/tasks/t4'),
      n('n4', 'round_started', 'Round 4 has begun', 'Meet your new child and your new secret name.', 300, read: true, route: '/g/$groupId'),
      n('n5', 'identity_revealed', 'Your Chris revealed themselves', 'Open round 2 to see who it was.', 2900, read: true),
    ];
  }

  Future<T> _delay<T>(T Function() f, {bool cached = false}) async {
    await Future<void>.delayed(latency);
    // Offline: like the real repository, reads that have a saved copy still return it (marked fromCache); everything else fails.
    if (scenario == DemoScenario.offline && !cached) throw const AppException('network');
    if (scenario == DemoScenario.serverError) throw const AppException('server');
    return f();
  }

  GroupStatus get _status => switch (scenario) {
        DemoScenario.scheduled => GroupStatus.scheduled,
        DemoScenario.paused => GroupStatus.paused,
        DemoScenario.ended => GroupStatus.ended,
        DemoScenario.revealed => GroupStatus.revealed,
        _ => GroupStatus.active,
      };

  // ── auth ──
  @override
  String? get currentUserId => _user;
  @override
  Stream<String?> authChanges() => _authCtrl.stream;
  @override
  bool get hasSavedIdentity => _user != null;
  @override
  Future<void> startPlaying(String displayName) async {
    await updateProfile(displayName: displayName.trim());
    _user = 'p1';
    _authCtrl.add(_user);
  }
  @override
  Future<void> signOut() async {
    _user = null;
    _authCtrl.add(null);
  }

  @override
  Future<void> deleteAccount() => signOut();

  // ── profile ──
  Profile _profile = const Profile(id: 'p1', displayName: 'Divya Raghavan',
      prefs: {'round': true, 'task': true, 'message': true, 'reveal': true, 'reminder': true});
  @override
  Future<Profile> myProfile() => _delay(() => _profile);
  @override
  Future<void> updateProfile({String? displayName, Map<String, bool>? prefs, bool? reduceMotion}) => _delay(() {
        _profile = Profile(id: 'p1', displayName: displayName ?? _profile.displayName, prefs: prefs ?? _profile.prefs,
            reduceMotion: reduceMotion ?? _profile.reduceMotion);
      });
  @override
  Stream<List<AppNotification>> watchNotifications() async* {
    yield scenario == DemoScenario.empty ? const [] : List.of(_notifications);
    yield* _notifCtrl.stream;
  }

  @override
  Future<void> markNotificationsRead([List<String>? ids]) => _delay(() {
        _notifications = [
          for (final n in _notifications)
            (ids == null || ids.contains(n.id))
                ? AppNotification(id: n.id, kind: n.kind, title: n.title, body: n.body, route: n.route, groupId: n.groupId,
                    createdAt: n.createdAt, readAt: DateTime.now())
                : n
        ];
        _notifCtrl.add(List.of(_notifications));
      });
  @override
  Future<void> registerDevice(String token, String appVersion) async {}
  @override
  Future<void> unregisterDevice(String token) async {}

  // ── groups ──
  @override
  Future<List<GroupSummary>> myGroups() => _delay(() => scenario == DemoScenario.empty
      ? const []
      : [
          if (!_deleted.contains(groupId)) GroupSummary(id: groupId, name: 'CSE Final Year Winter Mystery', status: _status, role: 'participant',
              startsAt: _start, revealAt: _roundStart(10).add(const Duration(hours: 7)), memberCount: 12),
          if (!_deleted.contains(group2Id)) GroupSummary(id: group2Id, name: 'Hostel Block C Secret Chris', status: GroupStatus.scheduled, role: 'organizer',
              startsAt: DateTime.now().add(const Duration(days: 2)), revealAt: DateTime.now().add(const Duration(days: 8)), memberCount: 6),
        ]);

  @override
  Future<({String groupId, String inviteCode})> createGroup({required String name, String? description, required DateTime startsAt,
          required DateTime revealAt, required GroupSettings settings}) =>
      _delay(() => (groupId: group2Id, inviteCode: 'STAR-2611'));

  @override
  Future<InvitationPreview> previewInvitation(String code) => _delay(() {
        if (code.toUpperCase() != 'SNOW-4827' && code.toUpperCase() != 'STAR-2611') throw const AppException('invalid_code');
        return InvitationPreview(groupId: groupId, name: 'CSE Final Year Winter Mystery',
            description: 'Section B · nine rounds of secret challenges before the holidays', status: GroupStatus.scheduled,
            startsAt: _start, revealAt: _roundStart(10), organizer: 'Meera Iyer', memberCount: 12, requiresApproval: true,
            roundCount: 9, roundHours: 24);
      });

  @override
  Future<({String status, String groupId})> joinGroup(String code) => _delay(() => (status: 'pending', groupId: groupId));
  @override
  Future<void> leaveGroup(String groupId) => _delay(() {});

  // ── game ──
  GroupInfo _groupInfo(String gid) => GroupInfo(id: gid, name: gid == groupId ? 'CSE Final Year Winter Mystery' : 'Hostel Block C Secret Chris',
      status: gid == groupId ? _status : GroupStatus.scheduled, startsAt: gid == groupId ? _start : DateTime.now().add(const Duration(days: 2)),
      endsAt: _roundStart(10), revealAt: _roundStart(10).add(const Duration(hours: 7)),
      pausedAt: scenario == DemoScenario.paused ? DateTime.now().subtract(const Duration(minutes: 20)) : null,
      isOrganizer: gid == group2Id || const {DemoScenario.organizer, DemoScenario.paused, DemoScenario.ended}.contains(scenario), roundCount: 9, timezone: 'Asia/Kolkata');

  RoundInfo _round(int n) => RoundInfo(id: roundId(n), roundNo: n,
      status: n < _current ? RoundStatus.closed : n == _current ? (scenario == DemoScenario.paused ? RoundStatus.paused : RoundStatus.active) : RoundStatus.scheduled,
      startsAt: _roundStart(n), endsAt: _roundStart(n + 1));

  @override
  Future<RoundView> roundView(String gid, {String? roundId}) => _delay(() {
        final settings = GroupSettings.defaults.copyWith(roundCount: 9, taskLimit: 3, guessAttempts: 1);
        if (gid == group2Id || scenario == DemoScenario.scheduled) {
          return RoundView(group: _groupInfo(gid), settings: settings, serverTime: DateTime.now(), myPoints: 0, fromCache: scenario == DemoScenario.offline);
        }
        final n = roundId == null ? _current : int.parse(roundId.substring(roundId.length - 2));
        final revealedAll = scenario == DemoScenario.revealed;
        final revealed = revealedAll || _revealedRounds.contains(n) || (scenario == DemoScenario.guessRevealed && n == _current);
        final guessed = _guesses[n];
        final tasksHere = scenario == DemoScenario.empty ? <TaskItem>[] : _tasks.where((t) => t.roundId == DemoGameRepository.roundId(n)).toList();
        return RoundView(
          fromCache: scenario == DemoScenario.offline,
          group: _groupInfo(gid),
          settings: settings,
          serverTime: DateTime.now(),
          round: _round(n),
          myPoints: 45,
          asChris: AsChris(assignmentId: 'a-chris-$n', active: true, myAlias: _myAlias[n] ?? 'Midnight Star',
              conversationId: n == 4 ? 'c-chris' : null, child: person(_childOf[n] ?? 'p3'), revealedToChild: false,
              tasks: tasksHere.where((t) => t.sent).toList()),
          asChild: AsChild(
            active: true,
            chrisAlias: _chrisAlias[n] ?? 'Frosted Raven',
            conversationId: n == 4 ? 'c-child' : (n == 2 ? 'c-r2' : null),
            revealed: revealed,
            chris: revealed ? person(_chrisOf[n] ?? 'p2') : null,
            guess: GuessState(
              attemptsUsed: (guessed != null || scenario == DemoScenario.noGuessesLeft) ? 1 : 0,
              attemptsAllowed: 1,
              enabled: true,
              guessedUserId: scenario == DemoScenario.guessRevealed ? 'p2' : guessed,
              isCorrect: revealed && guessed != null ? guessed == _chrisOf[n] : (scenario == DemoScenario.guessRevealed ? true : null),
            ),
            tasks: tasksHere.where((t) => !t.sent).toList(),
          ),
        );
      }, cached: true);

  @override
  Future<List<RoundInfo>> rounds(String gid) => _delay(() => [for (var i = 1; i <= 9; i++) _round(i)]);
  @override
  Stream<void> watchGroupChanges(String gid) => _changes.stream;

  void _replaceTask(String id, TaskItem Function(TaskItem t) f) {
    _tasks = [for (final t in _tasks) t.id == id ? f(t) : t];
    _changes.add(null);
  }

  TaskItem _with(TaskItem t, TaskStatus s, {Submission? submission, String? reason, String? feedback}) => TaskItem(
      id: t.id, roundId: t.roundId, title: t.title, instructions: t.instructions, category: t.category, evidenceType: t.evidenceType,
      status: s, revealsIdentity: t.revealsIdentity, createdAt: t.createdAt, hidden: t.hidden, sent: t.sent,
      declineReason: reason ?? t.declineReason, feedback: feedback ?? t.feedback, submission: submission ?? t.submission,
      submittedAt: t.submittedAt, reviewedAt: t.reviewedAt);

  @override
  Future<String> createTask({required String groupId, required String title, required String instructions, required String category,
          required EvidenceType evidence, String? recommendationId, bool revealsIdentity = false}) =>
      _delay(() {
        if (_tasks.where((t) => t.sent && t.roundId == roundId(_current) && t.status != TaskStatus.cancelled).length >= 3) {
          throw const AppException('task_limit_reached');
        }
        final id = 't${_tasks.length + 1}';
        _tasks.add(TaskItem(id: id, roundId: roundId(_current), title: title, instructions: instructions, category: category,
            evidenceType: evidence, status: TaskStatus.sent, revealsIdentity: revealsIdentity, createdAt: DateTime.now(), hidden: false, sent: true));
        _changes.add(null);
        return id;
      });

  @override
  Future<void> respondTask(String taskId, {required bool accept, String? reason}) =>
      _delay(() => _replaceTask(taskId, (t) => _with(t, accept ? TaskStatus.accepted : TaskStatus.declined, reason: reason)));
  @override
  Future<void> cancelTask(String taskId) => _delay(() => _replaceTask(taskId, (t) => _with(t, TaskStatus.cancelled)));
  @override
  Future<void> submitTask({required String groupId, required String taskId, String? note, List<EvidenceUpload> files = const []}) =>
      _delay(() => _replaceTask(taskId, (t) => _with(t, TaskStatus.submitted,
          submission: Submission(id: 's-$taskId', attemptNo: 1, note: note, status: 'pending', createdAt: DateTime.now(), evidence: const []))));
  @override
  Future<void> reviewTask(String taskId, {required bool approve, String? feedback}) =>
      _delay(() => _replaceTask(taskId, (t) => _with(t, approve ? TaskStatus.approved : TaskStatus.rejected, feedback: feedback)));
  @override
  Future<String> evidenceUrl(String path) => _delay(() => '');

  @override
  Future<({int attemptNo, int attemptsLeft})> submitGuess(String rid, String guessedUserId, {int attempt = 1}) => _delay(() {
        final n = int.parse(rid.substring(rid.length - 2));
        if (_guesses[n] == guessedUserId && attempt == 1) return (attemptNo: 1, attemptsLeft: 0);
        if (_guesses.containsKey(n)) throw const AppException('no_guesses_left');
        _guesses[n] = guessedUserId;
        _changes.add(null);
        return (attemptNo: 1, attemptsLeft: 0);
      });

  @override
  Future<List<Person>> roundMembers(String rid) =>
      _delay(() => (people.keys.map(person).toList()..sort((a, b) => a.displayName.compareTo(b.displayName))));

  // ── scores ──
  static const _points = {'p4': 60, 'p2': 55, 'p1': 45, 'p3': 45, 'p6': 40, 'p5': 35, 'p7': 30, 'p9': 30, 'p8': 25, 'p11': 20, 'p10': 15, 'p12': 10};
  static const _final = {'p3': 100, 'p4': 95, 'p1': 90, 'p2': 85, 'p6': 85, 'p5': 70, 'p7': 65, 'p9': 60, 'p8': 55, 'p11': 45, 'p10': 40, 'p12': 30};

  List<LeaderboardRow> _board(Map<String, int> pts) {
    final sorted = pts.entries.toList()..sort((a, b) => b.value.compareTo(a.value));
    return [
      for (final e in sorted)
        LeaderboardRow(person: person(e.key), points: e.value, rank: 1 + sorted.where((x) => x.value > e.value).length,
            tasksDone: e.value ~/ 10, isMe: e.key == 'p1')
    ];
  }

  @override
  Future<List<LeaderboardRow>> leaderboard(String gid) =>
      _delay(() => scenario == DemoScenario.empty || gid == group2Id ? const [] : _board(scenario == DemoScenario.revealed ? _final : _points));

  @override
  Future<List<PointsEntry>> pointsHistory(String gid) => _delay(() => scenario == DemoScenario.empty
      ? const []
      : [
          PointsEntry(points: 10, reason: 'task_approved', createdAt: DateTime.now().subtract(const Duration(hours: 3))),
          PointsEntry(points: 5, reason: 'correct_guess', createdAt: DateTime.now().subtract(const Duration(days: 1, hours: 2))),
          PointsEntry(points: 10, reason: 'task_approved', createdAt: DateTime.now().subtract(const Duration(days: 1, hours: 6))),
          PointsEntry(points: 10, reason: 'task_approved', createdAt: DateTime.now().subtract(const Duration(days: 2))),
          PointsEntry(points: 10, reason: 'task_approved', createdAt: DateTime.now().subtract(const Duration(days: 3))),
        ]);

  @override
  Future<List<Achievement>> achievements(String gid) => _delay(() {
        final unlocked = scenario == DemoScenario.empty ? <String>{} : {'detective', 'creative'};
        const defs = [
          ('champion', 'Christmas Champion', 'Finish the game in first place', 'crown'),
          ('detective', 'Mystery Detective', 'Make a correct guess that gets revealed', 'fingerprint'),
          ('taskmaster', 'Task Master', 'Complete 5 tasks', 'tasks'),
          ('creative', 'Creative Chris', 'Complete 3 creativity, music or drawing tasks', 'palette'),
          ('unstoppable', 'Unstoppable', 'Complete a task in 4 rounds in a row', 'zap'),
          ('master', 'Master of Mystery', 'Keep your identity hidden for the whole game', 'mask'),
        ];
        return [
          for (final d in defs)
            Achievement(id: d.$1, name: d.$2, description: d.$3, icon: d.$4,
                awardedAt: unlocked.contains(d.$1) ? DateTime.now().subtract(const Duration(days: 1)) : null)
        ];
      });

  @override
  Future<RevealResult> reveal(String gid) => _delay(() {
        if (scenario != DemoScenario.revealed) throw const AppException('not_revealed');
        return RevealResult(
          pairings: [
            for (var r = 1; r <= 4; r++) ...[
              RevealPairing(roundNo: r, alias: _chrisAlias[r]!, chris: person(_chrisOf[r]!), child: person('p1'), tasksApproved: r % 3 + 1),
              RevealPairing(roundNo: r, alias: _myAlias[r]!, chris: person('p1'), child: person(_childOf[r]!), tasksApproved: (r + 1) % 3 + 1),
            ]
          ],
          myGuesses: const [
            RevealGuess(roundNo: 2, guessed: 'Nikhil Rao', isCorrect: true, scored: true),
            RevealGuess(roundNo: 3, guessed: 'Meera Iyer', isCorrect: false, scored: false),
            RevealGuess(roundNo: 4, guessed: 'Arjun Prakash', isCorrect: true, scored: true),
          ],
          leaderboard: _board(_final),
          achievements: const [],
        );
      });

  // ── messaging ──
  @override
  Future<List<ConversationSummary>> conversations(String gid) => _delay(() {
        final empty = scenario == DemoScenario.empty;
        ConversationSummary c(String id, String kind, String role, String title, String sub, int? round, int unread) {
          final last = _messages[id]!.last;
          return ConversationSummary(id: id, kind: kind, role: role, title: title, subtitle: sub, roundNo: round,
              lastMessage: empty ? null : last.body, lastAt: empty ? null : last.createdAt, unread: empty ? 0 : unread, muted: false,
              revealed: id == 'c-r2');
        }
        return [
          c('c-child', 'pair', 'child', 'Frosted Raven', 'Your Chris', 4, 2),
          c('c-chris', 'pair', 'chris', 'Karthik Subramanian', 'Your child · you are Midnight Star', 4, 0),
          c('c-group', 'group', 'member', 'CSE Final Year Winter Mystery', 'Group chat', null, 1),
          c('c-r2', 'pair', 'child', 'Nikhil Rao', 'Your Chris', 2, 0),
        ];
      });

  @override
  Stream<List<ChatMessage>> watchMessages(String conversationId) async* {
    final ctrl = _msgCtrls.putIfAbsent(conversationId, () => StreamController<List<ChatMessage>>.broadcast());
    await Future<void>.delayed(const Duration(milliseconds: 150));
    yield scenario == DemoScenario.empty ? const [] : List.of(_messages[conversationId] ?? const []);
    if (scenario == DemoScenario.reconnecting) {
      await Future<void>.delayed(const Duration(milliseconds: 300));
      throw const AppException('network');
    }
    yield* ctrl.stream;
  }

  @override
  Future<ChatMessage> sendMessage({required String conversationId, required String body, required String clientId}) => _delay(() {
        final role = conversationId == 'c-chris' ? 'chris' : conversationId == 'c-group' ? 'member' : 'child';
        final msg = ChatMessage(id: clientId, conversationId: conversationId, senderRole: role, senderId: role == 'member' ? 'p1' : null,
            body: body.trim(), createdAt: DateTime.now(), clientId: clientId);
        (_messages[conversationId] ??= []).add(msg);
        _msgCtrls[conversationId]?.add(List.of(_messages[conversationId]!));
        return msg;
      });

  @override
  Future<void> markConversationRead(String conversationId) async {}
  @override
  Future<String> report({required String targetType, required String targetId, required String reason, String? details}) =>
      _delay(() => 'r-demo');

  // ── organizer ──
  @override
  Future<AdminOverview> adminOverview(String gid) => _delay(() => AdminOverview(
        members: [
          for (final e in people.entries)
            MemberInfo(person: person(e.key), role: e.key == 'p4' ? 'organizer' : 'participant', status: 'active',
                joinedAt: _start.subtract(Duration(days: 2, hours: int.parse(e.key.substring(1)))))
        ],
        joinRequests: [
          JoinRequestInfo(id: 'jr1', person: const Person(id: 'x1', displayName: 'Harini Venkat'), createdAt: DateTime.now().subtract(const Duration(hours: 3))),
          JoinRequestInfo(id: 'jr2', person: const Person(id: 'x2', displayName: 'Sanjay Mohan'), createdAt: DateTime.now().subtract(const Duration(hours: 9))),
        ],
        invitations: const [InvitationInfo(id: 'i1', code: 'SNOW-4827', uses: 13, revoked: false)],
        rounds: [
          for (var i = 1; i <= 9; i++)
            RoundProgress(roundNo: i, status: _round(i).status, startsAt: _roundStart(i), endsAt: _roundStart(i + 1),
                tasksSent: i < 4 ? 24 + i : (i == 4 ? 17 : 0), tasksApproved: i < 4 ? 19 + i : (i == 4 ? 9 : 0), guesses: i < 4 ? 10 : (i == 4 ? 6 : 0))
        ],
        openReports: 1,
      ));

  @override
  Future<void> decideJoinRequest(String requestId, {required bool approve}) => _delay(() {});
  @override
  Future<void> removeMember(String groupId, String userId) => _delay(() {});
  @override
  Future<String> createInvitation(String groupId) => _delay(() => 'BELL-3390');
  @override
  Future<void> revokeInvitation(String invitationId) => _delay(() {});
  @override
  Future<void> updateGroup(String groupId, {String? name, String? description, DateTime? startsAt, DateTime? revealAt, GroupSettings? settings}) =>
      _delay(() {});
  @override
  Future<bool> groupAccessible(String id) async => !_deleted.contains(id);

  @override
  Future<void> deleteGroup(String id) => _delay(() {
    if (!_groupInfo(id).isOrganizer) throw const AppException('not_organizer');
    _deleted.add(id);
    _changes.add(null);
  });

  @override
  Future<void> startGame(String groupId) => _delay(() => scenario = DemoScenario.active);
  @override
  Future<void> pauseGame(String groupId) => _delay(() {
        scenario = DemoScenario.paused;
        _changes.add(null);
      });
  @override
  Future<void> resumeGame(String groupId) => _delay(() {
        scenario = DemoScenario.active;
        _changes.add(null);
      });
  @override
  Future<void> endGameEarly(String groupId) => _delay(() {
        scenario = DemoScenario.revealed;
        _changes.add(null);
      });

  @override
  Future<List<ReportInfo>> reports(String groupId) => _delay(() => [
        ReportInfo(id: 'r1', targetType: 'message', reason: 'inappropriate', details: 'Not a nice thing to say in a game.',
            content: 'That was a really mean joke about my accent.', status: 'open', reporter: 'Priya Sundaram',
            createdAt: DateTime.now().subtract(const Duration(hours: 2))),
        ReportInfo(id: 'r2', targetType: 'task', reason: 'unsafe', content: 'Climb the water tank: Take a photo from the top.',
            status: 'actioned', action: 'hide_content', reporter: 'Aarav Menon', createdAt: DateTime.now().subtract(const Duration(days: 1))),
      ]);

  @override
  Future<void> moderate(String reportId, String action) => _delay(() {});
}
