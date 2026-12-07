import 'dart:convert';

import 'package:flutter/material.dart';

import '../models/chat_step.dart';
import '../theme/app_colors.dart';

class StepTimelineCard extends StatefulWidget {
  const StepTimelineCard({
    super.key,
    required this.steps,
    this.isStreaming = false,
  });

  final List<ChatStep> steps;
  final bool isStreaming;

  @override
  State<StepTimelineCard> createState() => _StepTimelineCardState();
}

class _StepTimelineCardState extends State<StepTimelineCard> {
  bool _expanded = false;

  @override
  Widget build(BuildContext context) {
    final toolAndThoughtSteps = widget.steps
        .where((s) =>
            s.isTool ||
            s.isThinking ||
            (s.stepType != 'user_input' &&
                s.stepType != 'agent_response' &&
                s.stepType != 'checkpoint'))
        .toList();
    if (toolAndThoughtSteps.isEmpty) return const SizedBox.shrink();

    final theme = Theme.of(context);
    final activeCount =
        toolAndThoughtSteps.where((s) => s.state == 'ACTIVE').length;
    final toolCount = toolAndThoughtSteps.where((s) => s.isTool).length;

    return Container(
      margin: const EdgeInsets.only(bottom: 8),
      decoration: BoxDecoration(
        color: theme.colorScheme.surfaceContainerHighest.withValues(alpha: 0.35),
        borderRadius: BorderRadius.circular(12),
        border: Border.all(
          color: activeCount > 0
              ? AppColors.orbitalGold.withValues(alpha: 0.5)
              : theme.dividerColor.withValues(alpha: 0.2),
        ),
      ),
      child: Column(
        children: [
          InkWell(
            onTap: () => setState(() => _expanded = !_expanded),
            borderRadius: BorderRadius.circular(12),
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
              child: Row(
                children: [
                  if (activeCount > 0 || widget.isStreaming)
                    const SizedBox(
                      width: 14,
                      height: 14,
                      child: CircularProgressIndicator(strokeWidth: 2),
                    )
                  else
                    const Icon(
                      Icons.check_circle_outline_rounded,
                      size: 16,
                      color: AppColors.mintTeal,
                    ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Text(
                      activeCount > 0
                          ? '正在执行工具步骤 (${toolAndThoughtSteps.last.toolName ?? toolAndThoughtSteps.last.stepType})...'
                          : '执行轨迹：$toolCount 次工具调用 / ${toolAndThoughtSteps.length} 步',
                      style: theme.textTheme.labelMedium?.copyWith(
                        fontWeight: FontWeight.w600,
                      ),
                      overflow: TextOverflow.ellipsis,
                    ),
                  ),
                  Icon(
                    _expanded
                        ? Icons.expand_less_rounded
                        : Icons.expand_more_rounded,
                    size: 18,
                    color: theme.colorScheme.onSurfaceVariant,
                  ),
                ],
              ),
            ),
          ),
          if (_expanded) ...[
            const Divider(height: 1),
            Padding(
              padding: const EdgeInsets.all(10),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: toolAndThoughtSteps.map((step) {
                  final hasError =
                      step.toolError != null && step.toolError!.isNotEmpty;
                  final paramsText = step.toolParameters != null
                      ? const JsonEncoder.withIndent('  ')
                          .convert(step.toolParameters)
                      : '';
                  return Container(
                    margin: const EdgeInsets.only(bottom: 8),
                    padding: const EdgeInsets.all(10),
                    decoration: BoxDecoration(
                      color: theme.colorScheme.surface.withValues(alpha: 0.7),
                      borderRadius: BorderRadius.circular(10),
                      border: Border.all(
                        color: hasError
                            ? theme.colorScheme.error.withValues(alpha: 0.5)
                            : theme.dividerColor.withValues(alpha: 0.15),
                      ),
                    ),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Row(
                          children: [
                            Icon(
                              step.isTool
                                  ? Icons.build_circle_outlined
                                  : Icons.psychology_outlined,
                              size: 15,
                              color: hasError
                                  ? theme.colorScheme.error
                                  : AppColors.orbitalGold,
                            ),
                            const SizedBox(width: 6),
                            Expanded(
                              child: Text(
                                step.toolName ?? step.stepType,
                                style: theme.textTheme.labelMedium?.copyWith(
                                  fontFamily: 'monospace',
                                  fontWeight: FontWeight.bold,
                                ),
                              ),
                            ),
                            if (step.durationSeconds != null)
                              Text(
                                '${step.durationSeconds!.toStringAsFixed(2)}s',
                                style: theme.textTheme.labelSmall?.copyWith(
                                  color: theme.colorScheme.onSurfaceVariant,
                                ),
                              ),
                          ],
                        ),
                        if (paramsText.isNotEmpty) ...[
                          const SizedBox(height: 6),
                          Text(
                            paramsText,
                            maxLines: 6,
                            overflow: TextOverflow.ellipsis,
                            style: TextStyle(
                              fontFamily: 'monospace',
                              fontSize: 11,
                              color: theme.colorScheme.onSurfaceVariant,
                            ),
                          ),
                        ],
                        if (step.toolOutput != null &&
                            step.toolOutput!.trim().isNotEmpty) ...[
                          const SizedBox(height: 6),
                          Container(
                            width: double.infinity,
                            padding: const EdgeInsets.all(8),
                            decoration: BoxDecoration(
                              color: AppColors.pureBlack.withValues(alpha: 0.25),
                              borderRadius: BorderRadius.circular(8),
                            ),
                            child: Text(
                              step.toolOutput!.trim(),
                              maxLines: 8,
                              overflow: TextOverflow.ellipsis,
                              style: const TextStyle(
                                fontFamily: 'monospace',
                                fontSize: 11,
                              ),
                            ),
                          ),
                        ],
                        if (hasError) ...[
                          const SizedBox(height: 6),
                          Text(
                            step.toolError!,
                            style: TextStyle(
                              fontSize: 11.5,
                              color: theme.colorScheme.error,
                            ),
                          ),
                        ],
                      ],
                    ),
                  );
                }).toList(),
              ),
            ),
          ],
        ],
      ),
    );
  }
}
