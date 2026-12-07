import 'package:flutter/material.dart';
import 'package:package_info_plus/package_info_plus.dart';

import '../state/app_controller.dart';
import '../theme/app_colors.dart';
import '../widgets/cli_settings_card.dart';
import '../widgets/contact_links_card.dart';

/// 独立设置页面：主题切换、CLI 运行偏好、本机路径定制、官方联系方式与应用信息。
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

  Future<void> _showCustomCliPathDialog() async {
    final pathCtrl =
        TextEditingController(text: widget.controller.hostStatus?.cliPath ?? '');
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('设置 Antigravity CLI 路径'),
        content: TextField(
          controller: pathCtrl,
          decoration: const InputDecoration(
            labelText: 'agy 可执行文件绝对路径',
            hintText: '/Users/xxx/.local/bin/agy',
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: const Text('取消'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(ctx, true),
            child: const Text('保存并刷新'),
          ),
        ],
      ),
    );
    if (ok == true) {
      await widget.controller.localEngine?.setCustomCliPath(pathCtrl.text);
      await widget.controller.refreshAll();
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final ctrl = widget.controller;

    return ListenableBuilder(
      listenable: ctrl,
      builder: (context, _) {
        final status = ctrl.hostStatus;

        return ListView(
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
                        const Icon(
                          Icons.palette_outlined,
                          color: AppColors.coralRed,
                        ),
                        const SizedBox(width: 8),
                        Text(
                          '外观与主题',
                          style: theme.textTheme.titleMedium
                              ?.copyWith(fontWeight: FontWeight.bold),
                        ),
                      ],
                    ),
                    const SizedBox(height: 12),
                    SegmentedButton<ThemeMode>(
                      segments: const [
                        ButtonSegment(
                          value: ThemeMode.dark,
                          icon: Icon(Icons.dark_mode_outlined, size: 16),
                          label: Text('深空暗色'),
                        ),
                        ButtonSegment(
                          value: ThemeMode.light,
                          icon: Icon(Icons.light_mode_outlined, size: 16),
                          label: Text('极简浅色'),
                        ),
                        ButtonSegment(
                          value: ThemeMode.system,
                          icon: Icon(Icons.brightness_auto_outlined, size: 16),
                          label: Text('跟随系统'),
                        ),
                      ],
                      selected: {ctrl.themeMode},
                      onSelectionChanged: (s) => ctrl.setThemeMode(s.first),
                    ),
                  ],
                ),
              ),
            ),
            const SizedBox(height: 12),
            CliSettingsCard(controller: ctrl),
            const SizedBox(height: 12),
            const ContactLinksCard(),
            const SizedBox(height: 12),
            Card(
              child: Padding(
                padding: const EdgeInsets.all(16),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        ClipRRect(
                          borderRadius: BorderRadius.circular(12),
                          child: Image.asset(
                            'assets/branding/app_icon_1024.png',
                            width: 48,
                            height: 48,
                          ),
                        ),
                        const SizedBox(width: 12),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                '糖葫芦重力 (THL Antigravity)',
                                style: theme.textTheme.titleMedium
                                    ?.copyWith(fontWeight: FontWeight.bold),
                              ),
                              Text(
                                '版本 $_appVersion · $_packageName',
                                style: theme.textTheme.bodySmall?.copyWith(
                                  color: theme.colorScheme.onSurfaceVariant,
                                ),
                              ),
                            ],
                          ),
                        ),
                      ],
                    ),
                    if (status != null) ...[
                      const SizedBox(height: 12),
                      Text(
                        'CLI 状态：${status.cliInstalled ? "已安装 (${status.cliVersion})" : "未检测到"}',
                        style: theme.textTheme.bodySmall,
                      ),
                      if (status.cliPath.isNotEmpty)
                        Text(
                          '路径：${status.cliPath}',
                          style: const TextStyle(
                            fontFamily: 'monospace',
                            fontSize: 11.5,
                          ),
                        ),
                    ],
                    if (ctrl.isDesktopHostSupported && !ctrl.isUsingRemoteHost) ...[
                      const SizedBox(height: 10),
                      OutlinedButton.icon(
                        onPressed: _showCustomCliPathDialog,
                        icon: const Icon(Icons.terminal_rounded, size: 17),
                        label: const Text('自定义 agy 可执行路径'),
                      ),
                    ],
                  ],
                ),
              ),
            ),
          ],
        );
      },
    );
  }
}
