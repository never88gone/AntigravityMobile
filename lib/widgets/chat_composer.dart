import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../models/execution_mode.dart';
import '../models/reasoning_effort.dart';
import '../state/app_controller.dart';
import '../theme/app_colors.dart';

/// 一体式智能指令输入器：桌面端支持 Enter 发送 / Shift+Enter 换行与 @文件引用插入，移动端保留触摸优化。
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
  late final FocusNode _focusNode = FocusNode(onKeyEvent: _handleKeyEvent);
  bool _showSlashMenu = false;

  static const _slashPresets = <({String cmd, String desc})>[
    (cmd: '/plan ', desc: '先调研并制定实现计划'),
    (cmd: '/goal ', desc: '自主连续推进直到目标达成'),
    (cmd: '/compact ', desc: '总结压缩当前上下文释放空间'),
    (cmd: '/review ', desc: '审查当前工作区代码改动'),
    (cmd: '/clear', desc: '清空并开启全新会话'),
  ];

  @override
  void initState() {
    super.initState();
    widget.controller.workbench.addListener(_consumePendingInsert);
  }

  @override
  void dispose() {
    widget.controller.workbench.removeListener(_consumePendingInsert);
    _focusNode.dispose();
    _textController.dispose();
    super.dispose();
  }

  void _consumePendingInsert() {
    final snippet = widget.controller.workbench.consumePendingInsert();
    if (snippet == null || snippet.isEmpty) return;
    final current = _textController.text;
    final spacer =
        current.isEmpty || current.endsWith(' ') || current.endsWith('\n')
            ? ''
            : ' ';
    final next = '$current$spacer$snippet';
    _textController.value = TextEditingValue(
      text: next,
      selection: TextSelection.collapsed(offset: next.length),
    );
    _focusNode.requestFocus();
  }

  KeyEventResult _handleKeyEvent(FocusNode node, KeyEvent event) {
    final isDesktop = !kIsWeb &&
        (defaultTargetPlatform == TargetPlatform.macOS ||
            defaultTargetPlatform == TargetPlatform.windows ||
            defaultTargetPlatform == TargetPlatform.linux);
    if (!isDesktop) return KeyEventResult.ignored;
    if (event is KeyDownEvent &&
        (event.logicalKey == LogicalKeyboardKey.enter ||
            event.logicalKey == LogicalKeyboardKey.numpadEnter)) {
      if (HardwareKeyboard.instance.isShiftPressed) {
        return KeyEventResult.ignored;
      }
      if (_textController.value.composing.isValid) {
        return KeyEventResult.ignored;
      }
      _send();
      return KeyEventResult.handled;
    }
    return KeyEventResult.ignored;
  }

  void _send() {
    final text = _textController.text.trim();
    if (text.isEmpty ||
        widget.controller.isSending ||
        widget.controller.client == null) {
      return;
    }
    _textController.clear();
    setState(() => _showSlashMenu = false);
    widget.onSubmitted(text);
  }

  String _resolveModelLabel(AppController ctrl) {
    if (ctrl.selectedModel.isEmpty) return '默认模型';
    for (final m in ctrl.models) {
      if (m.id == ctrl.selectedModel) return m.displayName;
    }
    return ctrl.selectedModel;
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final ctrl = widget.controller;
    final isWide = MediaQuery.sizeOf(context).width >= 880;

    return Container(
      padding: EdgeInsets.fromLTRB(isWide ? 18 : 12, 8, isWide ? 18 : 12, 10),
      decoration: BoxDecoration(
        color: isWide ? AppColors.transparent : theme.cardTheme.color,
        border: isWide
            ? null
            : Border(
                top: BorderSide(
                  color: theme.dividerColor.withValues(alpha: 0.25),
                ),
              ),
      ),
      child: Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 880),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              if (_showSlashMenu)
                Container(
                  margin: const EdgeInsets.only(bottom: 8),
                  padding: const EdgeInsets.symmetric(vertical: 4),
                  decoration: BoxDecoration(
                    color: theme.cardTheme.color,
                    borderRadius: BorderRadius.circular(10),
                    border: Border.all(
                      color: theme.dividerColor.withValues(alpha: 0.5),
                    ),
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
                            fontSize: 12.5,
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
              Container(
                decoration: BoxDecoration(
                  color: theme.cardTheme.color,
                  borderRadius: BorderRadius.circular(12),
                  border: Border.all(
                    color: theme.dividerColor.withValues(alpha: 0.55),
                  ),
                ),
                padding: const EdgeInsets.fromLTRB(12, 8, 10, 8),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    TextField(
                      controller: _textController,
                      focusNode: _focusNode,
                      minLines: isWide ? 2 : 1,
                      maxLines: 7,
                      keyboardType: TextInputType.multiline,
                      style: const TextStyle(fontSize: 13.5, height: 1.45),
                      onChanged: (v) {
                        if (v == '/' && !_showSlashMenu) {
                          setState(() => _showSlashMenu = true);
                        } else if (v.isEmpty && _showSlashMenu) {
                          setState(() => _showSlashMenu = false);
                        }
                      },
                      decoration: InputDecoration(
                        filled: false,
                        border: InputBorder.none,
                        enabledBorder: InputBorder.none,
                        focusedBorder: InputBorder.none,
                        hintText: isWide
                            ? '向 Antigravity 发送指令或自然语言任务（输入 / 展开指令，左侧文件树可点击 @ 插入文件）...'
                            : '输入指令或自然语言任务（支持 /plan /goal /compact）...',
                        hintStyle: TextStyle(
                          fontSize: 13,
                          color: theme.colorScheme.onSurfaceVariant
                              .withValues(alpha: 0.7),
                        ),
                        isDense: true,
                        contentPadding: const EdgeInsets.symmetric(
                          horizontal: 2,
                          vertical: 4,
                        ),
                      ),
                    ),
                    const SizedBox(height: 6),
                    Row(
                      children: [
                        Expanded(
                          child: SingleChildScrollView(
                            scrollDirection: Axis.horizontal,
                            child: Row(
                              children: [
                                _compactButton(
                                  theme: theme,
                                  icon: Icons.bolt_rounded,
                                  label: _showSlashMenu ? '收起' : '/ 指令',
                                  highlighted: _showSlashMenu,
                                  onTap: () => setState(
                                    () => _showSlashMenu = !_showSlashMenu,
                                  ),
                                ),
                                const SizedBox(width: 6),
                                PopupMenuButton<String>(
                                  tooltip: '选择推理模型',
                                  onSelected: ctrl.setSelectedModel,
                                  itemBuilder: (_) => [
                                    const PopupMenuItem(
                                      value: '',
                                      child: Text('默认模型'),
                                    ),
                                    ...ctrl.models.map(
                                      (m) => PopupMenuItem(
                                        value: m.id,
                                        child: Text(m.displayName),
                                      ),
                                    ),
                                  ],
                                  child: _compactPill(
                                    theme: theme,
                                    icon: Icons.auto_awesome_rounded,
                                    label: _resolveModelLabel(ctrl),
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
                                          child: Text(
                                            '${m.label} (${m.description})',
                                          ),
                                        ),
                                      )
                                      .toList(),
                                  child: _compactPill(
                                    theme: theme,
                                    icon: Icons.tune_rounded,
                                    label: ctrl.selectedMode.label,
                                  ),
                                ),
                                const SizedBox(width: 6),
                                PopupMenuButton<ReasoningEffort>(
                                  tooltip: '推理深度',
                                  onSelected: ctrl.setSelectedEffort,
                                  itemBuilder: (_) => ReasoningEffort.values
                                      .map(
                                        (e) => PopupMenuItem(
                                          value: e,
                                          child: Text(e.label),
                                        ),
                                      )
                                      .toList(),
                                  child: _compactPill(
                                    theme: theme,
                                    icon: Icons.psychology_rounded,
                                    label: '深度:${ctrl.selectedEffort.label}',
                                  ),
                                ),
                                const SizedBox(width: 6),
                                _compactButton(
                                  theme: theme,
                                  icon: ctrl.skipPermissions
                                      ? Icons.check_circle_outline_rounded
                                      : Icons.verified_user_outlined,
                                  label: '免确认',
                                  highlighted: ctrl.skipPermissions,
                                  onTap: () => ctrl.setSkipPermissions(
                                    !ctrl.skipPermissions,
                                  ),
                                ),
                                const SizedBox(width: 6),
                                _compactButton(
                                  theme: theme,
                                  icon: Icons.security_rounded,
                                  label: '沙盒',
                                  highlighted: ctrl.sandbox,
                                  onTap: () => ctrl.setSandbox(!ctrl.sandbox),
                                ),
                              ],
                            ),
                          ),
                        ),
                        const SizedBox(width: 8),
                        if (ctrl.isSending)
                          FilledButton.icon(
                            onPressed: ctrl.cancelCurrentRun,
                            style: FilledButton.styleFrom(
                              backgroundColor: AppColors.dangerRed,
                              visualDensity: VisualDensity.compact,
                              padding: const EdgeInsets.symmetric(
                                horizontal: 12,
                                vertical: 8,
                              ),
                            ),
                            icon: const Icon(Icons.stop_rounded, size: 15),
                            label: const Text(
                              '中止',
                              style: TextStyle(fontSize: 12),
                            ),
                          )
                        else if (isWide)
                          FilledButton.icon(
                            onPressed: ctrl.client == null ? null : _send,
                            style: FilledButton.styleFrom(
                              visualDensity: VisualDensity.compact,
                              padding: const EdgeInsets.symmetric(
                                horizontal: 12,
                                vertical: 8,
                              ),
                              shape: RoundedRectangleBorder(
                                borderRadius: BorderRadius.circular(8),
                              ),
                            ),
                            icon: const Icon(Icons.arrow_upward_rounded, size: 15),
                            label: const Text(
                              '发送',
                              style: TextStyle(fontSize: 12),
                            ),
                          )
                        else
                          FilledButton(
                            onPressed: ctrl.client == null ? null : _send,
                            style: FilledButton.styleFrom(
                              visualDensity: VisualDensity.compact,
                              padding: const EdgeInsets.symmetric(
                                horizontal: 12,
                                vertical: 10,
                              ),
                              minimumSize: const Size(40, 34),
                              shape: RoundedRectangleBorder(
                                borderRadius: BorderRadius.circular(8),
                              ),
                            ),
                            child: const Icon(Icons.arrow_upward_rounded, size: 17),
                          ),
                      ],
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _compactPill({
    required ThemeData theme,
    required IconData icon,
    required String label,
  }) {
    return Container(
      height: 26,
      padding: const EdgeInsets.symmetric(horizontal: 8),
      decoration: BoxDecoration(
        color: theme.colorScheme.surfaceContainerHighest.withValues(alpha: 0.55),
        borderRadius: BorderRadius.circular(7),
        border: Border.all(color: theme.dividerColor.withValues(alpha: 0.45)),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(icon, size: 13, color: theme.colorScheme.onSurfaceVariant),
          const SizedBox(width: 5),
          Text(label, style: const TextStyle(fontSize: 11.5)),
        ],
      ),
    );
  }

  Widget _compactButton({
    required ThemeData theme,
    required IconData icon,
    required String label,
    required bool highlighted,
    required VoidCallback onTap,
  }) {
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(7),
      child: Container(
        height: 26,
        padding: const EdgeInsets.symmetric(horizontal: 8),
        decoration: BoxDecoration(
          color: highlighted
              ? AppColors.coralRed.withValues(alpha: 0.16)
              : theme.colorScheme.surfaceContainerHighest.withValues(alpha: 0.5),
          borderRadius: BorderRadius.circular(7),
          border: Border.all(
            color: highlighted
                ? AppColors.coralRed.withValues(alpha: 0.45)
                : theme.dividerColor.withValues(alpha: 0.45),
          ),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(
              icon,
              size: 13,
              color: highlighted
                  ? AppColors.coralRed
                  : theme.colorScheme.onSurfaceVariant,
            ),
            const SizedBox(width: 4),
            Text(
              label,
              style: TextStyle(
                fontSize: 11.5,
                color: highlighted ? AppColors.coralRed : null,
              ),
            ),
          ],
        ),
      ),
    );
  }
}
