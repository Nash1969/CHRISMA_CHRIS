import 'dart:async';

import 'package:flutter/material.dart';

import '../data/models.dart';
import '../theme/app_colors.dart';
import '../theme/app_radius.dart';
import '../theme/app_spacing.dart';
import '../theme/app_theme_extensions.dart';
import '../theme/app_typography.dart';
import '../utils/format.dart';
import 'basics.dart';
import 'people.dart';

/// Live countdown that follows SERVER time ([skew] = server - device), so a wrong phone clock can't mislead.
class Countdown extends StatefulWidget {
  const Countdown({super.key, required this.until, this.skew = Duration.zero, this.big = false, this.prefix, this.onDone, this.color});
  final DateTime until;
  final Duration skew;
  final bool big;
  final String? prefix;
  final VoidCallback? onDone;
  final Color? color;
  @override
  State<Countdown> createState() => _CountdownState();
}

class _CountdownState extends State<Countdown> {
  Timer? _t;
  bool _fired = false;

  @override
  void initState() {
    super.initState();
    _t = Timer.periodic(const Duration(seconds: 1), (_) {
      if (!mounted) return;
      setState(() {});
      if (!_fired && _left <= Duration.zero) {
        _fired = true;
        widget.onDone?.call();
      }
    });
  }

  Duration get _left => widget.until.difference(DateTime.now().add(widget.skew));

  @override
  void dispose() {
    _t?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final left = _left;
    final text = widget.big ? Fmt.clock(left) : Fmt.duration(left);
    return Semantics(
      label: '${widget.prefix ?? ''} ${Fmt.duration(left)} left',
      excludeSemantics: true,
      child: Text(
        widget.prefix == null ? text : '${widget.prefix} $text',
        style: (widget.big ? AppTypography.countdown : AppTypography.ranking)
            .copyWith(color: widget.color ?? AppColors.textAccent, fontFeatures: const [FontFeature.tabularFigures()]),
      ),
    );
  }
}

/// Secret Name card: the Cinzel alias on mystery glass with a wax seal.
class SecretNameCard extends StatelessWidget {
  const SecretNameCard({super.key, required this.alias, required this.caption, this.large = false});
  final String alias, caption;
  final bool large;
  @override
  Widget build(BuildContext context) {
    final t = ChrismaTheme.of(context);
    return Semantics(
      label: '$caption: $alias',
      excludeSemantics: true,
      child: Container(
        padding: EdgeInsets.all(large ? AppSpacing.s24 : AppSpacing.s16),
        decoration: BoxDecoration(
          color: t.mystery,
          borderRadius: AppRadius.cardLgAll,
          border: Border.all(color: AppColors.accentGold.withValues(alpha: 0.45)),
          gradient: LinearGradient(begin: Alignment.topLeft, end: Alignment.bottomRight,
              colors: [t.mysteryElevated, t.mystery, AppColors.backgroundMystery]),
        ),
        child: Row(children: [
          Expanded(
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Eyebrow(caption),
              const Gap(6),
              Text(alias, style: (large ? AppTypography.secret.copyWith(fontSize: 28, height: 1.2) : AppTypography.secret)
                  .copyWith(color: AppColors.accentGold)),
            ]),
          ),
          Illustration('waxSeal', folder: 'branding', size: large ? 64 : 44),
        ]),
      ),
    );
  }
}

/// Status chip for tasks, rounds and games (never colour alone: always text + icon).
class StatusChip extends StatelessWidget {
  const StatusChip(this.label, {super.key, required this.color, this.icon});
  final String label;
  final Color color;
  final String? icon;

  factory StatusChip.task(TaskStatus s, {bool sent = false}) {
    final (String l, Color c, String i) = switch (s) {
      TaskStatus.sent => (sent ? 'Awaiting reply' : 'New', AppColors.statusInfo, 'mail'),
      TaskStatus.accepted => ('In progress', AppColors.accentGold, 'hourglass'),
      TaskStatus.declined => ('Declined', AppColors.textMuted, 'circleX'),
      TaskStatus.cancelled => ('Withdrawn', AppColors.textMuted, 'ban'),
      TaskStatus.submitted => (sent ? 'Needs review' : 'Submitted', AppColors.accentMint, 'upload'),
      TaskStatus.approved => ('Completed', AppColors.statusSuccess, 'circleCheck'),
      TaskStatus.rejected => ('Try again', AppColors.statusWarning, 'refresh'),
      TaskStatus.expired => ('Expired', AppColors.statusError, 'clock'),
    };
    return StatusChip(l, color: c, icon: i);
  }

  factory StatusChip.group(GroupStatus s) {
    final (String l, Color c, String i) = switch (s) {
      GroupStatus.draft => ('Draft', AppColors.textMuted, 'edit'),
      GroupStatus.scheduled => ('Starts soon', AppColors.statusInfo, 'calendar'),
      GroupStatus.active => ('Live', AppColors.statusSuccess, 'play'),
      GroupStatus.paused => ('Paused', AppColors.statusWarning, 'pause'),
      GroupStatus.ended => ('Reveal pending', AppColors.accentGold, 'hourglass'),
      GroupStatus.revealed => ('Revealed', AppColors.accentMint, 'sparkles'),
    };
    return StatusChip(l, color: c, icon: i);
  }

  @override
  Widget build(BuildContext context) => Container(
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
        decoration: BoxDecoration(color: color.withValues(alpha: 0.14), borderRadius: AppRadius.pillAll, border: Border.all(color: color.withValues(alpha: 0.5))),
        child: Row(mainAxisSize: MainAxisSize.min, children: [
          if (icon != null) ...[AppIcon(icon!, size: 13, color: color), const Gap(5)],
          Flexible(child: Text(label, maxLines: 1, overflow: TextOverflow.ellipsis, style: AppTypography.labelM.copyWith(color: color, fontSize: 12))),
        ]),
      );
}

/// Task card (paper tone): category icon, title, evidence type, status.
class TaskCard extends StatelessWidget {
  const TaskCard({super.key, required this.task, this.onTap, this.fromLabel});
  final TaskItem task;
  final VoidCallback? onTap;
  final String? fromLabel;

  @override
  Widget build(BuildContext context) {
    final t = ChrismaTheme.of(context);
    return CcCard(
      tone: CardTone.paper,
      onTap: onTap,
      semanticLabel: '${task.title}, ${task.category}, ${StatusChip.task(task.status, sent: task.sent).label}',
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Row(children: [
          Container(
            width: 36,
            height: 36,
            decoration: BoxDecoration(color: t.onPaperAccent.withValues(alpha: 0.1), borderRadius: AppRadius.smAll),
            child: Center(child: AppIcon(Fmt.categoryIcon[task.category] ?? 'target', size: 18, color: t.onPaperAccent)),
          ),
          const Gap(10),
          Expanded(child: Text(task.category.toUpperCase(), style: AppTypography.labelS.copyWith(color: t.onPaperAccent))),
          StatusChip.task(task.status, sent: task.sent),
        ]),
        const Gap(12),
        Text(task.title, style: AppTypography.h3.copyWith(color: t.onPaper), maxLines: 2, overflow: TextOverflow.ellipsis),
        const Gap(4),
        Text(task.instructions, style: AppTypography.bodyS.copyWith(color: t.onPaper.withValues(alpha: 0.8)), maxLines: 2, overflow: TextOverflow.ellipsis),
        const Gap(12),
        Row(children: [
          AppIcon(Fmt.evidenceIcon(task.evidenceType), size: 14, color: t.onPaper.withValues(alpha: 0.7)),
          const Gap(6),
          Text(Fmt.evidence(task.evidenceType), style: AppTypography.caption.copyWith(color: t.onPaper.withValues(alpha: 0.8))),
          if (task.revealsIdentity) ...[
            const Gap(10),
            AppIcon('unlock', size: 14, color: t.onPaperAccent),
            const Gap(4),
            Text('Reveals identity', style: AppTypography.caption.copyWith(color: t.onPaperAccent)),
          ],
          const Spacer(),
          Text(fromLabel ?? Fmt.ago(task.createdAt), style: AppTypography.caption.copyWith(color: t.onPaper.withValues(alpha: 0.7))),
        ]),
      ]),
    );
  }
}

/// Task status timeline (Sent → Accepted → Submitted → Completed).
class TaskTimeline extends StatelessWidget {
  const TaskTimeline({super.key, required this.status});
  final TaskStatus status;
  @override
  Widget build(BuildContext context) {
    const steps = ['Sent', 'Accepted', 'Submitted', 'Completed'];
    final reached = switch (status) {
      TaskStatus.sent || TaskStatus.declined || TaskStatus.cancelled => 0,
      TaskStatus.accepted || TaskStatus.rejected => 1,
      TaskStatus.submitted => 2,
      TaskStatus.approved => 3,
      TaskStatus.expired => -1,
    };
    final stopped = status == TaskStatus.declined || status == TaskStatus.cancelled || status == TaskStatus.expired;
    return Semantics(
      label: 'Progress: ${stopped ? StatusChip.task(status).label : steps[reached.clamp(0, 3)]}',
      excludeSemantics: true,
      child: Row(children: [
        for (var i = 0; i < steps.length; i++) ...[
          Column(children: [
            Container(
              width: 26,
              height: 26,
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                color: i <= reached ? AppColors.actionPrimary : AppColors.surfaceElevated,
                border: Border.all(color: i <= reached ? AppColors.actionPrimary : AppColors.borderDefault),
              ),
              child: Center(child: i <= reached ? const AppIcon('check', size: 14, color: AppColors.textOnAction) : null),
            ),
            const Gap(6),
            Text(steps[i], style: AppTypography.caption.copyWith(color: i <= reached ? AppColors.textPrimary : AppColors.textMuted)),
          ]),
          if (i < steps.length - 1)
            Expanded(
              child: Container(
                height: 2,
                margin: const EdgeInsets.only(bottom: 20, left: 4, right: 4),
                color: i < reached ? AppColors.actionPrimary : AppColors.borderDefault,
              ),
            ),
        ],
      ]),
    );
  }
}

/// Stat tile (points, rank, tasks).
class StatTile extends StatelessWidget {
  const StatTile({super.key, required this.label, required this.value, this.icon, this.accent = AppColors.textAccent});
  final String label, value;
  final String? icon;
  final Color accent;
  @override
  Widget build(BuildContext context) => CcCard(
        padding: const EdgeInsets.all(AppSpacing.s12),
        semanticLabel: '$label $value',
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          if (icon != null) AppIcon(icon!, size: 18, color: accent),
          const Gap(8),
          FittedBox(fit: BoxFit.scaleDown, child: Text(value, style: AppTypography.score.copyWith(color: AppColors.textPrimary))),
          Text(label, style: AppTypography.caption.copyWith(color: AppColors.textSecondary), maxLines: 1, overflow: TextOverflow.ellipsis),
        ]),
      );
}

/// Leaderboard row with competition rank (ties share a rank: 1, 2, 3, 3, 5).
class LeaderboardTile extends StatelessWidget {
  const LeaderboardTile({super.key, required this.row, this.tied = false});
  final LeaderboardRow row;
  final bool tied;
  @override
  Widget build(BuildContext context) => Semantics(
        label: '${tied ? 'Tied ' : ''}${Fmt.rank(row.rank)}, ${row.person.displayName}${row.isMe ? ', you' : ''}, ${row.points} points',
        excludeSemantics: true,
        child: Container(
          constraints: const BoxConstraints(minHeight: 64),
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
          decoration: BoxDecoration(
            color: row.isMe ? AppColors.surfaceElevated : AppColors.surfaceDefault,
            borderRadius: AppRadius.mdAll,
            border: Border.all(color: row.isMe ? AppColors.borderStrong : AppColors.borderDefault),
          ),
          child: Row(children: [
            SizedBox(
              width: 44,
              child: Text('${tied ? '=' : ''}${row.rank}', style: AppTypography.ranking.copyWith(
                  color: row.rank <= 3 ? AppColors.accentAchievement : AppColors.textSecondary)),
            ),
            CcAvatar(row.person, size: 38, ring: row.isMe ? AppColors.accentGold : null),
            const Gap(12),
            Expanded(
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Text(row.isMe ? '${row.person.displayName} (you)' : row.person.displayName, style: AppTypography.titleS, maxLines: 1, overflow: TextOverflow.ellipsis),
                Text('${row.tasksDone} tasks completed', style: AppTypography.caption.copyWith(color: AppColors.textSecondary)),
              ]),
            ),
            Text('${row.points}', style: AppTypography.ranking.copyWith(color: AppColors.textAccent)),
            const Gap(4),
            Text('pts', style: AppTypography.caption.copyWith(color: AppColors.textMuted)),
          ]),
        ),
      );
}

/// Podium for the top three (ties keep their shared rank).
class Podium extends StatelessWidget {
  const Podium({super.key, required this.rows});
  final List<LeaderboardRow> rows;
  @override
  Widget build(BuildContext context) {
    final top = rows.take(3).toList();
    if (top.isEmpty) return const SizedBox.shrink();
    final order = top.length == 3 ? [top[1], top[0], top[2]] : top;
    return Row(crossAxisAlignment: CrossAxisAlignment.end, children: [
      for (final r in order)
        Expanded(
          child: Semantics(
            label: '${Fmt.rank(r.rank)} ${r.person.displayName}, ${r.points} points',
            excludeSemantics: true,
            child: Column(children: [
              if (r.rank == 1) const AppIcon('crown', size: 24, color: AppColors.accentAchievement),
              const Gap(4),
              CcAvatar(r.person, size: r.rank == 1 ? 68 : 54, ring: r.rank == 1 ? AppColors.accentAchievement : AppColors.borderStrong),
              const Gap(6),
              Text(r.person.firstName, style: AppTypography.titleS, maxLines: 1, overflow: TextOverflow.ellipsis),
              Text('${r.points} pts', style: AppTypography.ranking.copyWith(color: AppColors.textAccent, fontSize: 14)),
              const Gap(6),
              Container(
                height: r.rank == 1 ? 76 : r.rank == 2 ? 56 : 42,
                margin: const EdgeInsets.symmetric(horizontal: 6),
                decoration: BoxDecoration(
                  borderRadius: const BorderRadius.vertical(top: Radius.circular(AppRadius.md)),
                  gradient: LinearGradient(begin: Alignment.topCenter, end: Alignment.bottomCenter,
                      colors: [AppColors.accentGold.withValues(alpha: r.rank == 1 ? 0.55 : 0.3), AppColors.surfaceDefault]),
                ),
                child: Center(child: Text(Fmt.rank(r.rank), style: AppTypography.ranking)),
              ),
            ]),
          ),
        ),
    ]);
  }
}

/// Achievement tile (locked/unlocked).
class AchievementTile extends StatelessWidget {
  const AchievementTile({super.key, required this.achievement});
  final Achievement achievement;
  @override
  Widget build(BuildContext context) {
    final a = achievement;
    return CcCard(
      tone: a.unlocked ? CardTone.elevated : CardTone.outline,
      glow: a.unlocked,
      semanticLabel: '${a.name}, ${a.unlocked ? 'unlocked' : 'locked'}. ${a.description}',
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Row(children: [
          Container(
            width: 44,
            height: 44,
            decoration: BoxDecoration(shape: BoxShape.circle,
                color: a.unlocked ? AppColors.accentAchievement.withValues(alpha: 0.18) : AppColors.surfaceDefault),
            child: Center(child: AppIcon(a.unlocked ? a.icon : 'lock', size: 22, color: a.unlocked ? AppColors.accentAchievement : AppColors.textMuted)),
          ),
          const Spacer(),
          if (a.unlocked) const AppIcon('circleCheck', size: 18, color: AppColors.statusSuccess),
        ]),
        const Gap(12),
        Text(a.name, style: AppTypography.titleS.copyWith(color: a.unlocked ? AppColors.textPrimary : AppColors.textSecondary)),
        const Gap(2),
        Text(a.description, style: AppTypography.bodyS.copyWith(color: AppColors.textMuted), maxLines: 3),
        const Gap(8),
        Text(a.unlocked ? 'Unlocked ${Fmt.day(a.awardedAt!)}' : 'Decided at the Grand Reveal',
            style: AppTypography.caption.copyWith(color: a.unlocked ? AppColors.textAccent : AppColors.textMuted)),
      ]),
    );
  }
}

/// Ink stamp used on guess results (CORRECT / NOT QUITE / SEALED).
class Stamp extends StatelessWidget {
  const Stamp(this.text, {super.key, required this.color});
  final String text;
  final Color color;
  @override
  Widget build(BuildContext context) => Transform.rotate(
        angle: -0.12,
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
          decoration: BoxDecoration(border: Border.all(color: color, width: 3), borderRadius: AppRadius.smAll),
          child: Text(text.toUpperCase(), style: AppTypography.secret.copyWith(color: color, letterSpacing: 3)),
        ),
      );
}
