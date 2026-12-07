import 'package:flutter/material.dart';
import 'package:flutter_markdown/flutter_markdown.dart';
import 'package:markdown/markdown.dart' as md;
import 'package:url_launcher/url_launcher.dart';

import '../theme/app_colors.dart';
import 'code_block_builder.dart';

class MarkdownMessageView extends StatelessWidget {
  const MarkdownMessageView({
    super.key,
    required this.content,
    this.isUser = false,
  });

  final String content;
  final bool isUser;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final textColor =
        isUser ? AppColors.pureWhite : theme.colorScheme.onSurface;
    final codeBg = isUser
        ? AppColors.pureBlack.withValues(alpha: 0.25)
        : theme.colorScheme.surfaceContainerHighest.withValues(alpha: 0.55);

    return MarkdownBody(
      data: content,
      selectable: true,
      extensionSet: md.ExtensionSet.gitHubFlavored,
      onTapLink: (text, href, title) {
        if (href != null && href.isNotEmpty) {
          launchUrl(Uri.parse(href), mode: LaunchMode.externalApplication);
        }
      },
      builders: {
        'pre': CodeBlockBuilder(theme: theme, isUser: isUser),
      },
      styleSheet: MarkdownStyleSheet.fromTheme(theme).copyWith(
        p: theme.textTheme.bodyMedium?.copyWith(
          color: textColor,
          height: 1.55,
        ),
        code: theme.textTheme.bodySmall?.copyWith(
          fontFamily: 'monospace',
          backgroundColor: codeBg,
          color: isUser ? AppColors.pureWhite : theme.colorScheme.primary,
        ),
        codeblockDecoration: BoxDecoration(
          color: AppColors.codeBlockFallbackBg,
          borderRadius: BorderRadius.circular(12),
          border: Border.all(color: AppColors.white12),
        ),
        blockquoteDecoration: BoxDecoration(
          border: Border(
            left: BorderSide(
              color: theme.colorScheme.primary.withValues(alpha: 0.7),
              width: 3,
            ),
          ),
          color:
              theme.colorScheme.surfaceContainerHighest.withValues(alpha: 0.25),
        ),
        listBullet: TextStyle(color: textColor),
        h1: theme.textTheme.titleLarge
            ?.copyWith(color: textColor, fontWeight: FontWeight.bold),
        h2: theme.textTheme.titleMedium
            ?.copyWith(color: textColor, fontWeight: FontWeight.bold),
        h3: theme.textTheme.titleSmall
            ?.copyWith(color: textColor, fontWeight: FontWeight.bold),
      ),
    );
  }
}
