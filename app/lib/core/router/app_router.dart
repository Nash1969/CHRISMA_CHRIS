import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../features/account/account_screens.dart';
import '../../features/admin/admin_screens.dart';
import '../../features/allocation/allocation_screens.dart';
import '../../features/chat/chat_screens.dart';
import '../../features/dashboard/dashboard_screens.dart';
import '../../features/groups/group_screens.dart';
import '../../features/groups/scan_invite_screen.dart';
import '../../features/guess/guess_screens.dart';
import '../../features/onboarding/onboarding_screens.dart';
import '../../features/reveal/reveal_screens.dart';
import '../../features/scores/score_screens.dart';
import '../../features/shell/group_shell.dart';
import '../../features/tasks/task_screens.dart';
import '../data/game_repository.dart';
import '../invite/invite_qr.dart';
import '../providers.dart';

final rootNavigatorKey = GlobalKey<NavigatorState>(debugLabel: 'root');

/// Re-evaluates redirects whenever the signed-in user changes.
class _AuthRefresh extends ChangeNotifier {
  _AuthRefresh(GameRepository repo) {
    _sub = repo.authChanges().listen((_) => notifyListeners());
  }
  late final StreamSubscription<String?> _sub;
  @override
  void dispose() {
    _sub.cancel();
    super.dispose();
  }
}

const _public = {'/', '/welcome', '/login', '/register'};

/// Only internal routes from notifications or links are followed.
bool isSafeRoute(String? r) => r != null && RegExp(r'^/(g/[0-9a-zA-Z-]+(/[0-9a-zA-Z/_-]*)?(\?[A-Za-z0-9=&_-]*)?|notifications|groups|join(\?(code|invite)=[A-Za-z0-9-]+)?)$').hasMatch(r);

final routerProvider = Provider<GoRouter>((ref) {
  final repo = ref.watch(repositoryProvider);
  final refresh = _AuthRefresh(repo);
  ref.onDispose(refresh.dispose);

  String gid(GoRouterState s) => s.pathParameters['gid']!;
  GoRoute full(String path, Widget Function(GoRouterState s) b) =>
      GoRoute(path: path, parentNavigatorKey: rootNavigatorKey, builder: (_, s) => b(s));

  return GoRouter(
    navigatorKey: rootNavigatorKey,
    initialLocation: '/',
    refreshListenable: refresh,
    redirect: (context, state) {
      final loc = state.matchedLocation;
      final signedIn = repo.currentUserId != null;
      if (!signedIn && !_public.contains(loc)) {
        return Uri(path: '/welcome', queryParameters: {'from': state.uri.toString()}).toString();
      }
      if (signedIn && (loc == '/welcome' || loc == '/login' || loc == '/register')) {
        final from = state.uri.queryParameters['from'];
        return isSafeRoute(from) ? from : '/groups';
      }
      return null;
    },
    errorBuilder: (context, state) => const MyGroupsScreen(),
    routes: [
      GoRoute(path: '/', builder: (_, __) => const SplashScreen()),
      GoRoute(path: '/welcome', builder: (_, s) => WelcomeScreen(from: s.uri.queryParameters['from'])),
      GoRoute(path: '/login', builder: (_, s) => LoginScreen(from: s.uri.queryParameters['from'])),
      GoRoute(path: '/register', builder: (_, s) => RegisterScreen(from: s.uri.queryParameters['from'])),
      GoRoute(path: '/groups', builder: (_, __) => const MyGroupsScreen()),
      GoRoute(path: '/groups/create', builder: (_, __) => const CreateGroupScreen()),
      // `invite` comes from invitation QR codes (com.chrismachris.game://app/join?invite=…), `code` from older links.
      GoRoute(path: '/join', builder: (_, s) => JoinGroupScreen(code: extractInviteCode(s.uri.queryParameters['invite'] ?? s.uri.queryParameters['code'] ?? ''))),
      GoRoute(path: '/join/scan', builder: (_, __) => const ScanInviteScreen()),
      GoRoute(path: '/notifications', builder: (_, __) => const NotificationsScreen()),
      GoRoute(path: '/settings', builder: (_, __) => const AppSettingsScreen()),
      GoRoute(path: '/profile', builder: (_, __) => const ProfileScreen()),

      // Full-screen game flows (no bottom navigation).
      full('/g/:gid/lobby', (s) => LobbyScreen(groupId: gid(s), createdCode: s.uri.queryParameters['created'])),
      full('/g/:gid/transition', (s) => RoundTransitionScreen(groupId: gid(s))),
      full('/g/:gid/identity', (s) => SecretIdentityScreen(groupId: gid(s))),
      full('/g/:gid/allocation', (s) => ChildAllocationScreen(groupId: gid(s))),
      full('/g/:gid/child', (s) => MyChildScreen(groupId: gid(s))),
      full('/g/:gid/chris', (s) => MyChrisScreen(groupId: gid(s))),
      full('/g/:gid/tasks/new', (s) => CreateTaskScreen(groupId: gid(s), recommendationId: s.uri.queryParameters['idea'])),
      full('/g/:gid/tasks/ideas', (s) => IdeasScreen(groupId: gid(s))),
      full('/g/:gid/tasks/ideas/:rid', (s) => IdeaPreviewScreen(groupId: gid(s), recommendationId: s.pathParameters['rid']!)),
      full('/g/:gid/tasks/:tid', (s) => TaskDetailsScreen(groupId: gid(s), taskId: s.pathParameters['tid']!)),
      full('/g/:gid/tasks/:tid/submit', (s) => SubmitTaskScreen(groupId: gid(s), taskId: s.pathParameters['tid']!)),
      full('/g/:gid/tasks/:tid/review', (s) => ReviewTaskScreen(groupId: gid(s), taskId: s.pathParameters['tid']!)),
      full('/g/:gid/chats/:cid', (s) => ConversationScreen(groupId: gid(s), conversationId: s.pathParameters['cid']!)),
      full('/g/:gid/guess', (s) => GuessScreen(groupId: gid(s), roundId: s.uri.queryParameters['round'])),
      full('/g/:gid/guess/confirm', (s) => GuessConfirmScreen(groupId: gid(s), roundId: s.uri.queryParameters['round']!,
          userId: s.uri.queryParameters['user']!)),
      full('/g/:gid/guess/result', (s) => GuessResultScreen(groupId: gid(s), roundId: s.uri.queryParameters['round'],
          fresh: s.uri.queryParameters['fresh'] == '1')),
      full('/g/:gid/leaderboard/points', (s) => PointsHistoryScreen(groupId: gid(s))),
      full('/g/:gid/leaderboard/achievements', (s) => AchievementsScreen(groupId: gid(s))),
      full('/g/:gid/rounds', (s) => RoundHistoryScreen(groupId: gid(s))),
      full('/g/:gid/rounds/:rid', (s) => RoundDetailsScreen(groupId: gid(s), roundId: s.pathParameters['rid']!)),
      full('/g/:gid/reveal/countdown', (s) => RevealCountdownScreen(groupId: gid(s))),
      full('/g/:gid/reveal/identity', (s) => IdentityRevealScreen(groupId: gid(s))),
      full('/g/:gid/reveal/results', (s) => FinalResultsScreen(groupId: gid(s))),
      full('/g/:gid/admin', (s) => AdminDashboardScreen(groupId: gid(s))),
      full('/g/:gid/admin/participants', (s) => ParticipantsScreen(groupId: gid(s))),
      full('/g/:gid/admin/settings', (s) => GroupSettingsScreen(groupId: gid(s))),
      full('/g/:gid/admin/rounds', (s) => RoundManagementScreen(groupId: gid(s))),
      full('/g/:gid/admin/moderation', (s) => ModerationScreen(groupId: gid(s))),

      // In-game tabs. A plain ShellRoute (not StatefulShellRoute): go_router does not allow a branch whose default
      // location contains a parameter such as :gid. GroupShell derives the active tab from the location.
      ShellRoute(
        builder: (context, s, child) => GroupShell(groupId: gid(s), location: s.uri.path, child: child),
        routes: [
          GoRoute(path: '/g/:gid', builder: (_, s) => HomeScreen(groupId: gid(s))),
          GoRoute(path: '/g/:gid/tasks', builder: (_, s) => TasksScreen(groupId: gid(s),
              initialTab: s.uri.queryParameters['tab'] == 'assigned' ? 1 : 0)),
          GoRoute(path: '/g/:gid/chats', builder: (_, s) => InboxScreen(groupId: gid(s))),
          GoRoute(path: '/g/:gid/leaderboard', builder: (_, s) => LeaderboardScreen(groupId: gid(s))),
          GoRoute(path: '/g/:gid/me', builder: (_, s) => ProfileScreen(groupId: gid(s))),
        ],
      ),
    ],
  );
});
