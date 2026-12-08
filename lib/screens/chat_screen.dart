import 'package:flutter/material.dart';

import '../state/app_controller.dart';
import '../theme/app_colors.dart';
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
  final ScrollController _scrollController = ScrollController(
    keepScrollOffset: false,
  );
  bool _showScrollToBottom = false;
  String? _lastConversationId;
  bool _wasLoadingHistory = false;

  @override
  void initState() {
    super.initState();
    _lastConversationId = widget.controller.activeConversationId;
    _wasLoadingHistory = widget.controller.isLoadingHistory;
    _scrollController.addListener(_onScrollChanged);
    widget.controller.addListener(_onControllerChanged);
  }

  @override
  void didUpdateWidget(covariant ChatScreen oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.controller != widget.controller) {
      oldWidget.controller.removeListener(_onControllerChanged);
      _lastConversationId = widget.controller.activeConversationId;
      _wasLoadingHistory = widget.controller.isLoadingHistory;
      widget.controller.addListener(_onControllerChanged);
    }
  }

  @override
  void dispose() {
    widget.controller.removeListener(_onControllerChanged);
    _scrollController.removeListener(_onScrollChanged);
    _scrollController.dispose();
    super.dispose();
  }

  void _onScrollChanged() {
    if (!_scrollController.hasClients) return;
    final shouldShow = _scrollController.offset > 180;
    if (shouldShow != _showScrollToBottom && mounted) {
      setState(() => _showScrollToBottom = shouldShow);
    }
  }

  void _onControllerChanged() {
    final ctrl = widget.controller;
    final finishedLoading = _wasLoadingHistory && !ctrl.isLoadingHistory;
    final switchedConversation =
        !ctrl.isSending && ctrl.activeConversationId != _lastConversationId;

    _wasLoadingHistory = ctrl.isLoadingHistory;
    _lastConversationId = ctrl.activeConversationId;

    if (ctrl.messages.isEmpty) {
      if (_showScrollToBottom && mounted) {
        setState(() => _showScrollToBottom = false);
      }
      return;
    }

    if (finishedLoading || switchedConversation) {
      _scrollToBottom(animated: false);
    }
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

  void _scrollToBottom({bool animated = true}) {
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted || !_scrollController.hasClients) return;
      if (_scrollController.offset <= 0) {
        if (_showScrollToBottom) {
          setState(() => _showScrollToBottom = false);
        }
        return;
      }
      if (animated) {
        _scrollController.animateTo(
          0,
          duration: const Duration(milliseconds: 220),
          curve: Curves.easeOut,
        );
      } else {
        _scrollController.jumpTo(0);
        if (_showScrollToBottom && mounted) {
          setState(() => _showScrollToBottom = false);
        }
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
                          : Stack(
                              children: [
                                ListView.builder(
                                  controller: _scrollController,
                                  // 反向挂载保证打开任意长短历史对话时默认停在最底部最新记录处
                                  reverse: true,
                                  padding: EdgeInsets.symmetric(
                                    horizontal: isWide ? 22 : 12,
                                    vertical: 14,
                                  ),
                                  itemCount: ctrl.messages.length,
                                  itemBuilder: (context, index) {
                                    final message = ctrl.messages[
                                        ctrl.messages.length - 1 - index];
                                    return Center(
                                      child: ConstrainedBox(
                                        constraints:
                                            const BoxConstraints(maxWidth: 860),
                                        child: ChatMessageBubble(
                                          key: ValueKey(message.id),
                                          message: message,
                                        ),
                                      ),
                                    );
                                  },
                                ),
                                if (_showScrollToBottom)
                                  Positioned(
                                    right: isWide ? 24 : 14,
                                    bottom: 14,
                                    child: Tooltip(
                                      message: '回到底部最新记录',
                                      child: Material(
                                        elevation: 3,
                                        borderRadius: BorderRadius.circular(20),
                                        color: theme.colorScheme.surface,
                                        child: InkWell(
                                          borderRadius:
                                              BorderRadius.circular(20),
                                          onTap: _scrollToBottom,
                                          child: Container(
                                            padding: const EdgeInsets.symmetric(
                                              horizontal: 12,
                                              vertical: 7,
                                            ),
                                            decoration: BoxDecoration(
                                              borderRadius:
                                                  BorderRadius.circular(20),
                                              border: Border.all(
                                                color: theme.dividerColor
                                                    .withValues(alpha: 0.35),
                                              ),
                                            ),
                                            child: Row(
                                              mainAxisSize: MainAxisSize.min,
                                              children: [
                                                const Icon(
                                                  Icons.arrow_downward_rounded,
                                                  size: 16,
                                                  color: AppColors.coralRed,
                                                ),
                                                const SizedBox(width: 4),
                                                Text(
                                                  '最新对话',
                                                  style: theme
                                                      .textTheme.labelMedium
                                                      ?.copyWith(
                                                    fontWeight: FontWeight.w600,
                                                  ),
                                                ),
                                              ],
                                            ),
                                          ),
                                        ),
                                      ),
                                    ),
                                  ),
                              ],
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
