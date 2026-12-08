import 'package:flutter/material.dart';

import '../state/app_controller.dart';
import '../theme/app_colors.dart';
import '../widgets/account_quick_switcher_sheet.dart';
import '../widgets/chat_composer.dart';
import '../widgets/chat_message_bubble.dart';
import '../widgets/conversation_history_sheet.dart';
import '../widgets/conversation_sidebar.dart';
import '../widgets/prompt_export_sheet.dart';

class ChatScreen extends StatefulWidget {
  const ChatScreen({
    super.key,
    required this.controller,
    required this.onJumpToHosts,
  });

  final AppController controller;
  final VoidCallback onJumpToHosts;

  @override
  State<ChatScreen> createState() => _ChatScreenState();
}

class _ChatScreenState extends State<ChatScreen> {
  final ScrollController _scrollController = ScrollController();
  bool _showSidebar = true;

  static const _quickPrompts = <({String title, String prompt})>[
    (
      title: '📊 项目全景梳理',
      prompt: '请快速分析当前工作区目录结构、核心技术栈和主要入口文件。',
    ),
    (
      title: '🧪 运行检查与测试',
      prompt: '请检查当前项目代码健康状况并运行相关单元测试，总结异常项。',
    ),
    (
      title: '📝 Git 改动总结',
      prompt: '请查看当前工作区的 git status 和最近变更内容，给出简洁中文摘要。',
    ),
  ];

  @override
  void dispose() {
    _scrollController.dispose();
    super.dispose();
  }

  void _openHistorySheet(AppController ctrl) {
    showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      builder: (_) => ConversationHistorySheet(
        controller: ctrl,
        onSelected: _scrollToBottom,
      ),
    );
  }

  void _openPromptSheet(AppController ctrl) {
    showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      builder: (_) => PromptExportSheet(
        conversationId: ctrl.activeConversationId,
        messages: ctrl.messages,
        onUsePrompt: (text) {
          ctrl.sendMessage(text);
          _scrollToBottom();
        },
      ),
    );
  }

  void _scrollToBottom() {
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (_scrollController.hasClients) {
        _scrollController.animateTo(
          _scrollController.position.maxScrollExtent,
          duration: const Duration(milliseconds: 220),
          curve: Curves.easeOut,
        );
      }
    });
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final ctrl = widget.controller;

    return ListenableBuilder(
      listenable: ctrl,
      builder: (context, _) {
        final status = ctrl.hostStatus;
        final activeAcc = ctrl.activeAccount;
        final fiveHourPct =
            activeAcc?.quota?.fiveHourBucket?.remainingPercent;
        final isWide = MediaQuery.sizeOf(context).width >= 960;

        final mainChatPane = Column(
          children: [
            _buildTopBar(context, theme, ctrl, status?.workspacePath ?? '',
                activeAcc?.displayName ?? status?.activeAccountEmail ?? '未登录',
                fiveHourPct, isWide),
            if (ctrl.bannerError != null)
              MaterialBanner(
                backgroundColor:
                    theme.colorScheme.error.withValues(alpha: 0.14),
                content: Text(
                  ctrl.bannerError!,
                  style: TextStyle(color: theme.colorScheme.error),
                ),
                actions: [
                  TextButton(
                    onPressed: ctrl.clearError,
                    child: const Text('关闭'),
                  ),
                ],
              ),
            Expanded(
              child: ctrl.client == null
                  ? _buildDisconnectedState(theme)
                  : (ctrl.isLoadingHistory
                      ? const Center(child: CircularProgressIndicator())
                      : (ctrl.messages.isEmpty
                          ? _buildEmptyState(theme)
                          : ListView.builder(
                              controller: _scrollController,
                              padding: const EdgeInsets.symmetric(
                                horizontal: 14,
                                vertical: 12,
                              ),
                              itemCount: ctrl.messages.length,
                              itemBuilder: (context, index) =>
                                  ChatMessageBubble(
                                      message: ctrl.messages[index]),
                            ))),
            ),
            ChatComposer(
              controller: ctrl,
              onSubmitted: (text) {
                ctrl.sendMessage(text);
                _scrollToBottom();
              },
            ),
          ],
        );

        if (isWide && _showSidebar && ctrl.client != null) {
          return Row(
            children: [
              ConversationSidebar(
                controller: ctrl,
                onSelectConversation: (item) {
                  ctrl.resumeConversation(item);
                  _scrollToBottom();
                },
                onCollapse: () => setState(() => _showSidebar = false),
              ),
              Expanded(child: mainChatPane),
            ],
          );
        }
        return mainChatPane;
      },
    );
  }

  Widget _buildTopBar(
    BuildContext context,
    ThemeData theme,
    AppController ctrl,
    String workspacePath,
    String accountName,
    int? fiveHourPct,
    bool isWide,
  ) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
      decoration: BoxDecoration(
        color: theme.cardTheme.color,
        border: Border(
          bottom: BorderSide(color: theme.dividerColor.withValues(alpha: 0.2)),
        ),
      ),
      child: Row(
        children: [
          if (isWide && !_showSidebar && ctrl.client != null) ...[
            IconButton(
              tooltip: '展开对话列表',
              onPressed: () => setState(() => _showSidebar = true),
              icon: const Icon(Icons.menu_open_rounded, size: 20),
              visualDensity: VisualDensity.compact,
            ),
            const SizedBox(width: 4),
          ],
          ClipRRect(
            borderRadius: BorderRadius.circular(8),
            child: Image.asset(
              'assets/branding/app_icon_1024.png',
              width: 28,
              height: 28,
              fit: BoxFit.cover,
            ),
          ),
          const SizedBox(width: 10),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Flexible(
                      child: Text(
                        ctrl.client == null
                            ? '未连接主机'
                            : (ctrl.isUsingRemoteHost
                                ? '遥控: ${ctrl.activeRemoteHost?.name ?? "远程电脑"}'
                                : '本机终端直连'),
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: theme.textTheme.titleSmall?.copyWith(
                          fontWeight: FontWeight.bold,
                        ),
                      ),
                    ),
                    if (ctrl.activeConversationId != null) ...[
                      const SizedBox(width: 6),
                      Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 5,
                          vertical: 2,
                        ),
                        decoration: BoxDecoration(
                          color: AppColors.coralRed.withValues(alpha: 0.16),
                          borderRadius: BorderRadius.circular(6),
                        ),
                        child: Text(
                          ctrl.activeConversationId!.substring(0, 6),
                          style: const TextStyle(
                            fontSize: 10,
                            color: AppColors.coralRed,
                            fontFamily: 'monospace',
                          ),
                        ),
                      ),
                    ],
                  ],
                ),
                if (workspacePath.isNotEmpty)
                  Text(
                    workspacePath,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: theme.textTheme.labelSmall?.copyWith(
                      color: theme.colorScheme.onSurfaceVariant,
                    ),
                  ),
              ],
            ),
          ),
          if (ctrl.client != null) ...[
            InkWell(
              onTap: () {
                showModalBottomSheet<void>(
                  context: context,
                  builder: (_) => AccountQuickSwitcherSheet(controller: ctrl),
                );
              },
              borderRadius: BorderRadius.circular(20),
              child: Container(
                padding:
                    const EdgeInsets.symmetric(horizontal: 8, vertical: 5),
                decoration: BoxDecoration(
                  color: theme.colorScheme.surfaceContainerHighest
                      .withValues(alpha: 0.7),
                  borderRadius: BorderRadius.circular(20),
                  border: Border.all(
                    color: AppColors.coralRed.withValues(alpha: 0.35),
                  ),
                ),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    const Icon(
                      Icons.switch_account_rounded,
                      size: 14,
                      color: AppColors.coralRed,
                    ),
                    const SizedBox(width: 4),
                    ConstrainedBox(
                      constraints: BoxConstraints(maxWidth: isWide ? 110 : 64),
                      child: Text(
                        accountName,
                        overflow: TextOverflow.ellipsis,
                        style: theme.textTheme.labelMedium?.copyWith(
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                    ),
                    if (fiveHourPct != null) ...[
                      const SizedBox(width: 4),
                      Text(
                        '$fiveHourPct%',
                        style: TextStyle(
                          fontSize: 11,
                          fontWeight: FontWeight.bold,
                          color: fiveHourPct >= 20
                              ? AppColors.mintTeal
                              : AppColors.dangerRed,
                        ),
                      ),
                    ],
                  ],
                ),
              ),
            ),
            const SizedBox(width: 2),
            IconButton(
              tooltip: '查看与输出对话提示词',
              onPressed: ctrl.messages.isEmpty ? null : () => _openPromptSheet(ctrl),
              icon: const Icon(Icons.text_snippet_outlined, size: 19),
              visualDensity: VisualDensity.compact,
              padding: const EdgeInsets.all(4),
              constraints: const BoxConstraints(minWidth: 32, minHeight: 32),
            ),
            IconButton(
              tooltip: '历史 AI 对话',
              onPressed: ctrl.isSending ? null : () => _openHistorySheet(ctrl),
              icon: const Icon(Icons.history_rounded, size: 19),
              visualDensity: VisualDensity.compact,
              padding: const EdgeInsets.all(4),
              constraints: const BoxConstraints(minWidth: 32, minHeight: 32),
            ),
            IconButton(
              tooltip: '开启新会话',
              onPressed: ctrl.isSending ? null : ctrl.startNewConversation,
              icon: const Icon(Icons.add_comment_outlined, size: 19),
              visualDensity: VisualDensity.compact,
              padding: const EdgeInsets.all(4),
              constraints: const BoxConstraints(minWidth: 32, minHeight: 32),
            ),
          ],
        ],
      ),
    );
  }

  Widget _buildDisconnectedState(ThemeData theme) {
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(24),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            ClipRRect(
              borderRadius: BorderRadius.circular(22),
              child: Image.asset(
                'assets/branding/app_icon_1024.png',
                width: 84,
                height: 84,
              ),
            ),
            const SizedBox(height: 18),
            Text(
              '欢迎使用「糖葫芦重力」',
              style: theme.textTheme.titleLarge
                  ?.copyWith(fontWeight: FontWeight.bold),
            ),
            const SizedBox(height: 8),
            Text(
              '当前处于移动遥控端模式，请先连接您安装了 Antigravity CLI 的 Mac 或 Windows 电脑。',
              textAlign: TextAlign.center,
              style: theme.textTheme.bodyMedium?.copyWith(
                color: theme.colorScheme.onSurfaceVariant,
              ),
            ),
            const SizedBox(height: 20),
            FilledButton.icon(
              onPressed: widget.onJumpToHosts,
              icon: const Icon(Icons.qr_code_scanner_rounded),
              label: const Text('前往连接桌面主机'),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildEmptyState(ThemeData theme) {
    return Center(
      child: SingleChildScrollView(
        padding: const EdgeInsets.all(24),
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 640),
          child: Column(
            children: [
              ClipRRect(
                borderRadius: BorderRadius.circular(20),
                child: Image.asset(
                  'assets/branding/app_icon_1024.png',
                  width: 72,
                  height: 72,
                ),
              ),
              const SizedBox(height: 16),
              Text(
                '糖葫芦重力 · Antigravity 控制台',
                style: theme.textTheme.titleLarge
                    ?.copyWith(fontWeight: FontWeight.bold),
              ),
              const SizedBox(height: 6),
              Text(
                '支持多 Gemini Pro 会员无缝切换、流式工具轨迹查看与跨端遥控执行',
                textAlign: TextAlign.center,
                style: theme.textTheme.bodySmall?.copyWith(
                  color: theme.colorScheme.onSurfaceVariant,
                ),
              ),
              const SizedBox(height: 24),
              Wrap(
                spacing: 10,
                runSpacing: 10,
                alignment: WrapAlignment.center,
                children: _quickPrompts.map((item) {
                  return ActionChip(
                    label: Text(item.title),
                    onPressed: () {
                      widget.controller.sendMessage(item.prompt);
                      _scrollToBottom();
                    },
                  );
                }).toList(),
              ),
              const SizedBox(height: 18),
              OutlinedButton.icon(
                onPressed: () => _openHistorySheet(widget.controller),
                icon: const Icon(Icons.history_rounded, size: 18),
                label: Text(
                  widget.controller.conversations.isNotEmpty
                      ? '查看历史 AI 对话 (${widget.controller.conversations.length})'
                      : '查看历史 AI 对话',
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
