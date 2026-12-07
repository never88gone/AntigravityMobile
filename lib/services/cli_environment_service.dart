import 'dart:convert';
import 'dart:io';
import 'dart:math';

import 'package:path/path.dart' as p;
import 'package:shared_preferences/shared_preferences.dart';

import '../models/cli_model_info.dart';
import '../models/cli_settings_model.dart';

/// 负责探测 Antigravity CLI 路径、构造代理环境变量、读写 settings.json 与查询工具/守护进程状态。
class CliEnvironmentService {
  static const _prefCustomCliPathKey = 'thl_custom_cli_path';
  static const _prefBridgePortKey = 'thl_bridge_port';
  static const _prefBridgeTokenKey = 'thl_bridge_token';

  String _cachedCliPath = '';
  String _cachedCliVersion = '';
  List<CliModelInfo> _cachedModels = const [];
  DateTime? _modelsCachedAt;

  String homeDir() =>
      Platform.environment['HOME'] ?? Platform.environment['USERPROFILE'] ?? '';

  Future<String> resolveCliPath() async {
    final prefs = await SharedPreferences.getInstance();
    final custom = prefs.getString(_prefCustomCliPathKey)?.trim() ?? '';
    if (custom.isNotEmpty && await File(custom).exists()) {
      _cachedCliPath = custom;
      return custom;
    }

    final home = homeDir();
    final candidates = <String>[
      if (Platform.isWindows) ...[
        if (home.isNotEmpty) p.join(home, '.local', 'bin', 'agy.exe'),
        if (home.isNotEmpty) p.join(home, '.gemini', 'bin', 'agy.exe'),
        p.join(
          Platform.environment['LOCALAPPDATA'] ?? '',
          'Programs',
          'antigravity',
          'agy.exe',
        ),
      ] else ...[
        if (home.isNotEmpty) p.join(home, '.local', 'bin', 'agy'),
        if (home.isNotEmpty) p.join(home, '.gemini', 'bin', 'agy'),
        '/opt/homebrew/bin/agy',
        '/usr/local/bin/agy',
      ],
    ];

    for (final path in candidates) {
      if (path.isNotEmpty && await File(path).exists()) {
        _cachedCliPath = path;
        return path;
      }
    }

    try {
      final res = await Process.run(
        Platform.isWindows ? 'where' : 'which',
        ['agy'],
      );
      if (res.exitCode == 0) {
        final firstLine =
            res.stdout.toString().split(RegExp(r'\r?\n')).first.trim();
        if (firstLine.isNotEmpty && await File(firstLine).exists()) {
          _cachedCliPath = firstLine;
          return firstLine;
        }
      }
    } catch (_) {}

    _cachedCliPath = '';
    return '';
  }

  Future<void> setCustomCliPath(String path) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(_prefCustomCliPathKey, path.trim());
    _cachedCliPath = '';
    _cachedCliVersion = '';
    await resolveCliPath();
  }

  Future<String> requireCliPath() async {
    final path =
        _cachedCliPath.isNotEmpty ? _cachedCliPath : await resolveCliPath();
    if (path.isEmpty) {
      throw StateError('未在本机检测到 Antigravity CLI (agy)，请先安装或指定路径');
    }
    return path;
  }

  Future<Map<String, String>> buildCliEnv() async {
    final env = Map<String, String>.from(Platform.environment);
    if (Platform.isMacOS &&
        !env.containsKey('https_proxy') &&
        !env.containsKey('HTTPS_PROXY')) {
      try {
        final res = await Process.run('scutil', ['--proxy']);
        if (res.exitCode == 0) {
          final text = res.stdout.toString();
          final httpMatch = RegExp(r'HTTPEnable\s*:\s*1').hasMatch(text);
          final hostMatch = RegExp(r'HTTPProxy\s*:\s*(\S+)').firstMatch(text);
          final portMatch = RegExp(r'HTTPPort\s*:\s*(\d+)').firstMatch(text);
          if (httpMatch && hostMatch != null && portMatch != null) {
            final proxyUrl = 'http://${hostMatch.group(1)}:${portMatch.group(1)}';
            env['http_proxy'] = proxyUrl;
            env['https_proxy'] = proxyUrl;
          }
        }
      } catch (_) {}
    }
    return env;
  }

  Future<String> fetchCliVersion(String cliPath) async {
    if (cliPath.isEmpty) return '';
    if (_cachedCliVersion.isNotEmpty) return _cachedCliVersion;
    try {
      final res = await Process.run(
        cliPath,
        ['--version'],
        environment: await buildCliEnv(),
      );
      if (res.exitCode == 0) {
        _cachedCliVersion = res.stdout.toString().trim();
      }
    } catch (_) {}
    return _cachedCliVersion;
  }

  Future<List<CliModelInfo>> listModels({bool forceRefresh = false}) async {
    final now = DateTime.now();
    if (!forceRefresh &&
        _cachedModels.isNotEmpty &&
        _modelsCachedAt != null &&
        now.difference(_modelsCachedAt!) < const Duration(minutes: 5)) {
      return _cachedModels;
    }
    final cliPath = await requireCliPath();
    final res = await Process.run(
      cliPath,
      ['models'],
      environment: await buildCliEnv(),
    );
    final raw = res.stdout
        .toString()
        .replaceAll(RegExp(r'\x1B\[[0-9;?]*[A-Za-z]'), '');
    final lines = raw
        .split(RegExp(r'[\r\n]+'))
        .map((e) => e.replaceAll(RegExp(r'^[\s⠋⠙⠹⠸⠼⠴⠦⠧⠇⠏]+'), '').trim())
        .where((e) => e.isNotEmpty && !e.startsWith('Fetching'))
        .toList();

    final models = <CliModelInfo>[];
    for (final line in lines) {
      final m = RegExp(r'^([a-zA-Z0-9._-]+)(?:\t+|\s{2,})(.+)$').firstMatch(line);
      if (m != null) {
        models.add(CliModelInfo(id: m.group(1)!, displayName: m.group(2)!.trim()));
      }
    }
    if (models.isNotEmpty) {
      _cachedModels = models;
      _modelsCachedAt = now;
    }
    return models;
  }

  File _settingsFile() =>
      File(p.join(homeDir(), '.gemini', 'antigravity-cli', 'settings.json'));

  Future<CliSettingsModel> getSettings() async {
    final f = _settingsFile();
    if (!await f.exists()) return const CliSettingsModel();
    try {
      final map = jsonDecode(await f.readAsString()) as Map<String, dynamic>;
      return CliSettingsModel.fromJson(map);
    } catch (_) {
      return const CliSettingsModel();
    }
  }

  Future<void> updateSettings(CliSettingsModel settings) async {
    final f = _settingsFile();
    if (!await f.parent.exists()) {
      await f.parent.create(recursive: true);
    }
    Map<String, dynamic> existing = {};
    if (await f.exists()) {
      try {
        existing = jsonDecode(await f.readAsString()) as Map<String, dynamic>;
      } catch (_) {}
    }
    final updated = {...existing, ...settings.toJson()};
    if (settings.agentMode.isEmpty) updated.remove('agentMode');
    if (settings.model.isEmpty) updated.remove('model');
    await f.writeAsString(const JsonEncoder.withIndent('  ').convert(updated));
  }

  Future<Map<String, dynamic>> getToolsOverview() async {
    final cliPath = await requireCliPath();
    final env = await buildCliEnv();
    final mcpRes = await Process.run(cliPath, ['mcp', 'list'], environment: env);
    final pluginRes =
        await Process.run(cliPath, ['plugin', 'list'], environment: env);
    final agentRes = await Process.run(cliPath, ['agents'], environment: env);
    return {
      'mcp': mcpRes.stdout.toString().trim(),
      'plugins': pluginRes.stdout.toString().trim(),
      'agents': agentRes.stdout.toString().trim(),
    };
  }

  Future<String> remoteControlAction(
    String action, {
    String? machineName,
  }) async {
    final cliPath = await requireCliPath();
    final args = <String>['remote-control', action];
    if (action == 'start' &&
        machineName != null &&
        machineName.trim().isNotEmpty) {
      args.addAll(['--name', machineName.trim()]);
    }
    final res = await Process.run(
      cliPath,
      args,
      environment: await buildCliEnv(),
    );
    final out = res.stdout.toString().trim();
    final err = res.stderr.toString().trim();
    return out.isNotEmpty ? out : err;
  }

  Future<int> getSavedBridgePort() async {
    final prefs = await SharedPreferences.getInstance();
    return prefs.getInt(_prefBridgePortKey) ?? 18920;
  }

  Future<void> saveBridgePort(int port) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setInt(_prefBridgePortKey, port);
  }

  Future<String> getOrCreateBridgeToken() async {
    final prefs = await SharedPreferences.getInstance();
    var token = prefs.getString(_prefBridgeTokenKey) ?? '';
    if (token.isEmpty) {
      token = _generateToken();
      await prefs.setString(_prefBridgeTokenKey, token);
    }
    return token;
  }

  Future<String> rotateBridgeToken() async {
    final prefs = await SharedPreferences.getInstance();
    final token = _generateToken();
    await prefs.setString(_prefBridgeTokenKey, token);
    return token;
  }

  String _generateToken() {
    const chars = 'abcdefghijkmnpqrstuvwxyzABCDEFGHJKLMNPQRSTUVWXYZ23456789';
    final rng = Random.secure();
    return List.generate(28, (_) => chars[rng.nextInt(chars.length)]).join();
  }
}
