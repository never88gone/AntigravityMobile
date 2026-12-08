import 'package:flutter/material.dart';

import '../state/app_controller.dart';
import '../widgets/chat_composer.dart';
import '../widgets/chat_message_bubble.dart';
import '../widgets/conversation_history_sheet.dart';
import '../widgets/prompt_export_sheet.dart';
import '../widgets/workbench_empty_state.dart';
import '../widgets/workbench_left_dock.dart';
import '../widgets/workbench_right_inspector.dart';
import '../widgets/workbench_status_bar.dart';
import '../widgets/workbench_top_bar.dart';
import 'settings/settings_cli_path_screen.dart';

/// 主工作台对话屏：桌面宽屏提供左(对话/文件)-中(流式对话)-右(Antigravity操控/提示词/代码预览)三栏格局，移动端保持紧凑单栏。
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

  void _openCliSettings(AppController ctrl) {
    Navigator.of(context).push(
      MaterialPageRoute<void>(
        builder: (_) => SettingsCliPathScreen(controller: ctrl),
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
        final width = MediaQuery.sizeOf(context).width;
        final isWide = width >= 880;
        final canShowLeft = isWide && ctrl.workbench.showLeftDock && ctrl.client != null;
        final canShowRight =
            width >= 1060 && ctrl.workbench.showRightInspector && ctrl.client != null;

        final centerPane = Column(
          children: [
            if (ctrl.bannerError != null)
              MaterialBanner(
                backgroundColor:
                    theme.colorScheme.error.withValues(alpha: 0.14),
                content: Text(
                  ctrl.bannerError!,
                  style: TextStyle(color: theme.colorScheme.error, fontSize: 12.5),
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
                          ? WorkbenchEmptyState(
                              controller: ctrl,
                              isWide: isWide,
                              onRunPrompt: (text) {
                                ctrl.sendMessage(text);
                                _scrollToBottom();
                              },
                              onOpenHistory: () => _openHistorySheet(ctrl),
                            )
                          : ListView.builder(
                              controller: _scrollController,
                              padding: EdgeInsets.symmetric(
                                horizontal: isWide ? 22 : 12,
                                vertical: 14,
                              ),
                              itemCount: ctrl.messages.length,
                              itemBuilder: (context, index) => Center(
                                child: ConstrainedBox(
                                  constraints: const BoxConstraints(maxWidth: 860),
                                  child: ChatMessageBubble(
                                    message: ctrl.messages[index],
                                  ),
                                ),
                              ),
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

        return Column(
          children: [
            WorkbenchTopBar(
              controller: ctrl,
              isWide: isWide,
              onOpenPrompts: () => _openPromptSheet(ctrl),
              onOpenHistory: () => _openHistorySheet(ctrl),
              onJumpToHosts: widget.onJumpToHosts,
              onOpenCliSettings: () => _openCliSettings(ctrl),
            ),
            Expanded(
              child: Row(
                children: [
                  if (canShowLeft)
                    WorkbenchLeftDock(
                      controller: ctrl,
                      onSelectConversation: (item) {
                        ctrl.resumeConversation(item);
                        _scrollToBottom();
                      },
                    ),
                  Expanded(child: centerPane),
                  if (canShowRight)
                    WorkbenchRightInspector(
                      controller: ctrl,
                      onJumpToHosts: widget.onJumpToHosts,
                      onOpenCliSettings: () => _openCliSettings(ctrl),
                      onOpenPromptExport: () => _openPromptSheet(ctrl),
                      onSendPrompt: (text) {
                        ctrl.sendMessage(text);
                        _scrollToBottom();
                      },
                    ),
                ],
              ),
            ),
            if (isWide)
              WorkbenchStatusBar(
                controller: ctrl,
                onJumpToHosts: widget.onJumpToHosts,
                onOpenCliSettings: () => _openCliSettings(ctrl),
              ),
          ],
        );
      },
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
              borderRadius: BorderRadius.circular(20),
              child: Image.asset(
                'assets/branding/app_icon_1024.png',
                width: 76,
                height: 76,
              ),
            ),
            const SizedBox(height: 16),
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
}
