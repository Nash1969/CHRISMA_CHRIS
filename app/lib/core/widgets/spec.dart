// Building blocks that mirror the Phase 1 screen DSL helpers (shell.ts: row, kv, hint, banner, pill, divider) and the
// Game components Round/Countdown and Round/Progress, so screens can be ported 1:1 from the approved Figma frames.
import 'dart:async';

import 'package:flutter/material.dart';

import '../theme/app_colors.dart';
import '../theme/app_typography.dart';
import 'basics.dart';

/// `row(icon, title, meta, trailing)`: 40dp icon tile (radius 12, elevated) + titleS + bodyS sage, 12dp vertical padding.
class IconRow extends StatelessWidget {
  const IconRow({super.key, required this.icon, required this.title, this.meta, this.trailing, this.color = AppColors.accentGold,
      this.tile = AppColors.surfaceElevated, this.onTap});
  final String icon, title;
  final String? meta;
  final Widget? trailing;
  final Color color, tile;
  final VoidCallback? onTap;
  @override
  Widget build(BuildContext context) {
    final row = Padding(
      padding: const EdgeInsets.symmetric(vertical: 12),
      child: Row(children: [
        Container(
          width: 40, height: 40,
          decoration: BoxDecoration(color: tile, borderRadius: BorderRadius.circular(12)),
          alignment: Alignment.center,
          child: AppIcon(icon, size: 20, color: color),
        ),
        const Gap(14),
        Expanded(
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, mainAxisSize: MainAxisSize.min, children: [
            Text(title, style: AppTypography.titleS),
            if (meta != null) ...[const Gap(2), Text(meta!, style: AppTypography.bodyS.copyWith(color: AppColors.textSecondary))],
          ]),
        ),
        if (trailing != null) ...[const Gap(10), trailing!],
      ]),
    );
    return onTap == null ? row : InkWell(onTap: onTap, borderRadius: BorderRadius.circular(12), child: row);
  }
}

/// `kv(label, value)`: bodyM sage label, labelL value, 10dp vertical padding.
class KvRow extends StatelessWidget {
  const KvRow(this.label, this.value, {super.key, this.valueColor = AppColors.textPrimary});
  final String label, value;
  final Color valueColor;
  @override
  Widget build(BuildContext context) => Padding(
        padding: const EdgeInsets.symmetric(vertical: 10),
        child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Expanded(child: Text(label, style: AppTypography.bodyM.copyWith(color: AppColors.textSecondary))),
          const Gap(12),
          Flexible(child: Text(value, textAlign: TextAlign.right, style: AppTypography.labelL.copyWith(color: valueColor))),
        ]),
      );
}

/// `hint(icon, text, color)`: 16dp icon + bodyS, top-aligned.
class HintLine extends StatelessWidget {
  const HintLine(this.icon, this.text, {super.key, this.color = AppColors.textSecondary});
  final String icon, text;
  final Color color;
  @override
  Widget build(BuildContext context) => Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Padding(padding: const EdgeInsets.only(top: 2), child: AppIcon(icon, size: 16, color: color)),
        const Gap(8),
        Expanded(child: Text(text, style: AppTypography.bodyS.copyWith(color: color))),
      ]);
}

enum Tone { info, warn, error, success }

Color toneColor(Tone t) => switch (t) {
      Tone.info => AppColors.accentMint,
      Tone.warn => AppColors.statusWarning,
      Tone.error => AppColors.statusError,
      Tone.success => AppColors.statusSuccess,
    };

/// `banner(icon, text, tone)`: 14dp radius, tone 10% fill + 35% stroke, 18dp icon, bodyS in the tone colour.
class InfoBanner extends StatelessWidget {
  const InfoBanner(this.icon, this.text, {super.key, this.tone = Tone.info, this.action, this.onAction});
  final String icon, text;
  final Tone tone;
  final String? action;
  final VoidCallback? onAction;
  @override
  Widget build(BuildContext context) {
    final c = toneColor(tone);
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
      decoration: BoxDecoration(
        color: c.withValues(alpha: 0.1),
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: c.withValues(alpha: 0.35)),
      ),
      child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
        AppIcon(icon, size: 18, color: c),
        const Gap(10),
        Expanded(child: Text(text, style: AppTypography.bodyS.copyWith(color: c))),
        if (action != null)
          InkWell(
            onTap: onAction,
            child: Padding(
              padding: const EdgeInsets.only(left: 8),
              child: Text(action!, style: AppTypography.labelM.copyWith(color: c, decoration: TextDecoration.underline, decorationColor: c)),
            ),
          ),
      ]),
    );
  }
}

/// `pill(label, {icon, color, fill})`: 28dp high, radius 14, 10dp side padding, 14dp icon, labelM. Default gold on gold 12%.
class Pill extends StatelessWidget {
  const Pill(this.label, {super.key, this.icon, this.color = AppColors.accentGold, this.fill, this.stroke});
  final String label;
  final String? icon;
  final Color color;
  final Color? fill, stroke;
  @override
  Widget build(BuildContext context) => Container(
        height: 28,
        padding: const EdgeInsets.symmetric(horizontal: 10),
        decoration: BoxDecoration(
          color: fill ?? AppColors.accentGold.withValues(alpha: 0.12),
          borderRadius: BorderRadius.circular(14),
          border: stroke == null ? null : Border.all(color: stroke!),
        ),
        child: Row(mainAxisSize: MainAxisSize.min, children: [
          if (icon != null) ...[AppIcon(icon!, size: 14, color: color), const Gap(6)],
          Flexible(child: Text(label, maxLines: 1, overflow: TextOverflow.ellipsis, style: AppTypography.labelM.copyWith(color: color))),
        ]),
      );
}

/// Horizontal rule with a centred caption ("or").
class OrDivider extends StatelessWidget {
  const OrDivider(this.label, {super.key});
  final String label;
  @override
  Widget build(BuildContext context) => Row(children: [
        const Expanded(child: Divider()),
        Padding(padding: const EdgeInsets.symmetric(horizontal: 12), child: Text(label, style: AppTypography.caption.copyWith(color: AppColors.textMuted))),
        const Expanded(child: Divider()),
      ]);
}

/// Round/Progress: "Round c of n" + remaining, then one 8dp segment per round (done = gold 55%, current = gold, upcoming = ivory 12%).
class RoundTrack extends StatelessWidget {
  const RoundTrack({super.key, required this.current, required this.total, this.finalHours});
  final int current, total;
  final int? finalHours;
  @override
  Widget build(BuildContext context) {
    final left = total - current;
    final remaining = current >= total ? (finalHours != null ? 'Final round · ${finalHours}h' : 'Final round') : '$left round${left == 1 ? '' : 's'} to go';
    return Semantics(
      label: 'Round $current of $total, $remaining',
      excludeSemantics: true,
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Row(children: [
          Expanded(child: Text('Round $current of $total', style: AppTypography.labelM)),
          Text(remaining, style: AppTypography.bodyS.copyWith(color: AppColors.textSecondary)),
        ]),
        const Gap(10),
        Row(children: [
          for (var i = 1; i <= total; i++) ...[
            if (i > 1) const Gap(4),
            Expanded(
              child: Container(
                height: 8,
                decoration: BoxDecoration(
                  borderRadius: BorderRadius.circular(4),
                  color: i < current
                      ? AppColors.accentGold.withValues(alpha: 0.55)
                      : i == current
                          ? AppColors.accentGold
                          : AppColors.textPrimary.withValues(alpha: 0.12),
                ),
              ),
            ),
          ],
        ]),
      ]),
    );
  }
}

/// Ticks once a second while mounted.
mixin _Ticker<T extends StatefulWidget> on State<T> {
  Timer? _t;
  @override
  void initState() {
    super.initState();
    _t = Timer.periodic(const Duration(seconds: 1), (_) {
      if (mounted) setState(() {});
    });
  }

  @override
  void dispose() {
    _t?.cancel();
    super.dispose();
  }
}

String _two(int v) => v.toString().padLeft(2, '0');

/// Round/Countdown Hero: eyebrow, three 84×64 digit boxes (hours : mins : secs), server-time note.
class CountdownPanel extends StatefulWidget {
  const CountdownPanel({super.key, required this.until, required this.label, this.skew = Duration.zero, this.note, this.onDone});
  final DateTime until;
  final String label;
  final Duration skew;
  final String? note;
  final VoidCallback? onDone;
  @override
  State<CountdownPanel> createState() => _CountdownPanelState();
}

class _CountdownPanelState extends State<CountdownPanel> with _Ticker<CountdownPanel> {
  bool _fired = false;
  @override
  Widget build(BuildContext context) {
    var left = widget.until.difference(DateTime.now().add(widget.skew));
    if (left.isNegative) {
      left = Duration.zero;
      if (!_fired) {
        _fired = true;
        WidgetsBinding.instance.addPostFrameCallback((_) => widget.onDone?.call());
      }
    }
    final h = left.inHours, m = left.inMinutes % 60, s = left.inSeconds % 60;
    Widget seg(String v, String unit) => Column(mainAxisSize: MainAxisSize.min, children: [
          Container(
            constraints: const BoxConstraints(minWidth: 64),
            height: 64,
            padding: const EdgeInsets.symmetric(horizontal: 10),
            decoration: BoxDecoration(
              color: AppColors.backgroundDefault,
              borderRadius: BorderRadius.circular(14),
              border: Border.all(color: AppColors.accentGold.withValues(alpha: 0.35)),
            ),
            alignment: Alignment.center,
            child: FittedBox(child: Text(v, style: AppTypography.countdown.copyWith(color: AppColors.textPrimary, fontFeatures: const [FontFeature.tabularFigures()]))),
          ),
          const Gap(4),
          Text(unit.toUpperCase(), style: AppTypography.labelS.copyWith(color: AppColors.textSecondary)),
        ]);
    Widget colon() => Padding(
          padding: const EdgeInsets.only(top: 14),
          child: Text(':', style: AppTypography.countdown.copyWith(color: AppColors.accentGold)),
        );
    return Semantics(
      label: '${widget.label}: $h hours $m minutes',
      excludeSemantics: true,
      child: Container(
        width: double.infinity,
        padding: const EdgeInsets.all(20),
        decoration: BoxDecoration(
          color: AppColors.surfaceDefault,
          borderRadius: BorderRadius.circular(24),
          border: Border.all(color: AppColors.borderDefault),
        ),
        child: Column(children: [
          Text(widget.label.toUpperCase(), style: AppTypography.labelS.copyWith(color: AppColors.accentGold)),
          const Gap(14),
          Row(mainAxisAlignment: MainAxisAlignment.center, crossAxisAlignment: CrossAxisAlignment.start, children: [
            Flexible(child: seg(_two(h), 'hours')),
            const Gap(8), colon(), const Gap(8),
            Flexible(child: seg(_two(m), 'mins')),
            const Gap(8), colon(), const Gap(8),
            Flexible(child: seg(_two(s), 'secs')),
          ]),
          if (widget.note != null) ...[
            const Gap(14),
            Row(mainAxisAlignment: MainAxisAlignment.center, crossAxisAlignment: CrossAxisAlignment.start, children: [
              const AppIcon('shieldCheck', size: 14, color: AppColors.textMuted),
              const Gap(6),
              Flexible(child: Text(widget.note!, textAlign: TextAlign.center, style: AppTypography.caption.copyWith(color: AppColors.textMuted))),
            ]),
          ],
        ]),
      ),
    );
  }
}

/// Round/Countdown Compact: 36dp pill, timer icon, gold HH:MM:SS, "left".
class CountdownPill extends StatefulWidget {
  const CountdownPill({super.key, required this.until, this.skew = Duration.zero});
  final DateTime until;
  final Duration skew;
  @override
  State<CountdownPill> createState() => _CountdownPillState();
}

class _CountdownPillState extends State<CountdownPill> with _Ticker<CountdownPill> {
  @override
  Widget build(BuildContext context) {
    var left = widget.until.difference(DateTime.now().add(widget.skew));
    if (left.isNegative) left = Duration.zero;
    final text = '${_two(left.inHours)}:${_two(left.inMinutes % 60)}:${_two(left.inSeconds % 60)}';
    return Semantics(
      label: '${left.inHours} hours ${left.inMinutes % 60} minutes left',
      excludeSemantics: true,
      child: Container(
        height: 36,
        padding: const EdgeInsets.symmetric(horizontal: 12),
        decoration: BoxDecoration(
          color: AppColors.backgroundDefault.withValues(alpha: 0.6),
          borderRadius: BorderRadius.circular(18),
          border: Border.all(color: AppColors.accentGold.withValues(alpha: 0.4)),
        ),
        child: Row(mainAxisSize: MainAxisSize.min, children: [
          const AppIcon('timer', size: 16, color: AppColors.accentGold),
          const Gap(8),
          Text(text, style: AppTypography.ranking.copyWith(color: AppColors.accentGold, fontFeatures: const [FontFeature.tabularFigures()])),
          const Gap(8),
          Text('left', style: AppTypography.caption.copyWith(color: AppColors.textSecondary)),
        ]),
      ),
    );
  }
}

/// Navigation/Tabs: underline tabs; selected = gold label + 3dp gold indicator, others sage on a line.
class UnderlineTabs extends StatelessWidget {
  const UnderlineTabs({super.key, required this.labels, required this.selected, required this.onChanged});
  final List<String> labels;
  final int selected;
  final ValueChanged<int> onChanged;
  @override
  Widget build(BuildContext context) => Row(children: [
        for (var i = 0; i < labels.length; i++)
          Expanded(
            child: Semantics(
              selected: i == selected,
              button: true,
              child: InkWell(
                onTap: () => onChanged(i),
                child: SizedBox(
                  height: 48,
                  child: Column(mainAxisAlignment: MainAxisAlignment.end, children: [
                    Text(labels[i], maxLines: 1, overflow: TextOverflow.ellipsis,
                        style: AppTypography.labelL.copyWith(color: i == selected ? AppColors.accentGold : AppColors.textSecondary)),
                    const Gap(12),
                    Container(
                      height: 3,
                      decoration: BoxDecoration(
                        color: i == selected ? AppColors.accentGold : AppColors.borderDefault,
                        borderRadius: BorderRadius.circular(2),
                      ),
                    ),
                  ]),
                ),
              ),
            ),
          ),
      ]);
}

/// `card()`: padding 20, radius 20, surface fill, line stroke (optionally gold stroke).
class SpecCard extends StatelessWidget {
  const SpecCard({super.key, required this.children, this.gap = 12, this.stroke, this.fill, this.onTap, this.padding = 20});
  final List<Widget> children;
  final double gap, padding;
  final Color? stroke, fill;
  final VoidCallback? onTap;
  @override
  Widget build(BuildContext context) {
    final body = Container(
      width: double.infinity,
      padding: EdgeInsets.all(padding),
      decoration: BoxDecoration(
        color: fill ?? AppColors.surfaceDefault,
        borderRadius: BorderRadius.circular(20),
        border: Border.all(color: stroke ?? AppColors.borderDefault),
      ),
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        for (var i = 0; i < children.length; i++) ...[if (i > 0) Gap(gap), children[i]],
      ]),
    );
    if (onTap == null) return body;
    return Material(color: Colors.transparent, borderRadius: BorderRadius.circular(20),
        child: InkWell(borderRadius: BorderRadius.circular(20), onTap: onTap, child: body));
  }
}
