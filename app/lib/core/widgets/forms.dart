import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../theme/app_colors.dart';
import '../theme/app_radius.dart';
import '../theme/app_spacing.dart';
import '../theme/app_typography.dart';
import 'basics.dart';

/// Text field with label above (Input component). Errors are announced by screen readers.
class CcTextField extends StatelessWidget {
  const CcTextField({super.key, required this.label, this.controller, this.hint, this.icon, this.obscure = false, this.keyboard,
      this.validator, this.maxLines = 1, this.maxLength, this.onChanged, this.autofillHints, this.textInputAction, this.onSubmitted,
      this.suffix, this.helper, this.enabled = true, this.capitalization = TextCapitalization.none});
  final String label;
  final TextEditingController? controller;
  final String? hint, icon, helper;
  final bool obscure, enabled;
  final TextInputType? keyboard;
  final String? Function(String?)? validator;
  final int maxLines;
  final int? maxLength;
  final ValueChanged<String>? onChanged, onSubmitted;
  final Iterable<String>? autofillHints;
  final TextInputAction? textInputAction;
  final Widget? suffix;
  final TextCapitalization capitalization;

  @override
  Widget build(BuildContext context) => Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Text(label, style: AppTypography.labelM.copyWith(color: AppColors.textSecondary)),
        const Gap(8),
        TextFormField(
          controller: controller,
          obscureText: obscure,
          enabled: enabled,
          keyboardType: keyboard,
          validator: validator,
          maxLines: obscure ? 1 : maxLines,
          minLines: 1,
          maxLength: maxLength,
          onChanged: onChanged,
          onFieldSubmitted: onSubmitted,
          autofillHints: autofillHints,
          textInputAction: textInputAction,
          textCapitalization: capitalization,
          style: AppTypography.bodyL,
          decoration: InputDecoration(
            hintText: hint,
            helperText: helper,
            helperStyle: AppTypography.bodyS.copyWith(color: AppColors.textMuted),
            counterStyle: AppTypography.caption.copyWith(color: AppColors.textMuted),
            prefixIcon: icon == null ? null : Padding(padding: const EdgeInsets.fromLTRB(16, 14, 12, 14), child: AppIcon(icon!, size: 20, color: AppColors.textSecondary)),
            suffixIcon: suffix,
            semanticCounterText: '',
          ),
        ),
      ]);
}

/// Invitation code boxes (XXXX-0000). Accepts typing or pasting a full code.
class CodeInput extends StatefulWidget {
  const CodeInput({super.key, required this.onCompleted, this.error = false, this.initial});
  final ValueChanged<String> onCompleted;
  final bool error;
  final String? initial;
  @override
  State<CodeInput> createState() => _CodeInputState();
}

class _CodeInputState extends State<CodeInput> {
  late final _ctrl = TextEditingController(text: widget.initial ?? '');
  final _focus = FocusNode();

  String get _clean => _ctrl.text.toUpperCase().replaceAll(RegExp(r'[^A-Z0-9]'), '');

  @override
  void dispose() {
    _ctrl.dispose();
    _focus.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final chars = _clean.padRight(8).split('');
    Widget box(int i) {
      final filled = chars[i].trim().isNotEmpty;
      final active = _focus.hasFocus && i == _clean.length.clamp(0, 7);
      return Expanded(
        child: Container(
          height: 52,
          margin: const EdgeInsets.symmetric(horizontal: 3),
          alignment: Alignment.center,
          decoration: BoxDecoration(
            color: AppColors.surfaceDefault,
            borderRadius: BorderRadius.circular(12),
            border: Border.all(
              width: active || widget.error ? 2 : 1,
              color: widget.error
                  ? AppColors.statusError
                  : active
                      ? AppColors.focusRing
                      : filled
                          ? AppColors.accentGold.withValues(alpha: 0.5)
                          : AppColors.borderDefault,
            ),
          ),
          child: Text(chars[i], style: AppTypography.score.copyWith(fontSize: 22)),
        ),
      );
    }

    return Semantics(
      textField: true,
      label: 'Invitation code, 8 characters',
      value: _clean,
      child: GestureDetector(
        onTap: () => _focus.requestFocus(),
        child: Stack(children: [
          Opacity(
            opacity: 0,
            child: TextField(
              controller: _ctrl,
              focusNode: _focus,
              autofocus: widget.initial == null,
              maxLength: 9,
              textCapitalization: TextCapitalization.characters,
              inputFormatters: [FilteringTextInputFormatter.allow(RegExp(r'[A-Za-z0-9-]'))],
              onChanged: (_) {
                setState(() {});
                if (_clean.length == 8) widget.onCompleted('${_clean.substring(0, 4)}-${_clean.substring(4)}');
              },
            ),
          ),
          Row(children: [
            for (var i = 0; i < 4; i++) box(i),
            Padding(padding: const EdgeInsets.symmetric(horizontal: 4), child: Text('–', style: AppTypography.h2.copyWith(color: AppColors.textMuted))),
            for (var i = 4; i < 8; i++) box(i),
          ]),
        ]),
      ),
    );
  }
}

/// Settings row: icon, title, optional subtitle, and a switch, value or chevron (List Item / Setting Row).
class SettingRow extends StatelessWidget {
  const SettingRow({super.key, required this.title, this.subtitle, this.icon, this.value, this.onChanged, this.onTap, this.trailingText,
      this.destructive = false});
  final String title;
  final String? subtitle, icon, trailingText;
  final bool? value;
  final ValueChanged<bool>? onChanged;
  final VoidCallback? onTap;
  final bool destructive;

  @override
  Widget build(BuildContext context) {
    final color = destructive ? AppColors.statusError : AppColors.textPrimary;
    final row = ConstrainedBox(
      constraints: const BoxConstraints(minHeight: 56),
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: AppSpacing.s16, vertical: 8),
        child: Row(children: [
          if (icon != null) ...[AppIcon(icon!, size: 20, color: destructive ? color : AppColors.textAccent), const Gap(14)],
          Expanded(
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, mainAxisSize: MainAxisSize.min, children: [
              Text(title, style: AppTypography.titleS.copyWith(color: color)),
              if (subtitle != null) Text(subtitle!, style: AppTypography.bodyS.copyWith(color: AppColors.textSecondary)),
            ]),
          ),
          if (trailingText != null) Text(trailingText!, style: AppTypography.labelM.copyWith(color: AppColors.textSecondary)),
          if (value != null) Switch(value: value!, onChanged: onChanged),
          if (value == null && onTap != null) const AppIcon('next', size: 18, color: AppColors.textMuted),
        ]),
      ),
    );
    if (value != null) {
      return MergeSemantics(child: InkWell(onTap: onChanged == null ? null : () => onChanged!(!value!), child: row));
    }
    return InkWell(onTap: onTap, child: row);
  }
}

/// Segmented control (tabs within a screen).
class Segmented<T> extends StatelessWidget {
  const Segmented({super.key, required this.values, required this.labels, required this.selected, required this.onChanged, this.counts});
  final List<T> values;
  final List<String> labels;
  final T selected;
  final ValueChanged<T> onChanged;
  final List<int>? counts;

  // Segmented Control (Phase 1): surface track radius 14, 4dp padding; selected = elevated + gold 50% stroke, gold label.
  @override
  Widget build(BuildContext context) => Container(
        padding: const EdgeInsets.all(4),
        decoration: BoxDecoration(color: AppColors.surfaceDefault, borderRadius: BorderRadius.circular(14), border: Border.all(color: AppColors.borderDefault)),
        child: Row(children: [
          for (var i = 0; i < values.length; i++) ...[
            if (i > 0) const SizedBox(width: 4),
            Expanded(
              child: Semantics(
                selected: values[i] == selected,
                button: true,
                child: InkWell(
                  borderRadius: BorderRadius.circular(10),
                  onTap: () => onChanged(values[i]),
                  child: AnimatedContainer(
                    duration: const Duration(milliseconds: 180),
                    height: 40,
                    alignment: Alignment.center,
                    decoration: BoxDecoration(
                      color: values[i] == selected ? AppColors.surfaceElevated : Colors.transparent,
                      borderRadius: BorderRadius.circular(10),
                      border: Border.all(color: values[i] == selected ? AppColors.accentGold.withValues(alpha: 0.5) : Colors.transparent),
                    ),
                    child: Text(
                      counts == null ? labels[i] : '${labels[i]} · ${counts![i]}',
                      style: AppTypography.labelM.copyWith(color: values[i] == selected ? AppColors.accentGold : AppColors.textSecondary),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                    ),
                  ),
                ),
              ),
            ),
          ],
        ]),
      );
}

/// Stepper header for multi-step forms (Create Group).
class StepHeader extends StatelessWidget {
  const StepHeader({super.key, required this.steps, required this.current});
  final List<String> steps;
  final int current;
  @override
  Widget build(BuildContext context) => Semantics(
        label: 'Step ${current + 1} of ${steps.length}: ${steps[current]}',
        excludeSemantics: true,
        child: Row(children: [
          for (var i = 0; i < steps.length; i++)
            Expanded(
              child: Column(children: [
                Container(
                  height: 4,
                  margin: const EdgeInsets.symmetric(horizontal: 2),
                  decoration: BoxDecoration(color: i <= current ? AppColors.actionPrimary : AppColors.surfaceElevated, borderRadius: AppRadius.pillAll),
                ),
                const Gap(6),
                Text(steps[i], style: AppTypography.caption.copyWith(color: i == current ? AppColors.textAccent : AppColors.textMuted),
                    maxLines: 1, overflow: TextOverflow.ellipsis),
              ]),
            ),
        ]),
      );
}

/// Selectable chip (categories, filters, evidence types).
class CcChip extends StatelessWidget {
  const CcChip(this.label, {super.key, this.icon, this.selected = false, this.onTap});
  final String label;
  final String? icon;
  final bool selected;
  final VoidCallback? onTap;
  @override
  Widget build(BuildContext context) => Semantics(
        selected: selected,
        button: onTap != null,
        child: Material(
          color: selected ? AppColors.actionPrimary : AppColors.surfaceDefault,
          shape: StadiumBorder(side: BorderSide(color: selected ? AppColors.actionPrimary : AppColors.borderDefault)),
          child: InkWell(
            customBorder: const StadiumBorder(),
            onTap: onTap,
            child: ConstrainedBox(
              constraints: const BoxConstraints(minHeight: 40),
              child: Padding(
                padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
                child: Row(mainAxisSize: MainAxisSize.min, children: [
                  if (icon != null) ...[AppIcon(icon!, size: 16, color: selected ? AppColors.textOnAction : AppColors.textAccent), const Gap(6)],
                  Text(label, style: AppTypography.labelM.copyWith(color: selected ? AppColors.textOnAction : AppColors.textPrimary)),
                ]),
              ),
            ),
          ),
        ),
      );
}


/// Checkbox (Phase 1 Forms/Checkbox): 48dp touch row, 24dp box radius 7, gold fill when checked, sage outline when not.
class CcCheckbox extends StatelessWidget {
  const CcCheckbox({super.key, required this.value, required this.label, required this.onChanged});
  final bool value;
  final String label;
  final ValueChanged<bool> onChanged;
  @override
  Widget build(BuildContext context) => MergeSemantics(
        child: Semantics(
          checked: value,
          child: InkWell(
            onTap: () => onChanged(!value),
            borderRadius: BorderRadius.circular(8),
            child: ConstrainedBox(
              constraints: const BoxConstraints(minHeight: 48),
              child: Row(children: [
                AnimatedContainer(
                  duration: const Duration(milliseconds: 120),
                  width: 24,
                  height: 24,
                  decoration: BoxDecoration(
                    color: value ? AppColors.actionPrimary : Colors.transparent,
                    borderRadius: BorderRadius.circular(7),
                    border: value ? null : Border.all(color: AppColors.textSecondary, width: 1.5),
                  ),
                  child: value ? const Center(child: AppIcon('check', size: 16, color: AppColors.textOnAction)) : null,
                ),
                const Gap(12),
                Flexible(child: Text(label, style: AppTypography.bodyM)),
              ]),
            ),
          ),
        ),
      );
}
