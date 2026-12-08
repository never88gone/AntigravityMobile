import 'dart:io';
import 'dart:ui' show Offset, Size;

import 'package:flutter/widgets.dart' show ListView;
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:thl_antigravity/main.dart';
import 'package:thl_antigravity/models/account_profile.dart';
import 'package:thl_antigravity/models/agent_stream_event.dart';
import 'package:thl_antigravity/models/chat_message.dart';
import 'package:thl_antigravity/models/cli_model_info.dart';
import 'package:thl_antigravity/models/cli_settings_model.dart';
import 'package:thl_antigravity/models/conversation_summary.dart';
import 'package:thl_antigravity/models/execution_mode.dart';
import 'package:thl_antigravity/models/host_status.dart';
import 'package:thl_antigravity/models/quota_summary.dart';
import 'package:thl_antigravity/models/reasoning_effort.dart';
import 'package:thl_antigravity/models/remote_host_config.dart';
import 'package:thl_antigravity/models/workspace_entry.dart';
import 'package:thl_antigravity/services/antigravity_client.dart';
import 'package:thl_antigravity/services/cli_environment_service.dart';
import 'package:thl_antigravity/services/conversation_context_builder.dart';
import 'package:thl_antigravity/services/conversation_history_service.dart';
import 'package:thl_antigravity/services/credential_vault.dart';
import 'package:thl_antigravity/services/desktop_cli_engine.dart';
import 'package:thl_antigravity/services/discovery_service.dart';
import 'package:thl_antigravity/services/host_bridge_server.dart';
import 'package:thl_antigravity/state/app_controller.dart';

class _FakeAntigravityClient implements AntigravityClient {
  _FakeAntigravityClient({this.longHistoryCount = 0});

  final int longHistoryCount;

  @override
  bool get isRemote => false;

  @override
  String get connectionLabel => '测试主机';

  @override
  Future<void> cancelRun(String runId) async {}

  @override
  Future<List<WorkspaceEntry>> browseDirectory(String path) async => const [];

  @override
  Future<void> deleteAccount(String accountId) async {}

  @override
  Future<void> deleteConversation(String conversationId) async {}

  @override
  Future<HostStatus> fetchStatus() async => const HostStatus(
        cliInstalled: true,
        cliVersion: '1.5.25',
        hostName: 'TestMac',
        activeAccountEmail: 'pro1@example.com',
        workspacePath: '/tmp/demo',
      );

  @override
  Future<CliSettingsModel> getSettings() async => const CliSettingsModel();

  @override
  Future<Map<String, dynamic>> getToolsOverview() async => const {};

  @override
  Future<List<AccountProfile>> listAccounts() async => const [];

  @override
  Future<List<ConversationSummary>> listConversations() async => [
        const ConversationSummary(
          id: 'conv_hist_123456',
          title: '历史开发讨论',
          workspace: '/tmp/demo',
          preview: '已经帮你完成架构重构',
          source: 'cli',
        ),
        if (longHistoryCount > 0)
          const ConversationSummary(
            id: 'conv_long_hist',
            title: '超长历史对话测试',
            workspace: '/tmp/demo',
            preview: '最新一条回复消息',
          ),
      ];

  @override
  Future<List<ChatMessage>> getConversationMessages(
      String conversationId) async {
    if (conversationId == 'conv_long_hist' && longHistoryCount > 0) {
      return List.generate(
        longHistoryCount,
        (i) => ChatMessage(
          id: 'long_msg_$i',
          role: i.isEven ? 'user' : 'assistant',
          content: '长对话测试记录第 ${i + 1} 条内容，用于验证默认滚动到最底部显示最新消息。',
          timestamp: DateTime(2026, 12, 8, 9, 0).add(Duration(minutes: i)),
        ),
      );
    }
    return [
      ChatMessage(
        id: 'u_hist_1',
        role: 'user',
        content: '帮我看看之前的项目方案',
        timestamp: DateTime(2026, 12, 8, 9, 0),
      ),
      ChatMessage(
        id: 'a_hist_1',
        role: 'assistant',
        content: '这是之前的方案梳理结果。',
        timestamp: DateTime(2026, 12, 8, 9, 1),
      ),
    ];
  }

  @override
  Future<List<CliModelInfo>> listModels() async => const [];

  @override
  Future<List<String>> listRecentWorkspaces() async => const [];

  @override
  Future<AccountProfile> loginNewAccount({
    String label = '',
    String tier = 'Gemini Pro',
  }) =>
      throw UnimplementedError();

  @override
  Future<String> readFilePreview(String path) async => '';

  @override
  Future<AccountProfile> refreshAccountQuota(String accountId) =>
      throw UnimplementedError();

  @override
  Future<List<AccountProfile>> refreshAllQuotas() async => const [];

  @override
  Future<String> remoteControlAction(String action, {String? machineName}) async =>
      '';

  @override
  Future<AccountProfile> saveCurrentAccount({
    String label = '',
    String tier = 'Gemini Pro',
  }) =>
      throw UnimplementedError();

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
  }) =>
      const Stream.empty();

  @override
  Future<void> setActiveWorkspace(String path) async {}

  @override
  Future<AccountProfile> switchAccount(String accountId) =>
      throw UnimplementedError();

  @override
  Future<AccountProfile?> switchToBestAccount() async => null;

  @override
  Future<void> updateAccountLabel(String accountId, String label,
      {String? tier}) async {}

  @override
  Future<void> updateSettings(CliSettingsModel settings) async {}
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  test('QuotaSummary 正确解析 agy usage --json 输出并计算可用分', () {
    final cliOutput = <String, dynamic>{
      'status': 'SUCCESS',
      'command': {
        'name': 'usage',
        'data': {
          'groups': [
            {
              'name': 'Gemini Models',
              'buckets': [
                {
                  'id': 'gemini-weekly',
                  'name': 'Weekly Limit Remaining',
                  'window': 'weekly',
                  'remaining_fraction': 0.55,
                  'reset_time': '2026-12-13T05:04:34Z',
                },
                {
                  'id': 'gemini-5h',
                  'name': 'Five Hour Limit Remaining',
                  'window': '5h',
                  'remaining_fraction': 0.80,
                  'reset_time': '2026-12-07T13:28:56Z',
                },
              ],
            },
          ],
        },
      },
    };

    final quota = QuotaSummary.fromCliUsageJson(cliOutput);
    expect(quota.weeklyBucket?.remainingPercent, 55);
    expect(quota.fiveHourBucket?.remainingPercent, 80);
    expect(quota.availabilityScore, closeTo(0.725, 0.001));
  });

  test('RemoteHostConfig 正确生成并解析二维码配对 URI', () {
    const config = RemoteHostConfig(
      id: '192.168.1.27:18920',
      name: 'MacStudio',
      host: '192.168.1.27',
      port: 18920,
      token: 'secretToken123',
      useTls: true,
    );

    final uri = config.toPairingUri();
    final parsed = RemoteHostConfig.tryParsePairingUri(uri);
    expect(parsed, isNotNull);
    expect(parsed!.host, '192.168.1.27');
    expect(parsed.port, 18920);
    expect(parsed.token, 'secretToken123');
    expect(parsed.name, 'MacStudio');
    expect(parsed.useTls, isTrue);
  });

  test('CredentialVault 加密写入与解密还原多账号档案', () async {
    final tmpDir = await Directory.systemTemp.createTemp('thl_vault_test_');
    try {
      final vault = CredentialVault(overrideSupportDir: tmpDir);
      final profiles = [
        const AccountProfile(
          id: '1',
          email: 'pro1@gmail.com',
          label: '主力会员',
          isActive: true,
          hasCredential: true,
          credentialPayload: '{"refresh_token":"tok_abc"}',
        ),
        const AccountProfile(
          id: '2',
          email: 'pro2@gmail.com',
          label: '备用会员',
          isActive: false,
          hasCredential: true,
          credentialPayload: '{"refresh_token":"tok_xyz"}',
        ),
      ];
      await vault.saveProfiles(profiles);
      final loaded = await vault.loadProfiles();
      expect(loaded.length, 2);
      expect(loaded[0].email, 'pro1@gmail.com');
      expect(loaded[1].credentialPayload, '{"refresh_token":"tok_xyz"}');

      // 确认落盘文件中不包含明文 token
      final rawFile = await File('${tmpDir.path}/account_vault_v1.enc').readAsString();
      expect(rawFile.contains('tok_abc'), isFalse);
      expect(rawFile.contains('pro1@gmail.com'), isFalse);
    } finally {
      await tmpDir.delete(recursive: true);
    }
  });

  test('HostBridgeServer + DiscoveryService 真实 UDP 广播与 HTTP 扫描可发现桌面主机', () async {
    SharedPreferences.setMockInitialValues({
      'thl_bridge_token': 'test_secret_token_never_leaked',
    });
    const testUdpPort = 28921;
    final server = HostBridgeServer(
      engine: DesktopCliEngine(),
      udpListenPort: testUdpPort,
    );
    await server.start(preferredPort: 0);
    final discovery = DiscoveryService(
      udpPort: testUdpPort,
      httpPort: server.port,
      enableMdns: false,
    );

    try {
      await discovery.startDiscovery(includeSubnetScan: true);
      final hosts = discovery.currentHosts;
      expect(hosts, isNotEmpty);
      expect(hosts.any((h) => h.port == server.port), isTrue);
      for (final host in hosts) {
        // 发现广播仅下发非敏感主机元数据，绝对不得泄露配对令牌
        expect(host.token, isEmpty);
        expect(host.discoverySource, isNotEmpty);
      }
    } finally {
      discovery.dispose();
      await server.stop();
    }
  });

  test('CliEnvironmentService 支持传入 agy 目录自动定位可执行文件并列出候选', () async {
    SharedPreferences.setMockInitialValues({});
    final tmpDir = await Directory.systemTemp.createTemp('thl_cli_dir_test_');
    try {
      final exeName = Platform.isWindows ? 'agy.exe' : 'agy';
      final exeFile = File('${tmpDir.path}${Platform.pathSeparator}$exeName');
      await exeFile.writeAsString('#!/bin/sh\necho 1.5.25\n');
      if (!Platform.isWindows) {
        await Process.run('chmod', ['+x', exeFile.path]);
      }

      final envSvc = CliEnvironmentService();
      final resolved = await envSvc.setCustomCliPath(tmpDir.path);
      expect(resolved, exeFile.path);

      final candidates = await envSvc.detectCliCandidates();
      expect(candidates.any((c) => c.path == exeFile.path && c.isSelected), isTrue);
    } finally {
      await tmpDir.delete(recursive: true);
    }
  });

  test('ConversationHistoryService 写入与还原本地历史对话记录', () async {
    final tmpDir = await Directory.systemTemp.createTemp('thl_hist_test_');
    try {
      final svc = ConversationHistoryService(
        envService: CliEnvironmentService(),
        overrideHistoryDir: tmpDir,
      );
      await svc.appendExchange(
        conversationId: 'conv_test_001',
        workspace: '/tmp/proj',
        userMessage: ChatMessage(
          id: 'u1',
          role: 'user',
          content: '请帮我查一下目录结构',
          timestamp: DateTime(2026, 12, 8, 10, 0),
        ),
        assistantMessage: ChatMessage(
          id: 'a1',
          role: 'assistant',
          content: '当前目录结构包含 lib/ 和 test/。',
          timestamp: DateTime(2026, 12, 8, 10, 1),
        ),
      );
      final msgs = await svc.loadConversationMessages('conv_test_001');
      expect(msgs.length, 2);
      expect(msgs[0].content, '请帮我查一下目录结构');
      expect(msgs[1].content, '当前目录结构包含 lib/ 和 test/。');

      final builder = ConversationContextBuilder(
        envService: CliEnvironmentService(),
        historyService: svc,
      );
      expect(await builder.hasNativeCliDb('conv_test_001'), isFalse);
      final handoff = await builder.buildHandoffInput(
        conversationId: 'conv_test_001',
        userPrompt: '获取当前修改的进度',
      );
      expect(handoff.prompt.contains('请帮我查一下目录结构'), isTrue);
      expect(handoff.prompt.contains('获取当前修改的进度'), isTrue);
      expect(
        ConversationContextBuilder.unwrapHandoffUserPrompt(handoff.prompt),
        '获取当前修改的进度',
      );
    } finally {
      await tmpDir.delete(recursive: true);
    }
  });

  testWidgets('糖葫芦重力主页面渲染完整且支持 Tab 切换、历史对话恢复与设置子页面', (tester) async {
    SharedPreferences.setMockInitialValues({});
    final controller = AppController(initialClient: _FakeAntigravityClient());
    await controller.refreshAll();

    await tester.pumpWidget(ThlAntigravityApp(controller: controller));
    await tester.pumpAndSettle();

    expect(find.text('糖葫芦重力 · Antigravity 控制台'), findsOneWidget);
    expect(find.text('查看历史 AI 对话 (1)'), findsOneWidget);
    await tester.tap(find.text('查看历史 AI 对话 (1)'));
    await tester.pumpAndSettle();
    expect(find.text('历史开发讨论'), findsOneWidget);

    await tester.tap(find.text('历史开发讨论'));
    await tester.pumpAndSettle();
    expect(find.text('帮我看看之前的项目方案'), findsOneWidget);
    expect(find.text('这是之前的方案梳理结果。'), findsOneWidget);

    // 打开对话提示词清单并校验可输出提取出的提示词
    await tester.tap(find.byTooltip('查看与输出对话提示词'));
    await tester.pumpAndSettle();
    expect(find.text('对话提示词清单 (1)'), findsOneWidget);
    expect(find.text('复制全部提示词'), findsOneWidget);
    await tester.tapAt(const Offset(10, 10));
    await tester.pumpAndSettle();

    expect(find.text('会员池'), findsOneWidget);
    await tester.tap(find.text('会员池'));
    await tester.pumpAndSettle();
    expect(find.text('Gemini Pro 多会员切换池'), findsOneWidget);

    expect(find.text('设置'), findsOneWidget);
    await tester.tap(find.text('设置'));
    await tester.pumpAndSettle();
    expect(find.text('外观与主题'), findsOneWidget);
    expect(find.text('CLI 运行策略'), findsOneWidget);
    expect(find.text('联系方式'), findsOneWidget);
    expect(find.text('关于糖葫芦重力'), findsOneWidget);
    // 设置一级页面保持清爽，联系方式细节仅在子页面展示
    expect(find.text('https://www.thltv.com'), findsNothing);

    await tester.tap(find.text('联系方式'));
    await tester.pumpAndSettle();
    expect(find.text('联系我们与官方渠道'), findsOneWidget);
    expect(find.text('https://www.thltv.com'), findsOneWidget);
    expect(find.text('support@thltv.com'), findsOneWidget);
    expect(find.text('https://t.me/tanghulutvos'), findsOneWidget);

    await tester.pageBack();
    await tester.pumpAndSettle();
    await tester.tap(find.text('外观与主题'));
    await tester.pumpAndSettle();
    expect(find.text('主题配色模式'), findsOneWidget);
  });

  testWidgets('宽屏桌面工作台渲染三栏布局与 Antigravity 操控中心', (tester) async {
    tester.view.physicalSize = const Size(1360, 860);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    SharedPreferences.setMockInitialValues({});
    final controller = AppController(initialClient: _FakeAntigravityClient());
    await controller.refreshAll();

    await tester.pumpWidget(ThlAntigravityApp(controller: controller));
    await tester.pumpAndSettle();

    expect(find.text('对话 (1)'), findsOneWidget);
    expect(find.text('CLI 1'), findsOneWidget);
    expect(find.text('IDE 0'), findsOneWidget);
    expect(find.text('CLI'), findsWidgets);
    expect(find.text('文件树'), findsOneWidget);
    expect(find.text('Antigravity 运行与桌面联动'), findsOneWidget);
    expect(find.text('Remote Control 守护进程'), findsOneWidget);
    expect(find.text('MCP / 插件 / Agents'), findsOneWidget);
    expect(find.textContaining('⌘N 新对话'), findsOneWidget);

    await tester.tap(find.text('文件树'));
    await tester.pumpAndSettle();
    expect(find.byTooltip('返回上级目录'), findsOneWidget);

    await tester.tap(find.text('提示词 (0)'));
    await tester.pumpAndSettle();
    expect(find.textContaining('自动抽取所有用户提示词'), findsOneWidget);
  });

  testWidgets('打开长历史对话时默认滚动到最底部展示最新记录，支持上翻后一键回到底部', (tester) async {
    tester.view.physicalSize = const Size(1280, 760);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    SharedPreferences.setMockInitialValues({});
    final controller = AppController(
      initialClient: _FakeAntigravityClient(longHistoryCount: 40),
    );
    await controller.refreshAll();

    await tester.pumpWidget(ThlAntigravityApp(controller: controller));
    await tester.pumpAndSettle();

    await tester.tap(find.text('超长历史对话测试').first);
    await tester.pumpAndSettle();

    // 最底部（第 40 条）与恢复提示应当直接可见，最顶部（第 1 条）应在视口外
    expect(find.textContaining('长对话测试记录第 40 条内容'), findsOneWidget);
    expect(find.textContaining('已恢复历史会话「超长历史对话测试」'), findsOneWidget);
    expect(find.textContaining('长对话测试记录第 1 条内容'), findsNothing);
    expect(find.text('最新对话'), findsNothing);

    // 向上拖动查看更早的历史消息，应出现「最新对话」回到底部按钮
    await tester.drag(
      find.ancestor(
        of: find.textContaining('长对话测试记录第 40 条内容'),
        matching: find.byType(ListView),
      ),
      const Offset(0, 600),
    );
    await tester.pumpAndSettle();
    expect(find.text('最新对话'), findsOneWidget);

    // 点击「最新对话」平滑回到底部
    await tester.tap(find.text('最新对话'));
    await tester.pumpAndSettle();
    expect(find.textContaining('长对话测试记录第 40 条内容'), findsOneWidget);
    expect(find.text('最新对话'), findsNothing);
  });
}
