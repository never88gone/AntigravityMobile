import 'package:flutter/material.dart';

import '../models/execution_mode.dart';
import '../models/reasoning_effort.dart';
import '../state/app_controller.dart';
import '../theme/app_colors.dart';

class ChatComposer extends StatefulWidget {
  const ChatComposer({
    super.key,
    required this.controller,
    required this.onSubmitted,
  });

  final AppController controller;
  final ValueChanged<String> onSubmitted;

  @override
  State<ChatComposer> createState() => _ChatComposerState();
}

class _ChatComposerState extends State<ChatComposer> {
  final TextEditingController _textController = TextEditingController();
  bool _showSlashMenu = false;

  static const _slashPresets = <({String cmd, String desc})>[
    (cmd: '/plan ', desc: '先调研并制定实现计划'),
    (cmd: '/goal ', desc: '自主连续推进直到目标达成'),
    (cmd: '/compact ', desc: '总结压缩当前上下文释放空间'),
    (cmd: '/review ', desc: '审查当前工作区代码改动'),
    (cmd: '/clear', desc: '清空并开启全新会话'),
  ];

  @override
  void dispose() {
    _textController.dispose();
    super.dispose();
  }

  void _send() {
    final text = _textController.text.trim();
    if (text.isEmpty || widget.controller.isSending) return;
    _textController.clear();
    setState(() => _showSlashMenu = false);
    widget.onSubmitted(text);
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final ctrl = widget.controller;

    return Container(
      padding: const EdgeInsets.fromLTRB(12, 8, 12, 12),
      decoration: BoxDecoration(
        color: theme.cardTheme.color,
        border: Border(
          top: BorderSide(color: theme.dividerColor.withValues(alpha: 0.25)),
        ),
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          if (_showSlashMenu)
            Container(
              margin: const EdgeInsets.only(bottom: 8),
              padding: const EdgeInsets.symmetric(vertical: 4),
              decoration: BoxDecoration(
                color: theme.colorScheme.surfaceContainerHighest
                    .withValues(alpha: 0.65),
                borderRadius: BorderRadius.circular(12),
              ),
              child: Column(
                children: _slashPresets.map((item) {
                  return ListTile(
                    dense: true,
                    visualDensity: VisualDensity.compact,
                    title: Text(
                      item.cmd.trim(),
                      style: const TextStyle(
                        fontFamily: 'monospace',
                        fontWeight: FontWeight.bold,
                        color: AppColors.coralRed,
                      ),
                    ),
                    subtitle: Text(item.desc, style: theme.textTheme.bodySmall),
                    onTap: () {
                      _textController.text = item.cmd;
                      _textController.selection = TextSelection.fromPosition(
                        TextPosition(offset: _textController.text.length),
                      );
                      setState(() => _showSlashMenu = false);
                      if (item.cmd == '/clear') _send();
                    },
                  );
                }).toList(),
              ),
            ),
          SingleChildScrollView(
            scrollDirection: Axis.horizontal,
            child: Row(
              children: [
                ActionChip(
                  avatar: const Icon(Icons.bolt_rounded, size: 15),
                  label: Text(_showSlashMenu ? '收起 /指令' : '/ 指令'),
                  onPressed: () =>
                      setState(() => _showSlashMenu = !_showSlashMenu),
                ),
                const SizedBox(width: 6),
                PopupMenuButton<String>(
                  tooltip: '选择推理模型',
                  onSelected: ctrl.setSelectedModel,
                  itemBuilder: (_) => [
                    const PopupMenuItem(value: '', child: Text('默认模型')),
                    ...ctrl.models.map(
                      (m) => PopupMenuItem(
                        value: m.id,
                        child: Text(m.displayName),
                      ),
                    ),
                  ],
                  child: Chip(
                    avatar: const Icon(Icons.auto_awesome_rounded, size: 15),
                    label: Text(
                      ctrl.selectedModel.isEmpty ? '默认模型' : ctrl.selectedModel,
                    ),
                  ),
                ),
                const SizedBox(width: 6),
                PopupMenuButton<ExecutionMode>(
                  tooltip: '执行模式',
                  onSelected: ctrl.setSelectedMode,
                  itemBuilder: (_) => ExecutionMode.values
                      .map(
                        (m) => PopupMenuItem(
                          value: m,
                          child: Text('${m.label} (${m.description})'),
                        ),
                      )
                      .toList(),
                  child: Chip(
                    avatar: const Icon(Icons.tune_rounded, size: 15),
                    label: Text(ctrl.selectedMode.label),
                  ),
                ),
                const SizedBox(width: 6),
                PopupMenuButton<ReasoningEffort>(
                  tooltip: '推理深度',
                  onSelected: ctrl.setSelectedEffort,
                  itemBuilder: (_) => ReasoningEffort.values
                      .map((e) => PopupMenuItem(value: e, child: Text(e.label)))
                      .toList(),
                  child: Chip(
                    avatar: const Icon(Icons.psychology_rounded, size: 15),
                    label: Text('深度:${ctrl.selectedEffort.label}'),
                  ),
                ),
                const SizedBox(width: 6),
                FilterChip(
                  label: const Text('免确认'),
                  selected: ctrl.skipPermissions,
                  onSelected: ctrl.setSkipPermissions,
                ),
                const SizedBox(width: 6),
                FilterChip(
                  label: const Text('沙盒'),
                  selected: ctrl.sandbox,
                  onSelected: ctrl.setSandbox,
                ),
              ],
            ),
          ),
          const SizedBox(height: 8),
          Row(
            crossAxisAlignment: CrossAxisAlignment.end,
            children: [
              Expanded(
                child: TextField(
                  controller: _textController,
                  minLines: 1,
                  maxLines: 5,
                  textInputAction: TextInputAction.send,
                  onChanged: (v) {
                    if (v == '/' && !_showSlashMenu) {
                      setState(() => _showSlashMenu = true);
                    } else if (v.isEmpty && _showSlashMenu) {
                      setState(() => _showSlashMenu = false);
                    }
                  },
                  onSubmitted: (_) => _send(),
                  decoration: const InputDecoration(
                    hintText: '输入指令或自然语言任务（支持 /plan /goal /compact）...',
                    contentPadding: EdgeInsets.symmetric(
                      horizontal: 14,
                      vertical: 12,
                    ),
                  ),
                ),
              ),
              const SizedBox(width: 8),
              if (ctrl.isSending)
                FilledButton.icon(
                  onPressed: ctrl.cancelCurrentRun,
                  style: FilledButton.styleFrom(
                    backgroundColor: AppColors.dangerRed,
                    padding: const EdgeInsets.symmetric(
                      horizontal: 14,
                      vertical: 14,
                    ),
                  ),
                  icon: const Icon(Icons.stop_rounded, size: 18),
                  label: const Text('中止'),
                )
              else
                FilledButton(
                  onPressed: ctrl.client == null ? null : _send,
                  style: FilledButton.styleFrom(
                    padding: const EdgeInsets.all(14),
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(14),
                    ),
                  ),
                  child: const Icon(Icons.arrow_upward_rounded),
                ),
            ],
          ),
        ],
      ),
    );
  }
}
