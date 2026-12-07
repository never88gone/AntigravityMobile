import 'package:flutter/material.dart';

import '../state/app_controller.dart';
import '../theme/app_colors.dart';

class AccountQuickSwitcherSheet extends StatelessWidget {
  const AccountQuickSwitcherSheet({
    super.key,
    required this.controller,
  });

  final AppController controller;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return SafeArea(
      child: Padding(
        padding: const EdgeInsets.fromLTRB(16, 12, 16, 20),
        child: ListenableBuilder(
          listenable: controller,
          builder: (context, _) {
            final accounts = controller.accounts;
            return Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Row(
                  children: [
                    const Icon(Icons.switch_account_rounded,
                        color: AppColors.coralRed),
                    const SizedBox(width: 8),
                    Text(
                      '快速切换 Gemini Pro 会员',
                      style: theme.textTheme.titleMedium
                          ?.copyWith(fontWeight: FontWeight.bold),
                    ),
                    const Spacer(),
                    TextButton.icon(
                      onPressed: controller.accountBusy
                          ? null
                          : () => controller.switchToBestAccount(),
                      icon: const Icon(Icons.auto_awesome_rounded, size: 16),
                      label: const Text('优选额度'),
                    ),
                  ],
                ),
                const SizedBox(height: 8),
                if (accounts.isEmpty)
                  Padding(
                    padding: const EdgeInsets.symmetric(vertical: 24),
                    child: Text(
                      '账号池暂无已保存账号，请前往「会员池」页添加或纳管当前账号。',
                      textAlign: TextAlign.center,
                      style: theme.textTheme.bodyMedium?.copyWith(
                        color: theme.colorScheme.onSurfaceVariant,
                      ),
                    ),
                  )
                else
                  ConstrainedBox(
                    constraints: const BoxConstraints(maxHeight: 360),
                    child: ListView.separated(
                      shrinkWrap: true,
                      itemCount: accounts.length,
                      separatorBuilder: (_, _) => const SizedBox(height: 8),
                      itemBuilder: (context, index) {
                        final item = accounts[index];
                        final h5 = item.quota?.fiveHourBucket?.remainingPercent;
                        final wk = item.quota?.weeklyBucket?.remainingPercent;
                        return ListTile(
                          shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(12),
                            side: BorderSide(
                              color: item.isActive
                                  ? AppColors.coralRed
                                  : theme.dividerColor.withValues(alpha: 0.25),
                            ),
                          ),
                          leading: CircleAvatar(
                            backgroundColor: item.isActive
                                ? AppColors.coralRed
                                : theme.colorScheme.surfaceContainerHighest,
                            child: Text(
                              item.displayName.substring(0, 1).toUpperCase(),
                              style: TextStyle(
                                color: item.isActive
                                    ? AppColors.pureWhite
                                    : theme.colorScheme.onSurface,
                              ),
                            ),
                          ),
                          title: Text(item.displayName),
                          subtitle: Text(
                            h5 != null
                                ? '${item.email} · 5h:$h5% / 周:${wk ?? "--"}%'
                                : item.email,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                          ),
                          trailing: item.isActive
                              ? const Icon(Icons.check_circle_rounded,
                                  color: AppColors.mintTeal)
                              : const Icon(Icons.chevron_right_rounded),
                          onTap: controller.accountBusy || item.isActive
                              ? null
                              : () async {
                                  Navigator.of(context).pop();
                                  await controller.switchAccount(item.id);
                                },
                        );
                      },
                    ),
                  ),
              ],
            );
          },
        ),
      ),
    );
  }
}
