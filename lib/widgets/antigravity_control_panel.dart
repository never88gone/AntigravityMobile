import 'package:flutter/material.dart';
import 'package:path/path.dart' as p;

import '../state/app_controller.dart';
import '../theme/app_colors.dart';

/// 右侧检查器 Tab 0：Antigravity 操控中心，直连本机 IDE、终端 CLI、Remote Control 与手机代理。
class AntigravityControlPanel extends StatefulWidget {
  const AntigravityControlPanel({
    super.key,
    required this.controller,
    required this.onJumpToHosts,
    required this.onOpenCliSettings,
  });

  final AppController controller;
  final VoidCallback onJumpToHosts;
  final VoidCallback onOpenCliSettings;

  @override
  State<AntigravityControlPanel> createState() =>
      _AntigravityControlPanelState();
}

class _AntigravityControlPanelState extends State<AntigravityControlPanel> {
  String _rcOutput = '';
  bool _rcBusy = false;

  Future<void> _runRemoteControl(String action) async {
    setState(() => _rcBusy = true);
    try {
      final out = await widget.controller.runRemoteControlAction(action);
      if (mounted) setState(() => _rcOutput = out.trim());
    } catch (e) {
      if (mounted) setState(() => _rcOutput = '执行失败: $e');
    } finally {
      if (mounted) setState(() => _rcBusy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final ctrl = widget.controller;
    final status = ctrl.hostStatus;
    final wb = ctrl.workbench;
    final wsPath = status?.workspacePath ?? '';
    final cliPath = status?.cliPath ?? '';
    final cliOk = status?.cliInstalled == true;
    final bridge = ctrl.bridgeServer;
    final tools = ctrl.toolsOverview;
    final rcStatus = status?.remoteControlStatus ?? '';

    return ListView(
      padding: const EdgeInsets.all(10),
      children: [
        _sectionCard(
          theme: theme,
          title: 'Antigravity 运行与桌面联动',
          trailing: TextButton(
            onPressed: widget.onOpenCliSettings,
            style: TextButton.styleFrom(
              visualDensity: VisualDensity.compact,
              padding: const EdgeInsets.symmetric(horizontal: 6),
            ),
            child: const Text('定位路径', style: TextStyle(fontSize: 11)),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                cliOk
                    ? 'CLI 版本 ${status!.cliVersion} · $cliPath'
                    : '未定位到 Antigravity CLI (agy)，请点击右上角「定位路径」选择安装目录。',
                style: TextStyle(
                  fontSize: 11.5,
                  fontFamily: 'monospace',
                  color: cliOk
                      ? theme.colorScheme.onSurfaceVariant
                      : AppColors.dangerRed,
                ),
              ),
              if (wb.detectedIdeAppPath != null) ...[
                const SizedBox(height: 4),
                Text(
                  'IDE 应用: ${p.basename(wb.detectedIdeAppPath!)}',
                  style: const TextStyle(
                    fontSize: 11,
                    fontFamily: 'monospace',
                    color: AppColors.mintTeal,
                  ),
                ),
              ],
              const SizedBox(height: 10),
              Wrap(
                spacing: 6,
                runSpacing: 6,
                children: [
                  if (!ctrl.isUsingRemoteHost && wb.detectedIdeAppPath != null)
                    FilledButton.tonalIcon(
                      onPressed: wsPath.isEmpty
                          ? null
                          : () => wb.openWorkspaceInIde(wsPath),
                      style: FilledButton.styleFrom(
                        visualDensity: VisualDensity.compact,
                        padding: const EdgeInsets.symmetric(horizontal: 10),
                      ),
                      icon: const Icon(Icons.open_in_new_rounded, size: 14),
                      label: const Text('打开 IDE', style: TextStyle(fontSize: 11.5)),
                    ),
                  if (!ctrl.isUsingRemoteHost && ctrl.isDesktopHostSupported)
                    OutlinedButton.icon(
                      onPressed: () => wb.openInteractiveCli(cliPath, wsPath),
                      style: OutlinedButton.styleFrom(
                        visualDensity: VisualDensity.compact,
                        padding: const EdgeInsets.symmetric(horizontal: 10),
                      ),
                      icon: const Icon(Icons.terminal_rounded, size: 14),
                      label: const Text('终端运行 agy', style: TextStyle(fontSize: 11.5)),
                    ),
                  if (!ctrl.isUsingRemoteHost && ctrl.isDesktopHostSupported)
                    OutlinedButton.icon(
                      onPressed: wsPath.isEmpty
                          ? null
                          : () => wb.revealWorkspaceFolder(wsPath),
                      style: OutlinedButton.styleFrom(
                        visualDensity: VisualDensity.compact,
                        padding: const EdgeInsets.symmetric(horizontal: 10),
                      ),
                      icon: const Icon(Icons.folder_open_rounded, size: 14),
                      label: const Text('打开目录', style: TextStyle(fontSize: 11.5)),
                    ),
                ],
              ),
            ],
          ),
        ),
        const SizedBox(height: 8),
        _sectionCard(
          theme: theme,
          title: 'Remote Control 守护进程',
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                _rcOutput.isNotEmpty
                    ? _rcOutput
                    : (rcStatus.isNotEmpty ? rcStatus : '尚未查询守护进程状态'),
                style: TextStyle(
                  fontSize: 11,
                  fontFamily: 'monospace',
                  color: theme.colorScheme.onSurfaceVariant,
                ),
              ),
              const SizedBox(height: 8),
              Wrap(
                spacing: 6,
                runSpacing: 6,
                children: [
                  FilledButton.tonalIcon(
                    onPressed: _rcBusy ? null : () => _runRemoteControl('start'),
                    style: FilledButton.styleFrom(
                      visualDensity: VisualDensity.compact,
                      padding: const EdgeInsets.symmetric(horizontal: 9),
                    ),
                    icon: const Icon(Icons.play_arrow_rounded, size: 14),
                    label: const Text('启动', style: TextStyle(fontSize: 11.5)),
                  ),
                  OutlinedButton.icon(
                    onPressed: _rcBusy ? null : () => _runRemoteControl('status'),
                    style: OutlinedButton.styleFrom(
                      visualDensity: VisualDensity.compact,
                      padding: const EdgeInsets.symmetric(horizontal: 9),
                    ),
                    icon: const Icon(Icons.refresh_rounded, size: 14),
                    label: const Text('状态', style: TextStyle(fontSize: 11.5)),
                  ),
                  OutlinedButton.icon(
                    onPressed: _rcBusy ? null : () => _runRemoteControl('stop'),
                    style: OutlinedButton.styleFrom(
                      visualDensity: VisualDensity.compact,
                      padding: const EdgeInsets.symmetric(horizontal: 9),
                    ),
                    icon: const Icon(Icons.stop_rounded, size: 14),
                    label: const Text('停止', style: TextStyle(fontSize: 11.5)),
                  ),
                ],
              ),
            ],
          ),
        ),
        if (!ctrl.isUsingRemoteHost && bridge != null) ...[
          const SizedBox(height: 8),
          _sectionCard(
            theme: theme,
            title: '手机遥控代理服务器',
            trailing: Switch(
              value: bridge.isRunning,
              onChanged: ctrl.toggleBridgeServer,
              materialTapTargetSize: MaterialTapTargetSize.shrinkWrap,
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  bridge.isRunning
                      ? '监听中 · http://${bridge.lanAddresses.isNotEmpty ? bridge.lanAddresses.first : "127.0.0.1"}:${bridge.port}'
                      : '当前未开启，开启后手机端可在局域网自动发现本机',
                  style: TextStyle(
                    fontSize: 11.5,
                    fontFamily: 'monospace',
                    color: bridge.isRunning
                        ? AppColors.mintTeal
                        : theme.colorScheme.onSurfaceVariant,
                  ),
                ),
                const SizedBox(height: 6),
                Align(
                  alignment: Alignment.centerLeft,
                  child: TextButton.icon(
                    onPressed: widget.onJumpToHosts,
                    style: TextButton.styleFrom(
                      visualDensity: VisualDensity.compact,
                      padding: const EdgeInsets.symmetric(horizontal: 4),
                    ),
                    icon: const Icon(Icons.qr_code_rounded, size: 14),
                    label: const Text('管理配对二维码与多端连接', style: TextStyle(fontSize: 11.5)),
                  ),
                ),
              ],
            ),
          ),
        ],
        const SizedBox(height: 8),
        _sectionCard(
          theme: theme,
          title: 'MCP / 插件 / Agents',
          trailing: IconButton(
            tooltip: '刷新工具列表',
            onPressed: ctrl.refreshToolsOverview,
            icon: const Icon(Icons.refresh_rounded, size: 15),
            visualDensity: VisualDensity.compact,
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              _miniToolOutput(theme, 'MCP 服务', tools['mcp']?.toString()),
              const SizedBox(height: 6),
              _miniToolOutput(theme, '已装插件', tools['plugins']?.toString()),
              const SizedBox(height: 6),
              _miniToolOutput(theme, 'Agents', tools['agents']?.toString()),
            ],
          ),
        ),
      ],
    );
  }

  Widget _miniToolOutput(ThemeData theme, String title, String? raw) {
    final text = (raw ?? '').trim();
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          title,
          style: const TextStyle(fontSize: 11, fontWeight: FontWeight.w600),
        ),
        const SizedBox(height: 3),
        Container(
          width: double.infinity,
          constraints: const BoxConstraints(maxHeight: 96),
          padding: const EdgeInsets.all(7),
          decoration: BoxDecoration(
            color: AppColors.codeBlockBg,
            borderRadius: BorderRadius.circular(6),
            border: Border.all(
              color: theme.dividerColor.withValues(alpha: 0.35),
            ),
          ),
          child: SingleChildScrollView(
            child: SingleChildScrollView(
              scrollDirection: Axis.horizontal,
              child: SelectableText(
                text.isEmpty ? '（无配置或等待读取）' : text,
                style: const TextStyle(
                  fontSize: 10.5,
                  height: 1.35,
                  fontFamily: 'monospace',
                  color: AppColors.codeTextLight,
                ),
              ),
            ),
          ),
        ),
      ],
    );
  }

  Widget _sectionCard({
    required ThemeData theme,
    required String title,
    required Widget child,
    Widget? trailing,
  }) {
    return Container(
      padding: const EdgeInsets.all(10),
      decoration: BoxDecoration(
        color: theme.cardTheme.color,
        borderRadius: BorderRadius.circular(10),
        border: Border.all(color: theme.dividerColor.withValues(alpha: 0.45)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Expanded(
                child: Text(
                  title,
                  style: const TextStyle(
                    fontSize: 12,
                    fontWeight: FontWeight.w700,
                  ),
                ),
              ),
              ?trailing,
            ],
          ),
          const SizedBox(height: 6),
          child,
        ],
      ),
    );
  }
}
