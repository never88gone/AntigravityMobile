import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:path/path.dart' as p;

import '../state/app_controller.dart';
import '../theme/app_colors.dart';

/// 右侧检查器 Tab 2：无阻塞代码与文本文件实时预览面板，支持一键插入 @文件路径 到对话输入区。
class FilePreviewPanel extends StatelessWidget {
  const FilePreviewPanel({
    super.key,
    required this.controller,
  });

  final AppController controller;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final wb = controller.workbench;
    if (wb.previewPath.isEmpty) {
      return Center(
        child: Text(
          '在左侧「文件树」中点击文件\n即可在此处预览代码并一键 @引用',
          textAlign: TextAlign.center,
          style: theme.textTheme.bodySmall?.copyWith(
            color: theme.colorScheme.onSurfaceVariant,
          ),
        ),
      );
    }

    final activeWs = controller.hostStatus?.workspacePath ?? '';
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(10, 8, 6, 6),
          child: Row(
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      p.basename(wb.previewPath),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(
                        fontSize: 12.5,
                        fontWeight: FontWeight.bold,
                      ),
                    ),
                    Text(
                      wb.previewPath,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        fontSize: 10.5,
                        fontFamily: 'monospace',
                        color: theme.colorScheme.onSurfaceVariant,
                      ),
                    ),
                  ],
                ),
              ),
              IconButton(
                tooltip: '插入 @文件引用',
                onPressed: () => wb.queueInsertToComposer(
                  wb.formatAtReference(wb.previewPath, activeWs),
                ),
                icon: const Icon(Icons.alternate_email_rounded, size: 16),
                visualDensity: VisualDensity.compact,
              ),
              IconButton(
                tooltip: '复制代码全文',
                onPressed: () => Clipboard.setData(
                  ClipboardData(text: wb.previewContent),
                ),
                icon: const Icon(Icons.copy_rounded, size: 15),
                visualDensity: VisualDensity.compact,
              ),
            ],
          ),
        ),
        Divider(height: 1, color: theme.dividerColor.withValues(alpha: 0.3)),
        Expanded(
          child: wb.loadingPreview
              ? const Center(child: CircularProgressIndicator())
              : Container(
                  width: double.infinity,
                  color: AppColors.codeBlockBg,
                  padding: const EdgeInsets.all(10),
                  child: SingleChildScrollView(
                    child: SingleChildScrollView(
                      scrollDirection: Axis.horizontal,
                      child: SelectableText(
                        wb.previewContent,
                        style: const TextStyle(
                          fontFamily: 'monospace',
                          fontSize: 11.5,
                          height: 1.45,
                          color: AppColors.codeTextLight,
                        ),
                      ),
                    ),
                  ),
                ),
        ),
      ],
    );
  }
}
