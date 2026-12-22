import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';
import 'package:forui/forui.dart';

import '../core/models.dart';
import '../core/theme_shift_controller.dart';
import 'widgets/forui_common.dart';

class TaskPage extends StatefulWidget {
  const TaskPage({super.key, required this.controller});

  final ThemeShiftController controller;

  @override
  State<TaskPage> createState() => _TaskPageState();
}

class _TaskPageState extends State<TaskPage> {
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
    final c = widget.controller;
    final job = c.job;
    final status = _StatusPresentation.of(job);
    return PageScroll(
      controller: _scrollController,
      children: [
        PageHeading(
          eyebrow: 'CURRENT TASK',
          title: '任务进度',
          subtitle: '转换在本机后台运行，读取、进度与结果都集中在这里。',
          trailing: FBadge(variant: status.variant, child: Text(status.label)),
        ),
        const SizedBox(height: 12),
        FCard(
          child: Padding(
            padding: const EdgeInsets.all(16),
            child: job == null
                ? _NoCurrentJob(controller: c)
                : _JobView(controller: c, job: job),
          ),
        ),
        const AppFooter(),
      ],
    );
  }
}

class _StatusPresentation {
  const _StatusPresentation(this.label, this.variant, this.icon);

  final String label;
  final FBadgeVariant variant;
  final IconData icon;

  static _StatusPresentation of(JobSnapshot? job) {
    if (job == null) {
      return const _StatusPresentation(
        '尚未开始',
        FBadgeVariant.outline,
        FLucideIcons.clock,
      );
    }
    if (job.isActive) {
      return const _StatusPresentation(
        '处理中',
        FBadgeVariant.primary,
        FLucideIcons.hourglass,
      );
    }
    if (job.isSucceeded) {
      return _StatusPresentation(
        job.dryRun ? '分析完成' : '已完成',
        FBadgeVariant.secondary,
        job.dryRun ? FLucideIcons.search : FLucideIcons.circleCheck,
      );
    }
    return const _StatusPresentation(
      '未能完成',
      FBadgeVariant.destructive,
      FLucideIcons.circleAlert,
    );
  }
}

class _NoCurrentJob extends StatelessWidget {
  const _NoCurrentJob({required this.controller});

  final ThemeShiftController controller;

  @override
  Widget build(BuildContext context) {
    final theme = context.theme;
    final history = controller.history;
    if (history.isEmpty) {
      return Column(
        children: [
          Icon(FLucideIcons.layers, size: 44, color: theme.colors.primary),
          const SizedBox(height: 12),
          Text('还没有进行中的任务', style: theme.typography.display.sm),
          const SizedBox(height: 6),
          Text(
            '选择一个小米主题，几步即可在手机上生成 HONOR 图标包。进度与结果会显示在这里。',
            textAlign: TextAlign.center,
            style: theme.typography.body.sm,
          ),
          const SizedBox(height: 12),
          Wrap(
            alignment: WrapAlignment.center,
            spacing: 6,
            runSpacing: 6,
            children: [
              FBadge(variant: FBadgeVariant.outline, child: Text('读取')),
              FBadge(variant: FBadgeVariant.outline, child: Text('映射')),
              FBadge(variant: FBadgeVariant.outline, child: Text('生成')),
              FBadge(variant: FBadgeVariant.secondary, child: Text('自检')),
            ],
          ),
          const SizedBox(height: 16),
          FButton(
            key: const Key('go_workbench_button'),
            onPress: () => controller.selectTab(0),
            prefix: const Icon(FLucideIcons.plus),
            child: const Text('去创建移植任务'),
          ),
        ],
      );
    }

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Row(
          children: [
            Expanded(
              child: Text('最近完成的任务', style: theme.typography.display.sm),
            ),
            FBadge(
              variant: FBadgeVariant.secondary,
              child: Text(
                '${history.length} / ${LocalEngineLimits.historyLimit}',
              ),
            ),
          ],
        ),
        const SizedBox(height: 6),
        Text(
          '结果只保存在这台设备上。点开可查看统计、再次分享，或移除历史任务。',
          style: theme.typography.body.xs,
        ),
        const SizedBox(height: 10),
        for (final job in history) ...[
          FCard(
            child: FItem(
              prefix: Icon(
                job.dryRun ? FLucideIcons.search : FLucideIcons.circleCheck,
              ),
              title: Text(
                (job.result?.meta.title.isNotEmpty ?? false)
                    ? job.result!.meta.title
                    : job.filename,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
              ),
              subtitle: Text(
                '${job.statusLabel} · ${_formatDate(job.completedAt ?? job.createdAt)}\n'
                '静态图标 ${job.result?.staticIcons ?? 0} · 动态资源 ${job.result?.dynamicAssets ?? 0}',
              ),
              suffix: FButton.icon(
                key: Key('delete_history_${job.id}'),
                variant: FButtonVariant.ghost,
                onPress: () => _confirmDeleteHistory(context, controller, job),
                child: const Icon(FLucideIcons.trash2),
              ),
              onPress: () => controller.openHistoryJob(job.id),
            ),
          ),
          const SizedBox(height: 8),
        ],
        const SizedBox(height: 8),
        FButton(
          key: const Key('new_task_from_history'),
          onPress: () => controller.selectTab(0),
          prefix: const Icon(FLucideIcons.plus),
          child: const Text('开始新移植'),
        ),
      ],
    );
  }
}

class _JobView extends StatelessWidget {
  const _JobView({required this.controller, required this.job});

  final ThemeShiftController controller;
  final JobSnapshot job;

  @override
  Widget build(BuildContext context) {
    final c = controller;
    final theme = context.theme;
    final status = _StatusPresentation.of(job);
    final active = job.isActive;
    final progress = job.progress.clamp(0, 100);
    final note = active
        ? '转换阶段与进度由本机引擎返回，可离开此页，任务会继续在后台处理。'
        : job.isFailed
        ? '任务已结束。请根据错误调整输入后再提交。'
        : job.dryRun
        ? '分析已结束，没有生成主题包或映射报告。'
        : '任务已完成。可分享或另存主题包与映射报告。';

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Icon(status.icon, color: theme.colors.primary),
            const SizedBox(width: 10),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    job.filename.isEmpty ? '当前主题任务' : job.filename,
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                    style: theme.typography.display.sm,
                  ),
                  const SizedBox(height: 2),
                  Text(
                    '${c.platformName(job.source)} → ${c.platformName(job.target)}${job.dryRun ? ' · 只分析' : ''}',
                    style: theme.typography.body.xs,
                  ),
                ],
              ),
            ),
            const SizedBox(width: 8),
            FBadge(variant: status.variant, child: Text(status.label)),
          ],
        ),
        const SizedBox(height: 16),
        Row(
          children: [
            Expanded(
              child: Text(
                job.stage.isEmpty ? job.statusLabel : job.stage,
                style: theme.typography.display.xs,
              ),
            ),
            const SizedBox(width: 8),
            Text('$progress%'),
          ],
        ),
        const SizedBox(height: 8),
        if (active && progress == 0)
          const FProgress()
        else
          FDeterminateProgress(value: progress / 100),
        const SizedBox(height: 8),
        Text(note, style: theme.typography.body.xs),
        if (c.taskNotice != null) ...[
          const SizedBox(height: 12),
          InfoPanel(
            message: c.taskNotice!,
            action: FButton(
              variant: FButtonVariant.ghost,
              size: FButtonSizeVariant.sm,
              onPress: c.clearTaskNotice,
              child: const Text('关闭'),
            ),
          ),
        ],
        if (job.error != null) ...[
          const SizedBox(height: 12),
          InfoPanel(
            destructive: true,
            title: '转换未能完成',
            message:
                '${job.error!.message}${job.error!.code.isNotEmpty ? '（${job.error!.code}）' : ''}',
          ),
        ],
        const SizedBox(height: 14),
        FCard(
          child: Padding(
            padding: const EdgeInsets.all(12),
            child: Column(
              children: [
                Row(
                  children: [
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text('任务编号', style: theme.typography.body.xs),
                          const SizedBox(height: 2),
                          Text(job.id),
                        ],
                      ),
                    ),
                    FButton.icon(
                      variant: FButtonVariant.ghost,
                      onPress: () => _copyJobId(context, job.id),
                      child: const Icon(FLucideIcons.copy),
                    ),
                  ],
                ),
                const SizedBox(height: 8),
                const FDivider(),
                const SizedBox(height: 8),
                Row(
                  children: [
                    Expanded(
                      child: _Fact(
                        label: '创建时间',
                        value: _formatDate(job.createdAt),
                      ),
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: _Fact(
                        label: job.completedAt != null ? '完成时间' : '处理方式',
                        value: job.completedAt != null
                            ? _formatDate(job.completedAt)
                            : (job.dryRun ? '只分析' : '本机离线'),
                      ),
                    ),
                  ],
                ),
              ],
            ),
          ),
        ),
        if (job.result != null) ...[
          const SizedBox(height: 4),
          _ResultView(controller: c, job: job, result: job.result!),
        ],
        if (!active) ...[
          const SizedBox(height: 16),
          const FDivider(),
          const SizedBox(height: 12),
          Wrap(
            spacing: 8,
            runSpacing: 8,
            alignment: WrapAlignment.spaceBetween,
            crossAxisAlignment: WrapCrossAlignment.center,
            children: [
              FButton(
                key: const Key('delete_job_button'),
                variant: FButtonVariant.destructive,
                size: FButtonSizeVariant.sm,
                onPress: c.deleting
                    ? null
                    : () => _confirmDeleteJob(context, c),
                prefix: c.deleting
                    ? const FCircularProgress(
                        size: FCircularProgressSizeVariant.sm,
                      )
                    : const Icon(FLucideIcons.trash2, size: 16),
                child: Text(c.deleting ? '正在清理…' : '清理任务文件'),
              ),
              FButton(
                key: const Key('new_task_button'),
                size: FButtonSizeVariant.sm,
                onPress: c.deleting ? null : c.newTask,
                prefix: const Icon(FLucideIcons.plus, size: 16),
                child: const Text('新建任务'),
              ),
            ],
          ),
        ],
      ],
    );
  }
}

class _Fact extends StatelessWidget {
  const _Fact({required this.label, required this.value});

  final String label;
  final String value;

  @override
  Widget build(BuildContext context) {
    final theme = context.theme;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(label, style: theme.typography.body.xs),
        const SizedBox(height: 2),
        Text(value),
      ],
    );
  }
}

class _ResultView extends StatelessWidget {
  const _ResultView({
    required this.controller,
    required this.job,
    required this.result,
  });

  final ThemeShiftController controller;
  final JobSnapshot job;
  final ConversionResult result;

  @override
  Widget build(BuildContext context) {
    final theme = context.theme;
    final meta = result.meta;
    final validation = result.validation;
    final warnings = result.warnings;
    final summary = StringBuffer(
      '静态图标 ${_formatCount(result.staticIcons)} · 动态资源 ${_formatCount(result.dynamicAssets)}',
    );
    if (result.iconMargin != null) {
      summary.write(' · 图标边距 ${result.iconMargin} px');
    }
    final artifacts = [
      for (final kind in const ['theme', 'report'])
        if (result.artifactFor(kind) != null) result.artifactFor(kind)!,
    ];
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        const SizedBox(height: 12),
        const FDivider(),
        const SizedBox(height: 14),
        Row(
          children: [
            Icon(
              job.dryRun ? FLucideIcons.fileSearch : FLucideIcons.circleCheck,
              color: theme.colors.primary,
            ),
            const SizedBox(width: 8),
            Text(
              job.dryRun ? '分析结果' : '移植结果',
              style: theme.typography.display.sm,
            ),
          ],
        ),
        if (meta.title.isNotEmpty) ...[
          const SizedBox(height: 6),
          Text(meta.title, style: theme.typography.display.md),
        ],
        const SizedBox(height: 12),
        LayoutBuilder(
          builder: (context, constraints) {
            final columns = constraints.maxWidth >= 560 ? 4 : 2;
            final width = (constraints.maxWidth - 8 * (columns - 1)) / columns;
            return Wrap(
              spacing: 8,
              runSpacing: 8,
              children: [
                _StatTile(
                  width: width,
                  label: '系统映射',
                  value: _formatCount(result.stats.mapped),
                ),
                _StatTile(
                  width: width,
                  label: '直接保留',
                  value: _formatCount(result.stats.passthrough),
                ),
                _StatTile(
                  width: width,
                  label: '已跳过',
                  value: _formatCount(result.stats.skipped),
                ),
                _StatTile(
                  width: width,
                  label: '动态映射',
                  value: _formatCount(result.stats.dynamic),
                ),
              ],
            );
          },
        ),
        const SizedBox(height: 8),
        Text(summary.toString(), style: theme.typography.body.xs),
        if (meta.nonEmptyFields.isNotEmpty) ...[
          const SizedBox(height: 10),
          FAccordion(
            children: [
              FAccordionItem(
                title: Text('主题信息', style: theme.typography.display.xs),
                child: _MetadataResult(meta: meta),
              ),
            ],
          ),
        ],
        if (validation != null) ...[
          const SizedBox(height: 12),
          InfoPanel(
            destructive: !validation.ok,
            icon: validation.ok
                ? FLucideIcons.shieldCheck
                : FLucideIcons.triangleAlert,
            title: validation.ok ? '输出自校验通过' : '输出自校验需注意',
            message: validation.summary.isEmpty
                ? (validation.ok ? '主题包已通过本地校验。' : '输出自校验存在需要注意的项目。')
                : validation.summary.join('\n'),
          ),
        ],
        if (warnings.isNotEmpty) ...[
          const SizedBox(height: 12),
          FAlert(
            icon: const Icon(FLucideIcons.triangleAlert),
            title: Text('注意事项 · ${warnings.length}'),
            subtitle: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                for (final warning in warnings)
                  Padding(
                    padding: const EdgeInsets.only(bottom: 4),
                    child: Text('• $warning'),
                  ),
              ],
            ),
          ),
        ],
        if (job.dryRun) ...[
          const SizedBox(height: 12),
          const InfoPanel(
            icon: FLucideIcons.search,
            message: '本次为只分析模式：未生成主题包或映射报告，也不执行输出包自校验。取消“只分析”后可新建移植任务。',
          ),
        ] else if (job.isSucceeded) ...[
          const SizedBox(height: 14),
          if (artifacts.isEmpty)
            const InfoPanel(
              message: '本机引擎没有返回可用的输出文件，请保留任务编号并重新转换。',
              icon: FLucideIcons.circleAlert,
            )
          else
            for (final artifact in artifacts) ...[
              _ArtifactTile(
                controller: controller,
                artifact: artifact,
                onShare: () =>
                    _shareArtifact(context, controller, artifact.kind),
              ),
              const SizedBox(height: 8),
            ],
          Text(
            '输出先保存在应用专属目录。点“分享 / 另存”可通过系统面板保存到文件管理器、网盘，或发送给主题管理器。',
            style: theme.typography.body.xs,
          ),
        ],
      ],
    );
  }
}

class _StatTile extends StatelessWidget {
  const _StatTile({
    required this.width,
    required this.label,
    required this.value,
  });

  final double width;
  final String label;
  final String value;

  @override
  Widget build(BuildContext context) {
    final theme = context.theme;
    return SizedBox(
      width: width,
      child: FCard(
        child: Padding(
          padding: const EdgeInsets.all(12),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(label, style: theme.typography.body.xs),
              const SizedBox(height: 4),
              Text(value, style: theme.typography.display.md),
            ],
          ),
        ),
      ),
    );
  }
}

class _MetadataResult extends StatelessWidget {
  const _MetadataResult({required this.meta});

  final ThemeMeta meta;

  static const _labels = {
    'title': '主题名称',
    'title_en': '英文名称',
    'designer': '作者',
    'version': '版本号',
    'brief_info': '简介',
    'brief_info_en': '英文简介',
  };

  @override
  Widget build(BuildContext context) {
    final theme = context.theme;
    final entries = meta.nonEmptyFields.entries.toList();
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        for (final entry in entries)
          Padding(
            padding: const EdgeInsets.only(bottom: 8),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                SizedBox(
                  width: 72,
                  child: Text(
                    _labels[entry.key] ?? entry.key,
                    style: theme.typography.body.xs,
                  ),
                ),
                const SizedBox(width: 8),
                Expanded(child: Text(entry.value)),
              ],
            ),
          ),
      ],
    );
  }
}

class _ArtifactTile extends StatelessWidget {
  const _ArtifactTile({
    required this.controller,
    required this.artifact,
    required this.onShare,
  });

  final ThemeShiftController controller;
  final ArtifactInfo artifact;
  final VoidCallback onShare;

  @override
  Widget build(BuildContext context) {
    final theme = context.theme;
    final primary = artifact.kind == 'theme';
    final label = primary ? '主题包' : '映射报告';
    return FCard(
      child: Padding(
        padding: const EdgeInsets.all(12),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Icon(primary ? FLucideIcons.download : FLucideIcons.fileText),
                const SizedBox(width: 10),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(label, style: theme.typography.display.xs),
                      const SizedBox(height: 2),
                      Text(
                        artifact.filename,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: theme.typography.body.xs,
                      ),
                      const SizedBox(height: 2),
                      Text(
                        '${formatBytes(artifact.size)} · 已生成到本机',
                        style: theme.typography.body.xs,
                      ),
                    ],
                  ),
                ),
              ],
            ),
            const SizedBox(height: 10),
            FButton(
              key: Key('share_${artifact.kind}_button'),
              variant: primary
                  ? FButtonVariant.primary
                  : FButtonVariant.outline,
              onPress: onShare,
              prefix: const Icon(FLucideIcons.share2, size: 18),
              child: Text(primary ? '分享 / 另存主题包' : '分享 / 另存报告'),
            ),
          ],
        ),
      ),
    );
  }
}

// ---------------------------------------------------------------------------
// Dialogs and helpers

Future<void> _shareArtifact(
  BuildContext context,
  ThemeShiftController controller,
  String kind,
) async {
  final ok = await controller.shareArtifact(kind);
  if (!ok && context.mounted) {
    showFToast(
      context: context,
      variant: FToastVariant.destructive,
      icon: const Icon(FLucideIcons.circleAlert),
      title: Text(controller.taskNotice ?? '无法打开系统分享面板，请稍后重试。'),
    );
  }
}

Future<void> _copyJobId(BuildContext context, String id) async {
  await Clipboard.setData(ClipboardData(text: id));
  if (context.mounted) {
    showFToast(
      context: context,
      icon: const Icon(FLucideIcons.check),
      title: const Text('任务编号已复制'),
    );
  }
}

Future<void> _confirmDeleteJob(
  BuildContext context,
  ThemeShiftController controller,
) async {
  final confirmed = await _confirmDestructiveAction(
    context,
    title: '清理任务文件？',
    message: '清理将删除本机的主题包、映射报告与任务记录，无法恢复。确定继续吗？',
    confirmLabel: '确认清理',
  );
  if (!confirmed || !context.mounted) return;
  final ok = await controller.deleteJob();
  if (ok && context.mounted) {
    showFToast(
      context: context,
      icon: const Icon(FLucideIcons.check),
      title: const Text('任务文件已清理'),
    );
  }
}

Future<void> _confirmDeleteHistory(
  BuildContext context,
  ThemeShiftController controller,
  JobSnapshot job,
) async {
  final title = (job.result?.meta.title.isNotEmpty ?? false)
      ? job.result!.meta.title
      : job.filename;
  final confirmed = await _confirmDestructiveAction(
    context,
    title: '移除历史任务？',
    message: '将移除“$title”的本机主题包、映射报告与历史记录，无法恢复。',
    confirmLabel: '确认移除',
  );
  if (confirmed) {
    await controller.deleteHistoryJob(job.id);
  }
}

/// Shows a Forui confirmation dialog using the stock adaptive dialog layout.
///
/// The title and body inherit [FDialogStyle.titleTextStyle] and
/// [FDialogStyle.bodyTextStyle]; only spacing and the primary-first action
/// order follow Forui's documented touch/desktop dialog examples.
Future<bool> _confirmDestructiveAction(
  BuildContext context, {
  required String title,
  required String message,
  required String confirmLabel,
}) async {
  final confirmed = await showFDialog<bool>(
    context: context,
    builder: (dialogContext, style, animation) {
      FButton confirm() => FButton(
        variant: FButtonVariant.destructive,
        size: FButtonSizeVariant.sm,
        onPress: () => Navigator.of(dialogContext).pop(true),
        child: Text(confirmLabel),
      );

      FButton cancel() => FButton(
        variant: FButtonVariant.outline,
        size: FButtonSizeVariant.sm,
        onPress: () => Navigator.of(dialogContext).pop(false),
        child: const Text('取消'),
      );

      Widget heading(BuildContext context, FDialogStyle style) {
        final touch = context.platformVariant.touch;
        return Padding(
          padding: touch
              ? const EdgeInsets.only(left: 8, right: 8, bottom: 9)
              : const EdgeInsets.only(left: 8, right: 8, bottom: 5),
          child: DefaultTextStyle.merge(
            style: style.titleTextStyle,
            child: Text(title),
          ),
        );
      }

      Widget body(BuildContext context, FDialogStyle style) {
        final touch = context.platformVariant.touch;
        return Flexible(
          child: Padding(
            padding: touch
                ? const EdgeInsets.only(left: 8, right: 8, bottom: 20)
                : const EdgeInsets.only(left: 8, right: 8, bottom: 16),
            child: DefaultTextStyle.merge(
              style: style.bodyTextStyle,
              child: Text(message),
            ),
          ),
        );
      }

      return FDialog.adaptive(
        animation: animation,
        semanticsLabel: title,
        verticalBuilder: (context, style) {
          final touch = context.platformVariant.touch;
          return Padding(
            padding: touch
                ? const EdgeInsets.symmetric(horizontal: 16, vertical: 18)
                : const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                heading(context, style),
                body(context, style),
                Column(
                  mainAxisSize: MainAxisSize.min,
                  spacing: touch ? 10 : 8,
                  children: [confirm(), cancel()],
                ),
              ],
            ),
          );
        },
        horizontalBuilder: (context, style) {
          final touch = context.platformVariant.touch;
          final actions = [confirm(), cancel()];
          return Padding(
            padding: touch
                ? const EdgeInsets.symmetric(horizontal: 16, vertical: 18)
                : const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                heading(context, style),
                body(context, style),
                Row(
                  mainAxisAlignment: MainAxisAlignment.end,
                  spacing: touch ? 10 : 8,
                  children: [
                    for (final action in actions)
                      if (touch) Expanded(child: action) else action,
                  ],
                ),
              ],
            ),
          );
        },
      );
    },
  );
  return confirmed ?? false;
}

String _formatDate(DateTime? value) {
  if (value == null) return '—';
  final local = value.toLocal();
  String two(int number) => number.toString().padLeft(2, '0');
  return '${two(local.month)}-${two(local.day)} ${two(local.hour)}:${two(local.minute)}';
}

String _formatCount(int? value) {
  if (value == null || value < 0) return '—';
  final text = value.toString();
  final buffer = StringBuffer();
  for (var i = 0; i < text.length; i++) {
    if (i > 0 && (text.length - i) % 3 == 0) buffer.write(',');
    buffer.write(text[i]);
  }
  return buffer.toString();
}
