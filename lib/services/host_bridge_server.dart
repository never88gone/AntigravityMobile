import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:nsd/nsd.dart' as nsd;

import '../models/cli_settings_model.dart';
import '../models/execution_mode.dart';
import '../models/reasoning_effort.dart';
import '../models/remote_host_config.dart';
import 'desktop_cli_engine.dart';
import 'lan_udp_responder.dart';

/// 桌面端内置局域网/公网桥接服务：让 iOS / Android 手机端遥控电脑上的 Antigravity CLI 与多账号切换。
class HostBridgeServer {
  HostBridgeServer({
    required DesktopCliEngine engine,
    int udpListenPort = LanUdpResponder.defaultUdpPort,
  })  : _engine = engine,
        _udpListenPort = udpListenPort;

  final DesktopCliEngine _engine;
  final int _udpListenPort;
  HttpServer? _server;
  nsd.Registration? _nsdRegistration;
  LanUdpResponder? _udpResponder;
  final Set<WebSocket> _wsClients = {};
  String _token = '';
  int _port = 18920;
  List<String> _lanAddresses = const [];

  bool get isRunning => _server != null;
  int get port => _port;
  String get token => _token;
  List<String> get lanAddresses => _lanAddresses;

  String? get primaryPairingUri {
    if (_lanAddresses.isEmpty || _token.isEmpty) return null;
    return RemoteHostConfig(
      id: '${_lanAddresses.first}:$_port',
      name: Platform.localHostname,
      host: _lanAddresses.first,
      port: _port,
      token: _token,
    ).toPairingUri();
  }

  Future<void> start({int? preferredPort}) async {
    if (_server != null) return;
    _port = preferredPort ?? await _engine.getSavedBridgePort();
    _token = await _engine.getOrCreateBridgeToken();
    _lanAddresses = await _detectLanAddresses();

    try {
      _server = await HttpServer.bind(InternetAddress.anyIPv4, _port, shared: true);
    } catch (_) {
      // 如果默认端口被占用，回退到系统自动分配端口
      _server = await HttpServer.bind(InternetAddress.anyIPv4, 0, shared: true);
      _port = _server!.port;
    }

    _engine.updateBridgeState(
      running: true,
      port: _port,
      lanAddresses: _lanAddresses,
    );

    _server!.listen(_handleHttpRequest);
    _udpResponder = LanUdpResponder(
      httpPortProvider: () => _port,
      addressesProvider: () => _lanAddresses,
      listenPort: _udpListenPort,
    );
    await _udpResponder!.start();
    // mDNS 注册交由后台异步完成，避免系统 Bonjour 回调延迟阻断桥接与 UDP 启动
    unawaited(_registerMdns());
  }

  Future<void> stop() async {
    for (final ws in _wsClients.toList()) {
      await ws.close();
    }
    _wsClients.clear();
    await _udpResponder?.stop();
    _udpResponder = null;
    if (_nsdRegistration != null) {
      try {
        await nsd.unregister(_nsdRegistration!);
      } catch (_) {}
      _nsdRegistration = null;
    }
    await _server?.close(force: true);
    _server = null;
    _engine.updateBridgeState(
      running: false,
      port: _port,
      lanAddresses: _lanAddresses,
    );
  }

  Future<String> rotateToken() async {
    _token = await _engine.rotateBridgeToken();
    return _token;
  }

  Future<void> _registerMdns() async {
    try {
      _nsdRegistration = await nsd.register(
        nsd.Service(
          name: '糖葫芦重力-${Platform.localHostname}',
          type: '_thl-agy._tcp',
          port: _port,
          txt: {
            'platform': utf8.encode(Platform.operatingSystem),
            'host': utf8.encode(Platform.localHostname),
          },
        ),
      );
    } catch (_) {
      // 部分无 Bonjour 权限或虚拟网卡环境下容错跳过
    }
  }

  Future<List<String>> _detectLanAddresses() async {
    final ips = <String>[];
    try {
      final interfaces = await NetworkInterface.list(
        type: InternetAddressType.IPv4,
        includeLoopback: false,
      );
      for (final iface in interfaces) {
        for (final addr in iface.addresses) {
          final ip = addr.address;
          if (!ip.startsWith('127.') && !ip.startsWith('169.254.')) {
            ips.add(ip);
          }
        }
      }
      // 优先把常见私有网段排到最前
      ips.sort((a, b) {
        int score(String ip) {
          if (ip.startsWith('192.168.')) return 0;
          if (ip.startsWith('10.')) return 1;
          if (ip.startsWith('172.')) return 2;
          return 3;
        }
        return score(a).compareTo(score(b));
      });
    } catch (_) {}
    if (ips.isEmpty) ips.add('127.0.0.1');
    return ips;
  }

  bool _isAuthorized(HttpRequest req) {
    final header = req.headers.value(HttpHeaders.authorizationHeader) ?? '';
    if (header == 'Bearer $_token') return true;
    final queryToken = req.uri.queryParameters['token'] ?? '';
    return queryToken.isNotEmpty && queryToken == _token;
  }

  Future<void> _handleHttpRequest(HttpRequest req) async {
    req.response.headers.add('Access-Control-Allow-Origin', '*');
    req.response.headers.add('Access-Control-Allow-Headers', 'Authorization, Content-Type');
    req.response.headers.add('Access-Control-Allow-Methods', 'GET, POST, DELETE, OPTIONS');

    if (req.method == 'OPTIONS') {
      req.response.statusCode = HttpStatus.noContent;
      await req.response.close();
      return;
    }

    if (req.uri.path == '/health') {
      await _writeJson(req.response, {
        'ok': true,
        'app': '糖葫芦重力',
        'host': Platform.localHostname,
        'port': _port,
        'platform': Platform.operatingSystem,
        'addresses': _lanAddresses,
      });
      return;
    }

    if (!_isAuthorized(req)) {
      await _writeJson(
        req.response,
        {'error': 'Unauthorized: invalid bridge token'},
        statusCode: HttpStatus.unauthorized,
      );
      return;
    }

    if (req.uri.path == '/ws' && WebSocketTransformer.isUpgradeRequest(req)) {
      final ws = await WebSocketTransformer.upgrade(req);
      _handleWebSocket(ws);
      return;
    }

    try {
      final path = req.uri.path;
      final method = req.method;

      if (method == 'GET' && path == '/api/v1/status') {
        final status = await _engine.fetchStatus();
        await _writeJson(req.response, status.toJson());
      } else if (method == 'GET' && path == '/api/v1/models') {
        final models = await _engine.listModels();
        await _writeJson(
            req.response, {'models': models.map((e) => e.toJson()).toList()});
      } else if (method == 'GET' && path == '/api/v1/accounts') {
        final accounts = await _engine.listAccounts();
        await _writeJson(req.response, {
          'accounts': accounts.map((e) => e.toPublicJson()).toList(),
        });
      } else if (method == 'POST' && path == '/api/v1/accounts/save-current') {
        final body = await _readJsonBody(req);
        final saved = await _engine.saveCurrentAccount(
          label: body['label']?.toString() ?? '',
          tier: body['tier']?.toString() ?? 'Gemini Pro',
        );
        await _writeJson(req.response, {'account': saved.toPublicJson()});
      } else if (method == 'POST' && path == '/api/v1/accounts/login') {
        final body = await _readJsonBody(req);
        final saved = await _engine.loginNewAccount(
          label: body['label']?.toString() ?? '',
          tier: body['tier']?.toString() ?? 'Gemini Pro',
        );
        await _writeJson(req.response, {'account': saved.toPublicJson()});
      } else if (method == 'POST' && path == '/api/v1/accounts/switch') {
        final body = await _readJsonBody(req);
        final switched =
            await _engine.switchAccount(body['account_id']?.toString() ?? '');
        await _writeJson(req.response, {'account': switched.toPublicJson()});
      } else if (method == 'POST' && path == '/api/v1/accounts/switch-best') {
        final switched = await _engine.switchToBestAccount();
        await _writeJson(
            req.response, {'account': switched?.toPublicJson()});
      } else if (method == 'POST' && path == '/api/v1/accounts/label') {
        final body = await _readJsonBody(req);
        await _engine.updateAccountLabel(
          body['account_id']?.toString() ?? '',
          body['label']?.toString() ?? '',
          tier: body['tier']?.toString(),
        );
        await _writeJson(req.response, {'ok': true});
      } else if (method == 'POST' && path == '/api/v1/accounts/delete') {
        final body = await _readJsonBody(req);
        await _engine.deleteAccount(body['account_id']?.toString() ?? '');
        await _writeJson(req.response, {'ok': true});
      } else if (method == 'POST' && path == '/api/v1/accounts/quota') {
        final body = await _readJsonBody(req);
        final id = body['account_id']?.toString() ?? '';
        if (id.isEmpty) {
          final all = await _engine.refreshAllQuotas();
          await _writeJson(req.response, {
            'accounts': all.map((e) => e.toPublicJson()).toList(),
          });
        } else {
          final one = await _engine.refreshAccountQuota(id);
          await _writeJson(req.response, {'account': one.toPublicJson()});
        }
      } else if (method == 'GET' && path == '/api/v1/conversations') {
        final list = await _engine.listConversations();
        await _writeJson(req.response, {
          'conversations': list.map((e) => e.toJson()).toList(),
        });
      } else if (method == 'GET' && path == '/api/v1/conversations/messages') {
        final id = req.uri.queryParameters['id'] ?? '';
        final msgs = await _engine.getConversationMessages(id);
        await _writeJson(req.response, {
          'messages': msgs.map((e) => e.toJson()).toList(),
        });
      } else if (method == 'POST' && path == '/api/v1/conversations/messages') {
        final body = await _readJsonBody(req);
        final msgs = await _engine.getConversationMessages(
            body['conversation_id']?.toString() ?? '');
        await _writeJson(req.response, {
          'messages': msgs.map((e) => e.toJson()).toList(),
        });
      } else if (method == 'POST' && path == '/api/v1/conversations/delete') {
        final body = await _readJsonBody(req);
        await _engine
            .deleteConversation(body['conversation_id']?.toString() ?? '');
        await _writeJson(req.response, {'ok': true});
      } else if (method == 'GET' && path == '/api/v1/workspaces') {
        final list = await _engine.listRecentWorkspaces();
        await _writeJson(req.response, {'workspaces': list});
      } else if (method == 'POST' && path == '/api/v1/workspaces/active') {
        final body = await _readJsonBody(req);
        await _engine.setActiveWorkspace(body['path']?.toString() ?? '');
        await _writeJson(req.response, {'ok': true});
      } else if (method == 'POST' && path == '/api/v1/files/list') {
        final body = await _readJsonBody(req);
        final entries =
            await _engine.browseDirectory(body['path']?.toString() ?? '');
        await _writeJson(req.response, {
          'entries': entries.map((e) => e.toJson()).toList(),
        });
      } else if (method == 'POST' && path == '/api/v1/files/read') {
        final body = await _readJsonBody(req);
        final content =
            await _engine.readFilePreview(body['path']?.toString() ?? '');
        await _writeJson(req.response, {'content': content});
      } else if (method == 'GET' && path == '/api/v1/settings') {
        final settings = await _engine.getSettings();
        await _writeJson(req.response, settings.toJson());
      } else if (method == 'POST' && path == '/api/v1/settings') {
        final body = await _readJsonBody(req);
        await _engine.updateSettings(CliSettingsModel.fromJson(body));
        await _writeJson(req.response, {'ok': true});
      } else if (method == 'GET' && path == '/api/v1/tools') {
        final overview = await _engine.getToolsOverview();
        await _writeJson(req.response, overview);
      } else if (method == 'POST' && path == '/api/v1/remote-control') {
        final body = await _readJsonBody(req);
        final output = await _engine.remoteControlAction(
          body['action']?.toString() ?? 'status',
          machineName: body['machine_name']?.toString(),
        );
        await _writeJson(req.response, {'output': output});
      } else if (method == 'POST' && path == '/api/v1/runs/cancel') {
        final body = await _readJsonBody(req);
        await _engine.cancelRun(body['run_id']?.toString() ?? '');
        await _writeJson(req.response, {'ok': true});
      } else {
        await _writeJson(
          req.response,
          {'error': 'Not found: $path'},
          statusCode: HttpStatus.notFound,
        );
      }
    } catch (e) {
      await _writeJson(
        req.response,
        {'error': e.toString()},
        statusCode: HttpStatus.badRequest,
      );
    }
  }

  void _handleWebSocket(WebSocket ws) {
    _wsClients.add(ws);
    ws.listen(
      (raw) async {
        if (raw is! String) return;
        try {
          final msg = jsonDecode(raw) as Map<String, dynamic>;
          final action = msg['action']?.toString() ?? '';
          if (action == 'prompt') {
            final clientRunId = msg['client_run_id']?.toString() ?? '';
            final stream = _engine.sendPrompt(
              prompt: msg['prompt']?.toString() ?? '',
              conversationId: msg['conversation_id']?.toString(),
              model: msg['model']?.toString(),
              mode: ExecutionMode.fromCliValue(msg['mode']?.toString()),
              effort: ReasoningEffort.fromCliValue(msg['effort']?.toString()),
              skipPermissions: msg['skip_permissions'] == true,
              sandbox: msg['sandbox'] == true,
              workspace: msg['workspace']?.toString(),
            );
            await for (final ev in stream) {
              if (ws.readyState != WebSocket.open) break;
              ws.add(jsonEncode({
                'event': 'agent_stream',
                'client_run_id': clientRunId,
                'payload': ev.toJson(),
              }));
            }
            if (ws.readyState == WebSocket.open) {
              ws.add(jsonEncode({
                'event': 'agent_done',
                'client_run_id': clientRunId,
              }));
            }
          } else if (action == 'cancel') {
            await _engine.cancelRun(msg['run_id']?.toString() ?? '');
          } else if (action == 'ping') {
            ws.add(jsonEncode({'event': 'pong'}));
          }
        } catch (e) {
          if (ws.readyState == WebSocket.open) {
            ws.add(jsonEncode({'event': 'error', 'error': e.toString()}));
          }
        }
      },
      onDone: () => _wsClients.remove(ws),
      onError: (_) => _wsClients.remove(ws),
    );
  }

  Future<Map<String, dynamic>> _readJsonBody(HttpRequest req) async {
    final raw = await utf8.decoder.bind(req).join();
    if (raw.trim().isEmpty) return {};
    final decoded = jsonDecode(raw);
    return decoded is Map<String, dynamic> ? decoded : {};
  }

  Future<void> _writeJson(
    HttpResponse resp,
    Map<String, dynamic> payload, {
    int statusCode = HttpStatus.ok,
  }) async {
    resp.statusCode = statusCode;
    resp.headers.contentType = ContentType.json;
    resp.write(jsonEncode(payload));
    await resp.close();
  }
}
