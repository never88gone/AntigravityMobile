import 'dart:convert';
import 'dart:io';

import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';

import '../models/chat_message.dart';
import '../models/chat_step.dart';
import '../models/conversation_summary.dart';
import '../models/token_usage.dart';
import 'cli_environment_service.dart';

/// 多源历史 AI 对话读写器：聚合 Antigravity IDE/CLI 数据库、transcript.jsonl 与本应用本地对话快照。
class ConversationHistoryService {
  ConversationHistoryService({
    required CliEnvironmentService envService,
    Directory? overrideHistoryDir,
  })  : _envService = envService,
        _overrideHistoryDir = overrideHistoryDir;

  final CliEnvironmentService _envService;
  final Directory? _overrideHistoryDir;

  Future<Directory> _historyDir() async {
    if (_overrideHistoryDir != null) {
      if (!await _overrideHistoryDir.exists()) {
        await _overrideHistoryDir.create(recursive: true);
      }
      return _overrideHistoryDir;
    }
    final appDir = await getApplicationSupportDirectory();
    final dir = Directory(p.join(appDir.path, 'chat_history'));
    if (!await dir.exists()) {
      await dir.create(recursive: true);
    }
    return dir;
  }

  List<String> _geminiRoots() {
    final home = _envService.homeDir();
    if (home.isEmpty) return const [];
    return [
      p.join(home, '.gemini', 'antigravity'),
      p.join(home, '.gemini', 'antigravity-cli'),
    ];
  }

  Future<List<ConversationSummary>> listAllConversations() async {
    final merged = <String, ConversationSummary>{};

    void upsert(ConversationSummary item) {
      if (item.id.isEmpty) return;
      final prev = merged[item.id];
      if (prev == null) {
        merged[item.id] = item;
        return;
      }
      final bestTitle = (item.title.isNotEmpty && item.title != '(untitled)' && !item.title.startsWith('会话 '))
          ? item.title
          : prev.title;
      final bestTime = (prev.updatedAt == null)
          ? item.updatedAt
          : ((item.updatedAt != null && item.updatedAt!.isAfter(prev.updatedAt!))
              ? item.updatedAt
              : prev.updatedAt);
      merged[item.id] = ConversationSummary(
        id: item.id,
        title: bestTitle.isNotEmpty ? bestTitle : '会话 ${item.id.substring(0, 8)}',
        workspace: item.workspace.isNotEmpty ? item.workspace : prev.workspace,
        updatedAt: bestTime,
        sizeLabel: item.sizeLabel.isNotEmpty ? item.sizeLabel : prev.sizeLabel,
        preview: item.preview.isNotEmpty ? item.preview : prev.preview,
      );
    }

    for (final item in await _readLocalSnapshotsIndex()) {
      upsert(item);
    }
    for (final root in _geminiRoots()) {
      for (final item in await _readSqliteSummaries(p.join(root, 'conversation_summaries.db'))) {
        upsert(item);
      }
      for (final item in await _readCacheMetadataJson(p.join(root, 'cache', 'conversation_metadata.json'))) {
        upsert(item);
      }
      for (final item in await _scanBrainTranscripts(p.join(root, 'brain'))) {
        upsert(item);
      }
    }
    for (final item in await _readCliConversationsList()) {
      upsert(item);
    }

    final list = merged.values.toList()
      ..sort((a, b) {
        final ta = a.updatedAt ?? DateTime.fromMillisecondsSinceEpoch(0);
        final tb = b.updatedAt ?? DateTime.fromMillisecondsSinceEpoch(0);
        return tb.compareTo(ta);
      });
    return list.length > 80 ? list.sublist(0, 80) : list;
  }

  Future<List<ChatMessage>> loadConversationMessages(String conversationId) async {
    final trimmed = conversationId.trim();
    if (trimmed.isEmpty) return const [];

    final localFile = File(p.join((await _historyDir()).path, '$trimmed.json'));
    if (await localFile.exists()) {
      try {
        final decoded = jsonDecode(await localFile.readAsString());
        if (decoded is Map<String, dynamic> && decoded['messages'] is List) {
          final msgs = (decoded['messages'] as List)
              .whereType<Map<String, dynamic>>()
              .map(ChatMessage.fromJson)
              .toList();
          if (msgs.isNotEmpty) return msgs;
        }
      } catch (_) {}
    }

    for (final root in _geminiRoots()) {
      final tp = File(p.join(root, 'brain', trimmed, '.system_generated', 'logs', 'transcript.jsonl'));
      if (await tp.exists()) {
        final parsed = await _parseTranscriptJsonl(tp);
        if (parsed.isNotEmpty) return parsed;
      }
    }

    for (final root in _geminiRoots()) {
      final ftsMsgs = await _readFtsFallback(p.join(root, 'conversation_summaries.db'), trimmed);
      if (ftsMsgs.isNotEmpty) return ftsMsgs;
    }

    return const [];
  }

  Future<void> appendExchange({
    required String conversationId,
    required ChatMessage userMessage,
    required ChatMessage assistantMessage,
    String workspace = '',
  }) async {
    final id = conversationId.trim();
    if (id.isEmpty) return;
    final file = File(p.join((await _historyDir()).path, '$id.json'));
    var existing = <ChatMessage>[];
    var title = '';
    if (await file.exists()) {
      try {
        final decoded = jsonDecode(await file.readAsString()) as Map<String, dynamic>;
        title = decoded['title']?.toString() ?? '';
        final rawMsgs = decoded['messages'] as List<dynamic>? ?? const [];
        existing = rawMsgs.whereType<Map<String, dynamic>>().map(ChatMessage.fromJson).toList();
      } catch (_) {}
    }
    if (title.isEmpty) {
      title = userMessage.content.split('\n').first.trim();
      if (title.length > 48) title = '${title.substring(0, 48)}...';
    }
    existing.add(userMessage);
    existing.add(assistantMessage);
    await file.writeAsString(
      jsonEncode({
        'id': id,
        'title': title,
        'workspace': workspace,
        'updated_at': DateTime.now().toUtc().toIso8601String(),
        'preview': assistantMessage.content.isNotEmpty
            ? assistantMessage.content.replaceAll('\n', ' ')
            : userMessage.content,
        'messages': existing.map((e) => e.toJson()).toList(),
      }),
      flush: true,
    );
  }

  Future<void> deleteLocalSnapshot(String conversationId) async {
    final file = File(p.join((await _historyDir()).path, '${conversationId.trim()}.json'));
    if (await file.exists()) {
      await file.delete();
    }
  }

  Future<List<ConversationSummary>> _readLocalSnapshotsIndex() async {
    final dir = await _historyDir();
    final items = <ConversationSummary>[];
    await for (final entity in dir.list(followLinks: false)) {
      if (entity is! File || !entity.path.endsWith('.json')) continue;
      try {
        final map = jsonDecode(await entity.readAsString()) as Map<String, dynamic>;
        items.add(ConversationSummary.fromJson(map));
      } catch (_) {}
    }
    return items;
  }

  String _sqliteBinary() {
    if (Platform.isMacOS && File('/usr/bin/sqlite3').existsSync()) {
      return '/usr/bin/sqlite3';
    }
    return 'sqlite3';
  }

  Future<List<ConversationSummary>> _readSqliteSummaries(String dbPath) async {
    if (Platform.isWindows || !await File(dbPath).exists()) return const [];
    try {
      final res = await Process.run(
        _sqliteBinary(),
        [
          '-json',
          dbPath,
          'SELECT conversation_id, title, preview, last_modified_time, workspace_uris '
              'FROM conversation_summaries ORDER BY last_modified_time DESC LIMIT 60;',
        ],
      ).timeout(const Duration(seconds: 4));
      if (res.exitCode != 0) return const [];
      final raw = res.stdout.toString().trim();
      if (raw.isEmpty || !raw.startsWith('[')) return const [];
      final rows = jsonDecode(raw) as List<dynamic>;
      return rows.whereType<Map<String, dynamic>>().map((row) {
        final id = row['conversation_id']?.toString() ?? '';
        final title = row['title']?.toString() ?? '';
        return ConversationSummary(
          id: id,
          title: title.isNotEmpty ? title : '会话 ${id.isNotEmpty ? id.substring(0, 8) : ''}',
          workspace: _extractFirstWorkspace(row['workspace_uris']?.toString() ?? ''),
          updatedAt: _parseFlexibleTime(row['last_modified_time']?.toString()),
          preview: row['preview']?.toString() ?? '',
        );
      }).where((e) => e.id.isNotEmpty).toList();
    } catch (_) {
      return const [];
    }
  }

  Future<List<ConversationSummary>> _readCacheMetadataJson(String jsonPath) async {
    final file = File(jsonPath);
    if (!await file.exists()) return const [];
    try {
      final map = jsonDecode(await file.readAsString());
      if (map is! Map<String, dynamic> || map['conversations'] is! Map) return const [];
      final convs = map['conversations'] as Map<String, dynamic>;
      final list = <ConversationSummary>[];
      for (final entry in convs.entries) {
        final summary = (entry.value as Map<String, dynamic>?)?['summary'];
        if (summary is! Map<String, dynamic>) continue;
        final id = summary['ID']?.toString() ?? entry.key;
        final title = summary['Title']?.toString() ?? '';
        final preview = summary['Preview']?.toString() ?? '';
        list.add(ConversationSummary(
          id: id,
          title: title.isNotEmpty ? title : (preview.isNotEmpty ? preview : '会话 ${id.substring(0, 8)}'),
          updatedAt: _parseFlexibleTime(summary['UpdatedAt']?.toString()),
          preview: preview,
        ));
      }
      return list;
    } catch (_) {
      return const [];
    }
  }

  Future<List<ConversationSummary>> _scanBrainTranscripts(String brainDir) async {
    final dir = Directory(brainDir);
    if (!await dir.exists()) return const [];
    final list = <ConversationSummary>[];
    try {
      await for (final entity in dir.list(followLinks: false)) {
        if (entity is! Directory) continue;
        final id = p.basename(entity.path);
        final tp = File(p.join(entity.path, '.system_generated', 'logs', 'transcript.jsonl'));
        if (!await tp.exists()) continue;
        final stat = await tp.stat();
        list.add(ConversationSummary(
          id: id,
          title: '会话 ${id.length >= 8 ? id.substring(0, 8) : id}',
          updatedAt: stat.modified.toUtc(),
          sizeLabel: '${(stat.size / 1024).toStringAsFixed(1)} KB',
        ));
      }
    } catch (_) {}
    return list;
  }

  Future<List<ConversationSummary>> _readCliConversationsList() async {
    final cliPath = await _envService.resolveCliPath();
    if (cliPath.isEmpty) return const [];
    try {
      final res = await Process.run(
        cliPath,
        ['conversations', 'list', '--limit', '50', '--sort', 'age'],
        environment: await _envService.buildCliEnv(),
      );
      final lines = res.stdout.toString().split(RegExp(r'\r?\n'));
      final list = <ConversationSummary>[];
      for (final line in lines) {
        final m = RegExp(
          r'([0-9a-fA-F]{8}-[0-9a-fA-F]{4}-[0-9a-fA-F]{4}-[0-9a-fA-F]{4}-[0-9a-fA-F]{12})',
        ).firstMatch(line);
        if (m == null) continue;
        final id = m.group(1)!;
        final remainder = line.replaceFirst(id, '').trim();
        list.add(ConversationSummary(
          id: id,
          title: remainder.isNotEmpty && !remainder.contains('(untitled)')
              ? remainder
              : 'CLI 会话 ${id.substring(0, 8)}',
          preview: line.trim(),
        ));
      }
      return list;
    } catch (_) {
      return const [];
    }
  }

  Future<List<ChatMessage>> _parseTranscriptJsonl(File file) async {
    final messages = <ChatMessage>[];
    final pendingSteps = <ChatStep>[];
    final pendingThinking = StringBuffer();
    var stepCounter = 0;

    try {
      final lines = file.openRead().transform(utf8.decoder).transform(const LineSplitter());
      await for (final line in lines) {
        if (!line.trimLeft().startsWith('{')) continue;
        Map<String, dynamic> obj;
        try {
          obj = jsonDecode(line) as Map<String, dynamic>;
        } catch (_) {
          continue;
        }
        final type = obj['type']?.toString() ?? '';
        final ts = _parseFlexibleTime(obj['created_at']?.toString()) ?? DateTime.now();

        if (type == 'USER_INPUT') {
          if (pendingSteps.isNotEmpty || pendingThinking.isNotEmpty) {
            pendingSteps.clear();
            pendingThinking.clear();
          }
          final clean = _cleanUserPrompt(obj['content']?.toString() ?? '');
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
            if (pendingThinking.isNotEmpty) pendingThinking.writeln();
            pendingThinking.write(thinking);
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
            pendingThinking.clear();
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

  Future<List<ChatMessage>> _readFtsFallback(String dbPath, String id) async {
    if (Platform.isWindows || !await File(dbPath).exists()) return const [];
    final safeId = id.replaceAll("'", '');
    try {
      final res = await Process.run(
        _sqliteBinary(),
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
        final userText = _cleanUserPrompt(r['user_body']?.toString() ?? '');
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

  String _cleanUserPrompt(String raw) {
    var text = raw.trim();
    final m = RegExp(r'<USER_REQUEST>\s*([\s\S]*?)\s*</USER_REQUEST>').firstMatch(text);
    if (m != null) {
      text = m.group(1)!.trim();
    }
    text = text.replaceAll(RegExp(r'<ADDITIONAL_METADATA>[\s\S]*?</ADDITIONAL_METADATA>'), '').trim();
    return text;
  }

  String _extractFirstWorkspace(String rawUris) {
    if (rawUris.isEmpty) return '';
    try {
      final arr = jsonDecode(rawUris) as List<dynamic>;
      if (arr.isNotEmpty) {
        return arr.first.toString().replaceFirst('file://', '');
      }
    } catch (_) {}
    return '';
  }

  DateTime? _parseFlexibleTime(String? raw) {
    if (raw == null || raw.trim().isEmpty) return null;
    final normalized = raw.trim().replaceFirst(' ', 'T').replaceFirst('+00:00', 'Z');
    return DateTime.tryParse(normalized)?.toLocal();
  }
}
