import 'package:flutter/widgets.dart';
import 'package:forui/forui.dart';

/// Layout-only helpers. All visible surfaces, colors, typography, controls and
/// feedback come from Forui's neutral touch theme; no custom style is defined.
class PageScroll extends StatelessWidget {
  const PageScroll({super.key, required this.children, this.controller});

  final List<Widget> children;
  final ScrollController? controller;

  @override
  Widget build(BuildContext context) {
    return Align(
      alignment: Alignment.topCenter,
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 780),
        child: SingleChildScrollView(
          controller: controller,
          padding: const EdgeInsets.all(16),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: children,
          ),
        ),
      ),
    );
  }
}

class BrandTitle extends StatelessWidget {
  const BrandTitle({super.key});

  @override
  Widget build(BuildContext context) {
    final theme = context.theme;
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Icon(FLucideIcons.arrowLeftRight, color: theme.colors.primary),
        const SizedBox(width: 8),
        Text('ThemeShift', style: theme.typography.display.sm),
      ],
    );
  }
}

class PageHeading extends StatelessWidget {
  const PageHeading({
    super.key,
    required this.eyebrow,
    required this.title,
    required this.subtitle,
    this.trailing,
  });

  final String eyebrow;
  final String title;
  final String subtitle;
  final Widget? trailing;

  @override
  Widget build(BuildContext context) {
    final theme = context.theme;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(eyebrow, style: theme.typography.body.xs),
        const SizedBox(height: 6),
        Row(
          crossAxisAlignment: CrossAxisAlignment.center,
          children: [
            Expanded(child: Text(title, style: theme.typography.display.xl)),
            if (trailing != null) ...[const SizedBox(width: 8), trailing!],
          ],
        ),
        const SizedBox(height: 6),
        Text(subtitle, style: theme.typography.body.sm),
      ],
    );
  }
}

class SectionHeading extends StatelessWidget {
  const SectionHeading({
    super.key,
    required this.number,
    required this.title,
    required this.subtitle,
    this.trailing,
  });

  final String number;
  final String title;
  final String subtitle;
  final Widget? trailing;

  @override
  Widget build(BuildContext context) {
    final theme = context.theme;
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        FBadge(variant: FBadgeVariant.secondary, child: Text(number)),
        const SizedBox(width: 10),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Expanded(
                    child: Text(title, style: theme.typography.display.sm),
                  ),
                  if (trailing != null) ...[
                    const SizedBox(width: 8),
                    trailing!,
                  ],
                ],
              ),
              const SizedBox(height: 2),
              Text(subtitle, style: theme.typography.body.xs),
            ],
          ),
        ),
      ],
    );
  }
}

class InfoPanel extends StatelessWidget {
  const InfoPanel({
    super.key,
    required this.message,
    this.title,
    this.destructive = false,
    this.icon,
    this.action,
  });

  final String message;
  final String? title;
  final bool destructive;
  final IconData? icon;
  final Widget? action;

  @override
  Widget build(BuildContext context) {
    final alert = FAlert(
      variant: destructive ? FAlertVariant.destructive : FAlertVariant.primary,
      icon: Icon(
        icon ?? (destructive ? FLucideIcons.circleAlert : FLucideIcons.info),
      ),
      title: Text(title ?? message),
      subtitle: title == null ? null : Text(message),
    );
    if (action == null) return alert;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        alert,
        const SizedBox(height: 8),
        Align(alignment: Alignment.centerRight, child: action),
      ],
    );
  }
}

class AppFooter extends StatelessWidget {
  const AppFooter({super.key});

  @override
  Widget build(BuildContext context) {
    final theme = context.theme;
    return Padding(
      padding: const EdgeInsets.only(top: 16, bottom: 8),
      child: Column(
        children: [
          const FDivider(),
          const SizedBox(height: 12),
          Text(
            'ThemeShift Studio · 独立、非官方的主题工具',
            textAlign: TextAlign.center,
            style: theme.typography.body.xs,
          ),
          const SizedBox(height: 2),
          Text(
            '请确认原始素材的使用与分发授权。',
            textAlign: TextAlign.center,
            style: theme.typography.body.xs,
          ),
        ],
      ),
    );
  }
}

class StepSelector extends StatelessWidget {
  const StepSelector({
    super.key,
    required this.currentStep,
    required this.onStepTap,
  });

  final int currentStep;
  final ValueChanged<int> onStepTap;

  @override
  Widget build(BuildContext context) {
    return Wrap(
      spacing: 8,
      runSpacing: 8,
      children: [
        FButton(
          size: FButtonSizeVariant.sm,
          mainAxisSize: MainAxisSize.min,
          variant: currentStep == 1
              ? FButtonVariant.primary
              : FButtonVariant.outline,
          onPress: () => onStepTap(1),
          child: const Text('1 文件'),
        ),
        FButton(
          size: FButtonSizeVariant.sm,
          mainAxisSize: MainAxisSize.min,
          variant: currentStep == 2
              ? FButtonVariant.primary
              : FButtonVariant.outline,
          onPress: () => onStepTap(2),
          child: const Text('2 设置'),
        ),
        FButton(
          size: FButtonSizeVariant.sm,
          mainAxisSize: MainAxisSize.min,
          variant: FButtonVariant.outline,
          onPress: () => onStepTap(3),
          child: const Text('3 结果'),
        ),
      ],
    );
  }
}
