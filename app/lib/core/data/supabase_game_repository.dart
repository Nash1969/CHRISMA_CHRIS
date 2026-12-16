import 'dart:async';
import 'dart:io';
import 'dart:typed_data';

import 'package:shared_preferences/shared_preferences.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'package:uuid/uuid.dart';

import 'app_exception.dart';
import 'auth_error.dart';
import 'cache_store.dart';
import 'game_repository.dart';
import 'models.dart';

/// Real backend. Every game decision happens in Postgres RPCs; this class only forwards requests and maps errors.
/// The client holds only the public anon key; Row Level Security decides what each signed-in user can read.
class SupabaseGameRepository implements GameRepository {
  SupabaseGameRepository(this._db, this._prefs, {this.cache});
  static const identityKey = 'player_session_created';
  final SharedPreferences _prefs;
  bool _creating = false;
  final SupabaseClient _db;
  final CacheStore? cache;
  static const _uuid = Uuid();

  @override
  bool get isDemo => false;

  Future<T> _guard<T>(Future<T> Function() run) async {
    try {
      return await run();
    } on PostgrestException catch (e) {
      if (e.code == 'PGRST202') throw const AppException('rpc_unavailable');
      if (e.code == 'P0001') throw AppException(e.message, e.details?.toString());
      if (e.code == '42501') throw const AppException('permission_denied');
      if (e.code == 'PGRST301' || e.code == '401') throw const AppException('session_expired');
      throw AppException('server', e.message);
    } on AuthException catch (e) {
      throw mapAuthError(e);
    } on StorageException catch (e) {
      throw AppException(e.statusCode == '413' ? 'evidence_too_large' : 'invalid_evidence', e.message);
    } on FunctionException catch (e) {
      final d = e.details;
      if (d is Map && d['error'] is String) throw AppException(d['error'] as String);
      throw AppException('server', e.reasonPhrase);
    } on SocketException {
      throw const AppException('network');
    } on TimeoutException {
      throw const AppException('network');
    } on AppException {
      rethrow;
    } catch (e) {
      final s = e.toString();
      if (s.contains('SocketException') || s.contains('ClientException') || s.contains('Failed host lookup')) {
        throw const AppException('network');
      }
      rethrow;
    }
  }

  Future<dynamic> _rpc(String fn, [Map<String, dynamic>? params]) =>
      _guard(() async => await _db.rpc(fn, params: params).timeout(const Duration(seconds: 20)));

  /// Remote first; on a network failure serve the last copy this user received (marked stale by the caller).
  Future<({Object? value, bool stale})> _cached(String key, Future<Object?> Function() remote) async {
    final generation = _cacheGeneration;
    final k = '${currentUserId ?? 'anon'}:$key';
    try {
      final v = await remote();
      if (generation == _cacheGeneration) await cache?.put(k, v);
      return (value: v, stale: false);
    } on AppException catch (e) {
      if (!e.isNetwork) rethrow;
      final hit = await cache?.get(k);
      if (hit == null) rethrow;
      return (value: hit.value, stale: true);
    }
  }

  String get _uid {
    final id = _db.auth.currentUser?.id;
    if (id == null) throw const AppException('not_authenticated');
    return id;
  }

  // ── auth ──
  @override
  String? get currentUserId => _db.auth.currentUser?.id;

  @override
  Stream<String?> authChanges() => _db.auth.onAuthStateChange
      .map((s) => s.session?.user.id)
      .handleError((Object _) {
        // A transient refresh error is not a sign-out or permission to create another player.
      });

  @override
  bool get hasSavedIdentity => currentUserId != null || (_prefs.getBool(identityKey) ?? false);

  @override
  Future<void> startPlaying(String displayName) => _guard(() async {
        if (currentUserId != null) return;
        if (hasSavedIdentity || _creating) throw const AppException('identity_locked');
        final name = displayName.trim();
        if (name.runes.length < 2 || name.runes.length > 40) throw const AppException('invalid_name');
        _creating = true;
        try {
          final response = await _db.auth.signInAnonymously(data: {'display_name': name});
          if (response.session == null || response.user?.id != currentUserId) {
            throw const AppException('auth_failure');
          }
          await _prefs.setBool(identityKey, true);
        } finally {
          _creating = false;
        }
      });

  @override
  Future<void> signOut() => _guard(() async {
        await cache?.clear();
        await _prefs.remove('last_group');
        await _prefs.remove(identityKey);
        try {
          await _db.auth.signOut(scope: SignOutScope.local);
        } finally {
          if (currentUserId != null) await _prefs.setBool(identityKey, true);
        }
      });

  @override
  Future<void> deleteAccount() => _guard(() async {
        await _db.functions.invoke('delete-account', method: HttpMethod.post);
        await signOut();
      });

  // ── profile & notifications ──
  @override
  Future<Profile> myProfile() => _guard(() async => Profile.fromJson(await _db.from('profiles').select().eq('id', _uid).single()));

  @override
  Future<void> updateProfile({String? displayName, Map<String, bool>? prefs, bool? reduceMotion}) => _guard(() async {
        await _db.from('profiles').update({
          if (displayName != null) 'display_name': displayName.trim(),
          if (prefs != null) 'notification_prefs': prefs,
          if (reduceMotion != null) 'reduce_motion': reduceMotion,
        }).eq('id', _uid);
      });

  @override
  Stream<List<AppNotification>> watchNotifications() => _db
      .from('notifications')
      .stream(primaryKey: ['id'])
      .eq('user_id', _uid)
      .order('created_at', ascending: false)
      .limit(100)
      .map((rows) => rows.map(AppNotification.fromJson).toList());

  @override
  Future<void> markNotificationsRead([List<String>? ids]) => _rpc('mark_notifications_read', {'p_ids': ids});

  @override
  Future<void> registerDevice(String token, String appVersion) =>
      _rpc('register_device', {'p_token': token, 'p_platform': 'android', 'p_app_version': appVersion});

  @override
  Future<void> unregisterDevice(String token) => _rpc('unregister_device', {'p_token': token});

  // ── groups ──
  @override
  Future<List<GroupSummary>> myGroups() async {
    final user = _uid;
    final previous = await cache?.get('$user:groups');
    final r = await _cached('groups', () => _guard(() async => await _db
        .from('group_members')
        .select('role, status, groups(id, name, status, starts_at, reveal_at)')
        .eq('user_id', _uid)
        .eq('status', 'active')));
    if (!r.stale && currentUserId == user && previous?.value is List) {
      final ids = (r.value as List).map((e) => e['groups']?['id']).toSet();
      for (final membership in previous!.value as List) {
        final id = membership['groups']?['id'];
        if (id is String && !ids.contains(id)) {
          await _forgetGroup(user, id, forgetList: false);
        }
      }
    }
    return ((r.value as List?) ?? const []).map((e) => GroupSummary.fromMembership((e as Map).cast()))
        .toList()
      ..sort((a, b) => b.startsAt.compareTo(a.startsAt));
  }

  @override
  Future<({String groupId, String inviteCode})> createGroup({required String name, String? description, required DateTime startsAt,
      required DateTime revealAt, required GroupSettings settings}) async {
    final r = await _rpc('create_group', {
      'p_name': name,
      'p_description': description,
      'p_timezone': 'Asia/Kolkata',
      'p_starts_at': startsAt.toUtc().toIso8601String(),
      'p_reveal_at': revealAt.toUtc().toIso8601String(),
      'p_settings': settings.toJson(),
      'p_publish': true,
    }) as Map;
    return (groupId: r['group_id'] as String, inviteCode: r['invite_code'] as String);
  }

  @override
  Future<InvitationPreview> previewInvitation(String code) async =>
      InvitationPreview.fromJson((await _rpc('preview_invitation', {'p_code': code}) as Map).cast<String, dynamic>());

  @override
  Future<({String status, String groupId})> joinGroup(String code) async {
    final r = await _rpc('join_group', {'p_code': code}) as Map;
    return (status: r['status'] as String, groupId: r['group_id'] as String);
  }

  @override
  Future<void> leaveGroup(String groupId) => _rpc('leave_group', {'p_group': groupId});

  // ── game ──
  @override
  Future<RoundView> roundView(String groupId, {String? roundId}) async {
    final r = await _cached('round:$groupId:${roundId ?? 'current'}', () => _rpc('get_round_view', {'p_group': groupId, 'p_round': roundId}));
    return RoundView.fromJson((r.value as Map).cast<String, dynamic>(), fromCache: r.stale);
  }

  @override
  Future<List<RoundInfo>> rounds(String groupId) => _guard(() async {
        final rows = await _db.from('rounds').select('id, round_no, status, starts_at, ends_at').eq('group_id', groupId).order('round_no');
        return rows.map(RoundInfo.fromJson).toList();
      });

  @override
  Stream<void> watchGroupChanges(String groupId) {
    late final StreamController<void> ctrl;
    RealtimeChannel? channel;
    ctrl = StreamController<void>.broadcast(
      onListen: () {
        void emit(PostgresChangePayload _) => ctrl.add(null);
        final filter = PostgresChangeFilter(type: PostgresChangeFilterType.eq, column: 'group_id', value: groupId);
        channel = _db
            .channel('group-$groupId-${_uuid.v4().substring(0, 8)}')
            .onPostgresChanges(event: PostgresChangeEvent.all, schema: 'public', table: 'tasks', filter: filter, callback: emit)
            .onPostgresChanges(event: PostgresChangeEvent.all, schema: 'public', table: 'rounds', filter: filter, callback: emit)
            .onPostgresChanges(
                event: PostgresChangeEvent.update,
                schema: 'public',
                table: 'groups',
                filter: PostgresChangeFilter(type: PostgresChangeFilterType.eq, column: 'id', value: groupId),
                callback: emit)
            .subscribe();
      },
      onCancel: () async {
        final c = channel;
        if (c != null) await _db.removeChannel(c);
      },
    );
    return ctrl.stream;
  }

  @override
  Future<String> createTask({required String groupId, required String title, required String instructions, required String category,
          required EvidenceType evidence, String? recommendationId, bool revealsIdentity = false}) async =>
      await _rpc('create_task', {
        'p_group': groupId,
        'p_title': title,
        'p_instructions': instructions,
        'p_category': category,
        'p_evidence_type': evidence.name,
        'p_recommendation_id': recommendationId,
        'p_reveals_identity': revealsIdentity,
      }) as String;

  @override
  Future<void> respondTask(String taskId, {required bool accept, String? reason}) =>
      _rpc('respond_task', {'p_task': taskId, 'p_accept': accept, 'p_reason': reason});

  @override
  Future<void> cancelTask(String taskId) => _rpc('cancel_task', {'p_task': taskId});

  @override
  Future<void> submitTask({required String groupId, required String taskId, String? note, List<EvidenceUpload> files = const []}) =>
      _guard(() async {
        final evidence = <Map<String, dynamic>>[];
        for (final f in files) {
          final safe = f.fileName.replaceAll(RegExp(r'[^A-Za-z0-9._-]'), '_');
          final name = '${_uuid.v4().substring(0, 8)}-${safe.length > 80 ? safe.substring(safe.length - 80) : safe}';
          final path = '$groupId/$taskId/$name';
          await _db.storage
              .from('evidence')
              .uploadBinary(path, Uint8List.fromList(f.bytes), fileOptions: FileOptions(contentType: f.mime, upsert: false));
          evidence.add({'kind': f.kind.name, 'path': path, 'mime': f.mime, 'bytes': f.bytes.length});
        }
        await _db.rpc('submit_task', params: {'p_task': taskId, 'p_note': note, 'p_evidence': evidence});
      });

  @override
  Future<void> reviewTask(String taskId, {required bool approve, String? feedback}) =>
      _rpc('review_task', {'p_task': taskId, 'p_approve': approve, 'p_feedback': feedback});

  @override
  Future<String> evidenceUrl(String path) => _guard(() => _db.storage.from('evidence').createSignedUrl(path, 300));

  @override
  Future<({int attemptNo, int attemptsLeft})> submitGuess(String roundId, String guessedUserId, {int attempt = 1}) async {
    final args = {'p_round': roundId, 'p_guessed_user': guessedUserId};
    final r = await _rpc('submit_guess_once', {...args, 'p_attempt': attempt}) as Map;
    return (attemptNo: (r['attempt_no'] as num).toInt(), attemptsLeft: (r['attempts_left'] as num).toInt());
  }

  @override
  Future<List<Person>> roundMembers(String roundId) => _guard(() async {
        final rows = await _db
            .from('round_members')
            .select('user_id, profiles(id, display_name, avatar_path)')
            .eq('round_id', roundId)
            .eq('active', true);
        final people = rows.map((r) => Person.fromJson((r['profiles'] as Map).cast<String, dynamic>())).toList()
          ..sort((a, b) => a.displayName.compareTo(b.displayName));
        return people;
      });

  // ── scores ──
  @override
  Future<List<LeaderboardRow>> leaderboard(String groupId) async {
    final r = await _cached('board:$groupId', () => _rpc('get_leaderboard', {'p_group': groupId}));
    return (r.value as List).map((e) => LeaderboardRow.fromJson((e as Map).cast())).toList();
  }

  @override
  Future<List<PointsEntry>> pointsHistory(String groupId) => _guard(() async {
        final rows = await _db.from('points_ledger').select('points, reason, created_at').eq('group_id', groupId).order('created_at', ascending: false);
        return rows.map(PointsEntry.fromJson).toList();
      });

  @override
  Future<List<Achievement>> achievements(String groupId) => _guard(() async {
        final defs = await _db.from('achievement_definitions').select().order('sort_order');
        final mine = await _db.from('user_achievements').select('achievement_id, awarded_at').eq('group_id', groupId).eq('user_id', _uid);
        final at = {for (final m in mine) m['achievement_id'] as String: DateTime.parse(m['awarded_at'] as String).toLocal()};
        return defs
            .map((d) => Achievement(id: d['id'] as String, name: d['name'] as String, description: d['description'] as String,
                icon: d['icon'] as String, awardedAt: at[d['id']]))
            .toList();
      });

  @override
  Future<RevealResult> reveal(String groupId) async =>
      RevealResult.fromJson((await _rpc('get_reveal', {'p_group': groupId}) as Map).cast<String, dynamic>());

  // ── messaging ──
  @override
  Future<List<ConversationSummary>> conversations(String groupId) async {
    final r = await _cached('convs:$groupId', () => _rpc('get_conversations', {'p_group': groupId}));
    return (r.value as List).map((e) => ConversationSummary.fromJson((e as Map).cast())).toList();
  }

  @override
  Stream<List<ChatMessage>> watchMessages(String conversationId) => _db
      .from('messages')
      .stream(primaryKey: ['id'])
      .eq('conversation_id', conversationId)
      .order('created_at', ascending: true)
      .map((rows) => rows.map(ChatMessage.fromJson).toList());

  @override
  Future<ChatMessage> sendMessage({required String conversationId, required String body, required String clientId}) async {
    final r = await _rpc('send_message', {'p_conversation': conversationId, 'p_body': body, 'p_client_id': clientId}) as Map;
    return ChatMessage(id: r['id'] as String, conversationId: conversationId, senderRole: 'self', body: body,
        createdAt: DateTime.parse(r['created_at'] as String).toLocal(), clientId: clientId);
  }

  @override
  Future<void> markConversationRead(String conversationId) => _rpc('mark_conversation_read', {'p_conversation': conversationId});

  @override
  Future<String> report({required String targetType, required String targetId, required String reason, String? details}) async =>
      await _rpc('report_content', {'p_target_type': targetType, 'p_target': targetId, 'p_reason': reason, 'p_details': details}) as String;

  // ── organizer ──
  @override
  Future<AdminOverview> adminOverview(String groupId) async =>
      AdminOverview.fromJson((await _rpc('admin_overview', {'p_group': groupId}) as Map).cast<String, dynamic>());

  @override
  Future<void> decideJoinRequest(String requestId, {required bool approve}) =>
      _rpc('decide_join_request', {'p_request': requestId, 'p_approve': approve});

  @override
  Future<void> removeMember(String groupId, String userId) => _rpc('remove_member', {'p_group': groupId, 'p_user': userId});

  @override
  Future<String> createInvitation(String groupId) async => await _rpc('create_invitation', {'p_group': groupId}) as String;

  @override
  Future<void> revokeInvitation(String invitationId) => _rpc('revoke_invitation', {'p_invitation': invitationId});

  @override
  Future<void> updateGroup(String groupId, {String? name, String? description, DateTime? startsAt, DateTime? revealAt, GroupSettings? settings}) =>
      _rpc('update_group', {
        'p_group': groupId,
        'p_name': name,
        'p_description': description,
        'p_starts_at': startsAt?.toUtc().toIso8601String(),
        'p_reveal_at': revealAt?.toUtc().toIso8601String(),
        'p_settings': settings?.toJson(),
      });

  int _cacheGeneration = 0;

  Future<void> _forgetGroup(String user, String group, {bool forgetList = true}) async {
    _cacheGeneration++;
    await cache?.forgetGroup(user, group, forgetList: forgetList);
    if (_prefs.getString('last_group') == group) await _prefs.remove('last_group');
  }

  @override
  Future<bool> groupAccessible(String groupId) => _guard(() async {
    final user = _uid;
    final row = await _db.from('groups').select('id').eq('id', groupId).maybeSingle()
        .timeout(const Duration(seconds: 10));
    if (user != currentUserId) return true;
    if (row == null) await _forgetGroup(user, groupId);
    return row != null;
  });

  @override
  Future<void> deleteGroup(String groupId) async {
    final user = _uid;
    await _rpc('delete_group', {'p_group': groupId});
    await _forgetGroup(user, groupId);
  }

  @override
  Future<void> startGame(String groupId) => _rpc('start_game', {'p_group': groupId});
  @override
  Future<void> pauseGame(String groupId) => _rpc('pause_game', {'p_group': groupId});
  @override
  Future<void> resumeGame(String groupId) => _rpc('resume_game', {'p_group': groupId});
  @override
  Future<void> endGameEarly(String groupId) => _rpc('end_game_early', {'p_group': groupId});

  @override
  Future<List<ReportInfo>> reports(String groupId) async =>
      ((await _rpc('list_reports', {'p_group': groupId})) as List).map((e) => ReportInfo.fromJson((e as Map).cast())).toList();

  @override
  Future<void> moderate(String reportId, String action) => _rpc('moderate_report', {'p_report': reportId, 'p_action': action});
}
