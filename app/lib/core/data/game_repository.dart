import 'models.dart';

/// Everything the app can ask of the backend. Implemented by [SupabaseGameRepository] (real) and
/// [DemoGameRepository] (debug builds only, clearly labelled fictional data).
abstract interface class GameRepository {
  bool get isDemo;

  // ── auth ──
  String? get currentUserId;
  Stream<String?> authChanges();
  Future<void> signIn({required String email, required String password});
  Future<void> signUp({required String displayName, required String email, required String password});
  Future<void> sendPasswordReset(String email);
  /// Fires when the user opened a password-reset email link and must choose a new password.
  Stream<void> passwordRecoveries();
  Future<void> updatePassword(String password);
  Future<void> signOut();
  Future<void> deleteAccount();

  // ── profile & notifications ──
  Future<Profile> myProfile();
  Future<void> updateProfile({String? displayName, Map<String, bool>? prefs, bool? reduceMotion});
  Stream<List<AppNotification>> watchNotifications();
  Future<void> markNotificationsRead([List<String>? ids]);
  Future<void> registerDevice(String token, String appVersion);
  Future<void> unregisterDevice(String token);

  // ── groups ──
  Future<List<GroupSummary>> myGroups();
  Future<({String groupId, String inviteCode})> createGroup({required String name, String? description, required DateTime startsAt,
      required DateTime revealAt, required GroupSettings settings});
  Future<InvitationPreview> previewInvitation(String code);
  Future<({String status, String groupId})> joinGroup(String code);
  Future<void> leaveGroup(String groupId);

  // ── game ──
  Future<RoundView> roundView(String groupId, {String? roundId});
  Future<List<RoundInfo>> rounds(String groupId);
  Stream<void> watchGroupChanges(String groupId);
  Future<String> createTask({required String groupId, required String title, required String instructions, required String category,
      required EvidenceType evidence, String? recommendationId, bool revealsIdentity = false});
  Future<void> respondTask(String taskId, {required bool accept, String? reason});
  Future<void> cancelTask(String taskId);
  Future<void> submitTask({required String groupId, required String taskId, String? note, List<EvidenceUpload> files = const []});
  Future<void> reviewTask(String taskId, {required bool approve, String? feedback});
  Future<String> evidenceUrl(String path);
  Future<({int attemptNo, int attemptsLeft})> submitGuess(String roundId, String guessedUserId);
  Future<List<Person>> roundMembers(String roundId);

  // ── scores ──
  Future<List<LeaderboardRow>> leaderboard(String groupId);
  Future<List<PointsEntry>> pointsHistory(String groupId);
  Future<List<Achievement>> achievements(String groupId);
  Future<RevealResult> reveal(String groupId);

  // ── messaging ──
  Future<List<ConversationSummary>> conversations(String groupId);
  Stream<List<ChatMessage>> watchMessages(String conversationId);
  Future<ChatMessage> sendMessage({required String conversationId, required String body, required String clientId});
  Future<void> markConversationRead(String conversationId);
  Future<String> report({required String targetType, required String targetId, required String reason, String? details});

  // ── organizer ──
  Future<AdminOverview> adminOverview(String groupId);
  Future<void> decideJoinRequest(String requestId, {required bool approve});
  Future<void> removeMember(String groupId, String userId);
  Future<String> createInvitation(String groupId);
  Future<void> revokeInvitation(String invitationId);
  Future<void> updateGroup(String groupId, {String? name, String? description, DateTime? startsAt, DateTime? revealAt, GroupSettings? settings});
  Future<void> startGame(String groupId);
  Future<void> pauseGame(String groupId);
  Future<void> resumeGame(String groupId);
  Future<void> endGameEarly(String groupId);
  Future<List<ReportInfo>> reports(String groupId);
  Future<void> moderate(String reportId, String action);
}
