import 'dart:io';

import 'package:file_picker/file_picker.dart';
import 'package:flutter/foundation.dart';

import '../models/cli_candidate.dart';
import '../services/desktop_cli_engine.dart';
import '../services/macos_bookmark_service.dart';

/// 管理桌面端本地 Antigravity CLI (`agy`) 候选目录检测、文件/目录选择及沙盒书签授权状态。
class CliPathState extends ChangeNotifier {
  final MacosBookmarkService _bookmarkService = MacosBookmarkService();

  List<CliCandidate> candidates = const [];
  bool isDetecting = false;
  bool isSandboxed = false;

  Future<void> refreshSandboxState() async {
    isSandboxed = await _bookmarkService.isSandboxed();
    notifyListeners();
  }

  Future<void> detectCandidates(DesktopCliEngine? engine) async {
    if (engine == null) return;
    isDetecting = true;
    notifyListeners();
    try {
      candidates = await engine.detectCliCandidates();
      isSandboxed = await _bookmarkService.isSandboxed();
    } finally {
      isDetecting = false;
      notifyListeners();
    }
  }

  Future<String> selectPath(DesktopCliEngine? engine, String pathOrDir) async {
    if (engine == null) {
      throw StateError('仅桌面端支持配置本地 CLI 路径');
    }
    final resolved = await engine.setCustomCliPath(pathOrDir);
    candidates = await engine.detectCliCandidates();
    notifyListeners();
    return resolved;
  }

  Future<String?> pickDirectory(
    DesktopCliEngine? engine, {
    String? initialDirectory,
  }) async {
    if (engine == null) return null;
    String? picked;
    if (!kIsWeb && Platform.isMacOS) {
      picked = await _bookmarkService.pickDirectoryAndBookmark(
        initialDirectory: initialDirectory,
        title: '请选择包含 agy 的目录（例如 ~/.local/bin 或 /opt/homebrew/bin）',
      );
    } else {
      final uri = await FilePicker.pickDirectory(
        dialogTitle: '选择 Antigravity CLI (agy) 所在目录',
        initialDirectory: initialDirectory,
      );
      picked = uri?.toFilePath(windows: Platform.isWindows);
    }
    if (picked == null || picked.trim().isEmpty) return null;
    return selectPath(engine, picked);
  }

  Future<String?> pickExecutable(
    DesktopCliEngine? engine, {
    String? initialDirectory,
  }) async {
    if (engine == null) return null;
    String? picked;
    if (!kIsWeb && Platform.isMacOS) {
      picked = await _bookmarkService.pickExecutableAndBookmark(
        initialDirectory: initialDirectory,
        title: '请选择 agy 可执行文件或其所在目录',
      );
    } else {
      final files = await FilePicker.pickFiles(
        dialogTitle: '选择 agy 可执行文件',
        initialDirectory: initialDirectory,
      );
      if (files.isNotEmpty) {
        picked = files.first.path;
      }
    }
    if (picked == null || picked.trim().isEmpty) return null;
    return selectPath(engine, picked);
  }
}
