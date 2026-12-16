// Data models. Field names follow the backend JSON (see documentation/API_CONTRACT.md).
// Hidden-identity rules are enforced on the server; these models only carry what the server chose to return.

DateTime? _dt(Object? v) => v == null ? null : DateTime.parse(v as String).toLocal();
DateTime _dtReq(Object? v) => DateTime.parse(v as String).toLocal();
int _int(Object? v) => v == null ? 0 : (v is int ? v : (v as num).toInt());
Map<String, dynamic> _map(Object? v) => (v as Map).cast<String, dynamic>();
List<Map<String, dynamic>> _list(Object? v) => v == null ? const [] : (v as List).map((e) => _map(e)).toList();

enum GroupStatus { draft, scheduled, active, paused, ended, revealed }

enum RoundStatus { scheduled, active, paused, closed }

enum TaskStatus { sent, accepted, declined, cancelled, submitted, approved, rejected, expired }

enum EvidenceType { photo, video, voice, text }

T _enum<T extends Enum>(List<T> values, Object? name, T fallback) =>
    values.firstWhere((e) => e.name == name, orElse: () => fallback);

class Person {
  const Person({required this.id, required this.displayName, this.avatarPath});
  final String id;
  final String displayName;
  final String? avatarPath;

  String get initials {
    final parts = displayName.trim().split(RegExp(r'\s+')).where((p) => p.isNotEmpty).toList();
    if (parts.isEmpty) return '?';
    return (parts.first[0] + (parts.length > 1 ? parts.last[0] : '')).toUpperCase();
  }

  String get firstName => displayName.split(' ').first;

  factory Person.fromJson(Map<String, dynamic> j) =>
      Person(id: (j['id'] ?? j['user_id']) as String, displayName: j['display_name'] as String, avatarPath: j['avatar_path'] as String?);
}

class Profile {
  const Profile({required this.id, required this.displayName, this.avatarPath, required this.prefs, this.reduceMotion = false});
  final String id;
  final String displayName;
  final String? avatarPath;
  final Map<String, bool> prefs;
  final bool reduceMotion;

  factory Profile.fromJson(Map<String, dynamic> j) => Profile(
        id: j['id'] as String,
        displayName: j['display_name'] as String,
        avatarPath: j['avatar_path'] as String?,
        prefs: (j['notification_prefs'] as Map? ?? const {}).map((k, v) => MapEntry(k as String, v == true)),
        reduceMotion: j['reduce_motion'] == true,
      );
}

class GroupSummary {
  const GroupSummary({required this.id, required this.name, required this.status, required this.role,
      required this.startsAt, required this.revealAt, this.memberCount});
  final String id;
  final String name;
  final GroupStatus status;
  final String role;
  final DateTime startsAt;
  final DateTime revealAt;
  final int? memberCount;
  bool get isOrganizer => role == 'organizer';

  factory GroupSummary.fromMembership(Map<String, dynamic> j) {
    final g = _map(j['groups']);
    return GroupSummary(
      id: g['id'] as String,
      name: g['name'] as String,
      status: _enum(GroupStatus.values, g['status'], GroupStatus.scheduled),
      role: j['role'] as String,
      startsAt: _dtReq(g['starts_at']),
      revealAt: _dtReq(g['reveal_at']),
    );
  }
}

class GroupSettings {
  const GroupSettings({required this.roundCount, required this.roundHours, this.taskLimit, required this.revealPolicy,
      required this.pointsTask, required this.pointsGuess, required this.guessAttempts, required this.guessingEnabled,
      required this.leaderboardEnabled, required this.requiresApproval, required this.reviewAfterDeadline,
      required this.finalHistoryVisibility, required this.achievementsEnabled});
  final int roundCount, roundHours, pointsTask, pointsGuess, guessAttempts;
  final int? taskLimit;
  final String revealPolicy, finalHistoryVisibility;
  final bool guessingEnabled, leaderboardEnabled, requiresApproval, reviewAfterDeadline, achievementsEnabled;

  factory GroupSettings.fromJson(Map<String, dynamic> j) => GroupSettings(
        roundCount: _int(j['round_count']),
        roundHours: _int(j['round_hours']),
        taskLimit: j['task_limit'] == null ? null : _int(j['task_limit']),
        revealPolicy: j['reveal_policy'] as String? ?? 'task_optional',
        pointsTask: _int(j['points_task']),
        pointsGuess: _int(j['points_guess']),
        guessAttempts: _int(j['guess_attempts']),
        guessingEnabled: j['guessing_enabled'] != false,
        leaderboardEnabled: j['leaderboard_enabled'] != false,
        requiresApproval: j['requires_approval'] == true,
        reviewAfterDeadline: j['review_after_deadline'] != false,
        finalHistoryVisibility: j['final_history_visibility'] as String? ?? 'involved',
        achievementsEnabled: j['achievements_enabled'] == true,
      );

  Map<String, dynamic> toJson() => {
        'round_count': roundCount, 'round_hours': roundHours, 'task_limit': taskLimit, 'reveal_policy': revealPolicy,
        'points_task': pointsTask, 'points_guess': pointsGuess, 'guess_attempts': guessAttempts,
        'guessing_enabled': guessingEnabled, 'leaderboard_enabled': leaderboardEnabled, 'requires_approval': requiresApproval,
        'review_after_deadline': reviewAfterDeadline, 'final_history_visibility': finalHistoryVisibility,
        'achievements_enabled': achievementsEnabled,
      };

  static const defaults = GroupSettings(roundCount: 5, roundHours: 24, taskLimit: null, revealPolicy: 'task_optional',
      pointsTask: 10, pointsGuess: 5, guessAttempts: 1, guessingEnabled: true, leaderboardEnabled: true, requiresApproval: true,
      reviewAfterDeadline: true, finalHistoryVisibility: 'involved', achievementsEnabled: true);

  GroupSettings copyWith({int? roundCount, int? roundHours, int? taskLimit, bool clearTaskLimit = false, String? revealPolicy,
          int? pointsTask, int? pointsGuess, int? guessAttempts, bool? guessingEnabled, bool? leaderboardEnabled,
          bool? requiresApproval, bool? reviewAfterDeadline, String? finalHistoryVisibility, bool? achievementsEnabled}) =>
      GroupSettings(
        roundCount: roundCount ?? this.roundCount, roundHours: roundHours ?? this.roundHours,
        taskLimit: clearTaskLimit ? null : (taskLimit ?? this.taskLimit), revealPolicy: revealPolicy ?? this.revealPolicy,
        pointsTask: pointsTask ?? this.pointsTask, pointsGuess: pointsGuess ?? this.pointsGuess,
        guessAttempts: guessAttempts ?? this.guessAttempts, guessingEnabled: guessingEnabled ?? this.guessingEnabled,
        leaderboardEnabled: leaderboardEnabled ?? this.leaderboardEnabled, requiresApproval: requiresApproval ?? this.requiresApproval,
        reviewAfterDeadline: reviewAfterDeadline ?? this.reviewAfterDeadline,
        finalHistoryVisibility: finalHistoryVisibility ?? this.finalHistoryVisibility,
        achievementsEnabled: achievementsEnabled ?? this.achievementsEnabled,
      );
}

class GroupInfo {
  const GroupInfo({required this.id, required this.name, required this.status, required this.startsAt, required this.endsAt,
      required this.revealAt, this.pausedAt, required this.isOrganizer, required this.roundCount, required this.timezone});
  final String id, name, timezone;
  final GroupStatus status;
  final DateTime startsAt, endsAt, revealAt;
  final DateTime? pausedAt;
  final bool isOrganizer;
  final int roundCount;

  factory GroupInfo.fromJson(Map<String, dynamic> j) => GroupInfo(
        id: j['id'] as String,
        name: j['name'] as String,
        status: _enum(GroupStatus.values, j['status'], GroupStatus.scheduled),
        startsAt: _dtReq(j['starts_at']),
        endsAt: _dtReq(j['ends_at']),
        revealAt: _dtReq(j['reveal_at']),
        pausedAt: _dt(j['paused_at']),
        isOrganizer: j['is_organizer'] == true,
        roundCount: _int(j['round_count']),
        timezone: j['timezone'] as String? ?? 'Asia/Kolkata',
      );
}

class RoundInfo {
  const RoundInfo({required this.id, required this.roundNo, required this.status, required this.startsAt, required this.endsAt});
  final String id;
  final int roundNo;
  final RoundStatus status;
  final DateTime startsAt, endsAt;

  factory RoundInfo.fromJson(Map<String, dynamic> j) => RoundInfo(
        id: j['id'] as String,
        roundNo: _int(j['round_no']),
        status: _enum(RoundStatus.values, j['status'], RoundStatus.scheduled),
        startsAt: _dtReq(j['starts_at']),
        endsAt: _dtReq(j['ends_at']),
      );
}

class Evidence {
  const Evidence({required this.id, required this.kind, this.path, this.mime, this.bytes});
  final String id;
  final EvidenceType kind;
  final String? path, mime;
  final int? bytes;
  factory Evidence.fromJson(Map<String, dynamic> j) => Evidence(
      id: j['id'] as String, kind: _enum(EvidenceType.values, j['kind'], EvidenceType.text), path: j['path'] as String?,
      mime: j['mime'] as String?, bytes: j['bytes'] == null ? null : _int(j['bytes']));
}

class Submission {
  const Submission({required this.id, required this.attemptNo, this.note, required this.status, required this.createdAt, required this.evidence});
  final String id, status;
  final int attemptNo;
  final String? note;
  final DateTime createdAt;
  final List<Evidence> evidence;
  factory Submission.fromJson(Map<String, dynamic> j) => Submission(
      id: j['id'] as String, attemptNo: _int(j['attempt_no']), note: j['note'] as String?, status: j['status'] as String,
      createdAt: _dtReq(j['created_at']), evidence: _list(j['evidence']).map(Evidence.fromJson).toList());
}

class TaskItem {
  const TaskItem({required this.id, required this.roundId, required this.title, required this.instructions, required this.category,
      required this.evidenceType, required this.status, required this.revealsIdentity, this.declineReason, this.feedback,
      required this.createdAt, this.submittedAt, this.reviewedAt, required this.hidden, required this.sent, this.submission});
  final String id, roundId, title, instructions, category;
  final EvidenceType evidenceType;
  final TaskStatus status;
  final bool revealsIdentity, hidden;
  /// true when the viewer is the Chris who sent it; false when the viewer received it.
  final bool sent;
  final String? declineReason, feedback;
  final DateTime createdAt;
  final DateTime? submittedAt, reviewedAt;
  final Submission? submission;

  bool get isOpen => status == TaskStatus.sent || status == TaskStatus.accepted || status == TaskStatus.rejected;

  factory TaskItem.fromJson(Map<String, dynamic> j) => TaskItem(
        id: j['id'] as String,
        roundId: j['round_id'] as String,
        title: j['title'] as String,
        instructions: j['instructions'] as String? ?? '',
        category: j['category'] as String,
        evidenceType: _enum(EvidenceType.values, j['evidence_type'], EvidenceType.text),
        status: _enum(TaskStatus.values, j['status'], TaskStatus.sent),
        revealsIdentity: j['reveals_identity'] == true,
        declineReason: j['decline_reason'] as String?,
        feedback: j['feedback'] as String?,
        createdAt: _dtReq(j['created_at']),
        submittedAt: _dt(j['submitted_at']),
        reviewedAt: _dt(j['reviewed_at']),
        hidden: j['hidden'] == true,
        sent: j['direction'] == 'sent',
        submission: j['submission'] == null ? null : Submission.fromJson(_map(j['submission'])),
      );
}

/// The viewer as a Chris (giver): their child is known, their own secret name is shown.
class AsChris {
  const AsChris({required this.assignmentId, required this.active, required this.myAlias, this.conversationId, required this.child,
      required this.revealedToChild, required this.tasks});
  final String assignmentId, myAlias;
  final bool active, revealedToChild;
  final String? conversationId;
  final Person child;
  final List<TaskItem> tasks;
  factory AsChris.fromJson(Map<String, dynamic> j) => AsChris(
        assignmentId: j['assignment_id'] as String,
        active: j['status'] == 'active',
        myAlias: j['my_alias'] as String,
        conversationId: j['conversation_id'] as String?,
        child: Person.fromJson(_map(j['child'])),
        revealedToChild: j['revealed_to_child'] == true,
        tasks: _list(j['tasks']).map(TaskItem.fromJson).toList(),
      );
}

class GuessState {
  const GuessState({required this.attemptsUsed, required this.attemptsAllowed, required this.enabled, this.guessedUserId, this.isCorrect});
  final int attemptsUsed, attemptsAllowed;
  final bool enabled;
  final String? guessedUserId;
  /// Always null until the identity has been revealed.
  final bool? isCorrect;
  int get attemptsLeft => (attemptsAllowed - attemptsUsed).clamp(0, 99);
  factory GuessState.fromJson(Map<String, dynamic> j) => GuessState(
      attemptsUsed: _int(j['attempts_used']), attemptsAllowed: _int(j['attempts_allowed']), enabled: j['enabled'] != false,
      guessedUserId: j['guessed_user_id'] as String?, isCorrect: j['is_correct'] as bool?);
}

/// The viewer as a child (receiver): only the Chris's secret name, unless revealed.
class AsChild {
  const AsChild({required this.active, required this.chrisAlias, this.conversationId, required this.revealed, this.chris,
      required this.guess, required this.tasks});
  final bool active, revealed;
  final String chrisAlias;
  final String? conversationId;
  final Person? chris;
  final GuessState guess;
  final List<TaskItem> tasks;
  factory AsChild.fromJson(Map<String, dynamic> j) => AsChild(
        active: j['status'] == 'active',
        chrisAlias: j['chris_alias'] as String,
        conversationId: j['conversation_id'] as String?,
        revealed: j['revealed'] == true,
        chris: j['chris'] == null ? null : Person.fromJson(_map(j['chris'])),
        guess: GuessState.fromJson(_map(j['guess'])),
        tasks: _list(j['tasks']).map(TaskItem.fromJson).toList(),
      );
}

class RoundView {
  const RoundView({required this.group, required this.settings, required this.serverTime, this.round, this.asChris, this.asChild,
      required this.myPoints, this.fromCache = false});
  final GroupInfo group;
  final GroupSettings settings;
  final DateTime serverTime;
  final RoundInfo? round;
  final AsChris? asChris;
  final AsChild? asChild;
  final int myPoints;
  final bool fromCache;

  /// Difference between server and device clocks, used by countdowns so they follow server time.
  Duration get clockSkew => serverTime.difference(DateTime.now());

  List<TaskItem> get receivedTasks => asChild?.tasks ?? const [];
  List<TaskItem> get sentTasks => asChris?.tasks ?? const [];
  TaskItem? taskById(String id) {
    for (final t in [...receivedTasks, ...sentTasks]) {
      if (t.id == id) return t;
    }
    return null;
  }

  factory RoundView.fromJson(Map<String, dynamic> j, {bool fromCache = false}) => RoundView(
        group: GroupInfo.fromJson(_map(j['group'])),
        settings: GroupSettings.fromJson(_map(j['settings'])),
        serverTime: _dtReq(j['server_time']),
        round: j['round'] == null ? null : RoundInfo.fromJson(_map(j['round'])),
        asChris: j['as_chris'] == null ? null : AsChris.fromJson(_map(j['as_chris'])),
        asChild: j['as_child'] == null ? null : AsChild.fromJson(_map(j['as_child'])),
        myPoints: _int(j['my_points']),
        fromCache: fromCache,
      );
}

class LeaderboardRow {
  const LeaderboardRow({required this.person, required this.points, required this.rank, required this.tasksDone, required this.isMe});
  final Person person;
  final int points, rank, tasksDone;
  final bool isMe;
  factory LeaderboardRow.fromJson(Map<String, dynamic> j) => LeaderboardRow(
      person: Person.fromJson(j), points: _int(j['points']), rank: _int(j['rank']), tasksDone: _int(j['tasks_done']), isMe: j['is_me'] == true);
}

class PointsEntry {
  const PointsEntry({required this.points, required this.reason, required this.createdAt});
  final int points;
  final String reason;
  final DateTime createdAt;
  factory PointsEntry.fromJson(Map<String, dynamic> j) =>
      PointsEntry(points: _int(j['points']), reason: j['reason'] as String, createdAt: _dtReq(j['created_at']));
}

class Achievement {
  const Achievement({required this.id, required this.name, required this.description, required this.icon, this.awardedAt});
  final String id, name, description, icon;
  final DateTime? awardedAt;
  bool get unlocked => awardedAt != null;
}

class ConversationSummary {
  const ConversationSummary({required this.id, required this.kind, required this.role, required this.title, required this.subtitle,
      this.roundNo, this.lastMessage, this.lastAt, required this.unread, required this.muted, this.revealed = false});
  final String id, kind, role, title, subtitle;
  /// For a child's pair chat: true once the Chris was revealed (title is then their real name).
  final bool revealed;
  final int? roundNo;
  final String? lastMessage;
  final DateTime? lastAt;
  final int unread;
  final bool muted;
  bool get isAnonymous => kind == 'pair' && role == 'child';
  factory ConversationSummary.fromJson(Map<String, dynamic> j) => ConversationSummary(
        id: j['id'] as String,
        kind: j['kind'] as String,
        role: j['role'] as String,
        title: j['title'] as String? ?? '',
        subtitle: j['subtitle'] as String? ?? '',
        roundNo: j['round_no'] == null ? null : _int(j['round_no']),
        lastMessage: j['last_message'] as String?,
        lastAt: _dt(j['last_at']),
        unread: _int(j['unread']),
        muted: j['muted'] == true,
        revealed: j['revealed'] == true,
      );
}

enum SendState { sent, sending, failed }

class ChatMessage {
  const ChatMessage({required this.id, required this.conversationId, required this.senderRole, this.senderId, required this.body,
      required this.createdAt, this.hidden = false, this.clientId, this.state = SendState.sent});
  final String id, conversationId, senderRole, body;
  final String? senderId, clientId;
  final DateTime createdAt;
  final bool hidden;
  final SendState state;

  bool isMine({required String myRole, required String myId}) =>
      senderRole == 'member' ? senderId == myId : senderRole == myRole;

  factory ChatMessage.fromJson(Map<String, dynamic> j) => ChatMessage(
        id: j['id'] as String,
        conversationId: j['conversation_id'] as String,
        senderRole: j['sender_role'] as String,
        senderId: j['sender_id'] as String?,
        body: j['body'] as String,
        createdAt: _dtReq(j['created_at']),
        hidden: j['hidden_at'] != null,
        clientId: j['client_id'] as String?,
      );

  ChatMessage copyWith({SendState? state, String? id}) => ChatMessage(id: id ?? this.id, conversationId: conversationId,
      senderRole: senderRole, senderId: senderId, body: body, createdAt: createdAt, hidden: hidden, clientId: clientId, state: state ?? this.state);
}

class AppNotification {
  const AppNotification({required this.id, required this.kind, required this.title, required this.body, this.route, this.groupId,
      required this.createdAt, this.readAt});
  final String id, kind, title, body;
  final String? route, groupId;
  final DateTime createdAt;
  final DateTime? readAt;
  bool get unread => readAt == null;
  factory AppNotification.fromJson(Map<String, dynamic> j) => AppNotification(
      id: j['id'] as String, kind: j['kind'] as String, title: j['title'] as String, body: j['body'] as String,
      route: j['route'] as String?, groupId: j['group_id'] as String?, createdAt: _dtReq(j['created_at']), readAt: _dt(j['read_at']));
}

class RevealPairing {
  const RevealPairing({required this.roundNo, required this.alias, required this.chris, required this.child, required this.tasksApproved});
  final int roundNo, tasksApproved;
  final String alias;
  final Person chris, child;
  factory RevealPairing.fromJson(Map<String, dynamic> j) => RevealPairing(roundNo: _int(j['round_no']), alias: j['alias'] as String,
      chris: Person.fromJson(_map(j['chris'])), child: Person.fromJson(_map(j['child'])), tasksApproved: _int(j['tasks_approved']));
}

class RevealGuess {
  const RevealGuess({required this.roundNo, required this.guessed, this.isCorrect, required this.scored});
  final int roundNo;
  final String guessed;
  final bool? isCorrect;
  final bool scored;
  factory RevealGuess.fromJson(Map<String, dynamic> j) => RevealGuess(
      roundNo: _int(j['round_no']), guessed: j['guessed'] as String, isCorrect: j['is_correct'] as bool?, scored: j['scored'] == true);
}

class RevealResult {
  const RevealResult({required this.pairings, required this.myGuesses, required this.leaderboard, required this.achievements});
  final List<RevealPairing> pairings;
  final List<RevealGuess> myGuesses;
  final List<LeaderboardRow> leaderboard;
  final List<Map<String, dynamic>> achievements;
  factory RevealResult.fromJson(Map<String, dynamic> j) => RevealResult(
        pairings: _list(j['pairings']).map(RevealPairing.fromJson).toList(),
        myGuesses: _list(j['my_guesses']).map(RevealGuess.fromJson).toList(),
        leaderboard: _list(j['leaderboard']).map(LeaderboardRow.fromJson).toList(),
        achievements: _list(j['achievements']),
      );
}

class MemberInfo {
  const MemberInfo({required this.person, required this.role, required this.status, required this.joinedAt});
  final Person person;
  final String role, status;
  final DateTime joinedAt;
  factory MemberInfo.fromJson(Map<String, dynamic> j) =>
      MemberInfo(person: Person.fromJson(j), role: j['role'] as String, status: j['status'] as String, joinedAt: _dtReq(j['joined_at']));
}

class JoinRequestInfo {
  const JoinRequestInfo({required this.id, required this.person, required this.createdAt});
  final String id;
  final Person person;
  final DateTime createdAt;
  factory JoinRequestInfo.fromJson(Map<String, dynamic> j) =>
      JoinRequestInfo(id: j['id'] as String, person: Person.fromJson(j), createdAt: _dtReq(j['created_at']));
}

class InvitationInfo {
  const InvitationInfo({required this.id, required this.code, required this.uses, this.maxUses, this.expiresAt, required this.revoked});
  final String id, code;
  final int uses;
  final int? maxUses;
  final DateTime? expiresAt;
  final bool revoked;
  factory InvitationInfo.fromJson(Map<String, dynamic> j) => InvitationInfo(id: j['id'] as String, code: j['code'] as String,
      uses: _int(j['uses']), maxUses: j['max_uses'] == null ? null : _int(j['max_uses']), expiresAt: _dt(j['expires_at']), revoked: j['revoked'] == true);
}

class RoundProgress {
  const RoundProgress({required this.roundNo, required this.status, required this.startsAt, required this.endsAt,
      required this.tasksSent, required this.tasksApproved, required this.guesses});
  final int roundNo, tasksSent, tasksApproved, guesses;
  final RoundStatus status;
  final DateTime startsAt, endsAt;
  factory RoundProgress.fromJson(Map<String, dynamic> j) => RoundProgress(roundNo: _int(j['round_no']),
      status: _enum(RoundStatus.values, j['status'], RoundStatus.scheduled), startsAt: _dtReq(j['starts_at']), endsAt: _dtReq(j['ends_at']),
      tasksSent: _int(j['tasks_sent']), tasksApproved: _int(j['tasks_approved']), guesses: _int(j['guesses']));
}

class AdminOverview {
  const AdminOverview({required this.members, required this.joinRequests, required this.invitations, required this.rounds, required this.openReports});
  final List<MemberInfo> members;
  final List<JoinRequestInfo> joinRequests;
  final List<InvitationInfo> invitations;
  final List<RoundProgress> rounds;
  final int openReports;
  factory AdminOverview.fromJson(Map<String, dynamic> j) => AdminOverview(
        members: _list(j['members']).map(MemberInfo.fromJson).toList(),
        joinRequests: _list(j['join_requests']).map(JoinRequestInfo.fromJson).toList(),
        invitations: _list(j['invitations']).map(InvitationInfo.fromJson).toList(),
        rounds: _list(j['rounds']).map(RoundProgress.fromJson).toList(),
        openReports: _int(j['open_reports']),
      );
}

class ReportInfo {
  const ReportInfo({required this.id, required this.targetType, required this.reason, this.details, this.content, required this.status,
      this.action, required this.reporter, required this.createdAt});
  final String id, targetType, reason, status, reporter;
  final String? details, content, action;
  final DateTime createdAt;
  factory ReportInfo.fromJson(Map<String, dynamic> j) => ReportInfo(id: j['id'] as String, targetType: j['target_type'] as String,
      reason: j['reason'] as String, details: j['details'] as String?, content: j['content'] as String?, status: j['status'] as String,
      action: j['action'] as String?, reporter: j['reporter'] as String, createdAt: _dtReq(j['created_at']));
}

class InvitationPreview {
  const InvitationPreview({required this.groupId, required this.name, this.description, required this.status, required this.startsAt,
      required this.revealAt, required this.organizer, required this.memberCount, required this.requiresApproval,
      required this.roundCount, required this.roundHours});
  final String groupId, name, organizer;
  final String? description;
  final GroupStatus status;
  final DateTime startsAt, revealAt;
  final int memberCount, roundCount, roundHours;
  final bool requiresApproval;
  factory InvitationPreview.fromJson(Map<String, dynamic> j) => InvitationPreview(
        groupId: j['group_id'] as String, name: j['name'] as String, description: j['description'] as String?,
        status: _enum(GroupStatus.values, j['status'], GroupStatus.scheduled), startsAt: _dtReq(j['starts_at']),
        revealAt: _dtReq(j['reveal_at']), organizer: j['organizer'] as String, memberCount: _int(j['member_count']),
        requiresApproval: j['requires_approval'] == true, roundCount: _int(j['round_count']), roundHours: _int(j['round_hours']));
}

class Recommendation {
  const Recommendation({required this.id, required this.title, required this.instructions, required this.category,
      required this.evidence, required this.minutes, this.context});
  final String id, title, instructions, category;
  final EvidenceType evidence;
  final int minutes;
  final String? context;
  factory Recommendation.fromJson(Map<String, dynamic> j) => Recommendation(
        id: j['id'] as String,
        title: j['title'] as String,
        instructions: j['instructions'] as String,
        category: j['category'] as String,
        evidence: switch ((j['evidence'] as String).toLowerCase()) {
          'photo' => EvidenceType.photo,
          'video' => EvidenceType.video,
          'voice note' => EvidenceType.voice,
          _ => EvidenceType.text,
        },
        minutes: _int(j['minutes']),
        context: j['context'] as String?,
      );
}

/// A file chosen by the user for task evidence (bytes are uploaded to private storage).
class EvidenceUpload {
  const EvidenceUpload({required this.kind, required this.fileName, required this.mime, required this.bytes});
  final EvidenceType kind;
  final String fileName, mime;
  final List<int> bytes;
}

const taskCategories = <String>['Fun', 'Creativity', 'Music', 'Movies', 'Comedy', 'College life', 'Friendship', 'Photography',
  'Acting', 'Singing', 'Dancing', 'Drawing', 'Puzzles', 'Engineering', 'Kindness', 'Storytelling', 'General challenges'];
