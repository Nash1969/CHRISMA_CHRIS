import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:image_picker/image_picker.dart';

import '../../core/data/models.dart';
import '../../core/providers.dart';
import '../../core/theme/app_colors.dart';
import '../../core/theme/app_radius.dart';
import '../../core/theme/app_spacing.dart';
import '../../core/theme/app_theme_extensions.dart';
import '../../core/theme/app_typography.dart';
import '../../core/utils/format.dart';
import '../../core/widgets/basics.dart';
import '../../core/widgets/buttons.dart';
import '../../core/widgets/feedback.dart';
import '../../core/widgets/forms.dart';
import '../../core/widgets/game.dart';
import '../../core/widgets/scaffold.dart';

RoundKey _cur(String gid) => (groupId: gid, roundId: null);

/// 15 Received Tasks / 16 Assigned Tasks (+ States · No received task, No assigned task).
class TasksScreen extends ConsumerStatefulWidget {
  const TasksScreen({super.key, required this.groupId, this.initialTab = 0});
  final String groupId;
  final int initialTab;
  @override
  ConsumerState<TasksScreen> createState() => _TasksScreenState();
}

class _TasksScreenState extends ConsumerState<TasksScreen> {
  late int _tab = widget.initialTab;

  @override
  void didUpdateWidget(TasksScreen old) {
    super.didUpdateWidget(old);
    // A link such as /tasks?tab=assigned must switch the tab even when Tasks is already open.
    if (old.initialTab != widget.initialTab) _tab = widget.initialTab;
  }

  @override
  Widget build(BuildContext context) {
    final gid = widget.groupId;
    final view = ref.watch(roundViewProvider(_cur(gid)));
    return CcScaffold(
      title: 'Tasks',
      subtitle: view.valueOrNull?.round == null ? null : 'Round ${view.value!.round!.roundNo}',
      showBack: false,
      actions: [CcIconButton('sparkles', tooltip: 'Challenge ideas', onPressed: () => context.push('/g/$gid/tasks/ideas'))],
      floating: _tab == 1 && view.valueOrNull?.group.status == GroupStatus.active && view.valueOrNull?.asChris != null
          ? FloatingActionButton.extended(
              onPressed: () => context.push('/g/$gid/tasks/new'),
              backgroundColor: AppColors.actionPrimary,
              foregroundColor: AppColors.textOnAction,
              icon: const AppIcon('plus', color: AppColors.textOnAction),
              label: Text('New task', style: AppTypography.labelL.copyWith(color: AppColors.textOnAction)),
            )
          : null,
      body: AsyncView(view, onRetry: () => ref.invalidate(roundViewProvider(_cur(gid))), builder: (v) {
        final received = v.receivedTasks;
        final sent = v.sentTasks;
        final list = _tab == 0 ? received : sent;
        return Column(children: [
          const Gap(8),
          Segmented<int>(
            values: const [0, 1],
            labels: const ['Received', 'Assigned'],
            counts: [received.where((t) => t.status == TaskStatus.sent).length, sent.where((t) => t.status == TaskStatus.submitted).length],
            selected: _tab,
            onChanged: (t) => setState(() => _tab = t),
          ),
          const Gap(12),
          Expanded(
            child: list.isEmpty
                ? (_tab == 0
                    ? CcEmptyState(illustration: 'envelopeSealed', title: 'No tasks received yet',
                        body: v.asChild == null ? 'You don’t have a Chris this round.' : '${v.asChild!.chrisAlias} hasn’t sent a task yet. Check back soon!')
                    : CcEmptyState(illustration: 'letter', title: 'No tasks assigned yet',
                        body: v.asChris == null ? 'You don’t have a Chris Child this round.' : 'Send ${v.asChris!.child.firstName} a fun, kind challenge.',
                        action: v.asChris == null || v.group.status != GroupStatus.active ? null : 'Create a task',
                        onAction: () => context.push('/g/$gid/tasks/new')))
                : PageList(
                    onRefresh: () async => ref.invalidate(roundViewProvider(_cur(gid))),
                    padding: const EdgeInsets.only(bottom: 96),
                    children: [
                      for (final t in list) ...[
                        TaskCard(task: t, onTap: () => context.push('/g/$gid/tasks/${t.id}'),
                            fromLabel: t.sent ? 'To ${v.asChris?.child.firstName ?? ''}' : 'From ${v.asChild?.chrisAlias ?? 'your Chris'}'),
                        const Gap(10),
                      ],
                    ],
                  ),
          ),
        ]);
      }),
    );
  }
}

/// 17 Create Task (optionally pre-filled from a challenge idea).
class CreateTaskScreen extends ConsumerStatefulWidget {
  const CreateTaskScreen({super.key, required this.groupId, this.recommendationId});
  final String groupId;
  final String? recommendationId;
  @override
  ConsumerState<CreateTaskScreen> createState() => _CreateTaskScreenState();
}

class _CreateTaskScreenState extends ConsumerState<CreateTaskScreen> {
  final _form = GlobalKey<FormState>();
  final _title = TextEditingController();
  final _text = TextEditingController();
  String _category = 'Fun';
  EvidenceType _evidence = EvidenceType.photo;
  bool _reveal = false, _busy = false, _prefilled = false;

  @override
  void dispose() {
    _title.dispose();
    _text.dispose();
    super.dispose();
  }

  void _prefill(List<Recommendation> recs) {
    if (_prefilled || widget.recommendationId == null) return;
    _prefilled = true;
    final r = recs.where((x) => x.id == widget.recommendationId).firstOrNull;
    if (r == null) return;
    _title.text = r.title;
    _text.text = r.instructions;
    _category = r.category;
    _evidence = r.evidence;
  }

  Future<void> _send() async {
    if (!_form.currentState!.validate()) return;
    setState(() => _busy = true);
    final ok = await runAction(context, () async {
      await ref.read(repositoryProvider).createTask(groupId: widget.groupId, title: _title.text.trim(), instructions: _text.text.trim(),
          category: _category, evidence: _evidence, recommendationId: widget.recommendationId, revealsIdentity: _reveal);
    }, success: 'Task sent to your Chris Child');
    if (mounted) setState(() => _busy = false);
    if (ok && mounted) {
      ref.invalidate(roundViewProvider(_cur(widget.groupId)));
      context.pop();
    }
  }

  @override
  Widget build(BuildContext context) {
    final recs = ref.watch(recommendationsProvider).valueOrNull;
    if (recs != null) _prefill(recs);
    final view = ref.watch(roundViewProvider(_cur(widget.groupId))).valueOrNull;
    final child = view?.asChris?.child;
    final allowReveal = view?.settings.revealPolicy == 'task_optional';
    return CcScaffold(
      title: 'Create task',
      subtitle: child == null ? null : 'For ${child.displayName}',
      bottom: BottomDock(children: [CcButton('Send task', icon: 'send', loading: _busy, onPressed: _send)]),
      body: Form(
        key: _form,
        child: ListView(children: [
          const Gap(8),
          CcCard(
            onTap: () => context.push('/g/${widget.groupId}/tasks/ideas'),
            semanticLabel: 'Browse 215 challenge ideas',
            child: const Row(children: [
              AppIcon('sparkles', color: AppColors.accentGold),
              Gap(12),
              Expanded(child: Text('Need inspiration? Browse 215 safe, free challenge ideas')),
              AppIcon('next', color: AppColors.textMuted),
            ]),
          ),
          const Gap(AppSpacing.s20),
          CcTextField(label: 'Title', controller: _title, maxLength: 80, hint: 'e.g. Canteen chai portrait', capitalization: TextCapitalization.sentences,
              validator: (v) => (v ?? '').trim().length < 3 ? 'Give the task a short title' : null),
          const Gap(8),
          CcTextField(label: 'Instructions', controller: _text, maxLines: 5, maxLength: 600, capitalization: TextCapitalization.sentences,
              hint: 'Explain what to do. Keep it kind, safe and free.', validator: (v) => (v ?? '').trim().length < 3 ? 'Add instructions' : null),
          const Gap(12),
          Text('Category', style: AppTypography.labelM.copyWith(color: AppColors.textSecondary)),
          const Gap(8),
          Wrap(spacing: 8, runSpacing: 8, children: [
            for (final c in taskCategories)
              CcChip(c, icon: Fmt.categoryIcon[c], selected: _category == c, onTap: () => setState(() => _category = c)),
          ]),
          const Gap(AppSpacing.s20),
          Text('Proof needed', style: AppTypography.labelM.copyWith(color: AppColors.textSecondary)),
          const Gap(8),
          Wrap(spacing: 8, runSpacing: 8, children: [
            for (final e in EvidenceType.values)
              CcChip(Fmt.evidence(e), icon: Fmt.evidenceIcon(e), selected: _evidence == e, onTap: () => setState(() => _evidence = e)),
          ]),
          if (allowReveal) ...[
            const Gap(AppSpacing.s16),
            CcCard(
              padding: EdgeInsets.zero,
              child: SettingRow(
                title: 'Reveal my identity when completed',
                subtitle: 'When you approve this task, your Chris Child learns who you are.',
                icon: 'unlock',
                value: _reveal,
                onChanged: (v) => setState(() => _reveal = v),
              ),
            ),
          ],
          const Gap(12),
          const CcBanner(BannerKind.info, 'Your child can decline any task, and can report anything unsafe.'),
          const Gap(24),
        ]),
      ),
    );
  }
}

/// 18 Task Details (+ States · accepted, in progress, submitted, completed, declined, expired, cancelled, report submitted).
class TaskDetailsScreen extends ConsumerWidget {
  const TaskDetailsScreen({super.key, required this.groupId, required this.taskId});
  final String groupId, taskId;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final view = ref.watch(roundViewProvider(_cur(groupId)));
    return CcScaffold(
      title: 'Task',
      actions: [
        CcIconButton('flag', tooltip: 'Report this task', onPressed: () => reportSheet(context, ref, targetType: 'task', targetId: taskId)),
      ],
      body: AsyncView(view, builder: (v) {
        final t = v.taskById(taskId);
        if (t == null) {
          return _HistoricTask(groupId: groupId, taskId: taskId);
        }
        return _TaskBody(v: v, t: t, groupId: groupId);
      }),
    );
  }
}

/// A task from an earlier round: look it up in that round's view.
class _HistoricTask extends ConsumerWidget {
  const _HistoricTask({required this.groupId, required this.taskId});
  final String groupId, taskId;
  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final rounds = ref.watch(roundsProvider(groupId)).valueOrNull ?? const [];
    for (final r in rounds.reversed) {
      final v = ref.watch(roundViewProvider((groupId: groupId, roundId: r.id))).valueOrNull;
      final t = v?.taskById(taskId);
      if (v != null && t != null) return _TaskBody(v: v, t: t, groupId: groupId);
    }
    return const CcEmptyState(illustration: 'envelopeOpen', title: 'Task not found', body: 'It may have been withdrawn or hidden by the organizer.');
  }
}

class _TaskBody extends ConsumerWidget {
  const _TaskBody({required this.v, required this.t, required this.groupId});
  final RoundView v;
  final TaskItem t;
  final String groupId;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final theme = ChrismaTheme.of(context);
    final repo = ref.read(repositoryProvider);
    final active = v.group.status == GroupStatus.active && v.round?.status == RoundStatus.active && v.round?.id == t.roundId;
    void refresh() => ref.invalidate(roundViewProvider(_cur(groupId)));

    final (String illus, String headline, String body) = switch (t.status) {
      TaskStatus.sent => t.sent
          ? ('letter', 'Waiting for a reply', 'Your Chris Child hasn’t accepted this yet. You can still withdraw it.')
          : ('envelopeSealed', 'A new task for you', 'Accept it to start, or decline if it’s not right for you. Declining has no penalty.'),
      TaskStatus.accepted => ('clock', 'In progress', t.sent ? 'Accepted! Waiting for their proof.' : 'Complete it and submit your proof before the round ends.'),
      TaskStatus.rejected => ('envelopeOpen', 'Try again', t.feedback ?? 'Your Chris asked for another attempt.'),
      TaskStatus.submitted => ('passport', t.sent ? 'Ready for review' : 'Submitted', t.sent ? 'Check the proof and approve it to award points.' : 'Your Chris will review it soon.'),
      TaskStatus.approved => ('trophy', 'Completed', '+${v.settings.pointsTask} points ${t.sent ? 'awarded to your child' : 'for you'}${t.feedback == null ? '' : ' · “${t.feedback}”'}'),
      TaskStatus.declined => ('snowflake', 'Declined', t.declineReason ?? 'This task was declined. No points either way.'),
      TaskStatus.expired => ('clock', 'Expired', 'The round ended before this task was finished.'),
      TaskStatus.cancelled => ('classified', 'Withdrawn', 'The Chris withdrew this task before it was accepted.'),
    };

    return Column(children: [
      Expanded(
        child: PageList(children: [
          const Gap(8),
          CcCard(
            tone: CardTone.paper,
            padding: const EdgeInsets.all(AppSpacing.s20),
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Row(children: [
                AppIcon(Fmt.categoryIcon[t.category] ?? 'target', size: 18, color: theme.onPaperAccent),
                const Gap(8),
                Expanded(child: Text(t.category.toUpperCase(), style: AppTypography.labelS.copyWith(color: theme.onPaperAccent))),
                StatusChip.task(t.status, sent: t.sent),
              ]),
              const Gap(14),
              Text(t.title, style: AppTypography.h1.copyWith(color: theme.onPaper)),
              const Gap(10),
              Text(t.instructions, style: AppTypography.bodyL.copyWith(color: theme.onPaper)),
              const Gap(16),
              Divider(color: theme.paperBorder),
              const Gap(10),
              Wrap(spacing: 16, runSpacing: 8, children: [
                _Meta(Fmt.evidenceIcon(t.evidenceType), 'Proof: ${Fmt.evidence(t.evidenceType)}', theme.onPaper),
                _Meta('profile', t.sent ? 'To ${v.asChris?.child.firstName ?? 'your child'}' : 'From ${v.asChild?.chrisAlias ?? 'your Chris'}', theme.onPaper),
                _Meta('clock', 'Sent ${Fmt.ago(t.createdAt)}', theme.onPaper),
                if (t.revealsIdentity) _Meta('unlock', 'Reveals the Chris when approved', theme.onPaperAccent),
              ]),
            ]),
          ),
          const Gap(16),
          TaskTimeline(status: t.status),
          const Gap(16),
          CcCard(
            child: Row(children: [
              Illustration(illus, size: 56),
              const Gap(14),
              Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Text(headline, style: AppTypography.titleM),
                const Gap(2),
                Text(body, style: AppTypography.bodyS.copyWith(color: AppColors.textSecondary)),
              ])),
            ]),
          ),
          if (t.submission != null) ...[
            const SectionHeader('Submitted proof'),
            _SubmissionView(s: t.submission!),
          ],
        ]),
      ),
      if (active || (t.sent && t.status == TaskStatus.submitted && v.settings.reviewAfterDeadline && v.group.status != GroupStatus.revealed))
        BottomDock(children: [
          if (!t.sent && t.status == TaskStatus.sent) ...[
            CcButton('Accept task', icon: 'check', onPressed: () async {
              if (await runAction(context, () => repo.respondTask(t.id, accept: true), success: 'Task accepted. You’ve got this!')) refresh();
            }),
            CcButton('Decline', variant: BtnVariant.ghost, onPressed: () async {
              final reason = await _askReason(context);
              if (reason == null || !context.mounted) return;
              if (await runAction(context, () => repo.respondTask(t.id, accept: false, reason: reason), success: 'Task declined')) refresh();
            }),
          ],
          if (!t.sent && (t.status == TaskStatus.accepted || t.status == TaskStatus.rejected))
            CcButton('Submit proof', icon: 'upload', onPressed: () => context.push('/g/$groupId/tasks/${t.id}/submit')),
          if (t.sent && t.status == TaskStatus.sent)
            CcButton('Withdraw task', variant: BtnVariant.destructive, onPressed: () async {
              final ok = await confirmAction(context, title: 'Withdraw this task?', confirm: 'Withdraw',
                  body: 'Your child will see that it was withdrawn. You can only withdraw before it’s accepted.');
              if (ok && context.mounted && await runAction(context, () => repo.cancelTask(t.id), success: 'Task withdrawn')) refresh();
            }),
          if (t.sent && t.status == TaskStatus.submitted)
            CcButton('Review proof', icon: 'eye', onPressed: () => context.push('/g/$groupId/tasks/${t.id}/review')),
        ]),
    ]);
  }

  Future<String?> _askReason(BuildContext context) async {
    final c = TextEditingController();
    final r = await showModalBottomSheet<String>(
      context: context,
      isScrollControlled: true,
      builder: (ctx) => Padding(
        padding: EdgeInsets.fromLTRB(20, 0, 20, MediaQuery.viewInsetsOf(ctx).bottom + 20),
        child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.start, children: [
          const Text('Decline this task?', style: AppTypography.h3),
          const Gap(6),
          Text('No points are lost. Your Chris sees your reason (optional).', style: AppTypography.bodyS.copyWith(color: AppColors.textSecondary)),
          const Gap(12),
          CcTextField(label: 'Reason (optional)', controller: c, maxLength: 280, maxLines: 3),
          const Gap(12),
          CcButton('Decline task', variant: BtnVariant.destructive, onPressed: () => Navigator.pop(ctx, c.text.trim())),
        ]),
      ),
    );
    c.dispose();
    return r;
  }
}

class _Meta extends StatelessWidget {
  const _Meta(this.icon, this.text, this.color);
  final String icon, text;
  final Color color;
  @override
  Widget build(BuildContext context) => Row(mainAxisSize: MainAxisSize.min, children: [
        AppIcon(icon, size: 14, color: color.withValues(alpha: 0.75)),
        const Gap(6),
        Text(text, style: AppTypography.bodyS.copyWith(color: color.withValues(alpha: 0.85))),
      ]);
}

class _SubmissionView extends ConsumerWidget {
  const _SubmissionView({required this.s});
  final Submission s;
  @override
  Widget build(BuildContext context, WidgetRef ref) => CcCard(
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Text('Attempt ${s.attemptNo} · ${Fmt.ago(s.createdAt)}', style: AppTypography.caption.copyWith(color: AppColors.textMuted)),
          if (s.note != null) ...[const Gap(6), Text(s.note!, style: AppTypography.bodyM)],
          for (final e in s.evidence) ...[
            const Gap(10),
            _EvidenceTile(e: e),
          ],
        ]),
      );
}

class _EvidenceTile extends ConsumerWidget {
  const _EvidenceTile({required this.e});
  final Evidence e;
  @override
  Widget build(BuildContext context, WidgetRef ref) {
    if (e.path == null) return const SizedBox.shrink();
    return FutureBuilder<String>(
      future: ref.read(repositoryProvider).evidenceUrl(e.path!),
      builder: (context, snap) {
        if (!snap.hasData || snap.data!.isEmpty) {
          return Row(children: [AppIcon(Fmt.evidenceIcon(e.kind), size: 18, color: AppColors.textAccent), const Gap(8), Text(Fmt.evidence(e.kind))]);
        }
        if (e.kind == EvidenceType.photo) {
          return ClipRRect(
            borderRadius: AppRadius.mdAll,
            child: Image.network(snap.data!, fit: BoxFit.cover, height: 220, width: double.infinity,
                semanticLabel: 'Photo proof', errorBuilder: (_, __, ___) => const Text('Photo could not be loaded')),
          );
        }
        return Row(children: [
          AppIcon(Fmt.evidenceIcon(e.kind), size: 18, color: AppColors.textAccent),
          const Gap(8),
          Expanded(child: Text('${Fmt.evidence(e.kind)} attached${e.bytes == null ? '' : ' · ${(e.bytes! / 1024).round()} KB'}')),
          TextButton(
            onPressed: () => showSnack(context, 'Opening media playback is available in the next update. Link valid for 5 minutes.'),
            child: const Text('Open'),
          ),
        ]);
      },
    );
  }
}

/// 19 Task Completion Submission.
class SubmitTaskScreen extends ConsumerStatefulWidget {
  const SubmitTaskScreen({super.key, required this.groupId, required this.taskId});
  final String groupId, taskId;
  @override
  ConsumerState<SubmitTaskScreen> createState() => _SubmitTaskScreenState();
}

class _SubmitTaskScreenState extends ConsumerState<SubmitTaskScreen> {
  final _note = TextEditingController();
  final _files = <EvidenceUpload>[];
  bool _busy = false;

  @override
  void dispose() {
    _note.dispose();
    super.dispose();
  }

  Future<void> _pick(EvidenceType kind, {bool camera = false}) async {
    try {
      if (kind == EvidenceType.voice) {
        final r = await FilePicker.platform.pickFiles(type: FileType.audio, withData: true);
        final f = r?.files.single;
        if (f?.bytes == null) return;
        setState(() => _files.add(EvidenceUpload(kind: kind, fileName: f!.name, mime: _mimeFor(f.name, 'audio/mp4'), bytes: f.bytes!)));
        return;
      }
      final picker = ImagePicker();
      final x = kind == EvidenceType.video
          ? await picker.pickVideo(source: camera ? ImageSource.camera : ImageSource.gallery, maxDuration: const Duration(seconds: 60))
          : await picker.pickImage(source: camera ? ImageSource.camera : ImageSource.gallery, maxWidth: 1920, imageQuality: 82);
      if (x == null) return;
      final bytes = await x.readAsBytes();
      if (!mounted) return;
      setState(() => _files.add(EvidenceUpload(kind: kind, fileName: x.name, mime: _mimeFor(x.name, kind == EvidenceType.video ? 'video/mp4' : 'image/jpeg'), bytes: bytes)));
    } catch (_) {
      if (mounted) showSnack(context, 'Couldn’t open that file. Check the app’s permission in your device settings.', error: true);
    }
  }

  String _mimeFor(String name, String fallback) {
    final ext = name.split('.').last.toLowerCase();
    return const {
          'jpg': 'image/jpeg', 'jpeg': 'image/jpeg', 'png': 'image/png', 'webp': 'image/webp', 'heic': 'image/heic',
          'mp4': 'video/mp4', 'mov': 'video/quicktime', 'm4a': 'audio/mp4', 'aac': 'audio/aac', 'mp3': 'audio/mpeg', 'ogg': 'audio/ogg',
        }[ext] ??
        fallback;
  }

  Future<void> _submit(TaskItem t) async {
    setState(() => _busy = true);
    final ok = await runAction(context, () => ref.read(repositoryProvider).submitTask(
        groupId: widget.groupId, taskId: t.id, note: _note.text.trim().isEmpty ? null : _note.text.trim(), files: _files),
        success: 'Submitted! Your Chris will review it.');
    if (mounted) setState(() => _busy = false);
    if (ok && mounted) {
      ref.invalidate(roundViewProvider(_cur(widget.groupId)));
      context.pop();
    }
  }

  @override
  Widget build(BuildContext context) {
    final v = ref.watch(roundViewProvider(_cur(widget.groupId))).valueOrNull;
    final t = v?.taskById(widget.taskId);
    if (t == null) return const CcScaffold(title: 'Submit proof', body: SkeletonList(count: 3));
    final needsFile = t.evidenceType != EvidenceType.text;
    final ready = needsFile ? _files.any((f) => f.kind == t.evidenceType) : _note.text.trim().length >= 3;
    return CcScaffold(
      title: 'Submit proof',
      subtitle: t.title,
      bottom: BottomDock(children: [
        CcButton('Submit', icon: 'upload', loading: _busy, onPressed: ready ? () => _submit(t) : null),
      ]),
      body: ListView(children: [
        const Gap(8),
        CcCard(tone: CardTone.paper, child: Text(t.instructions, style: AppTypography.bodyM.copyWith(color: ChrismaTheme.of(context).onPaper))),
        const Gap(AppSpacing.s20),
        if (needsFile) ...[
          Text('Add your ${Fmt.evidence(t.evidenceType).toLowerCase()}', style: AppTypography.titleM),
          const Gap(10),
          Row(children: [
            if (t.evidenceType != EvidenceType.voice) ...[
              Expanded(child: CcButton('Camera', icon: 'camera', variant: BtnVariant.secondary, onPressed: () => _pick(t.evidenceType, camera: true))),
              const Gap(10),
            ],
            Expanded(child: CcButton(t.evidenceType == EvidenceType.voice ? 'Choose audio' : 'Gallery', icon: 'image',
                variant: BtnVariant.secondary, onPressed: () => _pick(t.evidenceType))),
          ]),
          const Gap(10),
          for (final f in _files)
            CcCard(
              padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 6),
              child: Row(children: [
                AppIcon(Fmt.evidenceIcon(f.kind), size: 18, color: AppColors.textAccent),
                const Gap(10),
                Expanded(child: Text('${f.fileName} · ${(f.bytes.length / 1024).round()} KB', maxLines: 1, overflow: TextOverflow.ellipsis)),
                CcIconButton('trash', tooltip: 'Remove ${f.fileName}', onPressed: () => setState(() => _files.remove(f))),
              ]),
            ),
          const Gap(AppSpacing.s16),
        ],
        CcTextField(label: needsFile ? 'Note (optional)' : 'Your answer', controller: _note, maxLines: 5, maxLength: 1000,
            capitalization: TextCapitalization.sentences, onChanged: (_) => setState(() {})),
        const Gap(8),
        const CcBanner(BannerKind.info, 'Proof is private: only you and your Chris can see it.'),
        const Gap(24),
      ]),
    );
  }
}

/// 20 Task Review (Chris approves or asks for another try).
class ReviewTaskScreen extends ConsumerStatefulWidget {
  const ReviewTaskScreen({super.key, required this.groupId, required this.taskId});
  final String groupId, taskId;
  @override
  ConsumerState<ReviewTaskScreen> createState() => _ReviewTaskScreenState();
}

class _ReviewTaskScreenState extends ConsumerState<ReviewTaskScreen> {
  final _feedback = TextEditingController();
  bool _busy = false;
  bool _celebrate = false;

  @override
  void dispose() {
    _feedback.dispose();
    super.dispose();
  }

  Future<void> _review(bool approve) async {
    setState(() => _busy = true);
    final ok = await runAction(context, () => ref.read(repositoryProvider).reviewTask(widget.taskId, approve: approve,
        feedback: _feedback.text.trim().isEmpty ? null : _feedback.text.trim()));
    if (mounted) setState(() => _busy = false);
    if (!ok || !mounted) return;
    ref.invalidate(roundViewProvider(_cur(widget.groupId)));
    if (approve) {
      setState(() => _celebrate = true);
    } else {
      showSnack(context, 'Sent back with your feedback');
      context.pop();
    }
  }

  @override
  Widget build(BuildContext context) {
    final v = ref.watch(roundViewProvider(_cur(widget.groupId))).valueOrNull;
    final t = v?.taskById(widget.taskId);
    if (_celebrate) {
      return CcScaffold(
        backdrop: BackdropTone.aurora,
        showBack: false,
        body: Column(children: [
          const Spacer(),
          const AppLottie('task-completion', size: 240),
          const Text('Task approved!', style: AppTypography.displayS),
          const Gap(8),
          Text('+${v?.settings.pointsTask ?? 10} points for ${v?.asChris?.child.firstName ?? 'your child'}',
              style: AppTypography.bodyL.copyWith(color: AppColors.textSecondary)),
          const Spacer(),
          CcButton('Done', onPressed: () => context.pop()),
          const Gap(16),
        ]),
      );
    }
    if (t == null) return const CcScaffold(title: 'Review', body: SkeletonList(count: 3));
    return CcScaffold(
      title: 'Review proof',
      subtitle: t.title,
      bottom: BottomDock(children: [
        CcButton('Approve · +${v!.settings.pointsTask} pts', icon: 'check', loading: _busy, onPressed: () => _review(true)),
        CcButton('Ask to try again', variant: BtnVariant.ghost, onPressed: _busy ? null : () => _review(false)),
      ]),
      body: ListView(children: [
        const Gap(8),
        TaskCard(task: t),
        const SectionHeader('Their proof'),
        if (t.submission != null) _SubmissionView(s: t.submission!) else const Text('No proof yet.'),
        const Gap(AppSpacing.s16),
        CcTextField(label: 'Feedback (optional)', controller: _feedback, maxLength: 280, maxLines: 3,
            hint: 'Say something nice, or what to change', capitalization: TextCapitalization.sentences),
        const Gap(24),
      ]),
    );
  }
}

/// 21 Task Recommendation Library (+ State · No recommendations found).
class IdeasScreen extends ConsumerStatefulWidget {
  const IdeasScreen({super.key, required this.groupId});
  final String groupId;
  @override
  ConsumerState<IdeasScreen> createState() => _IdeasScreenState();
}

class _IdeasScreenState extends ConsumerState<IdeasScreen> {
  String _q = '';
  String? _cat;
  @override
  Widget build(BuildContext context) {
    final recs = ref.watch(recommendationsProvider);
    return CcScaffold(
      title: 'Challenge ideas',
      subtitle: 'Safe, free and declinable',
      body: AsyncView(recs, builder: (all) {
        final q = _q.toLowerCase();
        final list = all.where((r) => (_cat == null || r.category == _cat) &&
            (q.isEmpty || r.title.toLowerCase().contains(q) || r.instructions.toLowerCase().contains(q))).toList();
        return Column(children: [
          const Gap(8),
          TextField(
            onChanged: (v) => setState(() => _q = v),
            decoration: const InputDecoration(hintText: 'Search ideas', prefixIcon: Padding(padding: EdgeInsets.all(14), child: AppIcon('search', size: 18, color: AppColors.textMuted))),
          ),
          const Gap(10),
          SizedBox(
            height: 44,
            child: ListView(scrollDirection: Axis.horizontal, children: [
              CcChip('All', selected: _cat == null, onTap: () => setState(() => _cat = null)),
              for (final c in taskCategories) ...[const Gap(8), CcChip(c, icon: Fmt.categoryIcon[c], selected: _cat == c, onTap: () => setState(() => _cat = c))],
            ]),
          ),
          const Gap(10),
          Expanded(
            child: list.isEmpty
                ? CcEmptyState(illustration: 'star', title: 'No ideas found',
                    body: 'Try another word or category, or write your own task.', action: 'Write my own',
                    onAction: () => context.pushReplacement('/g/${widget.groupId}/tasks/new'))
                : ListView.separated(
                    itemCount: list.length,
                    padding: const EdgeInsets.only(bottom: 24),
                    separatorBuilder: (_, __) => const Gap(10),
                    itemBuilder: (_, i) => _IdeaTile(r: list[i], onTap: () => context.push('/g/${widget.groupId}/tasks/ideas/${list[i].id}')),
                  ),
          ),
        ]);
      }),
    );
  }
}

class _IdeaTile extends StatelessWidget {
  const _IdeaTile({required this.r, required this.onTap});
  final Recommendation r;
  final VoidCallback onTap;
  @override
  Widget build(BuildContext context) => CcCard(
        onTap: onTap,
        semanticLabel: '${r.title}, ${r.category}, about ${r.minutes} minutes',
        child: Row(children: [
          Container(width: 40, height: 40, decoration: const BoxDecoration(color: AppColors.surfaceElevated, shape: BoxShape.circle),
              child: Center(child: AppIcon(Fmt.categoryIcon[r.category] ?? 'target', size: 18, color: AppColors.accentGold))),
          const Gap(12),
          Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text(r.title, style: AppTypography.titleS),
            Text('${r.category} · ${Fmt.evidence(r.evidence)} · ~${r.minutes} min', style: AppTypography.caption.copyWith(color: AppColors.textSecondary)),
          ])),
          const AppIcon('next', size: 18, color: AppColors.textMuted),
        ]),
      );
}

/// 22 Challenge Preview.
class IdeaPreviewScreen extends ConsumerWidget {
  const IdeaPreviewScreen({super.key, required this.groupId, required this.recommendationId});
  final String groupId, recommendationId;
  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final recs = ref.watch(recommendationsProvider);
    return CcScaffold(
      title: 'Challenge preview',
      bottom: BottomDock(children: [
        CcButton('Use this challenge', icon: 'sparkles', onPressed: () => context.pushReplacement('/g/$groupId/tasks/new?idea=$recommendationId')),
      ]),
      body: AsyncView(recs, builder: (all) {
        final r = all.where((x) => x.id == recommendationId).firstOrNull;
        if (r == null) return const CcEmptyState(illustration: 'star', title: 'Idea not found', body: 'Pick another idea from the library.');
        final t = ChrismaTheme.of(context);
        return ListView(children: [
          const Gap(8),
          CcCard(
            tone: CardTone.paper,
            padding: const EdgeInsets.all(AppSpacing.s24),
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Row(children: [
                AppIcon(Fmt.categoryIcon[r.category] ?? 'target', color: t.onPaperAccent),
                const Gap(8),
                Text(r.category.toUpperCase(), style: AppTypography.labelS.copyWith(color: t.onPaperAccent)),
              ]),
              const Gap(14),
              Text(r.title, style: AppTypography.h1.copyWith(color: t.onPaper)),
              const Gap(10),
              Text(r.instructions, style: AppTypography.bodyL.copyWith(color: t.onPaper)),
              if (r.context != null) ...[const Gap(10), Text(r.context!, style: AppTypography.bodyS.copyWith(color: t.onPaper.withValues(alpha: 0.75)))],
            ]),
          ),
          const Gap(16),
          Row(children: [
            Expanded(child: StatTile(label: 'Proof', value: Fmt.evidence(r.evidence), icon: Fmt.evidenceIcon(r.evidence))),
            const Gap(10),
            Expanded(child: StatTile(label: 'Time', value: '~${r.minutes}m', icon: 'timer')),
            const Gap(10),
            const Expanded(child: StatTile(label: 'Cost', value: 'Free', icon: 'shieldCheck', accent: AppColors.statusSuccess)),
          ]),
          const Gap(12),
          const CcBanner(BannerKind.info, 'Every idea is safe, legal, free and can be declined or reported without penalty.'),
        ]);
      }),
    );
  }
}

/// Report sheet shared by tasks, submissions and messages.
Future<void> reportSheet(BuildContext context, WidgetRef ref, {required String targetType, required String targetId}) async {
  final reasons = {'unsafe': 'Unsafe or harmful', 'harassment': 'Harassment or bullying', 'inappropriate': 'Inappropriate', 'spam': 'Spam', 'other': 'Something else'};
  String? picked;
  final details = TextEditingController();
  final sent = await showModalBottomSheet<bool>(
    context: context,
    isScrollControlled: true,
    builder: (ctx) => StatefulBuilder(
      builder: (ctx, setS) => Padding(
        padding: EdgeInsets.fromLTRB(20, 0, 20, MediaQuery.viewInsetsOf(ctx).bottom + 20),
        child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.start, children: [
          Text('Report this ${targetType == 'message' ? 'message' : 'task'}', style: AppTypography.h3),
          const Gap(4),
          Text('Your organizer will review it. The author is never told who reported it.', style: AppTypography.bodyS.copyWith(color: AppColors.textSecondary)),
          const Gap(8),
          RadioGroup<String>(
            groupValue: picked,
            onChanged: (v) => setS(() => picked = v),
            child: Column(children: [
              for (final e in reasons.entries)
                RadioListTile<String>(value: e.key, title: Text(e.value), activeColor: AppColors.actionPrimary, contentPadding: EdgeInsets.zero),
            ]),
          ),
          CcTextField(label: 'Details (optional)', controller: details, maxLength: 500, maxLines: 3),
          const Gap(12),
          CcButton('Send report', variant: BtnVariant.destructive, onPressed: picked == null ? null : () async {
            final ok = await runAction(ctx, () => ref.read(repositoryProvider).report(targetType: targetType, targetId: targetId, reason: picked!,
                details: details.text.trim().isEmpty ? null : details.text.trim()));
            if (ok && ctx.mounted) Navigator.pop(ctx, true);
          }),
        ]),
      ),
    ),
  );
  details.dispose();
  if (sent == true && context.mounted) {
    await showDialog<void>(
      context: context,
      builder: (ctx) => AlertDialog(
        icon: const AppIcon('shieldCheck', size: 36, color: AppColors.statusSuccess),
        title: const Text('Report submitted', textAlign: TextAlign.center),
        content: const Text('Thank you for keeping the game kind. Your organizer has been notified.', textAlign: TextAlign.center),
        actions: [CcButton('OK', onPressed: () => Navigator.pop(ctx))],
      ),
    );
  }
}
