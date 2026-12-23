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

  void _scrollToTop() {
    if (_scrollController.hasClients) _scrollController.jumpTo(0);
  }

  Future<void> _showTaskList() async {
    _scrollToTop();
    await widget.controller.showTaskList();
  }

  Future<void> _openHistoryTask(String id) async {
    _scrollToTop();
    await widget.controller.openHistoryJob(id);
  }

  @override
  Widget build(BuildContext context) {
    final c = widget.controller;
    final job = c.job;
    final theme = context.theme;
    return PageScroll(
      controller: _scrollController,
      children: [
        Row(
          children: [
            Expanded(child: Text('任务', style: theme.typography.display.xl)),
            if (job != null && !job.isActive && !c.deleting)
              FButton(
                key: const Key('task_list_button'),
                variant: FButtonVariant.ghost,
                size: FButtonSizeVariant.sm,
                onPress: _showTaskList,
                prefix: const Icon(FLucideIcons.list, size: 16),
                child: const Text('任务列表'),
              ),
          ],
        ),
        const SizedBox(height: 16),
        if (job == null)
          _NoCurrentJob(controller: c, onOpenHistory: _openHistoryTask)
        else
          _JobView(controller: c, job: job),
      ],
    );
  }
}

class _NoCurrentJob extends StatelessWidget {
  const _NoCurrentJob({required this.controller, required this.onOpenHistory});

  final ThemeShiftController controller;
  final void Function(String id) onOpenHistory;

  @override
  Widget build(BuildContext context) {
    final c = controller;
    final history = c.history;
    final theme = context.theme;

    if (history.isEmpty) {
      return FCard(
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 28),
          child: Column(
            children: [
              Icon(FLucideIcons.inbox, size: 32, color: theme.colors.primary),
              const SizedBox(height: 12),
              Text(
                '还没有进行中的任务',
                textAlign: TextAlign.center,
                style: theme.typography.display.sm,
              ),
              const SizedBox(height: 6),
              Text(
                '选择一个小米主题，几步就能生成荣耀图标包。',
                textAlign: TextAlign.center,
                style: theme.typography.body.sm,
              ),
              const SizedBox(height: 16),
              FButton(
                key: const Key('go_workbench_button'),
                onPress: () => c.selectTab(0),
                prefix: const Icon(FLucideIcons.plus),
                child: const Text('开始移植'),
              ),
            ],
          ),
        ),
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
        const SizedBox(height: 4),
        Text('点开可查看统计、再次分享，或移除历史任务。', style: theme.typography.body.xs),
        const SizedBox(height: 12),
        for (final job in history) ...[
          FCard(
            child: FItem(
              prefix: Icon(
                job.dryRun ? FLucideIcons.fileSearch : FLucideIcons.circleCheck,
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
                maxLines: 2,
              ),
              suffix: FButton.icon(
                key: Key('delete_history_${job.id}'),
                variant: FButtonVariant.ghost,
                onPress: () => _confirmDeleteHistory(context, controller, job),
                semanticsLabel: '移除历史任务',
                child: const Icon(FLucideIcons.trash2),
              ),
              onPress: () => onOpenHistory(job.id),
            ),
          ),
          const SizedBox(height: 8),
        ],
        const SizedBox(height: 4),
        FButton(
          key: const Key('new_task_from_history'),
          variant: FButtonVariant.outline,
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
    if (job.isActive) {
      return _ActiveJob(controller: controller, job: job);
    }
    if (!job.isSucceeded) {
      return _FailedJob(controller: controller, job: job);
    }
    return _CompletedJob(controller: controller, job: job);
  }
}

class _ActiveJob extends StatelessWidget {
  const _ActiveJob({required this.controller, required this.job});

  final ThemeShiftController controller;
  final JobSnapshot job;

  @override
  Widget build(BuildContext context) {
    final c = controller;
    final theme = context.theme;
    final progress = job.progress.clamp(0, 100);
    return FCard(
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Icon(FLucideIcons.hourglass, color: theme.colors.primary),
                const SizedBox(width: 8),
                Expanded(
                  child: Text(
                    job.filename.isEmpty ? '当前主题任务' : job.filename,
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                    style: theme.typography.display.sm,
                  ),
                ),
                const SizedBox(width: 8),
                FBadge(
                  variant: FBadgeVariant.primary,
                  child: const Text('处理中'),
                ),
              ],
            ),
            const SizedBox(height: 4),
            Text(
              '${c.platformName(job.source)} → ${c.platformName(job.target)}${job.dryRun ? ' · 只分析' : ''}',
              style: theme.typography.body.xs,
            ),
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
            if (progress == 0)
              const FProgress()
            else
              FDeterminateProgress(value: progress / 100),
            const SizedBox(height: 8),
            Text('任务在后台处理，可以离开此页。', style: theme.typography.body.xs),
          ],
        ),
      ),
    );
  }
}

class _FailedJob extends StatelessWidget {
  const _FailedJob({required this.controller, required this.job});

  final ThemeShiftController controller;
  final JobSnapshot job;

  @override
  Widget build(BuildContext context) {
    final c = controller;
    final theme = context.theme;
    final error = job.error;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        FCard(
          child: Padding(
            padding: const EdgeInsets.all(16),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Icon(FLucideIcons.circleAlert, color: theme.colors.primary),
                    const SizedBox(width: 8),
                    Expanded(
                      child: Text(
                        job.filename.isEmpty ? '当前主题任务' : job.filename,
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                        style: theme.typography.display.sm,
                      ),
                    ),
                    const SizedBox(width: 8),
                    FBadge(
                      variant: FBadgeVariant.destructive,
                      child: const Text('未能完成'),
                    ),
                  ],
                ),
                const SizedBox(height: 4),
                Text(
                  '${c.platformName(job.source)} → ${c.platformName(job.target)}${job.dryRun ? ' · 只分析' : ''}',
                  style: theme.typography.body.xs,
                ),
                if (error != null) ...[
                  const SizedBox(height: 12),
                  InfoPanel(
                    destructive: true,
                    title: '转换未能完成',
                    message:
                        '${error.message}${error.code.isNotEmpty ? '（${error.code}）' : ''}',
                  ),
                ],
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
              ],
            ),
          ),
        ),
        const SizedBox(height: 12),
        FCard(
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 4),
            child: FAccordion(
              children: [
                FAccordionItem(
                  title: const Text('任务详情'),
                  child: _JobDetails(controller: c, job: job),
                ),
              ],
            ),
          ),
        ),
        const SizedBox(height: 16),
        _TaskActions(controller: c, newTaskPrimary: true),
      ],
    );
  }
}

class _CompletedJob extends StatelessWidget {
  const _CompletedJob({required this.controller, required this.job});

  final ThemeShiftController controller;
  final JobSnapshot job;

  @override
  Widget build(BuildContext context) {
    final c = controller;
    final theme = context.theme;
    final result = job.result;
    final meta = result?.meta;
    final validation = result?.validation;
    final warnings = result?.warnings ?? const <String>[];
    final artifacts = [
      if (result != null)
        for (final kind in const ['theme', 'report'])
          if (result.artifactFor(kind) != null) result.artifactFor(kind)!,
    ];

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        FCard(
          child: Padding(
            padding: const EdgeInsets.all(16),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Row(
                  children: [
                    Icon(
                      job.dryRun
                          ? FLucideIcons.fileSearch
                          : FLucideIcons.circleCheck,
                      color: theme.colors.primary,
                    ),
                    const SizedBox(width: 8),
                    Expanded(
                      child: Text(
                        job.dryRun ? '分析结果' : '移植结果',
                        style: theme.typography.display.sm,
                      ),
                    ),
                    FBadge(
                      variant: FBadgeVariant.secondary,
                      child: Text(job.dryRun ? '分析完成' : '已完成'),
                    ),
                  ],
                ),
                if (meta != null && meta.title.isNotEmpty) ...[
                  const SizedBox(height: 8),
                  Text(
                    meta.title,
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                    style: theme.typography.display.md,
                  ),
                ],
                const SizedBox(height: 4),
                Text(
                  '${job.filename} · ${c.platformName(job.source)} → ${c.platformName(job.target)}',
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                  style: theme.typography.body.xs,
                ),
                if (job.dryRun) ...[
                  const SizedBox(height: 12),
                  const InfoPanel(
                    icon: FLucideIcons.search,
                    message: '本次为只分析模式：未生成主题包或映射报告，也不执行输出包自校验。取消“只分析”后可新建移植任务。',
                  ),
                ] else if (result != null) ...[
                  const SizedBox(height: 12),
                  if (artifacts.isEmpty)
                    const InfoPanel(
                      message: '本机引擎没有返回可用的输出文件，请保留任务编号并重新转换。',
                      icon: FLucideIcons.circleAlert,
                    )
                  else
                    for (final artifact in artifacts) ...[
                      _ArtifactTile(
                        controller: c,
                        artifact: artifact,
                        onShare: () =>
                            _shareArtifact(context, c, artifact.kind),
                      ),
                      const SizedBox(height: 8),
                    ],
                  if (artifacts.isNotEmpty)
                    Text(
                      '点“分享 / 另存”可通过系统面板保存到文件管理器、网盘，或发送给主题管理器。',
                      style: theme.typography.body.xs,
                    ),
                ],
              ],
            ),
          ),
        ),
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
        if (result != null) ...[
          const SizedBox(height: 12),
          FCard(
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 4),
              child: FAccordion(
                children: [
                  FAccordionItem(
                    title: const Text('转换统计'),
                    child: _ResultStats(result: result),
                  ),
                  if (meta != null && meta.nonEmptyFields.isNotEmpty)
                    FAccordionItem(
                      title: const Text('主题信息'),
                      child: _MetadataResult(meta: meta),
                    ),
                  FAccordionItem(
                    title: const Text('任务详情'),
                    child: _JobDetails(controller: c, job: job),
                  ),
                ],
              ),
            ),
          ),
        ],
        const SizedBox(height: 16),
        _TaskActions(controller: c, newTaskPrimary: false),
      ],
    );
  }
}

class _TaskActions extends StatelessWidget {
  const _TaskActions({required this.controller, required this.newTaskPrimary});

  final ThemeShiftController controller;
  final bool newTaskPrimary;

  @override
  Widget build(BuildContext context) {
    final c = controller;
    return Row(
      children: [
        Expanded(
          child: FButton(
            key: const Key('new_task_button'),
            variant: newTaskPrimary
                ? FButtonVariant.primary
                : FButtonVariant.outline,
            size: FButtonSizeVariant.sm,
            onPress: c.deleting ? null : c.newTask,
            prefix: const Icon(FLucideIcons.plus, size: 16),
            child: const Text('新建移植'),
          ),
        ),
        const SizedBox(width: 8),
        Expanded(
          child: FButton(
            key: const Key('delete_job_button'),
            variant: FButtonVariant.destructive,
            size: FButtonSizeVariant.sm,
            onPress: c.deleting ? null : () => _confirmDeleteJob(context, c),
            prefix: c.deleting
                ? const FCircularProgress(size: FCircularProgressSizeVariant.sm)
                : const Icon(FLucideIcons.trash2, size: 16),
            child: Text(c.deleting ? '正在清理…' : '清理任务文件'),
          ),
        ),
      ],
    );
  }
}

class _ResultStats extends StatelessWidget {
  const _ResultStats({required this.result});

  final ConversionResult result;

  @override
  Widget build(BuildContext context) {
    final theme = context.theme;
    final summary = StringBuffer(
      '静态图标 ${_formatCount(result.staticIcons)} · 动态资源 ${_formatCount(result.dynamicAssets)}',
    );
    if (result.iconMargin != null) {
      summary.write(' · 图标边距 ${result.iconMargin} px');
    }
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Row(
          children: [
            Expanded(
              child: _Stat(
                label: '系统映射',
                value: _formatCount(result.stats.mapped),
              ),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: _Stat(
                label: '直接保留',
                value: _formatCount(result.stats.passthrough),
              ),
            ),
          ],
        ),
        const SizedBox(height: 12),
        Row(
          children: [
            Expanded(
              child: _Stat(
                label: '已跳过',
                value: _formatCount(result.stats.skipped),
              ),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: _Stat(
                label: '动态映射',
                value: _formatCount(result.stats.dynamic),
              ),
            ),
          ],
        ),
        const SizedBox(height: 12),
        Text(summary.toString(), style: theme.typography.body.xs),
      ],
    );
  }
}

class _Stat extends StatelessWidget {
  const _Stat({required this.label, required this.value});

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
        Text(value, style: theme.typography.display.md),
      ],
    );
  }
}

class _JobDetails extends StatelessWidget {
  const _JobDetails({required this.controller, required this.job});

  final ThemeShiftController controller;
  final JobSnapshot job;

  @override
  Widget build(BuildContext context) {
    final theme = context.theme;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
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
              semanticsLabel: '复制任务编号',
              child: const Icon(FLucideIcons.copy),
            ),
          ],
        ),
        const SizedBox(height: 8),
        const FDivider(),
        const SizedBox(height: 8),
        _DetailRow(label: '创建时间', value: _formatDate(job.createdAt)),
        if (job.completedAt != null)
          _DetailRow(label: '完成时间', value: _formatDate(job.completedAt))
        else
          _DetailRow(label: '处理方式', value: job.dryRun ? '只分析' : '本机离线'),
        _DetailRow(
          label: '源文件',
          value: job.filename.isEmpty ? '—' : job.filename,
        ),
      ],
    );
  }
}

class _DetailRow extends StatelessWidget {
  const _DetailRow({required this.label, required this.value});

  final String label;
  final String value;

  @override
  Widget build(BuildContext context) {
    final theme = context.theme;
    return Padding(
      padding: const EdgeInsets.only(bottom: 8),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          SizedBox(
            width: 72,
            child: Text(label, style: theme.typography.body.xs),
          ),
          const SizedBox(width: 8),
          Expanded(child: Text(value)),
        ],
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
