import 'package:flutter/widgets.dart';
import 'package:forui/forui.dart';

import '../core/models.dart';
import '../core/strategy_sync.dart';
import '../core/theme_shift_controller.dart';
import 'widgets/forui_common.dart';

class SettingsPage extends StatefulWidget {
  const SettingsPage({super.key, required this.controller});

  final ThemeShiftController controller;

  @override
  State<SettingsPage> createState() => _SettingsPageState();
}

class _SettingsPageState extends State<SettingsPage> {
  final ScrollController _scrollController = ScrollController(
    keepScrollOffset: false,
  );

  @override
  void dispose() {
    _scrollController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final controller = widget.controller;
    final theme = context.theme;
    final strategy = controller.strategy;
    final catalog = controller.catalog;

    return PageScroll(
      controller: _scrollController,
      children: [
        Text('设置', style: theme.typography.display.xl),
        const SizedBox(height: 4),
        Text('管理移植策略与应用更新。', style: theme.typography.body.sm),
        const SizedBox(height: 16),
        FCard(
          child: Padding(
            padding: const EdgeInsets.all(16),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Row(
                  children: [
                    Icon(
                      FLucideIcons.cloudDownload,
                      color: theme.colors.primary,
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text('移植策略', style: theme.typography.display.xs),
                          const SizedBox(height: 2),
                          Text(
                            '策略版本 ${strategy.version}',
                            style: theme.typography.body.xs,
                          ),
                        ],
                      ),
                    ),
                    FBadge(
                      variant: FBadgeVariant.secondary,
                      child: Text(strategy.origin.label),
                    ),
                  ],
                ),
                const SizedBox(height: 12),
                FButton(
                  key: const Key('strategy_sync_button'),
                  variant: FButtonVariant.outline,
                  onPress: controller.checkingStrategy
                      ? null
                      : controller.syncStrategy,
                  prefix: controller.checkingStrategy
                      ? const FCircularProgress(
                          size: FCircularProgressSizeVariant.sm,
                        )
                      : const Icon(FLucideIcons.refreshCw, size: 16),
                  child: Text(
                    controller.checkingStrategy ? '正在检查更新…' : '检查策略更新',
                  ),
                ),
                if (controller.strategyMessage != null) ...[
                  const SizedBox(height: 10),
                  InfoPanel(
                    message: controller.strategyMessage!,
                    destructive: controller.strategyMessageIsError,
                    icon: controller.strategyMessageIsError
                        ? FLucideIcons.circleAlert
                        : FLucideIcons.cloudCheck,
                  ),
                ],
              ],
            ),
          ),
        ),
        const SizedBox(height: 12),
        FCard(
          child: Padding(
            padding: const EdgeInsets.all(16),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Row(
                  children: [
                    Icon(FLucideIcons.download, color: theme.colors.primary),
                    const SizedBox(width: 10),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text('应用更新', style: theme.typography.display.xs),
                          const SizedBox(height: 2),
                          Text(
                            '当前版本 v${ServiceCatalog.builtIn.version}',
                            style: theme.typography.body.xs,
                          ),
                        ],
                      ),
                    ),
                    if (controller.availableUpdate != null)
                      FBadge(
                        variant: FBadgeVariant.secondary,
                        child: const Text('可更新'),
                      ),
                  ],
                ),
                const SizedBox(height: 12),
                FButton(
                  key: const Key('app_update_check_button'),
                  variant: FButtonVariant.outline,
                  onPress: controller.checkingUpdate
                      ? null
                      : controller.checkForUpdate,
                  prefix: controller.checkingUpdate
                      ? const FCircularProgress(
                          size: FCircularProgressSizeVariant.sm,
                        )
                      : const Icon(FLucideIcons.refreshCw, size: 16),
                  child: Text(controller.checkingUpdate ? '正在检查更新…' : '检查应用更新'),
                ),
                if (controller.updateMessage != null) ...[
                  const SizedBox(height: 10),
                  InfoPanel(
                    message: controller.updateMessage!,
                    destructive: controller.updateMessageIsError,
                    icon: controller.updateMessageIsError
                        ? FLucideIcons.circleAlert
                        : FLucideIcons.circleCheck,
                  ),
                ],
                if (controller.availableUpdate != null) ...[
                  if (controller.downloadingUpdate) ...[
                    const SizedBox(height: 14),
                    Row(
                      children: [
                        Expanded(
                          child: Text(
                            controller.updateDownloadProgress != null &&
                                    controller.updateDownloadProgress! >= 1
                                ? '正在校验安装包…'
                                : '正在下载更新…',
                            style: theme.typography.body.sm,
                          ),
                        ),
                        Text(
                          '${((controller.updateDownloadProgress ?? 0) * 100).round()}%',
                          style: theme.typography.body.sm,
                        ),
                      ],
                    ),
                    const SizedBox(height: 8),
                    FDeterminateProgress(
                      value: controller.updateDownloadProgress ?? 0,
                    ),
                    const SizedBox(height: 8),
                    Text(
                      '下载完成后会校验大小与 SHA-256，再交给你确认安装。',
                      style: theme.typography.body.xs,
                    ),
                  ] else ...[
                    const SizedBox(height: 10),
                    if (controller.updateDownloaded) ...[
                      FButton(
                        key: const Key('app_update_install_button'),
                        onPress: controller.installDownloadedUpdate,
                        prefix: const Icon(FLucideIcons.packageCheck, size: 16),
                        child: Text(
                          '安装新版本 ${controller.availableUpdate!.version}',
                        ),
                      ),
                    ] else
                      FButton(
                        key: const Key('app_update_download_button'),
                        onPress: controller.downloadUpdate,
                        prefix: const Icon(FLucideIcons.download, size: 16),
                        child: Text(
                          '下载新版本 ${controller.availableUpdate!.version}',
                        ),
                      ),
                    const SizedBox(height: 8),
                    FButton(
                      key: const Key('app_update_browser_button'),
                      variant: FButtonVariant.ghost,
                      size: FButtonSizeVariant.sm,
                      onPress: controller.openUpdateDownload,
                      prefix: const Icon(FLucideIcons.externalLink, size: 16),
                      child: const Text('改用浏览器下载'),
                    ),
                  ],
                ],
              ],
            ),
          ),
        ),
        const SizedBox(height: 16),
        FCard(
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 4),
            child: FAccordion(
              children: [
                FAccordionItem(
                  title: Row(
                    children: [
                      const Expanded(child: Text('转换引擎与支持范围')),
                      Text(
                        'v${catalog.version}',
                        style: theme.typography.body.xs,
                      ),
                    ],
                  ),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      Row(
                        children: [
                          Icon(FLucideIcons.cpu, color: theme.colors.primary),
                          const SizedBox(width: 10),
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(
                                  '本地转换引擎',
                                  style: theme.typography.display.xs,
                                ),
                                const SizedBox(height: 2),
                                Text(
                                  '转换与文件处理全部在设备上完成',
                                  style: theme.typography.body.xs,
                                ),
                              ],
                            ),
                          ),
                          FBadge(
                            variant: FBadgeVariant.secondary,
                            child: const Text('离线转换'),
                          ),
                        ],
                      ),
                      const SizedBox(height: 12),
                      const FDivider(),
                      const SizedBox(height: 12),
                      Row(
                        children: [
                          Expanded(
                            child: Text(
                              '可用移植方向',
                              style: theme.typography.display.xs,
                            ),
                          ),
                          FBadge(
                            variant: FBadgeVariant.secondary,
                            child: Text('${catalog.routes.length} 条路由'),
                          ),
                        ],
                      ),
                      const SizedBox(height: 8),
                      if (catalog.routes.isEmpty)
                        const InfoPanel(message: '当前引擎没有注册可用的转换方向。')
                      else
                        for (final route in catalog.routes) ...[
                          _RouteSummary(catalog: catalog, route: route),
                          const SizedBox(height: 8),
                        ],
                      const InfoPanel(
                        title: '图标以外，暂不处理',
                        message:
                            '壁纸、锁屏、字体和系统 UI 不会移植。动态图标仅转换已登记的映射资源，不做自动重绘；动态行为不保证跨厂商等价。',
                      ),
                      const SizedBox(height: 12),
                      const FDivider(),
                      const SizedBox(height: 12),
                      Text('已注册平台', style: theme.typography.display.xs),
                      const SizedBox(height: 4),
                      for (final platform in catalog.platforms)
                        FItem(
                          prefix: Icon(
                            platform.canRead
                                ? FLucideIcons.fileUp
                                : FLucideIcons.fileDown,
                          ),
                          title: Text(platform.name),
                          subtitle: Text(
                            '${platform.canRead ? '可读取${_modules(platform.readModules)}' : '不支持读取'} · '
                            '${platform.canWrite ? '可写出${_modules(platform.writeModules)}' : '不支持写出'}',
                          ),
                        ),
                      const SizedBox(height: 8),
                      Text('本地引擎与限制', style: theme.typography.display.xs),
                      const SizedBox(height: 8),
                      Wrap(
                        spacing: 6,
                        runSpacing: 6,
                        children: [
                          FBadge(
                            variant: FBadgeVariant.outline,
                            child: Text('输入上限 128 MB'),
                          ),
                          FBadge(
                            variant: FBadgeVariant.outline,
                            child: Text('单任务串行处理'),
                          ),
                          FBadge(
                            variant: FBadgeVariant.outline,
                            child: Text('最多保留 5 个历史任务'),
                          ),
                          FBadge(
                            variant: FBadgeVariant.outline,
                            child: Text('输出保留至手动清理'),
                          ),
                        ],
                      ),
                      const SizedBox(height: 10),
                      Text(
                        '归档在读取前检查路径安全、条目数量、压缩比与解压大小；单个图标先检查尺寸再解码。应用内置一份移植策略作为离线回退，云端同步只更新包名匹配规则，转换引擎与支持方向随应用版本提供。',
                        style: theme.typography.body.xs,
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
        ),
        const SizedBox(height: 12),
        Text(
          '策略与更新清单仅通过 HTTPS 获取；可选加速镜像只用于下载公开文件，应用不会上传你的内容。',
          textAlign: TextAlign.center,
          style: theme.typography.body.xs,
        ),
      ],
    );
  }

  String _modules(List<String> modules) {
    if (modules.isEmpty) return '';
    return '：${modules.map(_moduleName).join('、')}';
  }
}

class _RouteSummary extends StatelessWidget {
  const _RouteSummary({required this.catalog, required this.route});

  final ServiceCatalog catalog;
  final MigrationRoute route;

  @override
  Widget build(BuildContext context) {
    final theme = context.theme;
    final source = catalog.byId(route.source);
    final target = catalog.byId(route.target);
    if (source == null || target == null) return const SizedBox.shrink();
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Row(
          children: [
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(source.name, style: theme.typography.display.xs),
                  if (source.extensions.isNotEmpty) ...[
                    const SizedBox(height: 2),
                    Text(
                      source.extensions.join(' / '),
                      style: theme.typography.body.xs,
                    ),
                  ],
                ],
              ),
            ),
            const Padding(
              padding: EdgeInsets.symmetric(horizontal: 8),
              child: Icon(FLucideIcons.arrowRight),
            ),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(target.name, style: theme.typography.display.xs),
                  if (target.outputExtension.isNotEmpty) ...[
                    const SizedBox(height: 2),
                    Text(
                      target.outputExtension,
                      style: theme.typography.body.xs,
                    ),
                  ],
                ],
              ),
            ),
          ],
        ),
        const SizedBox(height: 10),
        Wrap(
          spacing: 6,
          runSpacing: 6,
          children: [
            for (final module in route.modules)
              FBadge(
                variant: FBadgeVariant.secondary,
                child: Text(_moduleName(module)),
              ),
          ],
        ),
      ],
    );
  }
}

String _moduleName(String id) {
  return switch (id) {
    'icons' => '图标',
    'dynamic_icons' => '动态图标',
    'wallpapers' => '壁纸',
    'lockscreen' => '锁屏',
    'system_ui' => '系统 UI',
    _ => id,
  };
}
