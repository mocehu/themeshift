import 'package:flutter/widgets.dart';
import 'package:forui/forui.dart';

import '../core/theme_shift_controller.dart';
import 'capabilities_page.dart';
import 'task_page.dart';
import 'widgets/forui_common.dart';
import 'workbench_page.dart';

class AppShell extends StatelessWidget {
  const AppShell({super.key, required this.controller});

  final ThemeShiftController controller;

  @override
  Widget build(BuildContext context) {
    final pages = <Widget>[
      WorkbenchPage(controller: controller),
      TaskPage(controller: controller),
      CapabilitiesPage(controller: controller),
    ];
    return FScaffold(
      childPad: false,
      header: FHeader(
        title: const BrandTitle(),
        suffixes: [
          FHeaderAction(
            key: const Key('local_info_button'),
            icon: const Icon(FLucideIcons.info),
            onPress: () => _showAboutSheet(context, controller),
            semanticsTooltip: '本地处理说明',
          ),
        ],
      ),
      footer: FBottomNavigationBar(
        index: controller.activeTab,
        onChange: controller.selectTab,
        children: [
          FBottomNavigationBarItem(
            icon: Icon(
              controller.activeTab == 0
                  ? FLucideIcons.layoutGrid
                  : FLucideIcons.layoutGrid,
            ),
            label: const Text('工作台'),
          ),
          FBottomNavigationBarItem(
            icon: Icon(FLucideIcons.history),
            label: const Text('当前任务'),
          ),
          FBottomNavigationBarItem(
            icon: Icon(FLucideIcons.layers),
            label: const Text('平台能力'),
          ),
        ],
      ),
      child: pages[controller.activeTab],
    );
  }
}

Future<void> _showAboutSheet(
  BuildContext context,
  ThemeShiftController controller,
) {
  return showFSheet<void>(
    context: context,
    side: FLayout.btt,
    mainAxisMaxRatio: 0.85,
    builder: (sheetContext) {
      final theme = sheetContext.theme;
      void close() => Navigator.of(sheetContext).pop();

      // FSheet/FModalSheetRoute does not paint a surface. The documented
      // Forui pattern is to color the sheet with the theme's background and
      // border tokens so it stays opaque above the dimmed page.
      return DecoratedBox(
        key: const Key('about_sheet_surface'),
        decoration: BoxDecoration(
          color: theme.colors.background,
          border: Border(top: BorderSide(color: theme.colors.border)),
        ),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Flexible(
              child: SingleChildScrollView(
                padding: const EdgeInsets.fromLTRB(16, 12, 16, 12),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Row(
                      children: [
                        Expanded(
                          child: Text(
                            '关于 ThemeShift',
                            style: theme.typography.display.md,
                          ),
                        ),
                        FButton.icon(
                          variant: FButtonVariant.ghost,
                          onPress: close,
                          semanticsLabel: '关闭',
                          child: const Icon(FLucideIcons.x),
                        ),
                      ],
                    ),
                    const SizedBox(height: 8),
                    Text(
                      '本地离线版 · v${controller.catalog.version}',
                      style: theme.typography.body.sm,
                    ),
                    const SizedBox(height: 16),
                    const InfoPanel(
                      title: '所有处理都在本机完成',
                      message:
                          '选择主题、解析 MTZ、归一化图标、生成 HNT 和自检都在设备上执行。应用不连接服务器，也不会上传你的文件。',
                      icon: FLucideIcons.shieldCheck,
                    ),
                    const SizedBox(height: 12),
                    FItem(
                      prefix: const Icon(FLucideIcons.smartphone),
                      title: const Text('当前支持'),
                      subtitle: const Text(
                        'Xiaomi / MIUI .mtz → HONOR .hnt，仅图标与已登记的动态图标。',
                        maxLines: 3,
                      ),
                    ),
                    FItem(
                      prefix: const Icon(FLucideIcons.folderOpen),
                      title: const Text('数据存储'),
                      subtitle: const Text(
                        '任务与输出保存在应用专属目录，仅保留最近 5 个历史任务，可随时在“当前任务”中清理。',
                        maxLines: 3,
                      ),
                    ),
                    FItem(
                      prefix: const Icon(FLucideIcons.externalLink),
                      title: const Text('外部链接'),
                      subtitle: const Text(
                        '只有素材入口 mtztheme.com 会在你主动点击后由系统浏览器打开；该站为第三方站点。',
                        maxLines: 3,
                      ),
                    ),
                    FItem(
                      prefix: const Icon(FLucideIcons.scale),
                      title: const Text('独立工具'),
                      subtitle: const Text(
                        'ThemeShift 是非官方工具，与小米、荣耀无隶属关系；商标归各自权利人，素材授权请自行确认。',
                        maxLines: 3,
                      ),
                    ),
                  ],
                ),
              ),
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 0, 16, 16),
              child: FButton(
                onPress: close,
                child: const Text('知道了'),
              ),
            ),
          ],
        ),
      );
    },
  );
}
