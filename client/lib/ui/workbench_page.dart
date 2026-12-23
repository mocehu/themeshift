import 'package:flutter/widgets.dart';
import 'package:forui/forui.dart';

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
  final Set<int> _expandedSections = {};

  @override
  void dispose() {
    _scrollController.dispose();
    super.dispose();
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

  @override
  Widget build(BuildContext context) {
    final c = widget.controller;
    final theme = context.theme;
    final enabled = !c.isLocked;
    final lockedMessage = c.deleting
        ? '正在清理任务文件，请稍候…'
        : c.isRunning
        ? '当前任务正在本机处理中。完成或清理后，才能创建新的移植任务。'
        : '正在准备本地任务目录，请稍候…';

    return PageScroll(
      controller: _scrollController,
      children: [
        Text('图标移植', style: theme.typography.display.xl),
        const SizedBox(height: 4),
        Text('选择小米主题，生成荣耀图标包。', style: theme.typography.body.sm),
        const SizedBox(height: 16),
        if (c.isLocked) ...[
          InfoPanel(
            message: lockedMessage,
            action: FButton(
              variant: FButtonVariant.ghost,
              size: FButtonSizeVariant.sm,
              onPress: () => c.selectTab(1),
              child: const Text('查看任务'),
            ),
          ),
        ] else ...[
          if (c.selectedFile == null)
            _FilePickerCard(controller: c)
          else
            _SelectedFileCard(
              controller: c,
              enabled: enabled,
              onPick: c.pickFile,
              onRemove: c.removeFile,
            ),
          if (c.fileError != null) ...[
            const SizedBox(height: 12),
            InfoPanel(message: c.fileError!, destructive: true),
          ],
          if (c.selectedFile == null) ...[
            const SizedBox(height: 12),
            _SourceSiteRow(onOpen: _openSourceSite),
          ] else ...[
            const SizedBox(height: 12),
            _DirectionFields(controller: c, enabled: enabled),
            if (c.formError != null) ...[
              const SizedBox(height: 12),
              InfoPanel(message: c.formError!, destructive: true),
            ],
            const SizedBox(height: 16),
            FButton(
              key: const Key('submit_job_button'),
              size: FButtonSizeVariant.lg,
              onPress: c.canSubmit ? c.submitJob : null,
              prefix: Icon(
                c.dryRun ? FLucideIcons.search : FLucideIcons.arrowLeftRight,
              ),
              child: Text(c.dryRun ? '开始分析' : '开始移植'),
            ),
            const SizedBox(height: 8),
            Text(
              '文件仅在本机处理，移植策略会自动同步。',
              textAlign: TextAlign.center,
              style: theme.typography.body.xs,
            ),
            const SizedBox(height: 16),
            _OptionsSection(
              controller: c,
              enabled: enabled,
              expanded: _expandedSections,
              onToggle: (index, expanded) {
                setState(() {
                  if (expanded) {
                    _expandedSections.add(index);
                  } else {
                    _expandedSections.remove(index);
                  }
                });
              },
            ),
          ],
        ],
      ],
    );
  }
}

class _FilePickerCard extends StatelessWidget {
  const _FilePickerCard({required this.controller});

  final ThemeShiftController controller;

  @override
  Widget build(BuildContext context) {
    final theme = context.theme;
    return FCard(
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 28),
        child: Column(
          children: [
            if (controller.checkingFile) ...[
              const FCircularProgress(),
              const SizedBox(height: 12),
              Text('正在检查文件…', style: theme.typography.body.sm),
            ] else ...[
              Icon(FLucideIcons.upload, size: 32, color: theme.colors.primary),
              const SizedBox(height: 12),
              Text(
                '选择小米主题文件',
                textAlign: TextAlign.center,
                style: theme.typography.display.sm,
              ),
              const SizedBox(height: 4),
              Text(
                controller.uploadLimitLabel,
                textAlign: TextAlign.center,
                style: theme.typography.body.xs,
              ),
              const SizedBox(height: 16),
              FButton(
                key: const Key('pick_file_button'),
                onPress: controller.isLocked ? null : controller.pickFile,
                prefix: const Icon(FLucideIcons.folderOpen),
                child: const Text('选择文件'),
              ),
            ],
          ],
        ),
      ),
    );
  }
}

class _SelectedFileCard extends StatelessWidget {
  const _SelectedFileCard({
    required this.controller,
    required this.enabled,
    required this.onPick,
    required this.onRemove,
  });

  final ThemeShiftController controller;
  final bool enabled;
  final VoidCallback onPick;
  final VoidCallback onRemove;

  @override
  Widget build(BuildContext context) {
    final c = controller;
    final file = c.selectedFile!;
    final theme = context.theme;
    return FCard(
      key: const Key('selected_file_card'),
      child: Padding(
        padding: const EdgeInsets.fromLTRB(16, 12, 8, 12),
        child: Row(
          children: [
            Icon(FLucideIcons.fileText, color: theme.colors.primary),
            const SizedBox(width: 10),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    file.name,
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                    style: theme.typography.display.xs,
                  ),
                  const SizedBox(height: 2),
                  Text(
                    '${formatBytes(file.size)} · 已就绪',
                    style: theme.typography.body.xs,
                  ),
                ],
              ),
            ),
            const SizedBox(width: 4),
            FButton.icon(
              key: const Key('replace_file_button'),
              variant: FButtonVariant.ghost,
              onPress: enabled ? onPick : null,
              semanticsLabel: '更换文件',
              child: const Icon(FLucideIcons.refreshCw),
            ),
            FButton.icon(
              key: const Key('remove_file_button'),
              variant: FButtonVariant.ghost,
              onPress: enabled ? onRemove : null,
              semanticsLabel: '移除文件',
              child: const Icon(FLucideIcons.x),
            ),
          ],
        ),
      ),
    );
  }
}

class _DirectionFields extends StatelessWidget {
  const _DirectionFields({required this.controller, required this.enabled});

  final ThemeShiftController controller;
  final bool enabled;

  @override
  Widget build(BuildContext context) {
    final c = controller;
    final direction = c.direction;
    final theme = context.theme;
    final fields = <Widget>[];

    if (c.sourceOptions.length > 1 || direction.ambiguous) {
      fields.add(
        FSelect<String>(
          key: const Key('source_select'),
          label: const Text('源平台'),
          items: {
            '自动识别来源': 'auto',
            for (final platform in c.sourceOptions) platform.name: platform.id,
          },
          control: FSelectControl.lifted(
            value: c.source,
            onChange: (value) {
              if (value != null) c.setSource(value);
            },
          ),
          enabled: enabled && !c.checkingFile,
        ),
      );
    }
    if (direction.targets.length > 1) {
      fields.add(
        FSelect<String>(
          key: const Key('target_select'),
          label: const Text('目标平台'),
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
        ),
      );
    }

    final ready =
        !direction.ambiguous &&
        !direction.mismatch &&
        direction.targets.isNotEmpty;

    if (!ready && fields.isEmpty) {
      return InfoPanel(
        message: direction.hint,
        destructive: direction.mismatch,
      );
    }

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (ready)
          Row(
            children: [
              Icon(FLucideIcons.arrowLeftRight, color: theme.colors.primary),
              const SizedBox(width: 8),
              Expanded(child: Text(direction.summary)),
            ],
          )
        else
          InfoPanel(message: direction.hint, destructive: direction.mismatch),
        if (fields.isNotEmpty) ...[const SizedBox(height: 12), ...fields],
      ],
    );
  }
}

class _SourceSiteRow extends StatelessWidget {
  const _SourceSiteRow({required this.onOpen});

  final VoidCallback onOpen;

  @override
  Widget build(BuildContext context) {
    final theme = context.theme;
    return Wrap(
      alignment: WrapAlignment.center,
      crossAxisAlignment: WrapCrossAlignment.center,
      spacing: 4,
      children: [
        Text('还没有主题文件？', style: theme.typography.body.xs),
        FButton(
          variant: FButtonVariant.ghost,
          size: FButtonSizeVariant.sm,
          mainAxisSize: MainAxisSize.min,
          onPress: onOpen,
          suffix: const Icon(FLucideIcons.externalLink, size: 16),
          child: const Text('前往 mtztheme.com'),
        ),
      ],
    );
  }
}

class _OptionsSection extends StatelessWidget {
  const _OptionsSection({
    required this.controller,
    required this.enabled,
    required this.expanded,
    required this.onToggle,
  });

  final ThemeShiftController controller;
  final bool enabled;
  final Set<int> expanded;
  final void Function(int index, bool expanded) onToggle;

  @override
  Widget build(BuildContext context) {
    final c = controller;
    final theme = context.theme;
    final spec = c.marginSpec;
    final margin = c.iconMargin;
    final fraction = spec == null || margin == null
        ? 0.0
        : ((margin - spec.min) / (spec.max - spec.min)).clamp(0.0, 1.0);

    return FCard(
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 4),
        child: FAccordion(
          // Forui 0.25 resets a managed accordion's visual state when its
          // parent rebuilds. Keep the open sections in this page's state so
          // changing a slider or the dry-run switch does not fold the panel.
          control: FAccordionControl.lifted(
            expanded: expanded.contains,
            onChange: onToggle,
          ),
          children: [
            FAccordionItem(
              title: Row(
                children: [
                  const Expanded(child: Text('图标与输出')),
                  if (margin != null)
                    Text('$margin px', style: theme.typography.body.xs),
                ],
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  if (spec != null && margin != null) ...[
                    FSlider(
                      key: const Key('icon_margin_slider'),
                      control: FSliderControl.liftedContinuous(
                        value: FSliderValue(max: fraction),
                        onChange: (value) {
                          c.setIconMargin(
                            spec.min + value.max * (spec.max - spec.min),
                          );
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
                  FSwitch(
                    key: const Key('dry_run_switch'),
                    value: c.dryRun,
                    onChange: enabled ? c.setDryRun : null,
                    label: const Text('只分析，不生成主题包'),
                    description: const Text('查看映射统计与警告，不提供主题包和映射报告。'),
                    enabled: enabled,
                  ),
                ],
              ),
            ),
            FAccordionItem(
              title: const Text('主题信息'),
              child: KeyedSubtree(
                key: ValueKey('meta_form_${c.formGeneration}'),
                child: _MetadataFields(controller: c, enabled: enabled),
              ),
            ),
          ],
        ),
      ),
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
