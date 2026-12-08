import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';
import 'package:path/path.dart' as p;

import '../models/workspace_entry.dart';
import '../state/app_controller.dart';
import '../theme/app_colors.dart';

class WorkspaceScreen extends StatefulWidget {
  const WorkspaceScreen({
    super.key,
    required this.controller,
    required this.onResumeToChat,
  });

  final AppController controller;
  final VoidCallback onResumeToChat;

  @override
  State<WorkspaceScreen> createState() => _WorkspaceScreenState();
}

class _WorkspaceScreenState extends State<WorkspaceScreen> {
  int _segment = 0; // 0: 文件, 1: 会话, 2: 工具与守护进程
  String _browsingPath = '';
  List<WorkspaceEntry> _entries = const [];
  bool _loadingFiles = false;
  String? _fileError;
  String _rcOutput = '';

  @override
  void initState() {
    super.initState();
    _loadDirectory('');
  }

  Future<void> _loadDirectory(String path) async {
    final client = widget.controller.client;
    if (client == null) return;
    setState(() {
      _loadingFiles = true;
      _fileError = null;
    });
    try {
      final target =
          path.isNotEmpty ? path : (widget.controller.hostStatus?.workspacePath ?? '');
      final list = await client.browseDirectory(target);
      if (!mounted) return;
      setState(() {
        _browsingPath = target;
        _entries = list;
        _loadingFiles = false;
      });
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _fileError = e.toString();
        _loadingFiles = false;
      });
    }
  }

  Future<void> _previewFile(WorkspaceEntry entry) async {
    final client = widget.controller.client;
    if (client == null) return;
    try {
      final content = await client.readFilePreview(entry.path);
      if (!mounted) return;
      await showDialog<void>(
        context: context,
        builder: (ctx) => AlertDialog(
          title: Text(entry.name),
          content: SizedBox(
            width: 680,
            height: 460,
            child: SingleChildScrollView(
              child: SelectableText(
                content,
                style: const TextStyle(fontFamily: 'monospace', fontSize: 12),
              ),
            ),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(ctx),
              child: const Text('关闭'),
            ),
          ],
        ),
      );
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('读取文件失败: $e')),
      );
    }
  }

  Future<void> _pickLocalFolder() async {
    final uri = await FilePicker.pickDirectory(
      dialogTitle: '选择 Antigravity 工作区目录',
    );
    if (uri != null) {
      final path = uri.toFilePath();
      if (path.isNotEmpty) {
        await widget.controller.setWorkspace(path);
        await _loadDirectory(path);
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final ctrl = widget.controller;

    return ListenableBuilder(
      listenable: ctrl,
      builder: (context, _) {
        if (ctrl.client == null) {
          return Center(
            child: Text(
              '请先连接桌面主机以浏览工作区与历史会话',
              style: theme.textTheme.bodyMedium?.copyWith(
                color: theme.colorScheme.onSurfaceVariant,
              ),
            ),
          );
        }

        return Column(
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 12, 16, 8),
              child: SegmentedButton<int>(
                segments: const [
                  ButtonSegment(
                    value: 0,
                    icon: Icon(Icons.folder_open_rounded, size: 17),
                    label: Text('工作区文件'),
                  ),
                  ButtonSegment(
                    value: 1,
                    icon: Icon(Icons.history_rounded, size: 17),
                    label: Text('历史会话'),
                  ),
                  ButtonSegment(
                    value: 2,
                    icon: Icon(Icons.extension_rounded, size: 17),
                    label: Text('工具与守护'),
                  ),
                ],
                selected: {_segment},
                onSelectionChanged: (s) {
                  final next = s.first;
                  setState(() => _segment = next);
                  if (next == 0) _loadDirectory(_browsingPath);
                  if (next == 1) ctrl.refreshConversations();
                  if (next == 2) ctrl.refreshToolsOverview();
                },
              ),
            ),
            Expanded(
              child: switch (_segment) {
                0 => _buildFilesTab(theme, ctrl),
                1 => _buildConversationsTab(theme, ctrl),
                _ => _buildToolsTab(theme, ctrl),
              },
            ),
          ],
        );
      },
    );
  }

  Widget _buildFilesTab(ThemeData theme, AppController ctrl) {
    final activeWs = ctrl.hostStatus?.workspacePath ?? '';
    return Column(
      children: [
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 6),
          child: Row(
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      '当前工作区: ${activeWs.isEmpty ? "未设置" : activeWs}',
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: theme.textTheme.labelMedium?.copyWith(
                        fontWeight: FontWeight.bold,
                      ),
                    ),
                    if (_browsingPath.isNotEmpty)
                      Text(
                        '浏览路径: $_browsingPath',
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: theme.textTheme.labelSmall?.copyWith(
                          color: theme.colorScheme.onSurfaceVariant,
                        ),
                      ),
                  ],
                ),
              ),
              if (!ctrl.isUsingRemoteHost && ctrl.isDesktopHostSupported)
                IconButton(
                  tooltip: '选择本机目录',
                  onPressed: _pickLocalFolder,
                  icon: const Icon(Icons.create_new_folder_outlined),
                ),
              IconButton(
                tooltip: '返回上级目录',
                onPressed: _browsingPath.isEmpty
                    ? null
                    : () => _loadDirectory(p.dirname(_browsingPath)),
                icon: const Icon(Icons.arrow_upward_rounded),
              ),
              if (_browsingPath.isNotEmpty && _browsingPath != activeWs)
                FilledButton.tonal(
                  onPressed: () => ctrl.setWorkspace(_browsingPath),
                  child: const Text('设为工作区'),
                ),
            ],
          ),
        ),
        if (ctrl.recentWorkspaces.isNotEmpty)
          SizedBox(
            height: 40,
            child: ListView.separated(
              padding: const EdgeInsets.symmetric(horizontal: 16),
              scrollDirection: Axis.horizontal,
              itemCount: ctrl.recentWorkspaces.length,
              separatorBuilder: (_, _) => const SizedBox(width: 8),
              itemBuilder: (context, idx) {
                final ws = ctrl.recentWorkspaces[idx];
                final isSelected = ws == activeWs;
                return ChoiceChip(
                  label: Text(p.basename(ws).isEmpty ? ws : p.basename(ws)),
                  selected: isSelected,
                  onSelected: (_) async {
                    await ctrl.setWorkspace(ws);
                    await _loadDirectory(ws);
                  },
                );
              },
            ),
          ),
        const Divider(height: 12),
        if (_loadingFiles)
          const Expanded(child: Center(child: CircularProgressIndicator()))
        else if (_fileError != null)
          Expanded(
            child: Center(
              child: Text(
                _fileError!,
                style: TextStyle(color: theme.colorScheme.error),
              ),
            ),
          )
        else
          Expanded(
            child: ListView.builder(
              itemCount: _entries.length,
              itemBuilder: (context, idx) {
                final entry = _entries[idx];
                return ListTile(
                  leading: Icon(
                    entry.isDirectory
                        ? Icons.folder_rounded
                        : Icons.description_outlined,
                    color: entry.isDirectory
                        ? AppColors.orbitalGold
                        : theme.colorScheme.onSurfaceVariant,
                  ),
                  title: Text(entry.name),
                  subtitle: entry.isDirectory
                      ? null
                      : Text('${entry.sizeBytes} bytes'),
                  trailing: entry.isDirectory
                      ? const Icon(Icons.chevron_right_rounded)
                      : null,
                  onTap: () {
                    if (entry.isDirectory) {
                      _loadDirectory(entry.path);
                    } else {
                      _previewFile(entry);
                    }
                  },
                );
              },
            ),
          ),
      ],
    );
  }

  Widget _buildConversationsTab(ThemeData theme, AppController ctrl) {
    final list = ctrl.conversations;
    if (list.isEmpty) {
      return Center(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            const Text('暂无已保存的 CLI 历史会话'),
            const SizedBox(height: 8),
            OutlinedButton.icon(
              onPressed: ctrl.refreshConversations,
              icon: const Icon(Icons.refresh_rounded, size: 17),
              label: const Text('刷新列表'),
            ),
          ],
        ),
      );
    }
    return RefreshIndicator(
      onRefresh: ctrl.refreshConversations,
      child: ListView.separated(
        padding: const EdgeInsets.all(16),
        itemCount: list.length,
        separatorBuilder: (_, _) => const SizedBox(height: 8),
        itemBuilder: (context, idx) {
          final item = list[idx];
          final sub = item.workspace.isNotEmpty
              ? '${item.workspace} · ${item.id}'
              : item.id;
          return Card(
            child: ListTile(
              leading: const Icon(Icons.forum_outlined, color: AppColors.coralRed),
              title: Text(item.title, maxLines: 1, overflow: TextOverflow.ellipsis),
              subtitle: Text(
                sub,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: const TextStyle(fontFamily: 'monospace', fontSize: 11.5),
              ),
              onTap: () {
                ctrl.resumeConversation(item);
                widget.onResumeToChat();
              },
              trailing: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  IconButton(
                    tooltip: '删除会话',
                    icon: const Icon(Icons.delete_outline_rounded, size: 20),
                    onPressed: () => ctrl.deleteConversation(item.id),
                  ),
                  FilledButton.tonal(
                    onPressed: () {
                      ctrl.resumeConversation(item);
                      widget.onResumeToChat();
                    },
                    child: const Text('查看/续聊'),
                  ),
                ],
              ),
            ),
          );
        },
      ),
    );
  }

  Widget _buildToolsTab(ThemeData theme, AppController ctrl) {
    final tools = ctrl.toolsOverview;
    final rcStatus = ctrl.hostStatus?.remoteControlStatus ?? '';
    return ListView(
      padding: const EdgeInsets.all(16),
      children: [
        Card(
          child: Padding(
            padding: const EdgeInsets.all(16),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  '官方 Remote Control 后台守护进程',
                  style: theme.textTheme.titleMedium
                      ?.copyWith(fontWeight: FontWeight.bold),
                ),
                const SizedBox(height: 6),
                Text(
                  rcStatus.isNotEmpty ? rcStatus : '未运行或点击查询状态',
                  style: const TextStyle(fontFamily: 'monospace', fontSize: 12),
                ),
                if (_rcOutput.isNotEmpty) ...[
                  const SizedBox(height: 8),
                  SelectableText(
                    _rcOutput,
                    style: const TextStyle(
                      fontFamily: 'monospace',
                      fontSize: 12,
                      color: AppColors.mintTeal,
                    ),
                  ),
                ],
                const SizedBox(height: 12),
                Wrap(
                  spacing: 8,
                  runSpacing: 8,
                  children: [
                    FilledButton.icon(
                      onPressed: () async {
                        final res = await ctrl.runRemoteControlAction('start');
                        if (mounted) setState(() => _rcOutput = res);
                      },
                      icon: const Icon(Icons.play_arrow_rounded, size: 17),
                      label: const Text('启动守护'),
                    ),
                    OutlinedButton.icon(
                      onPressed: () async {
                        final res = await ctrl.runRemoteControlAction('status');
                        if (mounted) setState(() => _rcOutput = res);
                      },
                      icon: const Icon(Icons.info_outline_rounded, size: 17),
                      label: const Text('查询状态'),
                    ),
                    OutlinedButton.icon(
                      onPressed: () async {
                        final res = await ctrl.runRemoteControlAction('stop');
                        if (mounted) setState(() => _rcOutput = res);
                      },
                      icon: const Icon(Icons.stop_rounded, size: 17),
                      label: const Text('停止守护'),
                    ),
                  ],
                ),
              ],
            ),
          ),
        ),
        const SizedBox(height: 12),
        _buildOverviewCard(theme, 'MCP 服务 (agy mcp list)', tools['mcp']?.toString() ?? '加载中...'),
        const SizedBox(height: 12),
        _buildOverviewCard(theme, '已安装插件 (agy plugin list)', tools['plugins']?.toString() ?? '加载中...'),
        const SizedBox(height: 12),
        _buildOverviewCard(theme, '自定义 Agents (agy agents)', tools['agents']?.toString() ?? '加载中...'),
      ],
    );
  }

  Widget _buildOverviewCard(ThemeData theme, String title, String content) {
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              title,
              style: theme.textTheme.titleSmall
                  ?.copyWith(fontWeight: FontWeight.bold),
            ),
            const SizedBox(height: 8),
            SelectableText(
              content.isEmpty ? '（无输出）' : content,
              style: const TextStyle(fontFamily: 'monospace', fontSize: 12),
            ),
          ],
        ),
      ),
    );
  }
}
