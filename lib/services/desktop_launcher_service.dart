import 'dart:io';

import 'package:path/path.dart' as p;

/// 桌面端 Antigravity IDE、终端交互模式与系统目录外部联动启动服务。
class DesktopLauncherService {
  const DesktopLauncherService();

  /// 检测本机已安装的 Antigravity IDE 应用路径。
  Future<String?> detectAntigravityIdeApp() async {
    if (Platform.isMacOS) {
      final home = Platform.environment['HOME'] ?? '';
      final candidates = <String>[
        '/Applications/Antigravity.app',
        '/Applications/Antigravity IDE.app',
        if (home.isNotEmpty) '$home/Applications/Antigravity.app',
        if (home.isNotEmpty) '$home/Applications/Antigravity IDE.app',
      ];
      for (final path in candidates) {
        if (await Directory(path).exists()) return path;
      }
      return null;
    }
    if (Platform.isWindows) {
      final localAppData = Platform.environment['LOCALAPPDATA'] ?? '';
      final programFiles = Platform.environment['ProgramFiles'] ?? '';
      final candidates = <String>[
        if (localAppData.isNotEmpty)
          p.join(localAppData, 'Programs', 'Antigravity', 'Antigravity.exe'),
        if (programFiles.isNotEmpty)
          p.join(programFiles, 'Antigravity', 'Antigravity.exe'),
      ];
      for (final path in candidates) {
        if (await File(path).exists()) return path;
      }
    }
    return null;
  }

  /// 在 Antigravity IDE 中打开指定工作区目录。
  Future<String> openWorkspaceInIde(String workspacePath) async {
    final target = workspacePath.trim();
    if (target.isEmpty || !await Directory(target).exists()) {
      throw StateError('工作区目录不存在: $workspacePath');
    }
    final appPath = await detectAntigravityIdeApp();
    if (appPath == null) {
      throw StateError('未检测到 Antigravity IDE 安装目录');
    }
    if (Platform.isMacOS) {
      final res = await Process.run('open', ['-a', appPath, target]);
      if (res.exitCode != 0) {
        throw StateError('打开 Antigravity IDE 失败: ${res.stderr}');
      }
      return '已在 ${p.basename(appPath)} 中打开 $target';
    }
    if (Platform.isWindows) {
      await Process.start(
        appPath,
        [target],
        mode: ProcessStartMode.detached,
      );
      return '已在 Antigravity IDE 中打开 $target';
    }
    throw UnsupportedError('当前平台不支持启动桌面 Antigravity IDE');
  }

  /// 在 Finder 或系统文件管理器中打开工作区目录。
  Future<void> revealWorkspaceInFileManager(String workspacePath) async {
    final target = workspacePath.trim();
    if (target.isEmpty || !await Directory(target).exists()) {
      throw StateError('目录不存在: $workspacePath');
    }
    if (Platform.isMacOS) {
      await Process.run('open', [target]);
    } else if (Platform.isWindows) {
      await Process.start('explorer', [target], mode: ProcessStartMode.detached);
    } else if (Platform.isLinux) {
      await Process.start('xdg-open', [target], mode: ProcessStartMode.detached);
    }
  }

  /// 在系统终端中进入工作区并启动交互式 Antigravity CLI (`agy`)。
  Future<void> launchInteractiveCliInTerminal({
    required String cliPath,
    required String workspacePath,
  }) async {
    final exe = cliPath.trim().isEmpty ? 'agy' : cliPath.trim();
    final dir = workspacePath.trim().isEmpty
        ? (Platform.environment['HOME'] ??
            Platform.environment['USERPROFILE'] ??
            '.')
        : workspacePath.trim();

    if (Platform.isMacOS) {
      final safeDir = dir.replaceAll('"', '\\"');
      final safeExe = exe.replaceAll('"', '\\"');
      final script = '''
tell application "Terminal"
  activate
  do script "cd \\"$safeDir\\" && \\"$safeExe\\""
end tell
''';
      final res = await Process.run('osascript', ['-e', script]);
      if (res.exitCode != 0) {
        throw StateError('启动 Terminal 失败: ${res.stderr}');
      }
      return;
    }
    if (Platform.isWindows) {
      await Process.start(
        'cmd',
        ['/c', 'start', 'cmd', '/k', 'cd /d "$dir" && "$exe"'],
        mode: ProcessStartMode.detached,
      );
      return;
    }
    throw UnsupportedError('当前平台不支持终端启动');
  }
}
