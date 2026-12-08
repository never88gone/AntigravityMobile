import 'package:flutter/material.dart';
import 'package:qr_flutter/qr_flutter.dart';

import '../services/host_bridge_server.dart';
import '../theme/app_colors.dart';

/// 桌面工作台顶部弹出的手机扫码配对二维码对话框。
class PairingQrDialog extends StatelessWidget {
  const PairingQrDialog({
    super.key,
    required this.server,
    required this.onJumpToHosts,
  });

  final HostBridgeServer server;
  final VoidCallback onJumpToHosts;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final addr =
        server.lanAddresses.isNotEmpty ? server.lanAddresses.first : '127.0.0.1';
    final pairingUri = server.primaryPairingUri;

    return AlertDialog(
      title: const Text('手机端扫码连接本机'),
      content: SizedBox(
        width: 300,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            if (pairingUri != null)
              Container(
                padding: const EdgeInsets.all(12),
                decoration: BoxDecoration(
                  color: AppColors.pureWhite,
                  borderRadius: BorderRadius.circular(12),
                ),
                child: QrImageView(
                  data: pairingUri,
                  size: 180,
                  backgroundColor: AppColors.pureWhite,
                ),
              )
            else
              const Padding(
                padding: EdgeInsets.symmetric(vertical: 20),
                child: Icon(Icons.qr_code_2_rounded, size: 72),
              ),
            const SizedBox(height: 12),
            Text(
              '服务地址: $addr:${server.port}',
              style: const TextStyle(fontFamily: 'monospace', fontSize: 12),
            ),
            const SizedBox(height: 4),
            Text(
              server.isRunning
                  ? '手机端打开「糖葫芦重力 -> 主机 -> 扫码配对」即可遥控本机 Antigravity'
                  : '代理服务当前已暂停，请先开启后再扫码',
              textAlign: TextAlign.center,
              style: theme.textTheme.bodySmall?.copyWith(
                color: theme.colorScheme.onSurfaceVariant,
              ),
            ),
          ],
        ),
      ),
      actions: [
        TextButton(
          onPressed: () {
            Navigator.pop(context);
            onJumpToHosts();
          },
          child: const Text('前往主机设置'),
        ),
        FilledButton(
          onPressed: () => Navigator.pop(context),
          child: const Text('完成'),
        ),
      ],
    );
  }
}
