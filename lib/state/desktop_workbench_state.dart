import 'package:flutter/foundation.dart';
import 'package:path/path.dart' as p;

import '../models/workspace_entry.dart';
import '../services/antigravity_client.dart';
import '../services/desktop_launcher_service.dart';

/// 管理桌面三栏工作台的面板切换、文件树浏览、代码预览及外部 Antigravity 联动状态。
class DesktopWorkbenchState extends ChangeNotifier {
  DesktopWorkbenchState({DesktopLauncherService? launcher})
      : _launcher = launcher ?? const DesktopLauncherService();

  final DesktopLauncherService _launcher;

  bool showLeftDock = true;
  bool showRightInspector = true;
  int leftTab = 0; // 0: 历史对话, 1: 工作区文件
  int rightTab = 0; // 0: Antigravity 操控, 1: 提示词, 2: 文件预览

  String? detectedIdeAppPath;
  String actionFeedback = '';
  bool actionIsError = false;

  String browsingDir = '';
  List<WorkspaceEntry> fileEntries = const [];
  bool loadingFiles = false;
  String? filesError;

  String previewPath = '';
  String previewContent = '';
  bool loadingPreview = false;

  String? _pendingInsertText;
  String? get pendingInsertText => _pendingInsertText;

  Future<void> detectIdeApp() async {
    try {
      detectedIdeAppPath = await _launcher.detectAntigravityIdeApp();
      notifyListeners();
    } catch (_) {}
  }

  void toggleLeftDock([bool? visible]) {
    showLeftDock = visible ?? !showLeftDock;
    notifyListeners();
  }

  void toggleRightInspector([bool? visible]) {
    showRightInspector = visible ?? !showRightInspector;
    notifyListeners();
  }

  void setLeftTab(int index, {AntigravityClient? client, String? workspacePath}) {
    leftTab = index;
    showLeftDock = true;
    notifyListeners();
    if (index == 1 && fileEntries.isEmpty && client != null) {
      loadDirectory(client, workspacePath ?? '');
    }
  }

  void setRightTab(int index) {
    rightTab = index;
    showRightInspector = true;
    notifyListeners();
  }

  void queueInsertToComposer(String snippet) {
    _pendingInsertText = snippet;
    notifyListeners();
  }

  String? consumePendingInsert() {
    final text = _pendingInsertText;
    _pendingInsertText = null;
    return text;
  }

  Future<void> loadDirectory(AntigravityClient? client, String path) async {
    if (client == null) return;
    loadingFiles = true;
    filesError = null;
    notifyListeners();
    try {
      final list = await client.browseDirectory(path);
      browsingDir = path;
      fileEntries = list;
    } catch (e) {
      filesError = e.toString();
    } finally {
      loadingFiles = false;
      notifyListeners();
    }
  }

  Future<void> openFilePreview(
    AntigravityClient? client,
    WorkspaceEntry entry,
  ) async {
    if (client == null || entry.isDirectory) return;
    previewPath = entry.path;
    previewContent = '';
    loadingPreview = true;
    rightTab = 2;
    showRightInspector = true;
    notifyListeners();
    try {
      previewContent = await client.readFilePreview(entry.path);
    } catch (e) {
      previewContent = '读取文件失败: $e';
    } finally {
      loadingPreview = false;
      notifyListeners();
    }
  }

  String formatAtReference(String filePath, String workspacePath) {
    if (workspacePath.isNotEmpty && p.isWithin(workspacePath, filePath)) {
      return '@${p.relative(filePath, from: workspacePath)} ';
    }
    return '@$filePath ';
  }

  Future<void> openWorkspaceInIde(String workspacePath) async {
    try {
      final msg = await _launcher.openWorkspaceInIde(workspacePath);
      actionFeedback = msg;
      actionIsError = false;
    } catch (e) {
      actionFeedback = e.toString();
      actionIsError = true;
    }
    notifyListeners();
  }

  Future<void> openInteractiveCli(String cliPath, String workspacePath) async {
    try {
      await _launcher.launchInteractiveCliInTerminal(
        cliPath: cliPath,
        workspacePath: workspacePath,
      );
      actionFeedback = '已在终端启动交互式 Antigravity CLI';
      actionIsError = false;
    } catch (e) {
      actionFeedback = e.toString();
      actionIsError = true;
    }
    notifyListeners();
  }

  Future<void> revealWorkspaceFolder(String workspacePath) async {
    try {
      await _launcher.revealWorkspaceInFileManager(workspacePath);
      actionFeedback = '已在系统文件管理器打开目录';
      actionIsError = false;
    } catch (e) {
      actionFeedback = e.toString();
      actionIsError = true;
    }
    notifyListeners();
  }

  void clearFeedback() {
    actionFeedback = '';
    actionIsError = false;
    notifyListeners();
  }
}
