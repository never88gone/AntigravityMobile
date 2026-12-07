import 'package:flutter/material.dart';

import '../models/account_profile.dart';
import '../state/app_controller.dart';
import '../theme/app_colors.dart';
import '../widgets/account_card.dart';

class AccountsScreen extends StatelessWidget {
  const AccountsScreen({super.key, required this.controller});

  final AppController controller;

  Future<void> _showEditLabelDialog(
    BuildContext context,
    AccountProfile profile,
  ) async {
    final labelCtrl = TextEditingController(text: profile.label);
    final tierCtrl = TextEditingController(text: profile.tier);
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('修改账号备注'),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            TextField(
              controller: labelCtrl,
              decoration: const InputDecoration(labelText: '备注昵称（如 Pro 主力号）'),
            ),
            const SizedBox(height: 12),
            TextField(
              controller: tierCtrl,
              decoration: const InputDecoration(labelText: '会员等级（如 Gemini Pro）'),
            ),
          ],
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: const Text('取消'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(ctx, true),
            child: const Text('保存'),
          ),
        ],
      ),
    );
    if (confirmed == true) {
      await controller.updateAccountLabel(
        profile.id,
        labelCtrl.text.trim(),
        tier: tierCtrl.text.trim(),
      );
    }
  }

  Future<void> _showAddLoginDialog(BuildContext context) async {
    final labelCtrl = TextEditingController();
    final tierCtrl = TextEditingController(text: 'Gemini Pro');
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('新增 Gemini Pro 会员账号'),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const Text(
              '确认后将在桌面宿主机打开浏览器执行 Google OAuth 登录，完成后自动安全保存至账号池并保留原账号快照。',
              style: TextStyle(fontSize: 13),
            ),
            const SizedBox(height: 14),
            TextField(
              controller: labelCtrl,
              decoration: const InputDecoration(
                labelText: '账号备注（可选，如 会员号2）',
              ),
            ),
            const SizedBox(height: 10),
            TextField(
              controller: tierCtrl,
              decoration: const InputDecoration(
                labelText: '会员类型',
              ),
            ),
          ],
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: const Text('取消'),
          ),
          FilledButton.icon(
            onPressed: () => Navigator.pop(ctx, true),
            icon: const Icon(Icons.login_rounded, size: 17),
            label: const Text('开始浏览器登录'),
          ),
        ],
      ),
    );
    if (confirmed == true) {
      await controller.loginNewAccount(
        label: labelCtrl.text.trim(),
        tier: tierCtrl.text.trim(),
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return ListenableBuilder(
      listenable: controller,
      builder: (context, _) {
        final accounts = controller.accounts;
        final active = controller.activeAccount;

        return RefreshIndicator(
          onRefresh: controller.refreshAccounts,
          child: ListView(
            padding: const EdgeInsets.all(16),
            children: [
              Card(
                child: Padding(
                  padding: const EdgeInsets.all(16),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        children: [
                          Container(
                            padding: const EdgeInsets.all(10),
                            decoration: BoxDecoration(
                              color: AppColors.coralRed.withValues(alpha: 0.16),
                              borderRadius: BorderRadius.circular(12),
                            ),
                            child: const Icon(
                              Icons.groups_rounded,
                              color: AppColors.coralRed,
                            ),
                          ),
                          const SizedBox(width: 12),
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(
                                  'Gemini Pro 多会员切换池',
                                  style: theme.textTheme.titleMedium?.copyWith(
                                    fontWeight: FontWeight.bold,
                                  ),
                                ),
                                Text(
                                  '已纳管 ${accounts.length} 个账号 · 当前使用：${active?.displayName ?? "未检测到"}',
                                  style: theme.textTheme.bodySmall?.copyWith(
                                    color: theme.colorScheme.onSurfaceVariant,
                                  ),
                                ),
                              ],
                            ),
                          ),
                          if (controller.accountBusy)
                            const SizedBox(
                              width: 20,
                              height: 20,
                              child: CircularProgressIndicator(strokeWidth: 2),
                            ),
                        ],
                      ),
                      const SizedBox(height: 14),
                      Wrap(
                        spacing: 8,
                        runSpacing: 8,
                        children: [
                          FilledButton.icon(
                            onPressed: controller.client == null ||
                                    controller.accountBusy
                                ? null
                                : () => _showAddLoginDialog(context),
                            icon: const Icon(Icons.person_add_alt_1_rounded,
                                size: 17),
                            label: const Text('新增会员登录'),
                          ),
                          OutlinedButton.icon(
                            onPressed: controller.client == null ||
                                    controller.accountBusy
                                ? null
                                : () => controller.saveCurrentAccount(),
                            icon: const Icon(Icons.save_alt_rounded, size: 17),
                            label: const Text('纳管本机当前账号'),
                          ),
                          OutlinedButton.icon(
                            onPressed: controller.client == null ||
                                    controller.accountBusy ||
                                    accounts.isEmpty
                                ? null
                                : controller.refreshAllQuotas,
                            icon: const Icon(Icons.sync_rounded, size: 17),
                            label: const Text('批量刷新额度'),
                          ),
                          FilledButton.tonalIcon(
                            onPressed: controller.client == null ||
                                    controller.accountBusy ||
                                    accounts.length < 2
                                ? null
                                : controller.switchToBestAccount,
                            icon: const Icon(Icons.auto_awesome_rounded,
                                size: 17),
                            label: const Text('切至最高余量号'),
                          ),
                        ],
                      ),
                    ],
                  ),
                ),
              ),
              const SizedBox(height: 12),
              if (accounts.isEmpty)
                Card(
                  child: Padding(
                    padding: const EdgeInsets.all(28),
                    child: Column(
                      children: [
                        Icon(
                          Icons.account_balance_wallet_outlined,
                          size: 44,
                          color: theme.colorScheme.onSurfaceVariant,
                        ),
                        const SizedBox(height: 12),
                        Text(
                          '尚未纳管多账号',
                          style: theme.textTheme.titleMedium,
                        ),
                        const SizedBox(height: 6),
                        Text(
                          '点击「纳管本机当前账号」保存当前系统钥匙串账号，或点击「新增会员登录」逐个接入您的多个 Gemini Pro 会员。',
                          textAlign: TextAlign.center,
                          style: theme.textTheme.bodySmall?.copyWith(
                            color: theme.colorScheme.onSurfaceVariant,
                          ),
                        ),
                      ],
                    ),
                  ),
                )
              else
                ...accounts.map(
                  (profile) => Padding(
                    padding: const EdgeInsets.only(bottom: 10),
                    child: AccountCard(
                      profile: profile,
                      busy: controller.accountBusy,
                      onSwitch: () => controller.switchAccount(profile.id),
                      onRefreshQuota: () =>
                          controller.refreshAccountQuota(profile.id),
                      onEditLabel: () =>
                          _showEditLabelDialog(context, profile),
                      onDelete: () => controller.deleteAccount(profile.id),
                    ),
                  ),
                ),
            ],
          ),
        );
      },
    );
  }
}
