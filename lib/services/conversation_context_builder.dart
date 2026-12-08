import 'dart:io';

import 'package:path/path.dart' as p;

import '../models/chat_message.dart';
import 'cli_environment_service.dart';
import 'conversation_history_service.dart';

/// 跨源历史对话上下文构建与提示词提取器：解决 IDE 会话无法直接用 agy --conversation 续聊的问题。
class ConversationContextBuilder {
  ConversationContextBuilder({
    required CliEnvironmentService envService,
    required ConversationHistoryService historyService,
  })  : _envService = envService,
        _historyService = historyService;

  final CliEnvironmentService _envService;
  final ConversationHistoryService _historyService;

  Future<bool> hasNativeCliDb(String conversationId) async {
    final trimmed = conversationId.trim();
    if (trimmed.isEmpty) return false;
    final home = _envService.homeDir();
    if (home.isEmpty) return false;
    final dbFile = File(
      p.join(home, '.gemini', 'antigravity-cli', 'conversations', '$trimmed.db'),
    );
    return dbFile.exists();
  }

  /// 当目标会话是 IDE/外部历史会话（不在 antigravity-cli/conversations 中）时，
  /// 自动加载该会话的真实工作区和历史对话摘要作为上下文前置注入，让新会话准确继承历史进度。
  Future<({String prompt, String? workspaceOverride})> buildHandoffInput({
    required String conversationId,
    required String userPrompt,
    int maxHistoryChars = 5500,
  }) async {
    final summaries = await _historyService.listAllConversations();
    String? detectedWorkspace;
    var title = conversationId;
    for (final s in summaries) {
      if (s.id == conversationId) {
        if (s.title.isNotEmpty) title = s.title;
        if (s.workspace.isNotEmpty && await Directory(s.workspace).exists()) {
          detectedWorkspace = s.workspace;
        }
        break;
      }
    }

    final messages = await _historyService.loadConversationMessages(conversationId);
    final relevant = messages
        .where((m) => (m.role == 'user' || m.role == 'assistant') && m.content.trim().isNotEmpty)
        .toList();

    if (relevant.isEmpty) {
      return (prompt: userPrompt, workspaceOverride: detectedWorkspace);
    }

    final promptTimeline = relevant
        .where((m) => m.role == 'user')
        .toList()
        .asMap()
        .entries
        .map((e) => '${e.key + 1}. ${_truncate(e.value.content, 180)}')
        .join('\n');

    final recentTurns = <String>[];
    var used = 0;
    for (final msg in relevant.reversed) {
      final roleLabel = msg.role == 'user' ? '用户' : '助手';
      final snippet = '[$roleLabel] ${_truncate(msg.content, 900)}';
      if (used + snippet.length > maxHistoryChars && recentTurns.isNotEmpty) {
        break;
      }
      recentTurns.insert(0, snippet);
      used += snippet.length;
    }

    final wrapped = StringBuffer()
      ..writeln('以下是你在「$title」(会话 ID: $conversationId) 中的历史对话记录与上下文，请结合当前工作区代码状态继续回答用户最新请求：')
      ..writeln()
      ..writeln('【历史用户提示词清单】')
      ..writeln(promptTimeline)
      ..writeln()
      ..writeln('【近期对话记录摘要】')
      ..writeln(recentTurns.join('\n\n'))
      ..writeln()
      ..writeln('【用户最新请求】')
      ..write(userPrompt);

    return (
      prompt: wrapped.toString(),
      workspaceOverride: detectedWorkspace,
    );
  }

  static List<ChatMessage> extractUserPrompts(List<ChatMessage> messages) =>
      messages
          .where((m) => m.role == 'user' && m.content.trim().isNotEmpty)
          .toList();

  /// 从历史接力上下文模板中提取用户真实输入，避免列表中充斥模板前缀。
  static String unwrapHandoffUserPrompt(String raw) {
    final trimmed = raw.trim();
    const marker = '【用户最新请求】';
    final idx = trimmed.lastIndexOf(marker);
    if (idx != -1) {
      final extracted = trimmed.substring(idx + marker.length).trim();
      if (extracted.isNotEmpty) return extracted;
    }
    return trimmed;
  }

  static String _truncate(String raw, int limit) {
    final compact = raw.trim();
    if (compact.length <= limit) return compact;
    return '${compact.substring(0, limit)}...';
  }
}
