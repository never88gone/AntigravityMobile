import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:url_launcher/url_launcher.dart';

import '../theme/app_colors.dart';

/// 设置页官方联系方式卡片：提供官网、支持邮箱与 Telegram 频道快捷打开与复制。
class ContactLinksCard extends StatelessWidget {
  const ContactLinksCard({super.key});

  static const String officialWebsite = 'https://www.thltv.com';
  static const String supportEmail = 'support@thltv.com';
  static const String telegramChannel = 'https://t.me/tanghulutvos';

  Future<void> _openExternal(
    BuildContext context, {
    required Uri uri,
    required String copyFallback,
    required String title,
  }) async {
    var launched = false;
    try {
      launched = await launchUrl(uri, mode: LaunchMode.externalApplication);
    } catch (_) {
      launched = false;
    }
    if (!launched) {
      await Clipboard.setData(ClipboardData(text: copyFallback));
      if (!context.mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('未能调起外部应用，已为您复制$title：$copyFallback')),
      );
    }
  }

  Future<void> _copyValue(
    BuildContext context,
    String title,
    String value,
  ) async {
    await Clipboard.setData(ClipboardData(text: value));
    if (!context.mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(content: Text('已复制$title：$value')),
    );
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);

    return Card(
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                const Icon(
                  Icons.support_agent_rounded,
                  color: AppColors.coralRed,
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: Text(
                    '联系我们与官方渠道',
                    style: theme.textTheme.titleMedium
                        ?.copyWith(fontWeight: FontWeight.bold),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 6),
            Text(
              '获取最新版本公告、多端使用支持或加入糖葫芦家族交流频道：',
              style: theme.textTheme.bodySmall?.copyWith(
                color: theme.colorScheme.onSurfaceVariant,
              ),
            ),
            const SizedBox(height: 8),
            _buildContactRow(
              context,
              icon: Icons.language_rounded,
              iconColor: AppColors.coralRed,
              title: '官网',
              value: officialWebsite,
              onTap: () => _openExternal(
                context,
                uri: Uri.parse(officialWebsite),
                copyFallback: officialWebsite,
                title: '官网地址',
              ),
              onCopy: () => _copyValue(context, '官网地址', officialWebsite),
            ),
            const Divider(height: 1),
            _buildContactRow(
              context,
              icon: Icons.email_outlined,
              iconColor: AppColors.orbitalGold,
              title: '邮箱',
              value: supportEmail,
              onTap: () => _openExternal(
                context,
                uri: Uri(
                  scheme: 'mailto',
                  path: supportEmail,
                  queryParameters: const {'subject': '糖葫芦重力 (THL Antigravity) 反馈'},
                ),
                copyFallback: supportEmail,
                title: '支持邮箱',
              ),
              onCopy: () => _copyValue(context, '支持邮箱', supportEmail),
            ),
            const Divider(height: 1),
            _buildContactRow(
              context,
              icon: Icons.send_rounded,
              iconColor: AppColors.mintTeal,
              title: 'Telegram 频道',
              value: telegramChannel,
              onTap: () => _openExternal(
                context,
                uri: Uri.parse(telegramChannel),
                copyFallback: telegramChannel,
                title: 'Telegram 频道',
              ),
              onCopy: () => _copyValue(context, 'Telegram 频道', telegramChannel),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildContactRow(
    BuildContext context, {
    required IconData icon,
    required Color iconColor,
    required String title,
    required String value,
    required VoidCallback onTap,
    required VoidCallback onCopy,
  }) {
    return ListTile(
      contentPadding: EdgeInsets.zero,
      leading: CircleAvatar(
        radius: 18,
        backgroundColor: iconColor.withValues(alpha: 0.14),
        child: Icon(icon, size: 19, color: iconColor),
      ),
      title: Text(title, style: const TextStyle(fontWeight: FontWeight.w600)),
      subtitle: SelectableText(
        value,
        style: const TextStyle(fontFamily: 'monospace', fontSize: 12.5),
      ),
      trailing: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          IconButton(
            tooltip: '复制$title',
            onPressed: onCopy,
            icon: const Icon(Icons.copy_rounded, size: 18),
          ),
          IconButton(
            tooltip: '打开$title',
            onPressed: onTap,
            icon: const Icon(Icons.open_in_new_rounded, size: 18),
          ),
        ],
      ),
      onTap: onTap,
    );
  }
}
