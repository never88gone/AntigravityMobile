import 'package:flutter/material.dart';

import '../state/app_controller.dart';
import '../theme/app_colors.dart';

class CliSettingsCard extends StatelessWidget {
  const CliSettingsCard({
    super.key,
    required this.controller,
  });

  final AppController controller;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final settings = controller.cliSettings;
    final hasClient = controller.client != null;

    return Card(
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                const Icon(Icons.tune_rounded, color: AppColors.orbitalGold),
                const SizedBox(width: 8),
                Text(
                  'Antigravity CLI 全局策略 (settings.json)',
                  style: theme.textTheme.titleMedium
                      ?.copyWith(fontWeight: FontWeight.bold),
                ),
              ],
            ),
            const SizedBox(height: 12),
            DropdownButtonFormField<String>(
              initialValue: const [
                'request-review',
                'proceed-in-sandbox',
                'always-proceed',
                'strict',
              ].contains(settings.toolPermission)
                  ? settings.toolPermission
                  : 'request-review',
              decoration: const InputDecoration(labelText: '工具执行权限策略'),
              items: const [
                DropdownMenuItem(
                    value: 'request-review',
                    child: Text('request-review（敏感工具请求确认）')),
                DropdownMenuItem(
                    value: 'proceed-in-sandbox',
                    child: Text('proceed-in-sandbox（沙盒内自动执行）')),
                DropdownMenuItem(
                    value: 'always-proceed',
                    child: Text('always-proceed（自动放行工具调用）')),
                DropdownMenuItem(
                    value: 'strict', child: Text('strict（每次工具均确认）')),
              ],
              onChanged: hasClient
                  ? (val) {
                      if (val != null) {
                        controller.updateCliSettings(
                          settings.copyWith(toolPermission: val),
                        );
                      }
                    }
                  : null,
            ),
            const SizedBox(height: 12),
            SwitchListTile(
              contentPadding: EdgeInsets.zero,
              title: const Text('开启 OS 终端沙盒 (enableTerminalSandbox)'),
              subtitle: const Text('限制 Agent 启动的本地命令权限边界'),
              value: settings.enableTerminalSandbox,
              onChanged: hasClient
                  ? (val) => controller.updateCliSettings(
                        settings.copyWith(enableTerminalSandbox: val),
                      )
                  : null,
            ),
            SwitchListTile(
              contentPadding: EdgeInsets.zero,
              title: const Text('允许访问工作区外文件 (allowNonWorkspaceAccess)'),
              value: settings.allowNonWorkspaceAccess,
              onChanged: hasClient
                  ? (val) => controller.updateCliSettings(
                        settings.copyWith(allowNonWorkspaceAccess: val),
                      )
                  : null,
            ),
            SwitchListTile(
              contentPadding: EdgeInsets.zero,
              title: const Text('配额用尽时自动使用 AI Credits (useG1Credits)'),
              value: settings.useG1Credits,
              onChanged: hasClient
                  ? (val) => controller.updateCliSettings(
                        settings.copyWith(useG1Credits: val),
                      )
                  : null,
            ),
          ],
        ),
      ),
    );
  }
}
