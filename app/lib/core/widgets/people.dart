import 'package:flutter/material.dart';

import '../data/models.dart';
import '../theme/app_colors.dart';
import '../theme/app_radius.dart';
import '../theme/app_typography.dart';
import 'basics.dart';

const _avatarTints = [
  Color(0xFF2F5A46), Color(0xFF4A3A63), Color(0xFF5C3B2E), Color(0xFF254B5A), Color(0xFF6B4B1F), Color(0xFF3E4F2A),
];

/// Avatar/Person: initials on a deterministic tint (no photos are required). [ring] marks "you" or a winner.
class CcAvatar extends StatelessWidget {
  const CcAvatar(this.person, {super.key, this.size = 44, this.ring});
  final Person person;
  final double size;
  final Color? ring;

  @override
  Widget build(BuildContext context) {
    final tint = _avatarTints[person.id.codeUnits.fold<int>(0, (a, b) => a + b) % _avatarTints.length];
    return Semantics(
      label: person.displayName,
      image: true,
      excludeSemantics: true,
      child: Container(
        width: size,
        height: size,
        padding: EdgeInsets.all(ring == null ? 0 : 2),
        decoration: BoxDecoration(shape: BoxShape.circle, border: ring == null ? null : Border.all(color: ring!, width: 2)),
        child: DecoratedBox(
          decoration: BoxDecoration(shape: BoxShape.circle, color: tint, border: Border.all(color: AppColors.borderDefault)),
          child: Center(
            child: Text(person.initials,
                style: (size >= 64 ? AppTypography.h2 : AppTypography.labelM).copyWith(color: AppColors.textPrimary, fontSize: size * 0.36)),
          ),
        ),
      ),
    );
  }
}

/// Avatar/Mystery: the hidden Chris (mask on dark glass).
class CcMysteryAvatar extends StatelessWidget {
  const CcMysteryAvatar({super.key, this.size = 44});
  final double size;
  @override
  Widget build(BuildContext context) => Semantics(
        label: 'Hidden identity',
        image: true,
        excludeSemantics: true,
        child: Container(
          width: size,
          height: size,
          decoration: BoxDecoration(
            shape: BoxShape.circle,
            color: AppColors.surfaceMysteryElevated,
            border: Border.all(color: AppColors.accentGold.withValues(alpha: 0.5)),
          ),
          child: Center(child: AppIcon('mask', size: size * 0.5, color: AppColors.accentGold)),
        ),
      );
}

/// Overlapping avatars with a "+N" counter.
class CcAvatarStack extends StatelessWidget {
  const CcAvatarStack(this.people, {super.key, this.max = 5, this.size = 32});
  final List<Person> people;
  final int max;
  final double size;
  @override
  Widget build(BuildContext context) {
    final shown = people.take(max).toList();
    final extra = people.length - shown.length;
    final w = size * 0.7;
    return Semantics(
      label: '${people.length} players',
      excludeSemantics: true,
      child: SizedBox(
        height: size,
        width: w * (shown.length - 1) + size + (extra > 0 ? w : 0),
        child: Stack(children: [
          for (var i = 0; i < shown.length; i++) Positioned(left: i * w, child: CcAvatar(shown[i], size: size)),
          if (extra > 0)
            Positioned(
              left: shown.length * w,
              child: Container(
                width: size,
                height: size,
                decoration: BoxDecoration(shape: BoxShape.circle, color: AppColors.surfaceElevated, border: Border.all(color: AppColors.borderDefault)),
                child: Center(child: Text('+$extra', style: AppTypography.caption.copyWith(color: AppColors.textSecondary))),
              ),
            ),
        ]),
      ),
    );
  }
}

/// Person row: avatar, name, optional subtitle and trailing widget.
class PersonTile extends StatelessWidget {
  const PersonTile({super.key, required this.person, this.subtitle, this.trailing, this.onTap, this.selected = false, this.isMe = false});
  final Person person;
  final String? subtitle;
  final Widget? trailing;
  final VoidCallback? onTap;
  final bool selected, isMe;

  @override
  Widget build(BuildContext context) => Semantics(
        selected: selected,
        button: onTap != null,
        child: Material(
          color: selected ? AppColors.surfaceElevated : Colors.transparent,
          shape: RoundedRectangleBorder(borderRadius: AppRadius.mdAll,
              side: BorderSide(color: selected ? AppColors.focusRing : Colors.transparent, width: 2)),
          child: InkWell(
            borderRadius: AppRadius.mdAll,
            onTap: onTap,
            child: ConstrainedBox(
              constraints: const BoxConstraints(minHeight: 60),
              child: Padding(
                padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
                child: Row(children: [
                  CcAvatar(person, size: 40, ring: isMe ? AppColors.accentGold : null),
                  const Gap(12),
                  Expanded(
                    child: Column(crossAxisAlignment: CrossAxisAlignment.start, mainAxisSize: MainAxisSize.min, children: [
                      Text(isMe ? '${person.displayName} (you)' : person.displayName, style: AppTypography.titleS, maxLines: 1, overflow: TextOverflow.ellipsis),
                      if (subtitle != null) Text(subtitle!, style: AppTypography.bodyS.copyWith(color: AppColors.textSecondary), maxLines: 1, overflow: TextOverflow.ellipsis),
                    ]),
                  ),
                  if (trailing != null) trailing!,
                ]),
              ),
            ),
          ),
        ),
      );
}
