import 'package:flutter/material.dart';
import 'package:forui/forui.dart';

import 'core/theme_shift_controller.dart';
import 'ui/app_shell.dart';

class ThemeShiftApp extends StatelessWidget {
  const ThemeShiftApp({super.key, required this.controller});

  final ThemeShiftController controller;

  @override
  Widget build(BuildContext context) {
    final theme = FTheme.neutral.light.touch;
    return MaterialApp(
      title: 'ThemeShift',
      debugShowCheckedModeBanner: false,
      theme: theme.toApproximateMaterialTheme(),
      locale: const Locale('zh', 'CN'),
      supportedLocales: FLocalizations.supportedLocales,
      localizationsDelegates: FLocalizations.localizationsDelegates,
      builder: (context, child) => FTheme(
        data: theme,
        platform: FPlatformVariant.android,
        child: FToaster(
          child: FTooltipGroup(child: child ?? const SizedBox.shrink()),
        ),
      ),
      home: ListenableBuilder(
        listenable: controller,
        builder: (context, _) {
          if (controller.bootstrapping) return const LaunchScreen();
          return AppShell(controller: controller);
        },
      ),
    );
  }
}

class LaunchScreen extends StatelessWidget {
  const LaunchScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final theme = context.theme;
    return FScaffold(
      child: Center(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(
              FLucideIcons.arrowLeftRight,
              size: 48,
              color: theme.colors.primary,
            ),
            const SizedBox(height: 16),
            Text('ThemeShift', style: theme.typography.display.lg),
            const SizedBox(height: 6),
            Text('正在准备本地工作台…', style: theme.typography.body.sm),
            const SizedBox(height: 20),
            const FCircularProgress(),
          ],
        ),
      ),
    );
  }
}
