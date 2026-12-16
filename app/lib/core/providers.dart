import 'dart:async';
import 'dart:convert';

import 'package:connectivity_plus/connectivity_plus.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'data/game_repository.dart';
import 'data/models.dart';

/// Overridden in main() with the real (or debug demo) repository.
final repositoryProvider = Provider<GameRepository>((ref) => throw UnimplementedError('repositoryProvider not overridden'));
final prefsProvider = Provider<SharedPreferences>((ref) => throw UnimplementedError('prefsProvider not overridden'));

// ── session ──
final authUserProvider = StreamProvider<String?>((ref) async* {
  final repo = ref.watch(repositoryProvider);
  yield repo.currentUserId;
  yield* repo.authChanges();
});

final profileProvider = FutureProvider.autoDispose<Profile>((ref) {
  ref.watch(authUserProvider);
  return ref.watch(repositoryProvider).myProfile();
});

// ── preferences ──
class ReduceMotionNotifier extends Notifier<bool> {
  static const _key = 'reduce_motion';
  @override
  bool build() => ref.watch(prefsProvider).getBool(_key) ?? false;
  Future<void> set(bool v) async {
    state = v;
    await ref.read(prefsProvider).setBool(_key, v);
  }
}

final reduceMotionProvider = NotifierProvider<ReduceMotionNotifier, bool>(ReduceMotionNotifier.new);

class LastGroupNotifier extends Notifier<String?> {
  static const _key = 'last_group';
  @override
  String? build() => ref.watch(prefsProvider).getString(_key);
  Future<void> set(String id) async {
    state = id;
    await ref.read(prefsProvider).setString(_key, id);
  }
}

final lastGroupProvider = NotifierProvider<LastGroupNotifier, String?>(LastGroupNotifier.new);

final connectivityProvider = StreamProvider<bool>((ref) async* {
  final c = Connectivity();
  bool online(List<ConnectivityResult> r) => r.any((x) => x != ConnectivityResult.none);
  yield online(await c.checkConnectivity());
  yield* c.onConnectivityChanged.map(online);
});

// ── groups & game ──
final groupsProvider = FutureProvider.autoDispose<List<GroupSummary>>((ref) {
  ref.watch(authUserProvider);
  return ref.watch(repositoryProvider).myGroups();
});

/// Emits whenever the server changes something in this group (Realtime). Watching it makes a provider refetch.
final groupChangesProvider = StreamProvider.autoDispose.family<int, String>((ref, groupId) {
  var n = 0;
  return ref.watch(repositoryProvider).watchGroupChanges(groupId).map((_) => ++n);
});

typedef RoundKey = ({String groupId, String? roundId});

final roundViewProvider = FutureProvider.autoDispose.family<RoundView, RoundKey>((ref, key) {
  ref.watch(groupChangesProvider(key.groupId));
  return ref.watch(repositoryProvider).roundView(key.groupId, roundId: key.roundId);
});

final roundsProvider = FutureProvider.autoDispose.family<List<RoundInfo>, String>((ref, gid) {
  ref.watch(groupChangesProvider(gid));
  return ref.watch(repositoryProvider).rounds(gid);
});

final roundMembersProvider = FutureProvider.autoDispose.family<List<Person>, String>(
    (ref, roundId) => ref.watch(repositoryProvider).roundMembers(roundId));

final leaderboardProvider = FutureProvider.autoDispose.family<List<LeaderboardRow>, String>((ref, gid) {
  ref.watch(groupChangesProvider(gid));
  return ref.watch(repositoryProvider).leaderboard(gid);
});

final pointsHistoryProvider =
    FutureProvider.autoDispose.family<List<PointsEntry>, String>((ref, gid) => ref.watch(repositoryProvider).pointsHistory(gid));

final achievementsProvider =
    FutureProvider.autoDispose.family<List<Achievement>, String>((ref, gid) => ref.watch(repositoryProvider).achievements(gid));

final revealProvider = FutureProvider.autoDispose.family<RevealResult, String>((ref, gid) {
  ref.watch(groupChangesProvider(gid));
  return ref.watch(repositoryProvider).reveal(gid);
});

final conversationsProvider = FutureProvider.autoDispose.family<List<ConversationSummary>, String>((ref, gid) {
  ref.watch(groupChangesProvider(gid));
  return ref.watch(repositoryProvider).conversations(gid);
});

final messagesProvider = StreamProvider.autoDispose.family<List<ChatMessage>, String>(
    (ref, conversationId) => ref.watch(repositoryProvider).watchMessages(conversationId));

final notificationsProvider = StreamProvider.autoDispose<List<AppNotification>>((ref) {
  ref.watch(authUserProvider);
  return ref.watch(repositoryProvider).watchNotifications();
});

final unreadNotificationsProvider = Provider.autoDispose<int>(
    (ref) => ref.watch(notificationsProvider).valueOrNull?.where((n) => n.unread).length ?? 0);

final adminProvider = FutureProvider.autoDispose.family<AdminOverview, String>((ref, gid) {
  ref.watch(groupChangesProvider(gid));
  return ref.watch(repositoryProvider).adminOverview(gid);
});

final reportsProvider =
    FutureProvider.autoDispose.family<List<ReportInfo>, String>((ref, gid) => ref.watch(repositoryProvider).reports(gid));

/// The 215 curated challenge ideas bundled with the app (Phase 1 recommendations).
final recommendationsProvider = FutureProvider<List<Recommendation>>((ref) async {
  final raw = jsonDecode(await rootBundle.loadString('assets/data/recommendations.json')) as Map<String, dynamic>;
  return (raw['tasks'] as List).map((e) => Recommendation.fromJson((e as Map).cast())).toList();
});
