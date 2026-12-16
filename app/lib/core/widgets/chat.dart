import 'package:flutter/material.dart';

import '../data/models.dart';
import '../theme/app_colors.dart';
import '../theme/app_radius.dart';
import '../theme/app_theme_extensions.dart';
import '../theme/app_typography.dart';
import '../utils/format.dart';
import 'basics.dart';
import 'people.dart';

/// Message bubble: mine (gold-edged, right), theirs (left), system (centred pill). Shows sending / failed states.
class MessageBubble extends StatelessWidget {
  const MessageBubble({super.key, required this.message, required this.mine, this.senderName, this.anonymous = false,
      this.onRetry, this.onLongPress});
  final ChatMessage message;
  final bool mine, anonymous;
  final String? senderName;
  final VoidCallback? onRetry, onLongPress;

  @override
  Widget build(BuildContext context) {
    final t = ChrismaTheme.of(context);
    if (message.senderRole == 'system') {
      return Center(
        child: Container(
          margin: const EdgeInsets.symmetric(vertical: 8),
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
          decoration: const BoxDecoration(color: AppColors.surfaceDefault, borderRadius: AppRadius.pillAll),
          child: Text(message.body, style: AppTypography.caption.copyWith(color: AppColors.textSecondary)),
        ),
      );
    }
    final failed = message.state == SendState.failed;
    final bg = mine ? AppColors.surfaceElevated : (anonymous ? t.mysteryElevated : AppColors.surfaceDefault);
    final status = switch (message.state) {
      SendState.sending => 'Sending…',
      SendState.failed => 'Not sent · tap to retry',
      SendState.sent => Fmt.time(message.createdAt),
    };
    return Semantics(
      label: '${mine ? 'You' : (senderName ?? 'Them')}: ${message.hidden ? 'message hidden' : message.body}. $status',
      excludeSemantics: true,
      button: failed,
      child: GestureDetector(
        onTap: failed ? onRetry : null,
        onLongPress: onLongPress,
        child: Align(
          alignment: mine ? Alignment.centerRight : Alignment.centerLeft,
          child: ConstrainedBox(
            constraints: BoxConstraints(maxWidth: MediaQuery.sizeOf(context).width * 0.78),
            child: Container(
              margin: const EdgeInsets.symmetric(vertical: 3),
              padding: const EdgeInsets.fromLTRB(14, 10, 14, 8),
              decoration: BoxDecoration(
                color: bg,
                borderRadius: BorderRadius.only(
                  topLeft: const Radius.circular(18),
                  topRight: const Radius.circular(18),
                  bottomLeft: Radius.circular(mine ? 18 : 6),
                  bottomRight: Radius.circular(mine ? 6 : 18),
                ),
                border: Border.all(color: failed ? AppColors.statusError : mine ? AppColors.borderStrong.withValues(alpha: 0.5) : AppColors.borderDefault),
              ),
              child: Column(crossAxisAlignment: mine ? CrossAxisAlignment.end : CrossAxisAlignment.start, children: [
                if (senderName != null && !mine)
                  Padding(
                    padding: const EdgeInsets.only(bottom: 2),
                    child: Text(senderName!, style: (anonymous ? AppTypography.secretS.copyWith(fontSize: 12) : AppTypography.labelM)
                        .copyWith(color: AppColors.textAccent)),
                  ),
                Text(message.hidden ? 'Message hidden by organizer' : message.body,
                    style: AppTypography.bodyM.copyWith(
                        color: message.hidden ? AppColors.textMuted : AppColors.textPrimary,
                        fontStyle: message.hidden ? FontStyle.italic : null)),
                const Gap(4),
                Row(mainAxisSize: MainAxisSize.min, children: [
                  if (message.state == SendState.sending) const SizedBox.square(dimension: 10, child: CircularProgressIndicator(strokeWidth: 1.5)),
                  if (failed) const AppIcon('alertCircle', size: 12, color: AppColors.statusError),
                  if (message.state != SendState.sent) const Gap(4),
                  Text(status, style: AppTypography.caption.copyWith(color: failed ? AppColors.statusError : AppColors.textMuted)),
                ]),
              ]),
            ),
          ),
        ),
      ),
    );
  }
}

/// Message composer with send button (Composer component). Disabled with a reason when read-only.
class Composer extends StatefulWidget {
  const Composer({super.key, required this.onSend, this.disabledReason, this.hint = 'Write a message'});
  final ValueChanged<String> onSend;
  final String? disabledReason;
  final String hint;
  @override
  State<Composer> createState() => _ComposerState();
}

class _ComposerState extends State<Composer> {
  final _c = TextEditingController();

  @override
  void dispose() {
    _c.dispose();
    super.dispose();
  }

  void _send() {
    final text = _c.text.trim();
    if (text.isEmpty) return;
    widget.onSend(text);
    _c.clear();
    setState(() {});
  }

  @override
  Widget build(BuildContext context) {
    if (widget.disabledReason != null) {
      return SafeArea(
        top: false,
        child: Container(
          padding: const EdgeInsets.all(16),
          color: AppColors.backgroundDefault,
          child: Row(children: [
            const AppIcon('lock', size: 16, color: AppColors.textMuted),
            const Gap(8),
            Expanded(child: Text(widget.disabledReason!, style: AppTypography.bodyS.copyWith(color: AppColors.textMuted))),
          ]),
        ),
      );
    }
    return SafeArea(
      top: false,
      child: Container(
        padding: const EdgeInsets.fromLTRB(12, 8, 8, 8),
        decoration: const BoxDecoration(color: AppColors.backgroundDefault, border: Border(top: BorderSide(color: AppColors.borderDefault))),
        child: Row(crossAxisAlignment: CrossAxisAlignment.end, children: [
          Expanded(
            child: TextField(
              controller: _c,
              minLines: 1,
              maxLines: 5,
              maxLength: 1000,
              textCapitalization: TextCapitalization.sentences,
              onChanged: (_) => setState(() {}),
              decoration: InputDecoration(hintText: widget.hint, counterText: '', isDense: true,
                  border: const OutlineInputBorder(borderRadius: AppRadius.pillAll, borderSide: BorderSide(color: AppColors.borderDefault)),
                  enabledBorder: const OutlineInputBorder(borderRadius: AppRadius.pillAll, borderSide: BorderSide(color: AppColors.borderDefault))),
            ),
          ),
          const Gap(8),
          IconButton.filled(
            tooltip: 'Send',
            onPressed: _c.text.trim().isEmpty ? null : _send,
            constraints: const BoxConstraints(minWidth: 48, minHeight: 48),
            style: IconButton.styleFrom(backgroundColor: AppColors.actionPrimary, disabledBackgroundColor: AppColors.actionDisabled),
            icon: AppIcon('send', size: 20, color: _c.text.trim().isEmpty ? AppColors.textDisabled : AppColors.textOnAction),
          ),
        ]),
      ),
    );
  }
}

/// Inbox row for one conversation.
class ConversationTile extends StatelessWidget {
  const ConversationTile({super.key, required this.c, required this.onTap});
  final ConversationSummary c;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final avatar = c.kind == 'group'
        ? Container(width: 48, height: 48, decoration: const BoxDecoration(shape: BoxShape.circle, color: AppColors.surfaceElevated),
            child: const Center(child: AppIcon('users', size: 22, color: AppColors.accentGold)))
        : c.isAnonymous && !c.revealed
            ? const CcMysteryAvatar(size: 48)
            : CcAvatar(Person(id: c.id, displayName: c.title), size: 48);
    return Semantics(
      button: true,
      label: '${c.title}, ${c.subtitle}${c.unread > 0 ? ', ${c.unread} unread' : ''}',
      excludeSemantics: true,
      child: InkWell(
        onTap: onTap,
        borderRadius: AppRadius.mdAll,
        child: Padding(
          padding: const EdgeInsets.symmetric(vertical: 10, horizontal: 4),
          child: Row(children: [
            avatar,
            const Gap(12),
            Expanded(
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Row(children: [
                  Flexible(
                    child: Text(c.title, maxLines: 1, overflow: TextOverflow.ellipsis,
                        style: (c.isAnonymous && !c.revealed ? AppTypography.secretS : AppTypography.titleS).copyWith(
                            color: c.isAnonymous && !c.revealed ? AppColors.textAccent : AppColors.textPrimary)),
                  ),
                  if (c.roundNo != null) ...[
                    const Gap(6),
                    Text('R${c.roundNo}', style: AppTypography.caption.copyWith(color: AppColors.textMuted)),
                  ],
                ]),
                Text(c.lastMessage ?? c.subtitle, maxLines: 1, overflow: TextOverflow.ellipsis,
                    style: AppTypography.bodyS.copyWith(color: c.unread > 0 ? AppColors.textPrimary : AppColors.textSecondary)),
              ]),
            ),
            const Gap(8),
            Column(crossAxisAlignment: CrossAxisAlignment.end, children: [
              if (c.lastAt != null) Text(Fmt.ago(c.lastAt!), style: AppTypography.caption.copyWith(color: AppColors.textMuted)),
              const Gap(4),
              if (c.unread > 0)
                Container(
                  padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 2),
                  decoration: const BoxDecoration(color: AppColors.accentRed, borderRadius: AppRadius.pillAll),
                  child: Text('${c.unread}', style: AppTypography.caption.copyWith(color: AppColors.textPrimary)),
                ),
            ]),
          ]),
        ),
      ),
    );
  }
}
