import 'package:flutter/material.dart';
import 'package:path/path.dart' as p;

import '../state/app_controller.dart';
import '../theme/app_colors.dart';

/// 无当前激活消息时的专业启动台视图：桌面端展示工作区、快捷操作与近期会话直达，移动端保持紧凑引导。
class WorkbenchEmptyState extends StatelessWidget {
  const WorkbenchEmptyState({
    super.key,
    required this.controller,
    required this.isWide,
    required this.onRunPrompt,
    required this.onOpenHistory,
  });

  final AppController controller;
  final bool isWide;
  final ValueChanged<String> onRunPrompt;
  final VoidCallback onOpenHistory;

  static const _quickTasks = <({IconData icon, String title, String desc, String prompt})>[
    (
      icon: Icons.account_tree_outlined,
      title: '项目全景梳理',
      desc: '扫描当前工作区目录结构、核心技术栈与模块职责',
      prompt: '请快速分析当前工作区目录结构、核心技术栈和主要入口文件。',
    ),
    (
      icon: Icons.biotech_outlined,
      title: '运行检查与测试',
      desc: '执行静态分析、单元测试并汇总警告与报错',
      prompt: '请检查当前项目代码健康状况并运行相关单元测试，总结异常项。',
    ),
    (
      icon: Icons.difference_outlined,
      title: 'Git 改动总结',
      desc: '查看工作区变更与近期提交，输出清晰改动摘要',
      prompt: '请查看当前工作区的 git status 和最近变更内容，给出简洁中文摘要。',
    ),
    (
      icon: Icons.build_circle_outlined,
      title: '排查并修复问题',
      desc: '针对当前项目构建、依赖或运行错误给出定位方案',
      prompt: '请检查当前工作区是否存在常见构建或配置隐患，给出修复建议。',
    ),
  ];

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final status = controller.hostStatus;
    final wsPath = status?.workspacePath ?? '';
    final wsName = p.basename(wsPath).isEmpty ? wsPath : p.basename(wsPath);

    if (!isWide) {
      return Center(
        child: SingleChildScrollView(
          padding: const EdgeInsets.all(22),
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 520),
            child: Column(
              children: [
                ClipRRect(
                  borderRadius: BorderRadius.circular(18),
                  child: Image.asset(
                    'assets/branding/app_icon_1024.png',
                    width: 64,
                    height: 64,
                  ),
                ),
                const SizedBox(height: 14),
                Text(
                  '糖葫芦重力 · Antigravity 控制台',
                  style: theme.textTheme.titleMedium?.copyWith(
                    fontWeight: FontWeight.bold,
                  ),
                ),
                const SizedBox(height: 16),
                Wrap(
                  spacing: 8,
                  runSpacing: 8,
                  alignment: WrapAlignment.center,
                  children: _quickTasks.take(3).map((item) {
                    return ActionChip(
                      avatar: Icon(item.icon, size: 15),
                      label: Text(item.title),
                      onPressed: () => onRunPrompt(item.prompt),
                    );
                  }).toList(),
                ),
                const SizedBox(height: 16),
                OutlinedButton.icon(
                  onPressed: onOpenHistory,
                  icon: const Icon(Icons.history_rounded, size: 17),
                  label: Text(
                    controller.conversations.isNotEmpty
                        ? '查看历史 AI 对话 (${controller.conversations.length})'
                        : '查看历史 AI 对话',
                  ),
                ),
              ],
            ),
          ),
        ),
      );
    }

    final recent = controller.conversations.take(4).toList();
    final suggestedProjects = <String>{
      ...controller.recentWorkspaces,
      ...controller.conversations
          .map((c) => c.workspace)
          .where((w) => w.trim().isNotEmpty && w != wsPath),
    }.take(5).toList();

    return SingleChildScrollView(
      padding: const EdgeInsets.symmetric(horizontal: 28, vertical: 22),
      child: Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 740),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  ClipRRect(
                    borderRadius: BorderRadius.circular(10),
                    child: Image.asset(
                      'assets/branding/app_icon_1024.png',
                      width: 38,
                      height: 38,
                    ),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          wsName.isEmpty
                              ? 'Antigravity 桌面工作台'
                              : '工作区: $wsName',
                          style: theme.textTheme.titleMedium?.copyWith(
                            fontWeight: FontWeight.bold,
                          ),
                        ),
                        Text(
                          wsPath.isEmpty
                              ? '请在顶部切换工作区目录或选择左侧历史会话'
                              : wsPath,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: theme.textTheme.bodySmall?.copyWith(
                            fontFamily: 'monospace',
                            color: theme.colorScheme.onSurfaceVariant,
                          ),
                        ),
                      ],
                    ),
                  ),
                  if (!controller.isUsingRemoteHost &&
                      controller.workbench.detectedIdeAppPath != null &&
                      wsPath.isNotEmpty)
                    FilledButton.tonalIcon(
                      onPressed: () =>
                          controller.workbench.openWorkspaceInIde(wsPath),
                      icon: const Icon(Icons.open_in_new_rounded, size: 15),
                      label: const Text('在 Antigravity 打开'),
                    ),
                ],
              ),
              if (suggestedProjects.isNotEmpty) ...[
                const SizedBox(height: 14),
                Wrap(
                  spacing: 6,
                  runSpacing: 6,
                  children: suggestedProjects.map((proj) {
                    final label = p.basename(proj).isEmpty ? proj : p.basename(proj);
                    final isCurrent = proj == wsPath;
                    return ActionChip(
                      avatar: Icon(
                        Icons.folder_outlined,
                        size: 14,
                        color: isCurrent ? AppColors.coralRed : AppColors.orbitalGold,
                      ),
                      label: Text(
                        label,
                        style: const TextStyle(fontSize: 11.5),
                      ),
                      onPressed: () => controller.setWorkspace(proj),
                    );
                  }).toList(),
                ),
              ],
              const SizedBox(height: 20),
              Text(
                '快捷指令任务',
                style: theme.textTheme.labelMedium?.copyWith(
                  fontWeight: FontWeight.bold,
                  color: theme.colorScheme.onSurfaceVariant,
                ),
              ),
              const SizedBox(height: 10),
              GridView.count(
                shrinkWrap: true,
                physics: const NeverScrollableScrollPhysics(),
                crossAxisCount: 2,
                mainAxisSpacing: 10,
                crossAxisSpacing: 10,
                childAspectRatio: 3.1,
                children: _quickTasks.map((task) {
                  return Card(
                    margin: EdgeInsets.zero,
                    child: InkWell(
                      borderRadius: BorderRadius.circular(12),
                      onTap: () => onRunPrompt(task.prompt),
                      child: Padding(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 14,
                          vertical: 10,
                        ),
                        child: Row(
                          children: [
                            Icon(task.icon, size: 18, color: AppColors.coralRed),
                            const SizedBox(width: 10),
                            Expanded(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                mainAxisAlignment: MainAxisAlignment.center,
                                children: [
                                  Text(
                                    task.title,
                                    style: theme.textTheme.titleSmall?.copyWith(
                                      fontSize: 13,
                                      fontWeight: FontWeight.w600,
                                    ),
                                  ),
                                  Text(
                                    task.desc,
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                    style: theme.textTheme.bodySmall?.copyWith(
                                      fontSize: 11.5,
                                      color: theme.colorScheme.onSurfaceVariant,
                                    ),
                                  ),
                                ],
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                  );
                }).toList(),
              ),
              if (recent.isNotEmpty) ...[
                const SizedBox(height: 22),
                Row(
                  children: [
                    Text(
                      '最近 Antigravity 对话',
                      style: theme.textTheme.labelMedium?.copyWith(
                        fontWeight: FontWeight.bold,
                        color: theme.colorScheme.onSurfaceVariant,
                      ),
                    ),
                    const Spacer(),
                    TextButton(
                      onPressed: onOpenHistory,
                      child: Text('全部 (${controller.conversations.length})'),
                    ),
                  ],
                ),
                const SizedBox(height: 6),
                ...recent.map((conv) {
                  return Card(
                    margin: const EdgeInsets.only(bottom: 6),
                    child: ListTile(
                      dense: true,
                      leading: const Icon(
                        Icons.forum_outlined,
                        size: 16,
                        color: AppColors.coralRed,
                      ),
                      title: Row(
                        children: [
                          Container(
                            margin: const EdgeInsets.only(right: 6),
                            padding: const EdgeInsets.symmetric(
                              horizontal: 5,
                              vertical: 1,
                            ),
                            decoration: BoxDecoration(
                              color: (conv.isCli
                                      ? AppColors.coralRed
                                      : AppColors.mintTeal)
                                  .withValues(alpha: 0.16),
                              borderRadius: BorderRadius.circular(4),
                            ),
                            child: Text(
                              conv.isCli ? 'CLI' : 'IDE',
                              style: TextStyle(
                                fontSize: 10,
                                fontWeight: FontWeight.bold,
                                fontFamily: 'monospace',
                                color: conv.isCli
                                    ? AppColors.coralRed
                                    : AppColors.mintTeal,
                              ),
                            ),
                          ),
                          Expanded(
                            child: Text(
                              conv.title,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: const TextStyle(fontSize: 13),
                            ),
                          ),
                        ],
                      ),
                      subtitle: Text(
                        conv.workspace.isEmpty ? conv.id : conv.workspace,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(
                          fontSize: 11,
                          fontFamily: 'monospace',
                        ),
                      ),
                      trailing: const Icon(Icons.chevron_right_rounded, size: 18),
                      onTap: () => controller.resumeConversation(conv),
                    ),
                  );
                }),
              ],
            ],
          ),
        ),
      ),
    );
  }
}
