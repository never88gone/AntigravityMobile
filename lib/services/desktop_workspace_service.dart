import 'dart:convert';
import 'dart:io';

import 'package:path/path.dart' as p;
import 'package:shared_preferences/shared_preferences.dart';

import '../models/chat_message.dart';
import '../models/conversation_summary.dart';
import '../models/workspace_entry.dart';
import 'cli_environment_service.dart';
import 'conversation_context_builder.dart';
import 'conversation_history_service.dart';

/// 负责桌面端工作区管理、本地文件浏览预览以及 CLI 历史会话列表与清理。
class DesktopWorkspaceService {
  DesktopWorkspaceService({
    required CliEnvironmentService envService,
    ConversationHistoryService? historyService,
  })  : _envService = envService,
        _historyService =
            historyService ?? ConversationHistoryService(envService: envService) {
    _contextBuilder = ConversationContextBuilder(
      envService: _envService,
      historyService: _historyService,
    );
  }

  static const _prefWorkspaceKey = 'thl_active_workspace';
  static const _prefRecentWorkspacesKey = 'thl_recent_workspaces';

  final CliEnvironmentService _envService;
  final ConversationHistoryService _historyService;
  late final ConversationContextBuilder _contextBuilder;
  String _activeWorkspace = '';
  List<String> _recentWorkspaces = const [];

  String get activeWorkspace => _activeWorkspace;

  Future<void> init() async {
    final prefs = await SharedPreferences.getInstance();
    _activeWorkspace = prefs.getString(_prefWorkspaceKey) ?? '';
    _recentWorkspaces =
        prefs.getStringList(_prefRecentWorkspacesKey) ?? <String>[];
    if (_activeWorkspace.isEmpty ||
        !await Directory(_activeWorkspace).exists()) {
      _activeWorkspace = _envService.homeDir();
    }
  }

  Future<List<ConversationSummary>> listConversations() =>
      _historyService.listAllConversations();

  Future<List<ChatMessage>> getConversationMessages(String conversationId) =>
      _historyService.loadConversationMessages(conversationId);

  Future<bool> hasNativeCliDb(String conversationId) =>
      _contextBuilder.hasNativeCliDb(conversationId);

  Future<({String prompt, String? workspaceOverride})> buildHandoffInput({
    required String conversationId,
    required String userPrompt,
  }) =>
      _contextBuilder.buildHandoffInput(
        conversationId: conversationId,
        userPrompt: userPrompt,
      );

  Future<void> recordStarted({
    required String conversationId,
    required ChatMessage userMessage,
    String workspace = '',
  }) =>
      _historyService.recordStarted(
        conversationId: conversationId,
        userMessage: userMessage,
        workspace: workspace,
      );

  Future<void> recordExchange({
    required String conversationId,
    required ChatMessage userMessage,
    required ChatMessage assistantMessage,
    String workspace = '',
  }) =>
      _historyService.appendExchange(
        conversationId: conversationId,
        userMessage: userMessage,
        assistantMessage: assistantMessage,
        workspace: workspace,
      );

  Future<void> deleteConversation(String conversationId) async {
    await _historyService.deleteLocalSnapshot(conversationId);
    final cliPath = await _envService.resolveCliPath();
    if (cliPath.isEmpty) return;
    try {
      await Process.run(
        cliPath,
        ['conversations', 'clean', conversationId],
        environment: await _envService.buildCliEnv(),
      );
    } catch (_) {}
  }

  Future<List<String>> listRecentWorkspaces() async {
    final prefs = await SharedPreferences.getInstance();
    _recentWorkspaces =
        prefs.getStringList(_prefRecentWorkspacesKey) ?? <String>[];
    final combined = <String>{
      if (_activeWorkspace.isNotEmpty) _activeWorkspace,
      ..._recentWorkspaces,
    };
    return combined.toList();
  }

  Future<void> setActiveWorkspace(String path) async {
    final dir = Directory(path);
    if (!await dir.exists()) {
      throw StateError('目录不存在: $path');
    }
    _activeWorkspace = path;
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(_prefWorkspaceKey, path);
    final list = List<String>.from(
        prefs.getStringList(_prefRecentWorkspacesKey) ?? <String>[]);
    list.remove(path);
    list.insert(0, path);
    if (list.length > 15) list.removeRange(15, list.length);
    _recentWorkspaces = list;
    await prefs.setStringList(_prefRecentWorkspacesKey, list);
  }

  Future<List<WorkspaceEntry>> browseDirectory(String path) async {
    final targetPath = path.isEmpty ? _activeWorkspace : path;
    final dir = Directory(targetPath);
    if (!await dir.exists()) {
      throw StateError('目录不存在: $targetPath');
    }
    final entities = await dir.list(followLinks: false).toList();
    final entries = <WorkspaceEntry>[];
    for (final entity in entities) {
      final name = p.basename(entity.path);
      if (name == '.DS_Store') continue;
      final stat = await entity.stat();
      entries.add(WorkspaceEntry(
        name: name,
        path: entity.path,
        isDirectory: stat.type == FileSystemEntityType.directory,
        sizeBytes: stat.size,
        modifiedAt: stat.modified,
      ));
    }
    entries.sort((a, b) {
      if (a.isDirectory != b.isDirectory) {
        return a.isDirectory ? -1 : 1;
      }
      return a.name.toLowerCase().compareTo(b.name.toLowerCase());
    });
    return entries;
  }

  Future<String> readFilePreview(String path) async {
    final file = File(path);
    if (!await file.exists()) {
      throw StateError('文件不存在: $path');
    }
    final size = await file.length();
    if (size > 256 * 1024) {
      final stream = file.openRead(0, 256 * 1024);
      final bytes =
          await stream.fold<List<int>>([], (acc, chunk) => acc..addAll(chunk));
      return '${utf8.decode(bytes, allowMalformed: true)}\n\n... [文件超过 256KB，已截断预览]';
    }
    final bytes = await file.readAsBytes();
    return utf8.decode(bytes, allowMalformed: true);
  }
}
