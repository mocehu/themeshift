import 'package:flutter/widgets.dart';
import 'package:forui/forui.dart';

import '../core/models.dart';
import '../core/theme_shift_controller.dart';
import 'widgets/forui_common.dart';

class WorkbenchPage extends StatefulWidget {
  const WorkbenchPage({super.key, required this.controller});

  final ThemeShiftController controller;

  @override
  State<WorkbenchPage> createState() => _WorkbenchPageState();
}

class _WorkbenchPageState extends State<WorkbenchPage> {
  final ScrollController _scrollController = ScrollController(
    keepScrollOffset: false,
  );

  @override
  void dispose() {
    _scrollController.dispose();
    super.dispose();
  }

  void _scrollToTop() {
    if (!_scrollController.hasClients) return;
    _scrollController.animateTo(
      0,
      duration: const Duration(milliseconds: 220),
      curve: Curves.easeOutCubic,
    );
  }

  Future<void> _openSourceSite() async {
    final opened = await widget.controller.openSourceSite();
    if (!opened && mounted) {
      showFToast(
        context: context,
        variant: FToastVariant.destructive,
        icon: const Icon(FLucideIcons.circleAlert),
        title: const Text('无法打开浏览器，请手动访问 www.mtztheme.com'),
      );
    }
  }

  void _next() {
    widget.controller.nextStep();
    _scrollToTop();
  }

  void _back() {
    widget.controller.previousStep();
    _scrollToTop();
  }

  void _onStepTap(int index) {
    final controller = widget.controller;
    if (index == 3) {
      controller.selectTab(1);
    } else if (index == 1) {
      if (controller.step == 2) _back();
    } else if (index == 2) {
      if (controller.step == 1) _next();
    }
  }

  @override
  Widget build(BuildContext context) {
    final controller = widget.controller;
    final theme = context.theme;
    final lockedMessage = controller.deleting
        ? '正在清理本地任务文件，请稍候…'
        : controller.isRunning
        ? '当前任务正在本机处理中。完成或清理后，才能创建新的移植任务。'
        : '正在准备本地任务目录，请稍候…';

    return PageScroll(
      controller: _scrollController,
      children: [
        PageHeading(
          eyebrow: 'ICON MIGRATION WORKSPACE',
          title: '图标移植工作台',
          subtitle: '上传源主题，选择目标平台。所有转换都在本机完成。',
          trailing: FBadge(
            variant: FBadgeVariant.secondary,
            child: const Text('仅图标模块'),
          ),
        ),
        const SizedBox(height: 12),
        if (controller.isLocked) ...[
          InfoPanel(
            message: lockedMessage,
            action: FButton(
              variant: FButtonVariant.ghost,
              size: FButtonSizeVariant.sm,
              onPress: () => controller.selectTab(1),
              child: const Text('查看任务'),
            ),
          ),
          const SizedBox(height: 12),
        ],
        FCard(
          child: Padding(
            padding: const EdgeInsets.all(16),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Text('创建移植任务', style: theme.typography.display.md),
                const SizedBox(height: 10),
                StepSelector(
                  currentStep: controller.step,
                  onStepTap: _onStepTap,
                ),
                const SizedBox(height: 12),
                const FDivider(),
                const SizedBox(height: 16),
                if (controller.step == 1)
                  _FileStep(
                    controller: controller,
                    onPick: controller.pickFile,
                    onOpenSite: _openSourceSite,
                    onNext: _next,
                  )
                else
                  _SettingsStep(controller: controller, onBack: _back),
              ],
            ),
          ),
        ),
        const AppFooter(),
      ],
    );
  }
}

class _FileStep extends StatelessWidget {
  const _FileStep({
    required this.controller,
    required this.onPick,
    required this.onOpenSite,
    required this.onNext,
  });

  final ThemeShiftController controller;
  final VoidCallback onPick;
  final VoidCallback onOpenSite;
  final VoidCallback onNext;

  @override
  Widget build(BuildContext context) {
    final c = controller;
    final theme = context.theme;
    final enabled = !c.isLocked;
    final direction = c.direction;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        SectionHeading(
          number: '01',
          title: '选择源主题',
          subtitle: c.uploadLimitLabel,
        ),
        const SizedBox(height: 10),
        if (c.selectedFile != null)
          _SelectedFileCard(
            file: c.selectedFile!,
            enabled: enabled,
            onReplace: onPick,
            onRemove: c.removeFile,
          )
        else
          FCard(
            child: Padding(
              padding: const EdgeInsets.all(16),
              child: Column(
                children: [
                  if (c.checkingFile) ...[
                    const FCircularProgress(),
                    const SizedBox(height: 10),
                    Text('正在检查文件…', style: theme.typography.body.sm),
                  ] else ...[
                    Icon(
                      FLucideIcons.upload,
                      size: 32,
                      color: theme.colors.primary,
                    ),
                    const SizedBox(height: 8),
                    Text('选择你的小米主题', style: theme.typography.display.sm),
                    const SizedBox(height: 4),
                    Text(
                      '支持 .mtz · 单个文件不超过 128 MB',
                      style: theme.typography.body.xs,
                    ),
                    const SizedBox(height: 12),
                    FButton(
                      key: const Key('pick_file_button'),
                      variant: FButtonVariant.outline,
                      onPress: enabled ? onPick : null,
                      prefix: const Icon(FLucideIcons.folderOpen),
                      child: const Text('从设备选择文件'),
                    ),
                  ],
                ],
              ),
            ),
          ),
        if (c.fileError != null) ...[
          const SizedBox(height: 10),
          InfoPanel(message: c.fileError!, destructive: true),
        ],
        const SizedBox(height: 8),
        Text(
          '扩展名仅用于初步筛选；主题结构、图标与压缩包安全限额仍会在本机解析验证。',
          style: theme.typography.body.xs,
        ),
        Wrap(
          crossAxisAlignment: WrapCrossAlignment.center,
          children: [
            Text('还没有主题文件？', style: theme.typography.body.xs),
            FButton(
              variant: FButtonVariant.ghost,
              size: FButtonSizeVariant.sm,
              mainAxisSize: MainAxisSize.min,
              onPress: onOpenSite,
              suffix: const Icon(FLucideIcons.externalLink, size: 16),
              child: const Text('前往 mtztheme.com'),
            ),
            Text('第三方站点，素材授权由其负责。', style: theme.typography.body.xs),
          ],
        ),
        const SizedBox(height: 8),
        const FDivider(),
        const SizedBox(height: 16),
        const SectionHeading(
          number: '02',
          title: '确认移植方向',
          subtitle: '选项来自当前内置引擎实际提供的平台与路由',
        ),
        const SizedBox(height: 12),
        LayoutBuilder(
          builder: (context, constraints) {
            final source = FSelect<String>(
              key: const Key('source_select'),
              label: const Text('源平台'),
              items: {
                '自动识别来源': 'auto',
                for (final platform in c.sourceOptions)
                  platform.name: platform.id,
              },
              control: FSelectControl.lifted(
                value: c.source,
                onChange: (value) {
                  if (value != null) c.setSource(value);
                },
              ),
              enabled: enabled && !c.checkingFile,
            );
            final target = FSelect<String>(
              key: const Key('target_select'),
              label: Row(
                children: [
                  const Text('目标平台'),
                  const SizedBox(width: 8),
                  FBadge(
                    variant: FBadgeVariant.secondary,
                    child: const Text('必选'),
                  ),
                ],
              ),
              hint: direction.ambiguous ? '请先明确选择源平台' : '请选择目标平台',
              items: {
                for (final platform in direction.targets)
                  '${platform.name}${platform.outputExtension.isNotEmpty ? ' · ${platform.outputExtension}' : ''}':
                      platform.id,
              },
              control: FSelectControl.lifted(
                value: direction.targets.any((item) => item.id == c.target)
                    ? c.target
                    : null,
                onChange: (value) {
                  if (value != null) c.setTarget(value);
                },
              ),
              enabled:
                  enabled &&
                  !c.checkingFile &&
                  !direction.ambiguous &&
                  direction.targets.isNotEmpty,
            );
            if (constraints.maxWidth >= 560) {
              return Row(
                crossAxisAlignment: CrossAxisAlignment.end,
                children: [
                  Expanded(child: source),
                  const Padding(
                    padding: EdgeInsets.symmetric(horizontal: 8),
                    child: Icon(FLucideIcons.arrowRight),
                  ),
                  Expanded(child: target),
                ],
              );
            }
            return Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                source,
                const Padding(
                  padding: EdgeInsets.symmetric(vertical: 4),
                  child: Icon(FLucideIcons.arrowDown),
                ),
                target,
              ],
            );
          },
        ),
        const SizedBox(height: 8),
        Text(direction.hint, style: theme.typography.body.xs),
        const SizedBox(height: 10),
        FAlert(
          icon: const Icon(FLucideIcons.arrowLeftRight),
          title: Text(direction.summary),
          subtitle: const Text('图标 · 已登记动态图标'),
        ),
        const SizedBox(height: 16),
        _StepFooter(
          hint: c.fileStepHint,
          button: FButton(
            key: const Key('next_step_button'),
            onPress: enabled && c.canContinueFromFile ? onNext : null,
            suffix: const Icon(FLucideIcons.arrowRight),
            child: const Text('下一步：图标设置'),
          ),
        ),
      ],
    );
  }
}

class _SelectedFileCard extends StatelessWidget {
  const _SelectedFileCard({
    required this.file,
    required this.enabled,
    required this.onReplace,
    required this.onRemove,
  });

  final SelectedThemeFile file;
  final bool enabled;
  final VoidCallback onReplace;
  final VoidCallback onRemove;

  @override
  Widget build(BuildContext context) {
    final theme = context.theme;
    return FCard(
      key: const Key('selected_file_card'),
      child: Padding(
        padding: const EdgeInsets.all(12),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                const Icon(FLucideIcons.fileText),
                const SizedBox(width: 10),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        file.name,
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                      ),
                      const SizedBox(height: 2),
                      Text(
                        '${formatBytes(file.size)} · 已就绪',
                        style: theme.typography.body.xs,
                      ),
                    ],
                  ),
                ),
                FButton.icon(
                  key: const Key('remove_file_button'),
                  variant: FButtonVariant.ghost,
                  onPress: enabled ? onRemove : null,
                  child: const Icon(FLucideIcons.x),
                ),
              ],
            ),
            FButton(
              key: const Key('replace_file_button'),
              variant: FButtonVariant.ghost,
              size: FButtonSizeVariant.sm,
              mainAxisSize: MainAxisSize.min,
              onPress: enabled ? onReplace : null,
              prefix: const Icon(FLucideIcons.refreshCw, size: 16),
              child: const Text('更换文件'),
            ),
          ],
        ),
      ),
    );
  }
}

class _StepFooter extends StatelessWidget {
  const _StepFooter({required this.hint, required this.button});

  final String hint;
  final Widget button;

  @override
  Widget build(BuildContext context) {
    final hintText = Text(hint, style: context.theme.typography.body.xs);
    return LayoutBuilder(
      builder: (context, constraints) {
        if (constraints.maxWidth >= 540) {
          return Row(
            children: [
              Expanded(child: hintText),
              const SizedBox(width: 12),
              button,
            ],
          );
        }
        return Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [hintText, const SizedBox(height: 8), button],
        );
      },
    );
  }
}

class _SettingsStep extends StatelessWidget {
  const _SettingsStep({required this.controller, required this.onBack});

  final ThemeShiftController controller;
  final VoidCallback onBack;

  @override
  Widget build(BuildContext context) {
    final c = controller;
    final theme = context.theme;
    final enabled = !c.isLocked;
    final spec = c.marginSpec;
    final margin = c.iconMargin;
    final metadataNumber = spec != null ? '04' : '03';
    final fraction = spec == null
        ? 0.0
        : ((margin! - spec.min) / (spec.max - spec.min)).clamp(0.0, 1.0);

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (spec != null && margin != null) ...[
          SectionHeading(
            number: '03',
            title: '图标边距',
            subtitle: '控制图标内容区与画布边缘的留白',
            trailing: FBadge(
              variant: FBadgeVariant.secondary,
              child: Text('$margin px'),
            ),
          ),
          const SizedBox(height: 8),
          FSlider(
            key: const Key('icon_margin_slider'),
            control: FSliderControl.liftedContinuous(
              value: FSliderValue(max: fraction),
              onChange: (value) {
                c.setIconMargin(spec.min + value.max * (spec.max - spec.min));
              },
            ),
            label: Text(
              spec.canvas != null
                  ? '画布 ${spec.canvas} px · 内容区 ${spec.canvas! - margin * 2} px'
                  : '边距越大，图标越小、留白越多',
            ),
            description: const Text('边距越大图标越小；过小可能被系统圆角裁切。'),
            enabled: enabled,
          ),
          const SizedBox(height: 4),
          Text(
            '${spec.min} px — ${spec.max} px',
            style: theme.typography.body.xs,
          ),
          const SizedBox(height: 12),
          const FDivider(),
          const SizedBox(height: 12),
        ],
        FAccordion(
          children: [
            FAccordionItem(
              title: Row(
                children: [
                  Text('主题信息', style: theme.typography.display.sm),
                  const SizedBox(width: 8),
                  FBadge(
                    variant: FBadgeVariant.secondary,
                    child: Text(metadataNumber),
                  ),
                ],
              ),
              child: KeyedSubtree(
                key: ValueKey('meta_form_${c.formGeneration}'),
                child: _MetadataFields(controller: c, enabled: enabled),
              ),
            ),
          ],
        ),
        const SizedBox(height: 12),
        FSwitch(
          key: const Key('dry_run_switch'),
          value: c.dryRun,
          onChange: enabled ? c.setDryRun : null,
          label: const Text('只分析，不生成主题包'),
          description: const Text('查看映射统计与警告，不提供主题包和映射报告。'),
          enabled: enabled,
        ),
        const SizedBox(height: 12),
        FItem(
          prefix: Icon(FLucideIcons.shieldCheck),
          title: Text('文件本地处理，策略自动同步'),
          subtitle: Text(
            '所有转换都在本机完成，文件不会上传到任何服务器；仅移植匹配策略会通过 HTTPS 从云端更新。mtztheme.com 为外部链接。',
          ),
        ),
        if (c.formError != null) ...[
          const SizedBox(height: 12),
          InfoPanel(message: c.formError!, destructive: true),
        ],
        const SizedBox(height: 14),
        FButton(
          key: const Key('submit_job_button'),
          size: FButtonSizeVariant.lg,
          onPress: enabled && c.canSubmit ? c.submitJob : null,
          prefix: Icon(
            c.dryRun ? FLucideIcons.search : FLucideIcons.arrowLeftRight,
          ),
          suffix: const Icon(FLucideIcons.arrowRight),
          child: Text(c.dryRun ? '开始分析' : '开始移植'),
        ),
        const SizedBox(height: 8),
        LayoutBuilder(
          builder: (context, constraints) {
            final back = FButton(
              key: const Key('back_step_button'),
              variant: FButtonVariant.ghost,
              size: FButtonSizeVariant.sm,
              onPress: enabled ? onBack : null,
              prefix: const Icon(FLucideIcons.arrowLeft, size: 16),
              child: const Text('返回上一步'),
            );
            final hint = Text(
              '按需调整图标边距与主题信息，然后开始移植。',
              style: theme.typography.body.xs,
            );
            if (constraints.maxWidth >= 520) {
              return Row(
                children: [
                  back,
                  const SizedBox(width: 8),
                  Expanded(child: hint),
                ],
              );
            }
            return Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [back, const SizedBox(height: 4), hint],
            );
          },
        ),
      ],
    );
  }
}

class _MetadataFields extends StatefulWidget {
  const _MetadataFields({required this.controller, required this.enabled});

  final ThemeShiftController controller;
  final bool enabled;

  @override
  State<_MetadataFields> createState() => _MetadataFieldsState();
}

class _MetadataFieldsState extends State<_MetadataFields> {
  static const _fields = [
    (key: 'title', label: '主题名称', hint: '保留源主题名称', maxLength: 200, maxLines: 1),
    (
      key: 'titleEn',
      label: '英文名称',
      hint: '保留源主题英文名称',
      maxLength: 200,
      maxLines: 1,
    ),
    (
      key: 'designer',
      label: '设计师 / 作者',
      hint: '保留源主题作者',
      maxLength: 200,
      maxLines: 1,
    ),
    (
      key: 'version',
      label: '版本号',
      hint: '保留源主题版本号',
      maxLength: 200,
      maxLines: 1,
    ),
    (
      key: 'briefInfo',
      label: '主题简介',
      hint: '保留源主题简介',
      maxLength: 2000,
      maxLines: 3,
    ),
    (
      key: 'briefInfoEn',
      label: '英文简介',
      hint: '保留源主题英文简介',
      maxLength: 2000,
      maxLines: 3,
    ),
  ];

  late final Map<String, TextEditingController> _controllers;

  @override
  void initState() {
    super.initState();
    _controllers = {
      for (final field in _fields)
        field.key: TextEditingController(
          text: widget.controller.metadata[field.key] ?? '',
        ),
    };
  }

  @override
  void dispose() {
    for (final controller in _controllers.values) {
      controller.dispose();
    }
    super.dispose();
  }

  Widget _field(
    ({String key, String label, String hint, int maxLength, int maxLines})
    field,
  ) {
    final testKey = switch (field.key) {
      'title' => 'title',
      'titleEn' => 'title_en',
      'designer' => 'designer',
      'version' => 'version',
      'briefInfo' => 'brief',
      'briefInfoEn' => 'brief_en',
      _ => field.key,
    };
    return FTextField(
      key: Key('metadata_$testKey'),
      control: FTextFieldControl.managed(
        controller: _controllers[field.key],
        onChange: (value) =>
            widget.controller.setMetadata(field.key, value.text),
      ),
      label: Text(field.label),
      hint: field.hint,
      maxLength: field.maxLength,
      maxLines: field.maxLines,
      enabled: widget.enabled,
    );
  }

  Widget _pair(Widget first, Widget second) {
    return LayoutBuilder(
      builder: (context, constraints) {
        if (constraints.maxWidth >= 540) {
          return Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Expanded(child: first),
              const SizedBox(width: 12),
              Expanded(child: second),
            ],
          );
        }
        return Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [first, const SizedBox(height: 12), second],
        );
      },
    );
  }

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        _pair(_field(_fields[0]), _field(_fields[1])),
        const SizedBox(height: 12),
        _pair(_field(_fields[2]), _field(_fields[3])),
        const SizedBox(height: 12),
        _field(_fields[4]),
        const SizedBox(height: 12),
        _field(_fields[5]),
      ],
    );
  }
}
