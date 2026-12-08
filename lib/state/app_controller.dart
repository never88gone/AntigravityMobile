import 'dart:async';
import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart' show ThemeMode;
import 'package:shared_preferences/shared_preferences.dart';

import '../models/account_profile.dart';
import '../models/chat_message.dart';
import '../models/cli_candidate.dart';
import '../models/cli_model_info.dart';
import '../models/cli_settings_model.dart';
import '../models/conversation_summary.dart';
import '../models/execution_mode.dart';
import '../models/host_status.dart';
import '../models/reasoning_effort.dart';
import '../models/remote_host_config.dart';
import '../services/antigravity_client.dart';
import '../services/desktop_cli_engine.dart';
import '../services/host_bridge_server.dart';
import 'account_pool_state.dart';
import 'chat_session_state.dart';
import 'cli_path_state.dart';
import 'desktop_workbench_state.dart';
import 'host_connection_state.dart';

/// 应用顶层状态协调器，聚合连接、多账号池与会话状态。
class AppController extends ChangeNotifier {
  AppController({AntigravityClient? initialClient}) {
    _connection.addListener(notifyListeners);
    _accountPool.addListener(notifyListeners);
    _chatSession.addListener(notifyListeners);
    _cliPathState.addListener(notifyListeners);
    workbench.addListener(notifyListeners);
    if (initialClient != null) {
      _connection.activeClient = initialClient;
      _initializing = false;
    }
  }

  static const _prefThemeModeKey = 'thl_theme_mode';

  final HostConnectionState _connection = HostConnectionState();
  final AccountPoolState _accountPool = AccountPoolState();
  final ChatSessionState _chatSession = ChatSessionState();
  final CliPathState _cliPathState = CliPathState();
  final DesktopWorkbenchState workbench = DesktopWorkbenchState();

  bool get isDesktopHostSupported =>
      !kIsWeb && (Platform.isMacOS || Platform.isWindows || Platform.isLinux);

  bool get isUsingRemoteHost => _connection.isUsingRemoteHost;
  HostBridgeServer? get bridgeServer => _connection.bridgeServer;
  DesktopCliEngine? get localEngine => _connection.localEngine;
  AntigravityClient? get client => _connection.activeClient;

  ThemeMode _themeMode = ThemeMode.dark;
  ThemeMode get themeMode => _themeMode;

  bool _initializing = true;
  bool get initializing => _initializing;

  String? _bannerError;
  String? get bannerError => _bannerError;

  List<CliCandidate> get cliCandidates => _cliPathState.candidates;
  bool get isDetectingCli => _cliPathState.isDetecting;
  bool get isMacosSandboxed => _cliPathState.isSandboxed;

  HostStatus? get hostStatus => _connection.hostStatus;
  List<RemoteHostConfig> get savedHosts => _connection.savedHosts;
  List<RemoteHostConfig> get discoveredHosts => _connection.discoveredHosts;
  bool get isScanningLan => _connection.isScanningLan;
  RemoteHostConfig? get activeRemoteHost => _connection.activeRemoteHost;

  List<AccountProfile> get accounts => _accountPool.accounts;
  bool get accountBusy => _accountPool.busy;
  AccountProfile? get activeAccount => _accountPool.activeAccount;

  String? get activeConversationId => _chatSession.activeConversationId;
  String get selectedModel => _chatSession.selectedModel;
  ExecutionMode get selectedMode => _chatSession.selectedMode;
  ReasoningEffort get selectedEffort => _chatSession.selectedEffort;
  bool get skipPermissions => _chatSession.skipPermissions;
  bool get sandbox => _chatSession.sandbox;
  List<ChatMessage> get messages => List.unmodifiable(_chatSession.messages);
  bool get isSending => _chatSession.isSending;
  bool get isLoadingHistory => _chatSession.isLoadingHistory;

  List<CliModelInfo> _models = const [];
  List<CliModelInfo> get models => _models;

  List<ConversationSummary> _conversations = const [];
  List<ConversationSummary> get conversations => _conversations;

  List<String> _recentWorkspaces = const [];
  List<String> get recentWorkspaces => _recentWorkspaces;

  CliSettingsModel _cliSettings = const CliSettingsModel();
  CliSettingsModel get cliSettings => _cliSettings;

  Map<String, dynamic> _toolsOverview = const {};
  Map<String, dynamic> get toolsOverview => _toolsOverview;

  Future<void> initialize() async {
    _initializing = true;
    notifyListeners();

    final prefs = await SharedPreferences.getInstance();
    final themeIndex = prefs.getInt(_prefThemeModeKey);
    if (themeIndex != null &&
        themeIndex >= 0 &&
        themeIndex < ThemeMode.values.length) {
      _themeMode = ThemeMode.values[themeIndex];
    }

    _connection.loadSavedHosts(prefs);
    // 初始化桌面端桥接服务的同时，不阻塞首屏直接异步启动局域网发现
    unawaited(_connection.startDiscovery());

    if (isDesktopHostSupported) {
      await _connection.initDesktopHost();
      unawaited(_cliPathState.detectCandidates(localEngine));
      unawaited(workbench.detectIdeApp());
      unawaited(refreshAll());
    } else {
      final last = await _connection.findLastConnectedHost(prefs);
      if (last != null) {
        unawaited(connectToRemoteHost(last, silent: true));
      }
    }

    _initializing = false;
    notifyListeners();
  }

  Future<void> setThemeMode(ThemeMode mode) async {
    _themeMode = mode;
    notifyListeners();
    final prefs = await SharedPreferences.getInstance();
    await prefs.setInt(_prefThemeModeKey, mode.index);
  }

  void clearError() {
    _bannerError = null;
    notifyListeners();
  }

  Future<void> switchToLocalHost() async {
    if (!isDesktopHostSupported) return;
    await _connection.switchToLocalHost();
    _bannerError = null;
    await refreshAll();
  }

  Future<bool> connectToRemoteHost(
    RemoteHostConfig config, {
    bool silent = false,
  }) async {
    try {
      await _connection.connectRemote(config);
      _bannerError = null;
      await refreshAll();
      return true;
    } catch (e) {
      if (!silent) {
        _bannerError = '连接主机 ${config.host}:${config.port} 失败: $e';
        notifyListeners();
      }
      return false;
    }
  }

  Future<void> removeSavedHost(String hostId) async {
    final switchedLocal =
        await _connection.removeSavedHost(hostId, isDesktopHostSupported);
    if (switchedLocal) await refreshAll();
  }

  Future<void> scanLanHosts() => _connection.startDiscovery();

  Future<void> restartDiscovery() => scanLanHosts();

  Future<void> toggleBridgeServer(bool enable) async {
    if (bridgeServer == null) return;
    if (enable) {
      await bridgeServer!.start();
    } else {
      await bridgeServer!.stop();
    }
    await refreshStatus();
  }

  Future<void> rotateBridgeToken() async {
    if (bridgeServer == null) return;
    await bridgeServer!.rotateToken();
    notifyListeners();
  }

  Future<void> refreshAll() async {
    if (client == null) return;
    unawaited(refreshModels());
    unawaited(refreshToolsOverview());
    unawaited(refreshAccounts());
    await Future.wait([
      refreshStatus(),
      refreshConversations(),
      refreshWorkspaces(),
      refreshSettings(),
    ]);
    unawaited(workbench.loadDirectory(client, hostStatus?.workspacePath ?? ''));
  }

  Future<void> refreshStatus() async {
    if (client == null) return;
    try {
      await _connection.refreshStatus();
      _bannerError = null;
    } catch (e) {
      _bannerError = '获取主机状态失败: $e';
      notifyListeners();
    }
  }

  Future<void> refreshModels() async {
    if (client == null) return;
    try {
      _models = await client!.listModels();
      if (_chatSession.selectedModel.isEmpty &&
          hostStatus?.activeModel.isNotEmpty == true) {
        _chatSession.selectedModel = hostStatus!.activeModel;
      }
    } catch (_) {}
    notifyListeners();
  }

  Future<void> refreshAccounts() async {
    if (client == null) return;
    try {
      await _accountPool.refresh(client);
    } catch (e) {
      _bannerError = '读取账号列表失败: $e';
      notifyListeners();
    }
  }

  Future<void> refreshConversations() async {
    if (client == null) return;
    try {
      _conversations = await client!.listConversations();
    } catch (_) {}
    notifyListeners();
  }

  Future<void> refreshWorkspaces() async {
    if (client == null) return;
    try {
      _recentWorkspaces = await client!.listRecentWorkspaces();
    } catch (_) {}
    notifyListeners();
  }

  Future<void> refreshSettings() async {
    if (client == null) return;
    try {
      _cliSettings = await client!.getSettings();
    } catch (_) {}
    notifyListeners();
  }

  Future<void> refreshToolsOverview() async {
    if (client == null) return;
    try {
      _toolsOverview = await client!.getToolsOverview();
    } catch (e) {
      _bannerError = '获取工具概览失败: $e';
    }
    notifyListeners();
  }

  Future<void> saveCurrentAccount({
    String label = '',
    String tier = 'Gemini Pro',
  }) async {
    if (client == null) return;
    try {
      await _accountPool.saveCurrent(client!, label: label, tier: tier);
      await refreshStatus();
    } catch (e) {
      _bannerError = e.toString();
      notifyListeners();
    }
  }

  Future<void> loginNewAccount({
    String label = '',
    String tier = 'Gemini Pro',
  }) async {
    if (client == null) return;
    try {
      await _accountPool.loginNew(client!, label: label, tier: tier);
      await refreshStatus();
    } catch (e) {
      _bannerError = e.toString();
      notifyListeners();
    }
  }

  Future<void> switchAccount(String accountId) async {
    if (client == null) return;
    try {
      await _accountPool.switchAccount(client!, accountId);
      await refreshStatus();
    } catch (e) {
      _bannerError = e.toString();
      notifyListeners();
    }
  }

  Future<void> switchToBestAccount() async {
    if (client == null) return;
    try {
      await _accountPool.switchToBest(client!);
      await refreshStatus();
    } catch (e) {
      _bannerError = e.toString();
      notifyListeners();
    }
  }

  Future<void> refreshAccountQuota(String accountId) async {
    if (client == null) return;
    try {
      await _accountPool.refreshOneQuota(client!, accountId);
    } catch (e) {
      _bannerError = e.toString();
      notifyListeners();
    }
  }

  Future<void> refreshAllQuotas() async {
    if (client == null) return;
    try {
      await _accountPool.refreshAllQuotas(client!);
    } catch (e) {
      _bannerError = e.toString();
      notifyListeners();
    }
  }

  Future<void> updateAccountLabel(
    String accountId,
    String label, {
    String? tier,
  }) async {
    if (client == null) return;
    await client!.updateAccountLabel(accountId, label, tier: tier);
    await refreshAccounts();
  }

  Future<void> deleteAccount(String accountId) async {
    if (client == null) return;
    await client!.deleteAccount(accountId);
    await refreshAccounts();
  }

  void setSelectedModel(String model) {
    _chatSession.selectedModel = model;
    notifyListeners();
  }

  void setSelectedMode(ExecutionMode mode) {
    _chatSession.selectedMode = mode;
    notifyListeners();
  }

  void setSelectedEffort(ReasoningEffort effort) {
    _chatSession.selectedEffort = effort;
    notifyListeners();
  }

  void setSkipPermissions(bool val) {
    _chatSession.skipPermissions = val;
    notifyListeners();
  }

  void setSandbox(bool val) {
    _chatSession.sandbox = val;
    notifyListeners();
  }

  void startNewConversation() => _chatSession.startNewConversation();

  Future<void> resumeConversation(ConversationSummary summary) =>
      _chatSession.resumeConversation(client, summary);

  Future<void> deleteConversation(String id) async {
    if (client == null) return;
    await client!.deleteConversation(id);
    if (_chatSession.activeConversationId == id) startNewConversation();
    await refreshConversations();
  }

  Future<void> setWorkspace(String path) async {
    if (client == null) return;
    try {
      await client!.setActiveWorkspace(path);
      await refreshStatus();
      await refreshWorkspaces();
      unawaited(workbench.loadDirectory(client, path));
    } catch (e) {
      _bannerError = e.toString();
      notifyListeners();
    }
  }

  Future<void> sendMessage(String text) async {
    if (client == null) return;
    await _chatSession.sendMessage(
      client: client!,
      text: text,
      accountEmail: activeAccount?.email ?? hostStatus?.activeAccountEmail,
      workspacePath: hostStatus?.workspacePath,
      onComplete: refreshConversations,
    );
  }

  Future<void> cancelCurrentRun() => _chatSession.cancelCurrentRun(client);

  Future<void> updateCliSettings(CliSettingsModel next) async {
    if (client == null) return;
    await client!.updateSettings(next);
    _cliSettings = next;
    notifyListeners();
  }

  Future<void> detectLocalCliPaths() =>
      _cliPathState.detectCandidates(localEngine);

  Future<String> selectCliPath(String pathOrDir) async {
    final resolved = await _cliPathState.selectPath(localEngine, pathOrDir);
    await refreshAll();
    return resolved;
  }

  Future<String?> pickCliDirectory() async {
    final resolved = await _cliPathState.pickDirectory(
      localEngine,
      initialDirectory: hostStatus?.cliPath,
    );
    if (resolved != null) await refreshAll();
    return resolved;
  }

  Future<String?> pickCliExecutable() async {
    final resolved = await _cliPathState.pickExecutable(
      localEngine,
      initialDirectory: hostStatus?.cliPath,
    );
    if (resolved != null) await refreshAll();
    return resolved;
  }

  Future<String> runRemoteControlAction(String action, {String? machineName}) async {
    if (client == null) return '';
    final out = await client!.remoteControlAction(action, machineName: machineName);
    await refreshStatus();
    return out;
  }

  @override
  void dispose() {
    _connection.removeListener(notifyListeners);
    _accountPool.removeListener(notifyListeners);
    _chatSession.removeListener(notifyListeners);
    _cliPathState.removeListener(notifyListeners);
    workbench.removeListener(notifyListeners);
    _connection.dispose();
    _accountPool.dispose();
    _chatSession.dispose();
    _cliPathState.dispose();
    workbench.dispose();
    super.dispose();
  }
}
