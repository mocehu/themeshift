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
