import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:uuid/uuid.dart';

import '../../core/data/app_exception.dart';
import '../../core/data/models.dart';
import '../../core/providers.dart';
import '../../core/theme/app_colors.dart';
import '../../core/theme/app_typography.dart';
import '../../core/widgets/basics.dart';
import '../../core/widgets/buttons.dart';
import '../../core/widgets/chat.dart';
import '../../core/widgets/feedback.dart';
import '../../core/widgets/people.dart';
import '../../core/widgets/scaffold.dart';
import '../tasks/task_screens.dart' show reportSheet;

/// 23 Anonymous Inbox.
class InboxScreen extends ConsumerWidget {
  const InboxScreen({super.key, required this.groupId});
  final String groupId;
  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final convs = ref.watch(conversationsProvider(groupId));
    return CcScaffold(
      title: 'Chat',
      subtitle: 'Secret names stay secret until the reveal',
      showBack: false,
      body: AsyncView(convs, onRetry: () => ref.invalidate(conversationsProvider(groupId)), builder: (list) {
        if (list.isEmpty) {
          return const CcEmptyState(illustration: 'envelopeOpen', title: 'No chats yet',
              body: 'When a round starts you can chat anonymously with your Chris and your Chris Child.');
        }
        final current = list.where((c) => c.kind == 'pair').toList()..sort((a, b) => (b.roundNo ?? 0).compareTo(a.roundNo ?? 0));
        final latest = current.isEmpty ? null : current.first.roundNo;
        final now = current.where((c) => c.roundNo == latest).toList();
        final older = current.where((c) => c.roundNo != latest).toList();
        final group = list.where((c) => c.kind == 'group').toList();
        return PageList(onRefresh: () async => ref.invalidate(conversationsProvider(groupId)), children: [
          if (now.isNotEmpty) SectionHeader('This round', eyebrow: 'Round $latest'),
          for (final c in now) ConversationTile(c: c, onTap: () => context.push('/g/$groupId/chats/${c.id}')),
          if (group.isNotEmpty) const SectionHeader('Everyone'),
          for (final c in group) ConversationTile(c: c, onTap: () => context.push('/g/$groupId/chats/${c.id}')),
          if (older.isNotEmpty) const SectionHeader('Earlier rounds'),
          for (final c in older) ConversationTile(c: c, onTap: () => context.push('/g/$groupId/chats/${c.id}')),
        ]);
      }),
    );
  }
}

/// 24 Active Anonymous Conversation / 25 Archived Read-Only Conversation
/// (+ States · Empty chat, Archived chat, Message sending, Message failed, Reconnecting).
class ConversationScreen extends ConsumerStatefulWidget {
  const ConversationScreen({super.key, required this.groupId, required this.conversationId});
  final String groupId, conversationId;
  @override
  ConsumerState<ConversationScreen> createState() => _ConversationScreenState();
}

class _ConversationScreenState extends ConsumerState<ConversationScreen> {
  final _pending = <ChatMessage>[];
  static const _uuid = Uuid();

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) => ref.read(repositoryProvider).markConversationRead(widget.conversationId).ignore());
  }

  Future<void> _send(String body, ConversationSummary c, {ChatMessage? retry}) async {
    final clientId = retry?.clientId ?? _uuid.v4();
    final draft = retry?.copyWith(state: SendState.sending) ??
        ChatMessage(id: clientId, conversationId: c.id, senderRole: c.role, senderId: ref.read(repositoryProvider).currentUserId,
            body: body, createdAt: DateTime.now(), clientId: clientId, state: SendState.sending);
    setState(() {
      _pending.removeWhere((m) => m.clientId == clientId);
      _pending.add(draft);
    });
    try {
      await ref.read(repositoryProvider).sendMessage(conversationId: c.id, body: body, clientId: clientId);
      setState(() => _pending.removeWhere((m) => m.clientId == clientId));
      ref.invalidate(conversationsProvider(widget.groupId));
    } on AppException catch (e) {
      setState(() {
        final i = _pending.indexWhere((m) => m.clientId == clientId);
        if (i >= 0) _pending[i] = _pending[i].copyWith(state: SendState.failed);
      });
      if (mounted && !e.isNetwork) showSnack(context, e.message, error: true);
    }
  }

  @override
  Widget build(BuildContext context) {
    final convs = ref.watch(conversationsProvider(widget.groupId)).valueOrNull;
    final c = convs?.where((x) => x.id == widget.conversationId).firstOrNull;
    final msgs = ref.watch(messagesProvider(widget.conversationId));
    final view = ref.watch(roundViewProvider((groupId: widget.groupId, roundId: null))).valueOrNull;
    final me = ref.read(repositoryProvider).currentUserId ?? '';
    final anonymous = c?.isAnonymous == true && c?.revealed != true;
    final revealedGame = view?.group.status == GroupStatus.revealed;
    final archived = c != null && c.kind == 'pair' && view?.round != null && c.roundNo != view!.round!.roundNo;
    final readOnly = revealedGame;

    final title = c == null
        ? 'Chat'
        : c.kind == 'group'
            ? c.title
            : c.role == 'child'
                ? (c.revealed ? c.title : 'Your Chris · ${c.title}')
                : c.title;
    final subtitle = c == null
        ? null
        : c.kind == 'group'
            ? 'Everyone in the game'
            : '${c.role == 'child' ? (c.revealed ? 'Revealed Chris' : 'Anonymous') : c.subtitle}${c.roundNo == null ? '' : ' · Round ${c.roundNo}'}';

    return CcScaffold(
      backdrop: anonymous ? BackdropTone.mystery : BackdropTone.forest,
      padBody: false,
      titleWidget: Row(children: [
        if (c != null) ...[
          if (c.kind == 'group')
            const CircleAvatar(radius: 18, backgroundColor: AppColors.surfaceElevated, child: AppIcon('users', size: 18, color: AppColors.accentGold))
          else if (anonymous)
            const CcMysteryAvatar(size: 36)
          else
            CcAvatar(Person(id: c.id, displayName: c.title), size: 36),
          const Gap(10),
        ],
        Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, mainAxisSize: MainAxisSize.min, children: [
          Text(title, maxLines: 1, overflow: TextOverflow.ellipsis,
              style: (anonymous ? AppTypography.secretS : AppTypography.titleM).copyWith(color: anonymous ? AppColors.textAccent : null)),
          if (subtitle != null) Text(subtitle, style: AppTypography.caption.copyWith(color: AppColors.textSecondary), maxLines: 1),
        ])),
      ]),
      bottom: c == null
          ? null
          : Composer(
              hint: c.role == 'chris' ? 'Message as your secret name' : 'Write a message',
              disabledReason: readOnly ? 'The game is over. This chat is now read-only.' : null,
              onSend: (b) => _send(b, c),
            ),
      body: Column(children: [
        if (archived && !readOnly)
          const Padding(padding: EdgeInsets.fromLTRB(16, 0, 16, 8),
              child: CcBanner(BannerKind.info, 'This chat is from an earlier round. You can still talk until the Grand Reveal.')),
        if (msgs.hasError)
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 0, 16, 8),
            child: CcBanner(BannerKind.reconnecting, 'Reconnecting…', action: 'Retry', onAction: () => ref.invalidate(messagesProvider(widget.conversationId))),
          ),
        Expanded(
          child: msgs.when(
            skipError: true,
            loading: () => const Center(child: CircularProgressIndicator()),
            error: (e, _) => CcErrorState(e, onRetry: () => ref.invalidate(messagesProvider(widget.conversationId))),
            data: (list) {
              final shown = [
                ...list,
                ..._pending.where((p) => !list.any((m) => m.clientId != null && m.clientId == p.clientId)),
              ];
              if (shown.isEmpty) {
                return CcEmptyState(
                  compact: true,
                  illustration: anonymous ? 'mask' : 'letter',
                  title: 'Say hello',
                  body: c?.role == 'chris'
                      ? 'Your child sees you only as your secret name. Be kind and keep the mystery!'
                      : 'Messages here are anonymous until the reveal.',
                );
              }
              return ListView.builder(
                reverse: true,
                padding: const EdgeInsets.fromLTRB(16, 8, 16, 16),
                itemCount: shown.length,
                itemBuilder: (_, i) {
                  final m = shown[shown.length - 1 - i];
                  final mine = m.state != SendState.sent || (c != null && m.isMine(myRole: c.role, myId: me));
                  String? sender;
                  if (!mine && c != null) {
                    sender = c.kind == 'group' ? _memberName(ref, m.senderId) : (c.role == 'child' && !c.revealed ? c.title : null);
                  }
                  return MessageBubble(
                    message: m,
                    mine: mine,
                    anonymous: anonymous && !mine,
                    senderName: sender,
                    onRetry: c == null ? null : () => _send(m.body, c, retry: m),
                    onLongPress: mine || m.state != SendState.sent ? null : () => reportSheet(context, ref, targetType: 'message', targetId: m.id),
                  );
                },
              );
            },
          ),
        ),
      ]),
    );
  }

  String? _memberName(WidgetRef ref, String? id) {
    if (id == null) return null;
    final board = ref.watch(leaderboardProvider(widget.groupId)).valueOrNull;
    return board?.where((r) => r.person.id == id).map((r) => r.person.displayName).firstOrNull ?? 'Player';
  }
}

/// Small "Retry" button used by some list states.
class RetryButton extends StatelessWidget {
  const RetryButton({super.key, required this.onPressed});
  final VoidCallback onPressed;
  @override
  Widget build(BuildContext context) => CcButton('Retry', variant: BtnVariant.ghost, size: BtnSize.small, expand: false, onPressed: onPressed);
}
