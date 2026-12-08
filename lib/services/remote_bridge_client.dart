import 'dart:async';
import 'dart:convert';

import 'package:http/http.dart' as http;
import 'package:web_socket_channel/web_socket_channel.dart';

import '../models/account_profile.dart';
import '../models/agent_stream_event.dart';
import '../models/chat_message.dart';
import '../models/cli_model_info.dart';
import '../models/cli_settings_model.dart';
import '../models/conversation_summary.dart';
import '../models/execution_mode.dart';
import '../models/host_status.dart';
import '../models/reasoning_effort.dart';
import '../models/remote_host_config.dart';
import '../models/workspace_entry.dart';
import 'antigravity_client.dart';

/// 移动端 / 跨机远程客户端：通过桌面端暴露的 HostBridgeServer 操作电脑上的 Antigravity CLI 与多账号池。
class RemoteBridgeClient implements AntigravityClient {
  RemoteBridgeClient({
    required this.hostConfig,
    http.Client? httpClient,
  }) : _http = httpClient ?? http.Client();

  final RemoteHostConfig hostConfig;
  final http.Client _http;

  @override
  bool get isRemote => true;

  @override
  String get connectionLabel => '${hostConfig.name} (${hostConfig.host}:${hostConfig.port})';

  Map<String, String> get _headers => {
        'Authorization': 'Bearer ${hostConfig.token}',
        'Content-Type': 'application/json',
      };

  Uri _uri(String path) => Uri.parse('${hostConfig.httpBaseUrl}$path');

  Future<Map<String, dynamic>> _get(String path) async {
    final resp = await _http
        .get(_uri(path), headers: _headers)
        .timeout(const Duration(seconds: 30));
    return _decodeResponse(resp);
  }

  Future<Map<String, dynamic>> _post(String path, [Map<String, dynamic>? body]) async {
    final resp = await _http
        .post(
          _uri(path),
          headers: _headers,
          body: jsonEncode(body ?? const {}),
        )
        .timeout(const Duration(seconds: 90));
    return _decodeResponse(resp);
  }

  Map<String, dynamic> _decodeResponse(http.Response resp) {
    final text = utf8.decode(resp.bodyBytes);
    final decoded = text.isNotEmpty ? jsonDecode(text) : <String, dynamic>{};
    final map = decoded is Map<String, dynamic>
        ? decoded
        : <String, dynamic>{'data': decoded};
    if (resp.statusCode >= 400) {
      throw StateError(map['error']?.toString() ?? '请求失败 (${resp.statusCode})');
    }
    return map;
  }

  @override
  Future<HostStatus> fetchStatus() async =>
      HostStatus.fromJson(await _get('/api/v1/status'));

  @override
  Future<List<CliModelInfo>> listModels() async {
    final data = await _get('/api/v1/models');
    final list = data['models'] as List<dynamic>? ?? const [];
    return list
        .whereType<Map<String, dynamic>>()
        .map(CliModelInfo.fromJson)
        .toList();
  }

  @override
  Future<List<AccountProfile>> listAccounts() async {
    final data = await _get('/api/v1/accounts');
    final list = data['accounts'] as List<dynamic>? ?? const [];
    return list
        .whereType<Map<String, dynamic>>()
        .map(AccountProfile.fromJson)
        .toList();
  }

  @override
  Future<AccountProfile> saveCurrentAccount({
    String label = '',
    String tier = 'Gemini Pro',
  }) async {
    final data = await _post('/api/v1/accounts/save-current', {
      'label': label,
      'tier': tier,
    });
    return AccountProfile.fromJson(data['account'] as Map<String, dynamic>);
  }

  @override
  Future<AccountProfile> loginNewAccount({
    String label = '',
    String tier = 'Gemini Pro',
  }) async {
    final data = await _post('/api/v1/accounts/login', {
      'label': label,
      'tier': tier,
    });
    return AccountProfile.fromJson(data['account'] as Map<String, dynamic>);
  }

  @override
  Future<AccountProfile> switchAccount(String accountId) async {
    final data =
        await _post('/api/v1/accounts/switch', {'account_id': accountId});
    return AccountProfile.fromJson(data['account'] as Map<String, dynamic>);
  }

  @override
  Future<AccountProfile?> switchToBestAccount() async {
    final data = await _post('/api/v1/accounts/switch-best');
    final raw = data['account'];
    if (raw is Map<String, dynamic>) {
      return AccountProfile.fromJson(raw);
    }
    return null;
  }

  @override
  Future<void> updateAccountLabel(String accountId, String label,
      {String? tier}) async {
    await _post('/api/v1/accounts/label', {
      'account_id': accountId,
      'label': label,
      'tier': ?tier,
    });
  }

  @override
  Future<void> deleteAccount(String accountId) async {
    await _post('/api/v1/accounts/delete', {'account_id': accountId});
  }

  @override
  Future<AccountProfile> refreshAccountQuota(String accountId) async {
    final data =
        await _post('/api/v1/accounts/quota', {'account_id': accountId});
    return AccountProfile.fromJson(data['account'] as Map<String, dynamic>);
  }

  @override
  Future<List<AccountProfile>> refreshAllQuotas() async {
    final data = await _post('/api/v1/accounts/quota', {});
    final list = data['accounts'] as List<dynamic>? ?? const [];
    return list
        .whereType<Map<String, dynamic>>()
        .map(AccountProfile.fromJson)
        .toList();
  }

  @override
  Stream<AgentStreamEvent> sendPrompt({
    required String prompt,
    String? conversationId,
    String? model,
    ExecutionMode mode = ExecutionMode.defaultMode,
    ReasoningEffort effort = ReasoningEffort.auto,
    bool skipPermissions = false,
    bool sandbox = false,
    String? workspace,
  }) async* {
    final clientRunId = DateTime.now().microsecondsSinceEpoch.toString();
    final wsUri = Uri.parse(
        '${hostConfig.wsUrl}?token=${Uri.encodeQueryComponent(hostConfig.token)}');
    final channel = WebSocketChannel.connect(wsUri);
    await channel.ready;

    channel.sink.add(jsonEncode({
      'action': 'prompt',
      'client_run_id': clientRunId,
      'prompt': prompt,
      if (conversationId != null && conversationId.isNotEmpty)
        'conversation_id': conversationId,
      if (model != null && model.isNotEmpty) 'model': model,
      'mode': mode.cliValue,
      'effort': effort.cliValue,
      'skip_permissions': skipPermissions,
      'sandbox': sandbox,
      if (workspace != null && workspace.isNotEmpty) 'workspace': workspace,
    }));

    try {
      await for (final raw in channel.stream) {
        if (raw is! String) continue;
        final msg = jsonDecode(raw) as Map<String, dynamic>;
        final ev = msg['event']?.toString() ?? '';
        if (ev == 'agent_stream' &&
            msg['client_run_id']?.toString() == clientRunId) {
          yield AgentStreamEvent.fromJson(
              msg['payload'] as Map<String, dynamic>);
        } else if (ev == 'agent_done' &&
            msg['client_run_id']?.toString() == clientRunId) {
          break;
        } else if (ev == 'error') {
          yield AgentStreamEvent(
            type: 'error',
            runId: clientRunId,
            error: msg['error']?.toString() ?? '远程流错误',
          );
          break;
        }
      }
    } finally {
      await channel.sink.close();
    }
  }

  @override
  Future<void> cancelRun(String runId) async {
    await _post('/api/v1/runs/cancel', {'run_id': runId});
  }

  @override
  Future<List<ConversationSummary>> listConversations() async {
    final data = await _get('/api/v1/conversations');
    final list = data['conversations'] as List<dynamic>? ?? const [];
    return list
        .whereType<Map<String, dynamic>>()
        .map(ConversationSummary.fromJson)
        .toList();
  }

  @override
  Future<List<ChatMessage>> getConversationMessages(String conversationId) async {
    final encoded = Uri.encodeQueryComponent(conversationId);
    final data = await _get('/api/v1/conversations/messages?id=$encoded');
    final list = data['messages'] as List<dynamic>? ?? const [];
    return list
        .whereType<Map<String, dynamic>>()
        .map(ChatMessage.fromJson)
        .toList();
  }

  @override
  Future<void> deleteConversation(String conversationId) async {
    await _post('/api/v1/conversations/delete',
        {'conversation_id': conversationId});
  }

  @override
  Future<List<String>> listRecentWorkspaces() async {
    final data = await _get('/api/v1/workspaces');
    return (data['workspaces'] as List<dynamic>? ?? const [])
        .map((e) => e.toString())
        .toList();
  }

  @override
  Future<void> setActiveWorkspace(String path) async {
    await _post('/api/v1/workspaces/active', {'path': path});
  }

  @override
  Future<List<WorkspaceEntry>> browseDirectory(String path) async {
    final data = await _post('/api/v1/files/list', {'path': path});
    final list = data['entries'] as List<dynamic>? ?? const [];
    return list
        .whereType<Map<String, dynamic>>()
        .map(WorkspaceEntry.fromJson)
        .toList();
  }

  @override
  Future<String> readFilePreview(String path) async {
    final data = await _post('/api/v1/files/read', {'path': path});
    return data['content']?.toString() ?? '';
  }

  @override
  Future<CliSettingsModel> getSettings() async =>
      CliSettingsModel.fromJson(await _get('/api/v1/settings'));

  @override
  Future<void> updateSettings(CliSettingsModel settings) async {
    await _post('/api/v1/settings', settings.toJson());
  }

  @override
  Future<Map<String, dynamic>> getToolsOverview() async =>
      _get('/api/v1/tools');

  @override
  Future<String> remoteControlAction(String action, {String? machineName}) async {
    final data = await _post('/api/v1/remote-control', {
      'action': action,
      'machine_name': ?machineName,
    });
    return data['output']?.toString() ?? '';
  }
}
