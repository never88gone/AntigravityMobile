import 'package:flutter/material.dart';

import '../models/quota_bucket.dart';
import '../theme/app_colors.dart';

class QuotaProgressBar extends StatelessWidget {
  const QuotaProgressBar({
    super.key,
    required this.title,
    required this.bucket,
  });

  final String title;
  final QuotaBucket? bucket;

  Color _barColor(double fraction) {
    if (fraction >= 0.5) return AppColors.mintTeal;
    if (fraction >= 0.2) return AppColors.warningOrange;
    return AppColors.dangerRed;
  }

  String _formatReset(DateTime? dt) {
    if (dt == null) return '';
    final local = dt.toLocal();
    final diff = local.difference(DateTime.now());
    if (diff.isNegative) return '即将刷新';
    if (diff.inDays >= 1) {
      return '${diff.inDays}天${diff.inHours % 24}小时后重置';
    }
    if (diff.inHours >= 1) {
      return '${diff.inHours}小时${diff.inMinutes % 60}分后重置';
    }
    return '${diff.inMinutes}分钟后重置';
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final fraction = bucket?.remainingFraction.clamp(0.0, 1.0) ?? 0.0;
    final pct = bucket != null ? '${bucket!.remainingPercent}%' : '--';
    final resetText = _formatReset(bucket?.resetTime);
    final color = bucket == null ? theme.disabledColor : _barColor(fraction);

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          children: [
            Text(
              title,
              style: theme.textTheme.labelMedium?.copyWith(
                color: theme.colorScheme.onSurfaceVariant,
              ),
            ),
            const Spacer(),
            if (resetText.isNotEmpty) ...[
              Text(
                resetText,
                style: theme.textTheme.labelSmall?.copyWith(
                  color: theme.colorScheme.onSurfaceVariant,
                ),
              ),
              const SizedBox(width: 8),
            ],
            Text(
              pct,
              style: theme.textTheme.labelMedium?.copyWith(
                fontWeight: FontWeight.bold,
                color: color,
              ),
            ),
          ],
        ),
        const SizedBox(height: 5),
        ClipRRect(
          borderRadius: BorderRadius.circular(6),
          child: LinearProgressIndicator(
            value: bucket == null ? 0.0 : fraction,
            minHeight: 7,
            backgroundColor: theme.colorScheme.surfaceContainerHighest,
            valueColor: AlwaysStoppedAnimation<Color>(color),
          ),
        ),
      ],
    );
  }
}
