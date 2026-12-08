import 'dart:async';
import 'dart:convert';
import 'dart:io';

import '../models/account_profile.dart';
import '../models/agent_stream_event.dart';
import '../models/chat_message.dart';
import '../models/chat_step.dart';
import '../models/cli_candidate.dart';
import '../models/cli_model_info.dart';
import '../models/cli_settings_model.dart';
import '../models/conversation_summary.dart';
import '../models/execution_mode.dart';
import '../models/host_status.dart';
import '../models/reasoning_effort.dart';
import '../models/token_usage.dart';
import '../models/workspace_entry.dart';
import 'antigravity_client.dart';
import 'cli_environment_service.dart';
import 'credential_vault.dart';
import 'desktop_account_service.dart';
import 'desktop_workspace_service.dart';

class DesktopCliEngine implements AntigravityClient {
  DesktopCliEngine({
    CredentialVault? vault,
    CliEnvironmentService? envService,
  }) : _envService = envService ?? CliEnvironmentService() {
    final credVault = vault ?? CredentialVault();
    _accountService = DesktopAccountService(
      vault: credVault,
      envService: _envService,
      hasActiveRuns: () => _activeRuns.isNotEmpty,
    );
    _workspaceService = DesktopWorkspaceService(envService: _envService);
  }

  final CliEnvironmentService _envService;
  late final DesktopAccountService _accountService;
  late final DesktopWorkspaceService _workspaceService;
  final Map<String, Process> _activeRuns = {};

  bool _bridgeRunning = false;
  int _bridgePort = 18920;
  List<String> _lanAddresses = const [];

  CliEnvironmentService get envService => _envService;

  void updateBridgeState({
    required bool running,
    required int port,
    required List<String> lanAddresses,
  }) {
    _bridgeRunning = running;
    _bridgePort = port;
    _lanAddresses = lanAddresses;
  }

  @override
  bool get isRemote => false;

  @override
  String get connectionLabel => '本机 CLI 直连 (${Platform.localHostname})';

  Future<void> init() async {
    await _workspaceService.init();
    await _envService.resolveCliPath();
  }

  Future<String> setCustomCliPath(String path) => _envService.setCustomCliPath(path);

  Future<List<CliCandidate>> detectCliCandidates() =>
      _envService.detectCliCandidates();

  Future<int> getSavedBridgePort() => _envService.getSavedBridgePort();

  Future<String> getOrCreateBridgeToken() => _envService.getOrCreateBridgeToken();

  Future<String> rotateBridgeToken() => _envService.rotateBridgeToken();

  @override
  Future<HostStatus> fetchStatus() async {
    await init();
    final cliPath = await _envService.resolveCliPath();
    final version = await _envService.fetchCliVersion(cliPath);
    final accounts = await _accountService.listAccounts();
    AccountProfile? activeProfile;
    for (final item in accounts) {
      if (item.isActive) {
        activeProfile = item;
        break;
      }
    }
    var activeEmail = activeProfile?.email ?? '';
    var activeLabel = activeProfile?.displayName ?? '';
    if (activeEmail.isEmpty) {
      activeEmail = await _accountService.detectActiveAccountEmail();
      activeLabel = activeEmail;
    }

    final settings = await _envService.getSettings();
    var rcStatus = '';
    if (cliPath.isNotEmpty) {
      try {
        rcStatus = await _envService.remoteControlAction('status');
      } catch (_) {}
    }

    return HostStatus(
      cliInstalled: cliPath.isNotEmpty,
      cliPath: cliPath,
      cliVersion: version,
      hostName: Platform.localHostname,
      platform: Platform.operatingSystem,
      activeAccountEmail: activeEmail,
      activeAccountLabel: activeLabel,
      activeModel: settings.model,
      workspacePath: _workspaceService.activeWorkspace,
      remoteControlStatus: rcStatus,
      bridgeRunning: _bridgeRunning,
      bridgePort: _bridgePort,
      lanAddresses: _lanAddresses,
    );
  }

  @override
  Future<List<CliModelInfo>> listModels() => _envService.listModels();

  @override
  Future<List<AccountProfile>> listAccounts() => _accountService.listAccounts();

  @override
  Future<AccountProfile> saveCurrentAccount({
    String label = '',
    String tier = 'Gemini Pro',
  }) =>
      _accountService.saveCurrentAccount(label: label, tier: tier);

  @override
  Future<AccountProfile> loginNewAccount({
    String label = '',
    String tier = 'Gemini Pro',
  }) =>
      _accountService.loginNewAccount(label: label, tier: tier);

  @override
  Future<AccountProfile> switchAccount(String accountId) =>
      _accountService.switchAccount(accountId);

  @override
  Future<void> updateAccountLabel(String accountId, String label,
          {String? tier}) =>
      _accountService.updateAccountLabel(accountId, label, tier: tier);

  @override
  Future<void> deleteAccount(String accountId) =>
      _accountService.deleteAccount(accountId);

  @override
  Future<AccountProfile> refreshAccountQuota(String accountId) =>
      _accountService.refreshAccountQuota(accountId);

  @override
  Future<List<AccountProfile>> refreshAllQuotas() =>
      _accountService.refreshAllQuotas();

  @override
  Future<AccountProfile?> switchToBestAccount() =>
      _accountService.switchToBestAccount();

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
    final cliPath = await _envService.requireCliPath();
    final runId = DateTime.now().microsecondsSinceEpoch.toString();
    var effectivePrompt = prompt;
    String? effectiveConvId = conversationId;
    String? workspaceOverride;

    if (conversationId != null && conversationId.isNotEmpty) {
      final hasCliDb = await _workspaceService.hasNativeCliDb(conversationId);
      if (!hasCliDb) {
        // IDE 历史对话不在 CLI 独立库中，自动注入历史提示词与问答摘要作为上下文接力
        final handoff = await _workspaceService.buildHandoffInput(
          conversationId: conversationId,
          userPrompt: prompt,
        );
        effectivePrompt = handoff.prompt;
        workspaceOverride = handoff.workspaceOverride;
        effectiveConvId = null;
      }
    }

    final candidateCwd = (workspace != null && workspace.isNotEmpty)
        ? workspace
        : (workspaceOverride ?? _workspaceService.activeWorkspace);
    final cwd = (candidateCwd.isNotEmpty && await Directory(candidateCwd).exists())
        ? candidateCwd
        : _envService.homeDir();

    final args = <String>[
      '-p',
      effectivePrompt,
      '--output-format',
      'stream-json',
      if (effectiveConvId != null && effectiveConvId.isNotEmpty) ...[
        '--conversation',
        effectiveConvId,
      ],
      if (model != null && model.isNotEmpty) ...['--model', model],
      if (mode != ExecutionMode.defaultMode) ...['--mode', mode.cliValue],
      if (effort != ReasoningEffort.auto) ...['--effort', effort.cliValue],
      if (skipPermissions) '--dangerously-skip-permissions',
      if (sandbox) '--sandbox',
    ];

    final proc = await Process.start(
      cliPath,
      args,
      workingDirectory: cwd,
      environment: await _envService.buildCliEnv(),
    );
    _activeRuns[runId] = proc;

    final controller = StreamController<AgentStreamEvent>();
    final stderrLines = <String>[];
    var resolvedConvId = conversationId ?? '';
    final stepsMap = <int, ChatStep>{};
    final textBuf = StringBuffer();
    String? finalResp;
    String? finalStatus;
    String? finalError;
    double? finalDuration;
    TokenUsage? finalUsage;

    proc.stderr
        .transform(utf8.decoder)
        .transform(const LineSplitter())
        .listen((line) {
      if (line.trim().isNotEmpty) stderrLines.add(line);
    });

    proc.stdout
        .transform(utf8.decoder)
        .transform(const LineSplitter())
        .listen(
      (line) {
        final trimmed = line.trim();
        if (trimmed.isEmpty || !trimmed.startsWith('{')) return;
        try {
          final json = jsonDecode(trimmed) as Map<String, dynamic>;
          final evName = json['event']?.toString() ?? '';
          if (evName == 'init') {
            final cid = json['conversation_id']?.toString();
            if (cid != null && cid.isNotEmpty) {
              resolvedConvId = cid;
              unawaited(_workspaceService.recordStarted(
                conversationId: cid,
                workspace: cwd,
                userMessage: ChatMessage(
                  id: 'u_$runId',
                  role: 'user',
                  content: prompt,
                  timestamp: DateTime.now().toUtc(),
                ),
              ));
            }
            controller.add(AgentStreamEvent(
              type: 'init',
              runId: runId,
              conversationId: cid,
              rawInit: json['init'] as Map<String, dynamic>?,
            ));
          } else if (evName == 'step_update') {
            final payload =
                json['step_update'] as Map<String, dynamic>? ?? const {};
            final cid = payload['conversation_id']?.toString();
            if (cid != null && cid.isNotEmpty) resolvedConvId = cid;
            final step = ChatStep.fromStreamPayload(payload);
            if (step.isResponse && step.textDelta.isNotEmpty) {
              textBuf.write(step.textDelta);
            }
            stepsMap[step.stepIndex] = step;
            controller.add(AgentStreamEvent(
              type: 'step_update',
              runId: runId,
              conversationId: cid,
              step: step,
            ));
          } else if (evName == 'result') {
            final resObj = json['result'] as Map<String, dynamic>? ?? const {};
            final cid = resObj['conversation_id']?.toString();
            if (cid != null && cid.isNotEmpty) resolvedConvId = cid;
            finalResp = resObj['response']?.toString();
            finalStatus = resObj['status']?.toString();
            finalError = resObj['error']?.toString();
            finalDuration = (resObj['duration_seconds'] as num?)?.toDouble();
            finalUsage = resObj['usage'] is Map<String, dynamic>
                ? TokenUsage.fromJson(resObj['usage'] as Map<String, dynamic>)
                : null;
            controller.add(AgentStreamEvent(
              type: 'result',
              runId: runId,
              conversationId: cid,
              finalResponse: finalResp,
              status: finalStatus,
              error: finalError,
              durationSeconds: finalDuration,
              usage: finalUsage,
            ));
          }
        } catch (e) {
          controller.add(AgentStreamEvent(
            type: 'error',
            runId: runId,
            error: '解析事件流失败: $e',
          ));
        }
      },
      onError: (Object err) {
        finalError = err.toString();
        controller.add(AgentStreamEvent(
          type: 'error',
          runId: runId,
          error: err.toString(),
        ));
      },
      onDone: () async {
        final exitCode = await proc.exitCode;
        _activeRuns.remove(runId);
        if (exitCode != 0 && stderrLines.isNotEmpty) {
          finalError = stderrLines.join('\n');
          controller.add(AgentStreamEvent(
            type: 'error',
            runId: runId,
            error: finalError,
          ));
        }
        final answerText = (finalResp != null && finalResp!.isNotEmpty)
            ? finalResp!
            : textBuf.toString();
        if (resolvedConvId.isNotEmpty &&
            (answerText.isNotEmpty || (finalError?.isNotEmpty ?? false))) {
          final now = DateTime.now().toUtc();
          final orderedSteps = stepsMap.values.toList()
            ..sort((a, b) => a.stepIndex.compareTo(b.stepIndex));
          await _workspaceService.recordExchange(
            conversationId: resolvedConvId,
            workspace: cwd,
            userMessage: ChatMessage(
              id: 'u_$runId',
              role: 'user',
              content: prompt,
              timestamp: now,
            ),
            assistantMessage: ChatMessage(
              id: 'a_$runId',
              role: 'assistant',
              content: answerText,
              timestamp: now,
              steps: orderedSteps,
              status: finalStatus,
              model: model,
              usage: finalUsage,
              durationSeconds: finalDuration,
              errorText: finalError,
            ),
          );
        }
        await controller.close();
      },
    );

    yield* controller.stream;
  }

  @override
  Future<void> cancelRun(String runId) async {
    if (runId.isEmpty) {
      for (final p in _activeRuns.values.toList()) {
        p.kill(ProcessSignal.sigint);
      }
      _activeRuns.clear();
      return;
    }
    _activeRuns.remove(runId)?.kill(ProcessSignal.sigint);
  }

  @override
  Future<List<ConversationSummary>> listConversations() =>
      _workspaceService.listConversations();

  @override
  Future<List<ChatMessage>> getConversationMessages(String conversationId) =>
      _workspaceService.getConversationMessages(conversationId);

  @override
  Future<void> deleteConversation(String conversationId) =>
      _workspaceService.deleteConversation(conversationId);

  @override
  Future<List<String>> listRecentWorkspaces() =>
      _workspaceService.listRecentWorkspaces();

  @override
  Future<void> setActiveWorkspace(String path) =>
      _workspaceService.setActiveWorkspace(path);

  @override
  Future<List<WorkspaceEntry>> browseDirectory(String path) =>
      _workspaceService.browseDirectory(path);

  @override
  Future<String> readFilePreview(String path) =>
      _workspaceService.readFilePreview(path);

  @override
  Future<CliSettingsModel> getSettings() => _envService.getSettings();

  @override
  Future<void> updateSettings(CliSettingsModel settings) =>
      _envService.updateSettings(settings);

  @override
  Future<Map<String, dynamic>> getToolsOverview() =>
      _envService.getToolsOverview();

  @override
  Future<String> remoteControlAction(String action, {String? machineName}) =>
      _envService.remoteControlAction(action, machineName: machineName);
}
