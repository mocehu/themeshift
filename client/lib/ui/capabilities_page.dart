import 'package:flutter/widgets.dart';
import 'package:forui/forui.dart';

import '../core/models.dart';
import '../core/theme_shift_controller.dart';
import 'widgets/forui_common.dart';

class CapabilitiesPage extends StatefulWidget {
  const CapabilitiesPage({super.key, required this.controller});

  final ThemeShiftController controller;

  @override
  State<CapabilitiesPage> createState() => _CapabilitiesPageState();
}

class _CapabilitiesPageState extends State<CapabilitiesPage> {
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
    final theme = context.theme;
    final catalog = widget.controller.catalog;
    return PageScroll(
      controller: _scrollController,
      children: [
        const PageHeading(
          eyebrow: 'LOCAL ENGINE CAPABILITIES',
          title: '平台能力',
          subtitle: '当前内置的离线转换引擎与支持方向。没有账号，也没有远程服务。',
        ),
        const SizedBox(height: 12),
        FCard(
          child: Padding(
            padding: const EdgeInsets.all(16),
            child: Row(
              children: [
                const Icon(FLucideIcons.cpu),
                const SizedBox(width: 10),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text('本地转换引擎', style: theme.typography.display.xs),
                      const SizedBox(height: 2),
                      Text('无需联网，文件不离开设备', style: theme.typography.body.xs),
                    ],
                  ),
                ),
                FBadge(
                  variant: FBadgeVariant.secondary,
                  child: const Text('离线可用'),
                ),
              ],
            ),
          ),
        ),
        const SizedBox(height: 16),
        Row(
          children: [
            Expanded(child: Text('可用移植方向', style: theme.typography.display.sm)),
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
            _RouteCard(catalog: catalog, route: route),
            const SizedBox(height: 8),
          ],
        const SizedBox(height: 8),
        const InfoPanel(
          title: '图标以外，暂不处理',
          message: '壁纸、锁屏、字体和系统 UI 不会移植。动态图标仅转换已登记的映射资源，不做自动重绘；动态行为不保证跨厂商等价。',
        ),
        const SizedBox(height: 16),
        Text('已注册平台', style: theme.typography.display.sm),
        const SizedBox(height: 8),
        FCard(
          child: Column(
            children: [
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
            ],
          ),
        ),
        const SizedBox(height: 16),
        Text('本地引擎与限制', style: theme.typography.display.sm),
        const SizedBox(height: 8),
        FCard(
          child: Padding(
            padding: const EdgeInsets.all(14),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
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
                  '归档在读取前检查路径安全、条目数量、压缩比与解压大小；单个图标先检查尺寸再解码。所有平台知识来自随应用内置的映射数据，不展示未实现的品牌或反向方向。',
                  style: theme.typography.body.xs,
                ),
              ],
            ),
          ),
        ),
        const AppFooter(),
      ],
    );
  }

  String _modules(List<String> modules) {
    if (modules.isEmpty) return '';
    return '：${modules.map(_moduleName).join('、')}';
  }
}

class _RouteCard extends StatelessWidget {
  const _RouteCard({required this.catalog, required this.route});

  final ServiceCatalog catalog;
  final MigrationRoute route;

  @override
  Widget build(BuildContext context) {
    final theme = context.theme;
    final source = catalog.byId(route.source);
    final target = catalog.byId(route.target);
    if (source == null || target == null) return const SizedBox.shrink();
    return FCard(
      child: Padding(
        padding: const EdgeInsets.all(14),
        child: Column(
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
        ),
      ),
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
