import '../models/account_profile.dart';
import '../models/agent_stream_event.dart';
import '../models/chat_message.dart';
import '../models/cli_model_info.dart';
import '../models/cli_settings_model.dart';
import '../models/conversation_summary.dart';
import '../models/execution_mode.dart';
import '../models/host_status.dart';
import '../models/reasoning_effort.dart';
import '../models/workspace_entry.dart';

/// 统一的 Antigravity 操作接口：桌面端由本地 CLI 引擎实现，手机端/跨机模式由远程桥接客户端实现。
abstract class AntigravityClient {
  bool get isRemote;
  String get connectionLabel;

  Future<HostStatus> fetchStatus();
  Future<List<CliModelInfo>> listModels();

  Future<List<AccountProfile>> listAccounts();
  Future<AccountProfile> saveCurrentAccount({
    String label = '',
    String tier = 'Gemini Pro',
  });
  Future<AccountProfile> loginNewAccount({
    String label = '',
    String tier = 'Gemini Pro',
  });
  Future<AccountProfile> switchAccount(String accountId);
  Future<void> updateAccountLabel(String accountId, String label, {String? tier});
  Future<void> deleteAccount(String accountId);
  Future<AccountProfile> refreshAccountQuota(String accountId);
  Future<List<AccountProfile>> refreshAllQuotas();
  Future<AccountProfile?> switchToBestAccount();

  Stream<AgentStreamEvent> sendPrompt({
    required String prompt,
    String? conversationId,
    String? model,
    ExecutionMode mode = ExecutionMode.defaultMode,
    ReasoningEffort effort = ReasoningEffort.auto,
    bool skipPermissions = false,
    bool sandbox = false,
    String? workspace,
  });

  Future<void> cancelRun(String runId);
  Future<List<ConversationSummary>> listConversations();
  Future<List<ChatMessage>> getConversationMessages(String conversationId);
  Future<void> deleteConversation(String conversationId);

  Future<List<String>> listRecentWorkspaces();
  Future<void> setActiveWorkspace(String path);
  Future<List<WorkspaceEntry>> browseDirectory(String path);
  Future<String> readFilePreview(String path);

  Future<CliSettingsModel> getSettings();
  Future<void> updateSettings(CliSettingsModel settings);
  Future<Map<String, dynamic>> getToolsOverview();
  Future<String> remoteControlAction(String action, {String? machineName});
}
