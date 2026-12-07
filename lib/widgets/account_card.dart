import 'package:flutter/material.dart';

import '../models/account_profile.dart';
import '../theme/app_colors.dart';
import 'quota_progress_bar.dart';

class AccountCard extends StatelessWidget {
  const AccountCard({
    super.key,
    required this.profile,
    required this.busy,
    required this.onSwitch,
    required this.onRefreshQuota,
    required this.onEditLabel,
    required this.onDelete,
  });

  final AccountProfile profile;
  final bool busy;
  final VoidCallback onSwitch;
  final VoidCallback onRefreshQuota;
  final VoidCallback onEditLabel;
  final VoidCallback onDelete;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final initial = profile.displayName.isNotEmpty
        ? profile.displayName.substring(0, 1).toUpperCase()
        : 'G';

    return Card(
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(16),
        side: BorderSide(
          color: profile.isActive
              ? AppColors.coralRed
              : theme.dividerColor.withValues(alpha: 0.25),
          width: profile.isActive ? 1.6 : 1,
        ),
      ),
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                CircleAvatar(
                  radius: 20,
                  backgroundColor: profile.isActive
                      ? AppColors.coralRed
                      : theme.colorScheme.surfaceContainerHighest,
                  child: Text(
                    initial,
                    style: TextStyle(
                      fontWeight: FontWeight.bold,
                      color: profile.isActive
                          ? AppColors.pureWhite
                          : theme.colorScheme.onSurface,
                    ),
                  ),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        children: [
                          Flexible(
                            child: Text(
                              profile.displayName,
                              style: theme.textTheme.titleMedium?.copyWith(
                                fontWeight: FontWeight.w700,
                              ),
                              overflow: TextOverflow.ellipsis,
                            ),
                          ),
                          const SizedBox(width: 8),
                          Container(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 8,
                              vertical: 2,
                            ),
                            decoration: BoxDecoration(
                              color: AppColors.orbitalGold.withValues(alpha: 0.16),
                              borderRadius: BorderRadius.circular(6),
                            ),
                            child: Text(
                              profile.tier,
                              style: const TextStyle(
                                fontSize: 11,
                                fontWeight: FontWeight.w600,
                                color: AppColors.orbitalGold,
                              ),
                            ),
                          ),
                          if (profile.isActive) ...[
                            const SizedBox(width: 6),
                            Container(
                              padding: const EdgeInsets.symmetric(
                                horizontal: 8,
                                vertical: 2,
                              ),
                              decoration: BoxDecoration(
                                color: AppColors.mintTeal.withValues(alpha: 0.16),
                                borderRadius: BorderRadius.circular(6),
                              ),
                              child: const Text(
                                '使用中',
                                style: TextStyle(
                                  fontSize: 11,
                                  fontWeight: FontWeight.w600,
                                  color: AppColors.mintTeal,
                                ),
                              ),
                            ),
                          ],
                        ],
                      ),
                      const SizedBox(height: 2),
                      Text(
                        profile.email,
                        style: theme.textTheme.bodySmall?.copyWith(
                          color: theme.colorScheme.onSurfaceVariant,
                        ),
                        overflow: TextOverflow.ellipsis,
                      ),
                    ],
                  ),
                ),
                PopupMenuButton<String>(
                  enabled: !busy,
                  onSelected: (value) {
                    if (value == 'edit') onEditLabel();
                    if (value == 'delete') onDelete();
                  },
                  itemBuilder: (ctx) => const [
                    PopupMenuItem(value: 'edit', child: Text('修改备注 / 等级')),
                    PopupMenuItem(value: 'delete', child: Text('从账号池移除')),
                  ],
                ),
              ],
            ),
            const SizedBox(height: 14),
            QuotaProgressBar(
              title: '5 小时动态额度',
              bucket: profile.quota?.fiveHourBucket,
            ),
            const SizedBox(height: 10),
            QuotaProgressBar(
              title: '本周总配额',
              bucket: profile.quota?.weeklyBucket,
            ),
            if (profile.lastError != null && profile.lastError!.isNotEmpty) ...[
              const SizedBox(height: 10),
              Text(
                profile.lastError!,
                maxLines: 2,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(
                  fontSize: 12,
                  color: theme.colorScheme.error,
                ),
              ),
            ],
            const SizedBox(height: 14),
            Row(
              children: [
                Expanded(
                  child: OutlinedButton.icon(
                    onPressed: busy ? null : onRefreshQuota,
                    icon: const Icon(Icons.refresh_rounded, size: 17),
                    label: const Text('刷新额度'),
                  ),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: FilledButton.icon(
                    onPressed: (busy || profile.isActive) ? null : onSwitch,
                    icon: Icon(
                      profile.isActive
                          ? Icons.check_circle_rounded
                          : Icons.swap_horiz_rounded,
                      size: 17,
                    ),
                    label: Text(profile.isActive ? '当前活跃' : '切换至此号'),
                  ),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}
