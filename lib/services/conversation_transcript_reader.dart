import 'dart:convert';
import 'dart:io';

import '../models/chat_message.dart';
import '../models/chat_step.dart';
import '../models/token_usage.dart';
import 'conversation_context_builder.dart';

/// 负责解析 Antigravity 历史对话 transcript.jsonl 与 SQLite FTS 回退消息记录。
class ConversationTranscriptReader {
  const ConversationTranscriptReader();

  static String sqliteBinary() {
    if (Platform.isMacOS && File('/usr/bin/sqlite3').existsSync()) {
      return '/usr/bin/sqlite3';
    }
    return 'sqlite3';
  }

  static DateTime? parseFlexibleTime(String? raw) {
    if (raw == null || raw.trim().isEmpty) return null;
    final normalized =
        raw.trim().replaceFirst(' ', 'T').replaceFirst('+00:00', 'Z');
    return DateTime.tryParse(normalized)?.toLocal();
  }

  static String cleanUserPrompt(String raw) {
    var text = raw.trim();
    final m = RegExp(r'<USER_REQUEST>\s*([\s\S]*?)\s*</USER_REQUEST>')
        .firstMatch(text);
    if (m != null) {
      text = m.group(1)!.trim();
    }
    text = text
        .replaceAll(
          RegExp(r'<ADDITIONAL_METADATA>[\s\S]*?</ADDITIONAL_METADATA>'),
          '',
        )
        .trim();
    return ConversationContextBuilder.unwrapHandoffUserPrompt(text);
  }

  /// 仅扫描 transcript.jsonl 的前若干行，抽取用户发出的第一条干净提示词作为历史列表标题。
  Future<String> extractFirstUserTitle(File file) async {
    try {
      var scanned = 0;
      final lines = file
          .openRead()
          .transform(utf8.decoder)
          .transform(const LineSplitter());
      await for (final line in lines) {
        scanned++;
        if (scanned > 40) break;
        if (!line.trimLeft().startsWith('{')) continue;
        final obj = jsonDecode(line) as Map<String, dynamic>;
        if (obj['type']?.toString() != 'USER_INPUT') continue;
        final clean = cleanUserPrompt(obj['content']?.toString() ?? '');
        if (clean.isNotEmpty && !clean.startsWith('以下是你在「')) {
          final firstLine = clean.split('\n').first.trim();
          return firstLine.length > 48
              ? '${firstLine.substring(0, 48)}...'
              : firstLine;
        }
      }
    } catch (_) {}
    return '';
  }

  Future<List<ChatMessage>> parseTranscriptJsonl(File file) async {
    final messages = <ChatMessage>[];
    final pendingSteps = <ChatStep>[];
    var stepCounter = 0;

    try {
      final lines = file
          .openRead()
          .transform(utf8.decoder)
          .transform(const LineSplitter());
      await for (final line in lines) {
        if (!line.trimLeft().startsWith('{')) continue;
        Map<String, dynamic> obj;
        try {
          obj = jsonDecode(line) as Map<String, dynamic>;
        } catch (_) {
          continue;
        }
        final type = obj['type']?.toString() ?? '';
        final ts =
            parseFlexibleTime(obj['created_at']?.toString()) ?? DateTime.now();

        if (type == 'USER_INPUT') {
          pendingSteps.clear();
          final clean = cleanUserPrompt(obj['content']?.toString() ?? '');
          if (clean.isNotEmpty) {
            messages.add(ChatMessage(
              id: 'hist_u_${obj['step_index'] ?? messages.length}',
              role: 'user',
              content: clean,
              timestamp: ts,
            ));
          }
        } else if (type == 'PLANNER_RESPONSE') {
          final thinking = obj['thinking']?.toString() ?? '';
          if (thinking.isNotEmpty) {
            pendingSteps.add(ChatStep(
              stepIndex: stepCounter++,
              stepType: 'thought',
              state: 'DONE',
              textDelta: thinking,
            ));
          }
          final toolCalls = obj['tool_calls'] as List<dynamic>? ?? const [];
          for (final tc in toolCalls.whereType<Map<String, dynamic>>()) {
            pendingSteps.add(ChatStep(
              stepIndex: stepCounter++,
              stepType: 'tool',
              state: 'DONE',
              toolName: tc['name']?.toString() ?? 'tool',
              toolParameters: tc['arguments'] is Map<String, dynamic>
                  ? tc['arguments'] as Map<String, dynamic>
                  : null,
            ));
          }
          final content = obj['content']?.toString().trim() ?? '';
          final err = obj['error']?.toString();
          if (content.isNotEmpty || (err != null && err.isNotEmpty)) {
            final inTok = (obj['input_tokens'] as num?)?.toInt() ?? 0;
            final cacheTok = (obj['cache_read_tokens'] as num?)?.toInt() ?? 0;
            final outTok = (obj['output_tokens'] as num?)?.toInt() ?? 0;
            messages.add(ChatMessage(
              id: 'hist_a_${obj['step_index'] ?? messages.length}',
              role: 'assistant',
              content: content,
              timestamp: ts,
              steps: List<ChatStep>.from(pendingSteps),
              status: obj['status']?.toString(),
              model: obj['model']?.toString(),
              usage: (inTok + outTok) > 0
                  ? TokenUsage(
                      inputTokens: inTok,
                      outputTokens: outTok,
                      cacheReadTokens: cacheTok,
                    )
                  : null,
              errorText: err,
            ));
            pendingSteps.clear();
            stepCounter = 0;
          }
        }
      }
    } catch (_) {}

    if (messages.length > 100) {
      return messages.sublist(messages.length - 100);
    }
    return messages;
  }

  Future<List<ChatMessage>> readFtsFallback(String dbPath, String id) async {
    if (Platform.isWindows || !await File(dbPath).exists()) return const [];
    final safeId = id.replaceAll("'", '');
    try {
      final res = await Process.run(
        sqliteBinary(),
        [
          '-json',
          dbPath,
          "SELECT user_body, agent_body FROM conversations_fts WHERE conversation_id='$safeId' ORDER BY chunk_index ASC LIMIT 40;",
        ],
      ).timeout(const Duration(seconds: 4));
      if (res.exitCode != 0) return const [];
      final raw = res.stdout.toString().trim();
      if (raw.isEmpty || !raw.startsWith('[')) return const [];
      final rows = jsonDecode(raw) as List<dynamic>;
      final list = <ChatMessage>[];
      for (var i = 0; i < rows.length; i++) {
        final r = rows[i] as Map<String, dynamic>;
        final userText = cleanUserPrompt(r['user_body']?.toString() ?? '');
        final agentText = r['agent_body']?.toString().trim() ?? '';
        if (userText.isNotEmpty) {
          list.add(ChatMessage(
            id: 'fts_u_$i',
            role: 'user',
            content: userText,
            timestamp: DateTime.now(),
          ));
        }
        if (agentText.isNotEmpty) {
          list.add(ChatMessage(
            id: 'fts_a_$i',
            role: 'assistant',
            content: agentText,
            timestamp: DateTime.now(),
          ));
        }
      }
      return list;
    } catch (_) {
      return const [];
    }
  }
}
