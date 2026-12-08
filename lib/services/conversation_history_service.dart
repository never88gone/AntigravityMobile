import 'dart:convert';
import 'dart:io';

import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';

import '../models/chat_message.dart';
import '../models/conversation_summary.dart';
import 'cli_environment_service.dart';
import 'conversation_context_builder.dart';
import 'conversation_transcript_reader.dart';

/// 多源历史 AI 对话读写器：聚合 Antigravity IDE/CLI 数据库、transcript.jsonl 与本应用本地对话快照。
class ConversationHistoryService {
  ConversationHistoryService({
    required CliEnvironmentService envService,
    Directory? overrideHistoryDir,
    ConversationTranscriptReader? transcriptReader,
  })  : _envService = envService,
        _overrideHistoryDir = overrideHistoryDir,
        _transcriptReader =
            transcriptReader ?? const ConversationTranscriptReader();

  final CliEnvironmentService _envService;
  final Directory? _overrideHistoryDir;
  final ConversationTranscriptReader _transcriptReader;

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

  Future<Set<String>> _listNativeCliDbIds() async {
    final home = _envService.homeDir();
    if (home.isEmpty) return const {};
    final dir = Directory(p.join(home, '.gemini', 'antigravity-cli', 'conversations'));
    if (!await dir.exists()) return const {};
    final ids = <String>{};
    await for (final entity in dir.list(followLinks: false)) {
      if (entity is File && entity.path.endsWith('.db')) {
        ids.add(p.basenameWithoutExtension(entity.path));
      }
    }
    return ids;
  }

  Future<List<ConversationSummary>> listAllConversations() async {
    final merged = <String, ConversationSummary>{};
    final cliDbIds = await _listNativeCliDbIds();

    bool isGenericTitle(String t) =>
        t.isEmpty ||
        t == '(untitled)' ||
        t.startsWith('会话 ') ||
        t.startsWith('CLI 会话 ') ||
        t.startsWith('以下是你在「') ||
        RegExp(r'^\d+(\.\d+)?\s+[KMG]?B\s+\d{4}-\d{2}-\d{2}').hasMatch(t);

    void upsert(ConversationSummary item) {
      if (item.id.isEmpty) return;
      final prev = merged[item.id];
      final resolvedSource = (item.source == 'cli' ||
              prev?.source == 'cli' ||
              cliDbIds.contains(item.id))
          ? 'cli'
          : 'ide';
      if (prev == null) {
        merged[item.id] = ConversationSummary(
          id: item.id,
          title: item.title,
          workspace: item.workspace,
          updatedAt: item.updatedAt,
          sizeLabel: item.sizeLabel,
          preview: item.preview,
          source: resolvedSource,
          isRunning: item.isRunning,
        );
        return;
      }
      final bestTitle = !isGenericTitle(item.title)
          ? item.title
          : (!isGenericTitle(prev.title) ? prev.title : item.title);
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
        source: resolvedSource,
        isRunning: item.isRunning || prev.isRunning,
      );
    }

    for (final item in await _readLocalSnapshotsIndex()) {
      upsert(item);
    }
    for (final root in _geminiRoots()) {
      for (final item in await _readSqliteSummaries(p.join(root, 'conversation_summaries.db'), cliDbIds: cliDbIds)) {
        upsert(item);
      }
      for (final item in await _readCacheMetadataJson(p.join(root, 'cache', 'conversation_metadata.json'), cliDbIds: cliDbIds)) {
        upsert(item);
      }
      for (final item in await _scanBrainTranscripts(p.join(root, 'brain'), cliDbIds: cliDbIds)) {
        upsert(item);
      }
    }
    for (final item in await _readCliConversationsList(cliDbIds)) {
      upsert(item);
    }

    // 对缺失有效标题的 CLI 会话，直接从 transcript.jsonl 首条用户输入还原干净标题
    final home = _envService.homeDir();
    if (home.isNotEmpty) {
      for (final id in cliDbIds) {
        final existing = merged[id];
        if (existing != null && isGenericTitle(existing.title)) {
          final tp = File(p.join(home, '.gemini', 'antigravity-cli', 'brain', id, '.system_generated', 'logs', 'transcript.jsonl'));
          if (await tp.exists()) {
            final cleanTitle = await _transcriptReader.extractFirstUserTitle(tp);
            if (cleanTitle.isNotEmpty) {
              merged[id] = ConversationSummary(
                id: existing.id,
                title: cleanTitle,
                workspace: existing.workspace,
                updatedAt: existing.updatedAt,
                sizeLabel: existing.sizeLabel,
                preview: cleanTitle,
                source: existing.source,
                isRunning: existing.isRunning,
              );
            }
          }
        }
      }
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
        final parsed = await _transcriptReader.parseTranscriptJsonl(tp);
        if (parsed.isNotEmpty) return parsed;
      }
    }

    for (final root in _geminiRoots()) {
      final ftsMsgs = await _transcriptReader.readFtsFallback(
        p.join(root, 'conversation_summaries.db'),
        trimmed,
      );
      if (ftsMsgs.isNotEmpty) return ftsMsgs;
    }

    return const [];
  }

  Future<void> recordStarted({
    required String conversationId,
    required ChatMessage userMessage,
    String workspace = '',
  }) async {
    final id = conversationId.trim();
    if (id.isEmpty) return;
    final file = File(p.join((await _historyDir()).path, '$id.json'));
    if (await file.exists()) return;
    final cleanFirst = userMessage.content.split('\n').first.trim();
    final title = cleanFirst.length > 48 ? '${cleanFirst.substring(0, 48)}...' : cleanFirst;
    await file.writeAsString(
      jsonEncode({
        'id': id,
        'title': title,
        'workspace': workspace,
        'source': 'cli',
        'is_running': true,
        'updated_at': DateTime.now().toUtc().toIso8601String(),
        'preview': userMessage.content,
        'messages': [userMessage.toJson()],
      }),
      flush: true,
    );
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
        'source': 'cli',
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
        map['source'] = 'cli';
        items.add(ConversationSummary.fromJson(map));
      } catch (_) {}
    }
    return items;
  }

  Future<List<ConversationSummary>> _readSqliteSummaries(
    String dbPath, {
    required Set<String> cliDbIds,
  }) async {
    if (Platform.isWindows || !await File(dbPath).exists()) return const [];
    try {
      final res = await Process.run(
        ConversationTranscriptReader.sqliteBinary(),
        [
          '-json',
          dbPath,
          'SELECT conversation_id, title, preview, last_modified_time, workspace_uris, status, source '
              'FROM conversation_summaries ORDER BY last_modified_time DESC LIMIT 60;',
        ],
      ).timeout(const Duration(seconds: 4));
      if (res.exitCode != 0) return const [];
      final raw = res.stdout.toString().trim();
      if (raw.isEmpty || !raw.startsWith('[')) return const [];
      final rows = jsonDecode(raw) as List<dynamic>;
      return rows.whereType<Map<String, dynamic>>().map((row) {
        final id = row['conversation_id']?.toString() ?? '';
        final rawPreview = ConversationContextBuilder.unwrapHandoffUserPrompt(
          row['preview']?.toString() ?? '',
        );
        final rawTitle = row['title']?.toString().trim() ?? '';
        final fallbackTitle = rawPreview.isNotEmpty && !rawPreview.startsWith('以下是你在「')
            ? rawPreview.split('\n').first.trim()
            : '会话 ${id.isNotEmpty ? id.substring(0, 8) : ''}';
        final rowSrc = row['source']?.toString().toUpperCase() ?? '';
        final src = (cliDbIds.contains(id) || rowSrc.contains('CLI')) ? 'cli' : 'ide';
        final running = row['status']?.toString() == 'CASCADE_RUN_STATUS_RUNNING';
        return ConversationSummary(
          id: id,
          title: rawTitle.isNotEmpty ? rawTitle : fallbackTitle,
          workspace: _extractFirstWorkspace(row['workspace_uris']?.toString() ?? ''),
          updatedAt: ConversationTranscriptReader.parseFlexibleTime(
            row['last_modified_time']?.toString(),
          ),
          preview: rawPreview,
          source: src,
          isRunning: running,
        );
      }).where((e) => e.id.isNotEmpty).toList();
    } catch (_) {
      return const [];
    }
  }

  Future<List<ConversationSummary>> _readCacheMetadataJson(
    String jsonPath, {
    required Set<String> cliDbIds,
  }) async {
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
        final preview = ConversationContextBuilder.unwrapHandoffUserPrompt(
          summary['Preview']?.toString() ?? '',
        );
        list.add(ConversationSummary(
          id: id,
          title: title.isNotEmpty ? title : (preview.isNotEmpty ? preview : '会话 ${id.substring(0, 8)}'),
          updatedAt: ConversationTranscriptReader.parseFlexibleTime(
            summary['UpdatedAt']?.toString(),
          ),
          preview: preview,
          source: cliDbIds.contains(id) ? 'cli' : 'ide',
        ));
      }
      return list;
    } catch (_) {
      return const [];
    }
  }

  Future<List<ConversationSummary>> _scanBrainTranscripts(
    String brainDir, {
    required Set<String> cliDbIds,
  }) async {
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
          source: cliDbIds.contains(id) ? 'cli' : 'ide',
        ));
      }
    } catch (_) {}
    return list;
  }

  Future<List<ConversationSummary>> _readCliConversationsList(
    Set<String> cliDbIds,
  ) async {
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
      final rowStrip = RegExp(
        r'^[\d.]+\s+[KMG]?B\s+\d{4}-\d{2}-\d{2}\s+\d{2}:\d{2}\s+\S+\s+(.*)$',
      );
      for (final line in lines) {
        final m = RegExp(
          r'([0-9a-fA-F]{8}-[0-9a-fA-F]{4}-[0-9a-fA-F]{4}-[0-9a-fA-F]{4}-[0-9a-fA-F]{12})',
        ).firstMatch(line);
        if (m == null) continue;
        final id = m.group(1)!;
        if (!cliDbIds.contains(id)) continue;
        var remainder = line.replaceFirst(id, '').trim();
        final stripMatch = rowStrip.firstMatch(remainder);
        if (stripMatch != null) {
          remainder = stripMatch.group(1)!.trim();
        }
        remainder = ConversationContextBuilder.unwrapHandoffUserPrompt(remainder);
        list.add(ConversationSummary(
          id: id,
          title: remainder.isNotEmpty && !remainder.contains('(untitled)')
              ? remainder
              : 'CLI 会话 ${id.substring(0, 8)}',
          preview: remainder,
          source: 'cli',
          isRunning: line.toLowerCase().contains('active'),
        ));
      }
      return list;
    } catch (_) {
      return const [];
    }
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
}
