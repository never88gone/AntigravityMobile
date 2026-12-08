import 'package:flutter/material.dart';
import 'package:package_info_plus/package_info_plus.dart';

import '../state/app_controller.dart';
import '../theme/app_colors.dart';
import 'settings/settings_about_screen.dart';
import 'settings/settings_appearance_screen.dart';
import 'settings/settings_cli_path_screen.dart';
import 'settings/settings_cli_policy_screen.dart';
import 'settings/settings_contact_screen.dart';

/// 设置一级页面：保持清爽简洁的分组导航入口，各项详细设置分别进入独立子页面。
class SettingsScreen extends StatefulWidget {
  const SettingsScreen({
    super.key,
    required this.controller,
  });

  final AppController controller;

  @override
  State<SettingsScreen> createState() => _SettingsScreenState();
}

class _SettingsScreenState extends State<SettingsScreen> {
  String _appVersion = '1.0.0';
  String _packageName = 'com.never88gone.antigravitymobile';

  @override
  void initState() {
    super.initState();
    _loadPackageInfo();
  }

  Future<void> _loadPackageInfo() async {
    try {
      final info = await PackageInfo.fromPlatform();
      if (!mounted) return;
      setState(() {
        _appVersion = '${info.version}+${info.buildNumber}';
        if (info.packageName.isNotEmpty) _packageName = info.packageName;
      });
    } catch (_) {}
  }

  String _themeModeLabel(ThemeMode mode) {
    switch (mode) {
      case ThemeMode.dark:
        return '深空暗色';
      case ThemeMode.light:
        return '极简浅色';
      case ThemeMode.system:
        return '跟随系统';
    }
  }

  void _pushPage(Widget page) {
    Navigator.of(context).push(MaterialPageRoute(builder: (_) => page));
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final ctrl = widget.controller;

    return ListenableBuilder(
      listenable: ctrl,
      builder: (context, _) {
        final status = ctrl.hostStatus;
        final showLocalCliPicker =
            ctrl.isDesktopHostSupported && !ctrl.isUsingRemoteHost;
        final cliSummary = status == null
            ? '等待状态检测'
            : (status.cliInstalled
                ? '已就绪 · ${status.cliVersion}'
                : '未定位到 agy，点击设置目录');

        return ListView(
          padding: const EdgeInsets.all(16),
          children: [
            Card(
              child: ListTile(
                contentPadding:
                    const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
                leading: ClipRRect(
                  borderRadius: BorderRadius.circular(12),
                  child: Image.asset(
                    'assets/branding/app_icon_1024.png',
                    width: 46,
                    height: 46,
                  ),
                ),
                title: Text(
                  '糖葫芦重力',
                  style: theme.textTheme.titleMedium
                      ?.copyWith(fontWeight: FontWeight.bold),
                ),
                subtitle: Text('版本 $_appVersion · Antigravity 控制台'),
              ),
            ),
            const SizedBox(height: 12),
            Card(
              child: Column(
                children: [
                  _buildEntryTile(
                    icon: Icons.palette_outlined,
                    iconColor: AppColors.coralRed,
                    title: '外观与主题',
                    subtitle: _themeModeLabel(ctrl.themeMode),
                    onTap: () => _pushPage(
                      SettingsAppearanceScreen(controller: ctrl),
                    ),
                  ),
                  if (showLocalCliPicker) ...[
                    const Divider(height: 1, indent: 56),
                    _buildEntryTile(
                      icon: Icons.terminal_rounded,
                      iconColor: status?.cliInstalled == true
                          ? AppColors.mintTeal
                          : AppColors.warningOrange,
                      title: '本地 Antigravity CLI 目录',
                      subtitle: cliSummary,
                      onTap: () => _pushPage(
                        SettingsCliPathScreen(controller: ctrl),
                      ),
                    ),
                  ],
                  const Divider(height: 1, indent: 56),
                  _buildEntryTile(
                    icon: Icons.tune_rounded,
                    iconColor: AppColors.orbitalGold,
                    title: 'CLI 运行策略',
                    subtitle: ctrl.cliSettings.toolPermission,
                    onTap: () => _pushPage(
                      SettingsCliPolicyScreen(controller: ctrl),
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 12),
            Card(
              child: Column(
                children: [
                  _buildEntryTile(
                    icon: Icons.support_agent_rounded,
                    iconColor: AppColors.mintTeal,
                    title: '联系方式',
                    subtitle: '官网 · 邮箱 · Telegram 频道',
                    onTap: () => _pushPage(const SettingsContactScreen()),
                  ),
                  const Divider(height: 1, indent: 56),
                  _buildEntryTile(
                    icon: Icons.info_outline_rounded,
                    iconColor: AppColors.coralGlow,
                    title: '关于糖葫芦重力',
                    subtitle: '版本 $_appVersion',
                    onTap: () => _pushPage(
                      SettingsAboutScreen(
                        controller: ctrl,
                        appVersion: _appVersion,
                        packageName: _packageName,
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ],
        );
      },
    );
  }

  Widget _buildEntryTile({
    required IconData icon,
    required Color iconColor,
    required String title,
    required String subtitle,
    required VoidCallback onTap,
  }) {
    return ListTile(
      leading: CircleAvatar(
        radius: 18,
        backgroundColor: iconColor.withValues(alpha: 0.14),
        child: Icon(icon, size: 19, color: iconColor),
      ),
      title: Text(title, style: const TextStyle(fontWeight: FontWeight.w600)),
      subtitle: Text(subtitle),
      trailing: const Icon(Icons.chevron_right_rounded),
      onTap: onTap,
    );
  }
}
