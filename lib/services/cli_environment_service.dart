import 'dart:convert';
import 'dart:io';
import 'dart:math';

import 'package:path/path.dart' as p;
import 'package:shared_preferences/shared_preferences.dart';

import '../models/cli_candidate.dart';
import '../models/cli_model_info.dart';
import '../models/cli_settings_model.dart';

/// 负责探测 Antigravity CLI 路径、构造代理环境变量、读写 settings.json 与查询工具/守护进程状态。
class CliEnvironmentService {
  static const _prefCustomCliPathKey = 'thl_custom_cli_path';
  static const _prefCustomCliDirsKey = 'thl_custom_cli_dirs';
  static const _prefBridgePortKey = 'thl_bridge_port';
  static const _prefBridgeTokenKey = 'thl_bridge_token';

  String _cachedCliPath = '';
  String _cachedCliVersion = '';
  List<CliModelInfo> _cachedModels = const [];
  DateTime? _modelsCachedAt;

  String homeDir() =>
      Platform.environment['HOME'] ?? Platform.environment['USERPROFILE'] ?? '';

  List<String> _executableNames() {
    if (Platform.isWindows) {
      return const ['agy.exe', 'agy.cmd', 'agy.bat', 'agy'];
    }
    return const ['agy'];
  }

  List<({String dir, String source})> _defaultSearchDirectories() {
    final home = homeDir();
    final pathSeparator = Platform.isWindows ? ';' : ':';
    final envPath = Platform.environment['PATH'] ?? '';
    final pathDirs = envPath
        .split(pathSeparator)
        .map((e) => e.trim())
        .where((e) => e.isNotEmpty);

    return [
      if (Platform.isWindows) ...[
        if (home.isNotEmpty)
          (dir: p.join(home, '.local', 'bin'), source: '默认安装目录'),
        if (home.isNotEmpty)
          (dir: p.join(home, '.gemini', 'bin'), source: 'Gemini 目录'),
        if ((Platform.environment['LOCALAPPDATA'] ?? '').isNotEmpty)
          (
            dir: p.join(
              Platform.environment['LOCALAPPDATA']!,
              'Programs',
              'antigravity',
            ),
            source: 'LocalAppData 程序目录',
          ),
        if ((Platform.environment['APPDATA'] ?? '').isNotEmpty)
          (
            dir: p.join(Platform.environment['APPDATA']!, 'npm'),
            source: 'npm 全局目录',
          ),
        if ((Platform.environment['ProgramFiles'] ?? '').isNotEmpty)
          (
            dir: p.join(Platform.environment['ProgramFiles']!, 'Antigravity'),
            source: 'Program Files',
          ),
      ] else ...[
        if (home.isNotEmpty)
          (dir: p.join(home, '.local', 'bin'), source: '默认安装目录'),
        if (home.isNotEmpty)
          (dir: p.join(home, '.gemini', 'bin'), source: 'Gemini 目录'),
        (dir: '/opt/homebrew/bin', source: 'Homebrew (Apple Silicon)'),
        (dir: '/usr/local/bin', source: '系统 /usr/local/bin'),
        (
          dir: '/Applications/Antigravity.app/Contents/Resources/app/bin',
          source: 'Antigravity 桌面端内置',
        ),
        if (home.isNotEmpty) (dir: p.join(home, 'bin'), source: '用户 bin 目录'),
      ],
      for (final d in pathDirs) (dir: d, source: '系统 PATH'),
    ];
  }

  Future<String?> _findCliInDirectory(String dirPath) async {
    if (dirPath.trim().isEmpty) return null;
    final dir = Directory(dirPath.trim());
    if (!await dir.exists()) return null;
    for (final exe in _executableNames()) {
      final candidate = p.join(dir.path, exe);
      if (await File(candidate).exists()) {
        return candidate;
      }
    }
    return null;
  }

  Future<String> resolveCliPath() async {
    final prefs = await SharedPreferences.getInstance();
    final custom = prefs.getString(_prefCustomCliPathKey)?.trim() ?? '';
    if (custom.isNotEmpty) {
      if (await File(custom).exists()) {
        _cachedCliPath = custom;
        return custom;
      }
      final fromDir = await _findCliInDirectory(custom);
      if (fromDir != null) {
        _cachedCliPath = fromDir;
        return fromDir;
      }
    }

    final customDirs =
        prefs.getStringList(_prefCustomCliDirsKey) ?? const <String>[];
    for (final dir in customDirs) {
      final found = await _findCliInDirectory(dir);
      if (found != null) {
        _cachedCliPath = found;
        return found;
      }
    }

    for (final entry in _defaultSearchDirectories()) {
      final found = await _findCliInDirectory(entry.dir);
      if (found != null) {
        _cachedCliPath = found;
        return found;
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

  Future<List<CliCandidate>> detectCliCandidates() async {
    final prefs = await SharedPreferences.getInstance();
    final activePath = await resolveCliPath();
    final seen = <String, CliCandidate>{};

    Future<void> addPath(String rawPath, String source) async {
      final normalized = p.normalize(rawPath.trim());
      if (normalized.isEmpty || seen.containsKey(normalized)) return;
      if (!await File(normalized).exists()) return;
      final version = await _probeVersionUncached(normalized);
      seen[normalized] = CliCandidate(
        path: normalized,
        directory: p.dirname(normalized),
        source: source,
        version: version,
        isSelected: p.normalize(activePath) == normalized,
      );
    }

    final custom = prefs.getString(_prefCustomCliPathKey)?.trim() ?? '';
    if (custom.isNotEmpty) {
      if (await Directory(custom).exists()) {
        final fromDir = await _findCliInDirectory(custom);
        if (fromDir != null) await addPath(fromDir, '用户指定目录');
      } else {
        await addPath(custom, '用户指定路径');
      }
    }

    final customDirs =
        prefs.getStringList(_prefCustomCliDirsKey) ?? const <String>[];
    for (final dir in customDirs) {
      final found = await _findCliInDirectory(dir);
      if (found != null) await addPath(found, '已授权自定义目录');
    }

    for (final entry in _defaultSearchDirectories()) {
      final found = await _findCliInDirectory(entry.dir);
      if (found != null) await addPath(found, entry.source);
    }

    try {
      final res = await Process.run(
        Platform.isWindows ? 'where' : 'which',
        Platform.isWindows ? ['agy'] : ['-a', 'agy'],
      );
      if (res.exitCode == 0) {
        for (final line in res.stdout.toString().split(RegExp(r'\r?\n'))) {
          if (line.trim().isNotEmpty) {
            await addPath(line.trim(), '系统命令定位');
          }
        }
      }
    } catch (_) {}

    return seen.values.toList();
  }

  Future<String> setCustomCliPath(String pathOrDir) async {
    final trimmed = pathOrDir.trim();
    final prefs = await SharedPreferences.getInstance();
    if (trimmed.isEmpty) {
      await prefs.remove(_prefCustomCliPathKey);
      _cachedCliPath = '';
      _cachedCliVersion = '';
      _cachedModels = const [];
      _modelsCachedAt = null;
      return resolveCliPath();
    }

    var resolved = trimmed;
    var recordDir = '';
    if (await Directory(trimmed).exists()) {
      recordDir = trimmed;
      final found = await _findCliInDirectory(trimmed);
      if (found == null) {
        throw StateError('该目录中未找到 agy 可执行文件: $trimmed');
      }
      resolved = found;
    } else if (await File(trimmed).exists()) {
      recordDir = p.dirname(trimmed);
    } else {
      throw StateError('指定路径不存在: $trimmed');
    }

    await prefs.setString(_prefCustomCliPathKey, resolved);
    if (recordDir.isNotEmpty) {
      final dirs =
          List<String>.from(prefs.getStringList(_prefCustomCliDirsKey) ?? []);
      dirs.remove(recordDir);
      dirs.insert(0, recordDir);
      if (dirs.length > 10) dirs.removeRange(10, dirs.length);
      await prefs.setStringList(_prefCustomCliDirsKey, dirs);
    }
    _cachedCliPath = '';
    _cachedCliVersion = '';
    _cachedModels = const [];
    _modelsCachedAt = null;
    return resolveCliPath();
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
    if (_cachedCliPath.isNotEmpty) {
      final cliDir = p.dirname(_cachedCliPath);
      final sep = Platform.isWindows ? ';' : ':';
      final currentPath = env['PATH'] ?? '';
      if (!currentPath.split(sep).contains(cliDir)) {
        env['PATH'] = currentPath.isEmpty ? cliDir : '$cliDir$sep$currentPath';
      }
    }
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

  Future<String> _probeVersionUncached(String cliPath) async {
    if (cliPath.isEmpty) return '';
    try {
      final res = await Process.run(
        cliPath,
        ['--version'],
        environment: await buildCliEnv(),
      );
      if (res.exitCode == 0) {
        return res.stdout.toString().trim();
      }
    } catch (_) {}
    return '';
  }

  Future<String> fetchCliVersion(String cliPath) async {
    if (cliPath.isEmpty) return '';
    if (_cachedCliVersion.isNotEmpty) return _cachedCliVersion;
    final ver = await _probeVersionUncached(cliPath);
    if (ver.isNotEmpty) _cachedCliVersion = ver;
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
