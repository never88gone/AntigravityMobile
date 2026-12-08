import 'package:flutter/material.dart';

import '../../state/app_controller.dart';

/// 设置子页面：应用版本、包名及宿主机 CLI 环境概览信息。
class SettingsAboutScreen extends StatelessWidget {
  const SettingsAboutScreen({
    super.key,
    required this.controller,
    required this.appVersion,
    required this.packageName,
  });

  final AppController controller;
  final String appVersion;
  final String packageName;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);

    return Scaffold(
      appBar: AppBar(title: const Text('关于糖葫芦重力')),
      body: ListenableBuilder(
        listenable: controller,
        builder: (context, _) {
          final status = controller.hostStatus;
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
                          ClipRRect(
                            borderRadius: BorderRadius.circular(14),
                            child: Image.asset(
                              'assets/branding/app_icon_1024.png',
                              width: 56,
                              height: 56,
                            ),
                          ),
                          const SizedBox(width: 14),
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(
                                  '糖葫芦重力 (THL Antigravity)',
                                  style: theme.textTheme.titleMedium
                                      ?.copyWith(fontWeight: FontWeight.bold),
                                ),
                                const SizedBox(height: 2),
                                Text(
                                  '版本 $appVersion',
                                  style: theme.textTheme.bodySmall?.copyWith(
                                    color: theme.colorScheme.onSurfaceVariant,
                                  ),
                                ),
                                Text(
                                  packageName,
                                  style: const TextStyle(
                                    fontFamily: 'monospace',
                                    fontSize: 11.5,
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ],
                      ),
                      const Divider(height: 24),
                      Text(
                        '宿主机连接模式：${controller.isUsingRemoteHost ? "远程桥接控制" : (controller.isDesktopHostSupported ? "桌面本地 CLI + 远程桥接代理" : "移动端远程控制")}',
                        style: theme.textTheme.bodySmall,
                      ),
                      if (status != null) ...[
                        const SizedBox(height: 8),
                        Text(
                          'CLI 状态：${status.cliInstalled ? "已安装 (${status.cliVersion})" : "未检测到"}',
                          style: theme.textTheme.bodySmall,
                        ),
                        if (status.cliPath.isNotEmpty) ...[
                          const SizedBox(height: 4),
                          SelectableText(
                            'CLI 路径：${status.cliPath}',
                            style: const TextStyle(
                              fontFamily: 'monospace',
                              fontSize: 11.5,
                            ),
                          ),
                        ],
                      ],
                    ],
                  ),
                ),
              ),
            ],
          );
        },
      ),
    );
  }
}
