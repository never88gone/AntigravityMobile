import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:qr_flutter/qr_flutter.dart';

import '../state/app_controller.dart';
import '../theme/app_colors.dart';

class HostBridgeCard extends StatelessWidget {
  const HostBridgeCard({
    super.key,
    required this.controller,
  });

  final AppController controller;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final bridge = controller.bridgeServer;
    if (!controller.isDesktopHostSupported || bridge == null) {
      return const SizedBox.shrink();
    }

    final pairingUri = bridge.primaryPairingUri;

    return Card(
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                const Icon(Icons.cast_connected_rounded,
                    color: AppColors.coralRed),
                const SizedBox(width: 8),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        '桌面端远程桥接服务 (Host Bridge)',
                        style: theme.textTheme.titleMedium
                            ?.copyWith(fontWeight: FontWeight.bold),
                      ),
                      Text(
                        bridge.isRunning
                            ? '运行中 · 端口 ${bridge.port} · 支持手机扫码或局域网自动发现'
                            : '已停止',
                        style: theme.textTheme.bodySmall?.copyWith(
                          color: bridge.isRunning
                              ? AppColors.mintTeal
                              : theme.colorScheme.onSurfaceVariant,
                        ),
                      ),
                    ],
                  ),
                ),
                Switch(
                  value: bridge.isRunning,
                  onChanged: controller.toggleBridgeServer,
                ),
              ],
            ),
            if (bridge.isRunning) ...[
              const SizedBox(height: 14),
              Wrap(
                spacing: 20,
                runSpacing: 16,
                crossAxisAlignment: WrapCrossAlignment.center,
                children: [
                  if (pairingUri != null)
                    Container(
                      padding: const EdgeInsets.all(10),
                      decoration: BoxDecoration(
                        color: AppColors.pureWhite,
                        borderRadius: BorderRadius.circular(14),
                      ),
                      child: QrImageView(
                        data: pairingUri,
                        version: QrVersions.auto,
                        size: 148,
                        backgroundColor: AppColors.pureWhite,
                      ),
                    ),
                  ConstrainedBox(
                    constraints: const BoxConstraints(maxWidth: 420),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          '手机端打开「糖葫芦重力」扫码即可立即操控本机：',
                          style: theme.textTheme.bodySmall?.copyWith(
                            color: theme.colorScheme.onSurfaceVariant,
                          ),
                        ),
                        const SizedBox(height: 8),
                        SelectableText(
                          '局域网地址: ${bridge.lanAddresses.map((ip) => '$ip:${bridge.port}').join('  |  ')}',
                          style: const TextStyle(
                            fontFamily: 'monospace',
                            fontSize: 12,
                          ),
                        ),
                        const SizedBox(height: 6),
                        SelectableText(
                          '配对令牌: ${bridge.token}',
                          style: const TextStyle(
                            fontFamily: 'monospace',
                            fontSize: 12,
                          ),
                        ),
                        const SizedBox(height: 6),
                        Text(
                          controller.hostStatus?.cliInstalled == true
                              ? '本地代理 CLI 已就绪 (${controller.hostStatus!.cliVersion}) · 可直接供手机端远程调度'
                              : '提示：尚未定位到本机 agy，请点击下方按钮选择安装目录后即可代理执行',
                          style: theme.textTheme.bodySmall?.copyWith(
                            color: controller.hostStatus?.cliInstalled == true
                                ? AppColors.mintTeal
                                : AppColors.warningOrange,
                          ),
                        ),
                        const SizedBox(height: 10),
                        Wrap(
                          spacing: 8,
                          runSpacing: 8,
                          children: [
                            OutlinedButton.icon(
                              onPressed: controller.pickCliDirectory,
                              icon: const Icon(Icons.folder_open_rounded,
                                  size: 16),
                              label: const Text('选择 agy 目录'),
                            ),
                            if (pairingUri != null)
                              OutlinedButton.icon(
                                onPressed: () {
                                  Clipboard.setData(
                                      ClipboardData(text: pairingUri));
                                  ScaffoldMessenger.of(context).showSnackBar(
                                    const SnackBar(
                                        content: Text('已复制配对连接码')),
                                  );
                                },
                                icon: const Icon(Icons.copy_rounded, size: 16),
                                label: const Text('复制配对链接'),
                              ),
                            OutlinedButton.icon(
                              onPressed: controller.rotateBridgeToken,
                              icon: const Icon(Icons.key_rounded, size: 16),
                              label: const Text('重置令牌'),
                            ),
                            if (controller.isUsingRemoteHost)
                              FilledButton.tonalIcon(
                                onPressed: controller.switchToLocalHost,
                                icon: const Icon(Icons.computer_rounded,
                                    size: 16),
                                label: const Text('切回本机直连'),
                              ),
                          ],
                        ),
                      ],
                    ),
                  ),
                ],
              ),
            ],
          ],
        ),
      ),
    );
  }
}
