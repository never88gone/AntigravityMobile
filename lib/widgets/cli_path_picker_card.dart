import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';

import '../models/cli_candidate.dart';
import '../state/app_controller.dart';
import '../theme/app_colors.dart';

/// 桌面端 Antigravity CLI (`agy`) 目录检测、系统选择器与路径切换卡片。
class CliPathPickerCard extends StatefulWidget {
  const CliPathPickerCard({
    super.key,
    required this.controller,
  });

  final AppController controller;

  @override
  State<CliPathPickerCard> createState() => _CliPathPickerCardState();
}

class _CliPathPickerCardState extends State<CliPathPickerCard> {
  Future<void> _runWithFeedback(Future<String?> Function() action) async {
    try {
      final resolved = await action();
      if (!mounted || resolved == null || resolved.isEmpty) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('已切换 agy 路径：$resolved')),
      );
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('设置 agy 路径失败：$e')),
      );
    }
  }

  Future<void> _showManualPathDialog() async {
    final pathCtrl = TextEditingController(
      text: widget.controller.hostStatus?.cliPath ?? '',
    );
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('指定 agy 路径或安装目录'),
        content: TextField(
          controller: pathCtrl,
          decoration: InputDecoration(
            labelText: '可执行文件或所在目录绝对路径',
            hintText: !kIsWeb && Platform.isWindows
                ? r'C:\Users\xxx\.local\bin 或 agy.exe'
                : '/Users/xxx/.local/bin 或 /Users/xxx/.local/bin/agy',
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: const Text('取消'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(ctx, true),
            child: const Text('保存并刷新'),
          ),
        ],
      ),
    );
    if (ok == true) {
      await _runWithFeedback(
        () => widget.controller.selectCliPath(pathCtrl.text),
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final ctrl = widget.controller;
    if (!ctrl.isDesktopHostSupported || ctrl.isUsingRemoteHost) {
      return const SizedBox.shrink();
    }

    final status = ctrl.hostStatus;
    final candidates = ctrl.cliCandidates;
    final cliPath = status?.cliPath ?? '';
    final cliInstalled = status?.cliInstalled ?? false;

    return Card(
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Icon(
                  Icons.terminal_rounded,
                  color: cliInstalled ? AppColors.mintTeal : AppColors.warningOrange,
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        '本地 Antigravity CLI (agy) 目录与路径',
                        style: theme.textTheme.titleMedium
                            ?.copyWith(fontWeight: FontWeight.bold),
                      ),
                      Text(
                        cliInstalled
                            ? '当前已就绪 · 版本 ${status?.cliVersion ?? ''}'
                            : '尚未定位到 agy，请扫描常见目录或手动指定安装目录',
                        style: theme.textTheme.bodySmall?.copyWith(
                          color: cliInstalled
                              ? AppColors.mintTeal
                              : AppColors.warningOrange,
                        ),
                      ),
                    ],
                  ),
                ),
                if (ctrl.isDetectingCli)
                  const SizedBox(
                    width: 18,
                    height: 18,
                    child: CircularProgressIndicator(strokeWidth: 2),
                  ),
              ],
            ),
            if (cliPath.isNotEmpty) ...[
              const SizedBox(height: 10),
              SelectableText(
                '当前路径：$cliPath',
                style: const TextStyle(fontFamily: 'monospace', fontSize: 12),
              ),
            ],
            if (ctrl.isMacosSandboxed) ...[
              const SizedBox(height: 6),
              Text(
                '已启用 macOS App Store 沙盒安全书签：通过「选择 agy 目录」授权一次后即可持久化访问。',
                style: theme.textTheme.bodySmall?.copyWith(
                  color: theme.colorScheme.onSurfaceVariant,
                ),
              ),
            ],
            const SizedBox(height: 12),
            Wrap(
              spacing: 8,
              runSpacing: 8,
              children: [
                FilledButton.tonalIcon(
                  onPressed:
                      ctrl.isDetectingCli ? null : ctrl.detectLocalCliPaths,
                  icon: const Icon(Icons.manage_search_rounded, size: 17),
                  label: Text(ctrl.isDetectingCli ? '正在检测...' : '检测本地 agy 目录'),
                ),
                FilledButton.icon(
                  onPressed: () => _runWithFeedback(ctrl.pickCliDirectory),
                  icon: const Icon(Icons.folder_open_rounded, size: 17),
                  label: const Text('选择 agy 目录'),
                ),
                OutlinedButton.icon(
                  onPressed: () => _runWithFeedback(ctrl.pickCliExecutable),
                  icon: const Icon(Icons.insert_drive_file_outlined, size: 17),
                  label: const Text('选择可执行文件'),
                ),
                OutlinedButton.icon(
                  onPressed: _showManualPathDialog,
                  icon: const Icon(Icons.edit_outlined, size: 17),
                  label: const Text('手动输入'),
                ),
              ],
            ),
            if (candidates.isNotEmpty) ...[
              const SizedBox(height: 14),
              Text(
                '检测到的本地候选目录与路径 (${candidates.length})：',
                style: theme.textTheme.labelMedium,
              ),
              const SizedBox(height: 6),
              ...candidates.map((item) => _buildCandidateTile(context, item)),
            ],
          ],
        ),
      ),
    );
  }

  Widget _buildCandidateTile(BuildContext context, CliCandidate item) {
    final theme = Theme.of(context);
    final subtitleParts = <String>[
      item.source,
      if (item.version.isNotEmpty) 'v${item.version}',
      '目录 ${item.directory}',
    ];

    return ListTile(
      contentPadding: EdgeInsets.zero,
      dense: true,
      leading: Icon(
        item.isSelected
            ? Icons.check_circle_rounded
            : Icons.radio_button_unchecked_rounded,
        color: item.isSelected
            ? AppColors.mintTeal
            : theme.colorScheme.onSurfaceVariant,
      ),
      title: Text(
        item.path,
        style: const TextStyle(fontFamily: 'monospace', fontSize: 12),
      ),
      subtitle: Text(
        subtitleParts.join(' · '),
        style: theme.textTheme.bodySmall,
      ),
      trailing: item.isSelected
          ? const Chip(label: Text('使用中'))
          : TextButton(
              onPressed: () => _runWithFeedback(
                () => widget.controller.selectCliPath(item.path),
              ),
              child: const Text('使用'),
            ),
      onTap: item.isSelected
          ? null
          : () => _runWithFeedback(
                () => widget.controller.selectCliPath(item.path),
              ),
    );
  }
}
