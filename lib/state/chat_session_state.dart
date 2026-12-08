import 'dart:async';

import 'package:flutter/foundation.dart';

import '../models/agent_stream_event.dart';
import '../models/chat_message.dart';
import '../models/chat_step.dart';
import '../models/conversation_summary.dart';
import '../models/execution_mode.dart';
import '../models/reasoning_effort.dart';
import '../services/antigravity_client.dart';

/// 管理实时流式对话、模型/模式参数与会话历史恢复。
class ChatSessionState extends ChangeNotifier {
  StreamSubscription<AgentStreamEvent>? _runSub;

  String? activeConversationId;
  String selectedModel = '';
  ExecutionMode selectedMode = ExecutionMode.defaultMode;
  ReasoningEffort selectedEffort = ReasoningEffort.auto;
  bool skipPermissions = true;
  bool sandbox = false;

  final List<ChatMessage> messages = [];
  bool isSending = false;
  bool isLoadingHistory = false;
  String activeRunId = '';

  void startNewConversation() {
    activeConversationId = null;
    isLoadingHistory = false;
    messages.clear();
    notifyListeners();
  }

  Future<void> resumeConversation(
    AntigravityClient? client,
    ConversationSummary summary,
  ) async {
    activeConversationId = summary.id;
    messages.clear();
    isLoadingHistory = client != null;
    notifyListeners();

    if (client == null) {
      messages.add(ChatMessage(
        id: 'resume_${summary.id}',
        role: 'system',
        content: '已挂载历史会话 `${summary.id}`\n接下来发送的消息将继续该会话上下文。',
        timestamp: DateTime.now(),
      ));
      notifyListeners();
      return;
    }

    try {
      final loaded = await client.getConversationMessages(summary.id);
      if (activeConversationId != summary.id) return;
      messages.clear();
      if (loaded.isNotEmpty) {
        messages.addAll(loaded);
        messages.add(ChatMessage(
          id: 'resume_tip_${summary.id}',
          role: 'system',
          content: '已恢复历史会话「${summary.title}」（共 ${loaded.length} 条记录），可直接继续发送消息。',
          timestamp: DateTime.now(),
        ));
      } else {
        messages.add(ChatMessage(
          id: 'resume_${summary.id}',
          role: 'system',
          content: '已挂载历史会话「${summary.title}」(`${summary.id}`)\n该会话暂无本地文本正文记录，接下来发送的消息将继续原上下文。',
          timestamp: DateTime.now(),
        ));
      }
    } catch (e) {
      messages.add(ChatMessage(
        id: 'resume_err_${summary.id}',
        role: 'system',
        content: '已挂载会话 `${summary.id}`，加载历史内容时出错：$e',
        timestamp: DateTime.now(),
      ));
    } finally {
      isLoadingHistory = false;
      notifyListeners();
    }
  }

  Future<void> sendMessage({
    required AntigravityClient client,
    required String text,
    required String? accountEmail,
    required String? workspacePath,
    required Future<void> Function() onComplete,
  }) async {
    final trimmed = text.trim();
    if (trimmed.isEmpty || isSending) return;

    if (trimmed == '/clear' || trimmed == '/new') {
      startNewConversation();
      return;
    }

    final userMsg = ChatMessage(
      id: 'u_${DateTime.now().microsecondsSinceEpoch}',
      role: 'user',
      content: trimmed,
      timestamp: DateTime.now(),
      accountEmail: accountEmail,
    );
    final assistantId = 'a_${DateTime.now().microsecondsSinceEpoch}';
    final assistantMsg = ChatMessage(
      id: assistantId,
      role: 'assistant',
      content: '',
      timestamp: DateTime.now(),
      isStreaming: true,
      model: selectedModel,
      accountEmail: accountEmail,
    );

    messages.add(userMsg);
    messages.add(assistantMsg);
    isSending = true;
    notifyListeners();

    final stream = client.sendPrompt(
      prompt: trimmed,
      conversationId: activeConversationId,
      model: selectedModel.isNotEmpty ? selectedModel : null,
      mode: selectedMode,
      effort: selectedEffort,
      skipPermissions: skipPermissions,
      sandbox: sandbox,
      workspace: workspacePath,
    );

    final stepsMap = <int, ChatStep>{};
    final textBuffer = StringBuffer();

    _runSub = stream.listen(
      (event) {
        activeRunId = event.runId;
        if (event.conversationId != null && event.conversationId!.isNotEmpty) {
          final isNew = activeConversationId != event.conversationId;
          activeConversationId = event.conversationId;
          if (event.type == 'init' && isNew) {
            Future<void>.delayed(const Duration(milliseconds: 350), onComplete);
          }
        }
        final idx = messages.indexWhere((m) => m.id == assistantId);
        if (idx < 0) return;
        var current = messages[idx];

        if (event.type == 'step_update' && event.step != null) {
          final step = event.step!;
          if (step.isResponse && step.textDelta.isNotEmpty) {
            textBuffer.write(step.textDelta);
          }
          final prev = stepsMap[step.stepIndex];
          if (prev != null &&
              step.state == 'ACTIVE' &&
              prev.textDelta.isNotEmpty) {
            stepsMap[step.stepIndex] =
                step.copyWith(textDelta: prev.textDelta + step.textDelta);
          } else {
            stepsMap[step.stepIndex] = step;
          }
          final orderedSteps = stepsMap.values.toList()
            ..sort((a, b) => a.stepIndex.compareTo(b.stepIndex));
          current = current.copyWith(
            content: textBuffer.toString(),
            steps: orderedSteps,
          );
          messages[idx] = current;
        } else if (event.type == 'result') {
          final finalResp = (event.finalResponse?.isNotEmpty ?? false)
              ? event.finalResponse!
              : textBuffer.toString();
          current = current.copyWith(
            content: finalResp,
            isStreaming: false,
            status: event.status,
            durationSeconds: event.durationSeconds,
            usage: event.usage,
            errorText: event.error,
          );
          messages[idx] = current;
        } else if (event.type == 'error') {
          current = current.copyWith(
            isStreaming: false,
            errorText: event.error ?? '执行出错',
          );
          messages[idx] = current;
        }
        notifyListeners();
      },
      onError: (Object err) {
        final idx = messages.indexWhere((m) => m.id == assistantId);
        if (idx >= 0) {
          messages[idx] = messages[idx].copyWith(
            isStreaming: false,
            errorText: err.toString(),
          );
        }
        isSending = false;
        activeRunId = '';
        notifyListeners();
      },
      onDone: () async {
        final idx = messages.indexWhere((m) => m.id == assistantId);
        if (idx >= 0 && messages[idx].isStreaming) {
          messages[idx] = messages[idx].copyWith(isStreaming: false);
        }
        isSending = false;
        activeRunId = '';
        notifyListeners();
        await onComplete();
      },
    );
  }

  Future<void> cancelCurrentRun(AntigravityClient? client) async {
    if (client == null) return;
    await client.cancelRun(activeRunId);
    await _runSub?.cancel();
    _runSub = null;
    isSending = false;
    activeRunId = '';
    for (var i = 0; i < messages.length; i++) {
      if (messages[i].isStreaming) {
        messages[i] = messages[i].copyWith(
          isStreaming: false,
          errorText: '已手动中断生成',
        );
      }
    }
    notifyListeners();
  }

  @override
  void dispose() {
    _runSub?.cancel();
    super.dispose();
  }
}
