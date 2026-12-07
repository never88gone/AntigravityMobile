import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';

import '../models/remote_host_config.dart';
import '../state/app_controller.dart';
import '../theme/app_colors.dart';
import '../widgets/host_bridge_card.dart';
import 'qr_scanner_screen.dart';

/// 主机管理页面：桌面端桥接服务二维码、多模局域网自动发现（mDNS / UDP 广播 / 子网扫描）与远程主机连接管理。
class SettingsHostsScreen extends StatefulWidget {
  const SettingsHostsScreen({
    super.key,
    required this.controller,
  });

  final AppController controller;

  @override
  State<SettingsHostsScreen> createState() => _SettingsHostsScreenState();
}

class _SettingsHostsScreenState extends State<SettingsHostsScreen> {
  bool get _canUseCameraScanner =>
      !kIsWeb && (Platform.isAndroid || Platform.isIOS);

  Future<void> _scanQrAndConnect() async {
    final config = await Navigator.of(context).push<RemoteHostConfig>(
      MaterialPageRoute(builder: (_) => const QrScannerScreen()),
    );
    if (config != null && mounted) {
      await widget.controller.connectToRemoteHost(config);
    }
  }

  Future<void> _showConnectDialog({RemoteHostConfig? preset}) async {
    final pairCtrl = TextEditingController();
    final nameCtrl = TextEditingController(text: preset?.name ?? '');
    final hostCtrl = TextEditingController(text: preset?.host ?? '');
    final portCtrl =
        TextEditingController(text: (preset?.port ?? 18920).toString());
    final tokenCtrl = TextEditingController(text: preset?.token ?? '');
    var useTls = preset?.useTls ?? false;

    final confirmed = await showDialog<RemoteHostConfig>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setDialogState) => AlertDialog(
          title: const Text('连接桌面宿主机'),
          content: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                TextField(
                  controller: pairCtrl,
                  decoration: const InputDecoration(
                    labelText: '快速粘贴配对链接 (thlagy://pair?...)',
                    hintText: '粘贴后自动识别主机与令牌',
                  ),
                  onChanged: (val) {
                    final parsed = RemoteHostConfig.tryParsePairingUri(val);
                    if (parsed != null) {
                      setDialogState(() {
                        nameCtrl.text = parsed.name;
                        hostCtrl.text = parsed.host;
                        portCtrl.text = parsed.port.toString();
                        tokenCtrl.text = parsed.token;
                        useTls = parsed.useTls;
                      });
                    }
                  },
                ),
                const SizedBox(height: 12),
                TextField(
                  controller: nameCtrl,
                  decoration: const InputDecoration(labelText: '主机名称（可选）'),
                ),
                const SizedBox(height: 10),
                TextField(
                  controller: hostCtrl,
                  decoration: const InputDecoration(
                    labelText: 'IP 地址或域名',
                    hintText: '如 192.168.1.27',
                  ),
                ),
                const SizedBox(height: 10),
                TextField(
                  controller: portCtrl,
                  keyboardType: TextInputType.number,
                  decoration: const InputDecoration(labelText: '端口'),
                ),
                const SizedBox(height: 10),
                TextField(
                  controller: tokenCtrl,
                  decoration: const InputDecoration(labelText: '配对令牌 (Token)'),
                ),
                const SizedBox(height: 8),
                SwitchListTile(
                  contentPadding: EdgeInsets.zero,
                  title: const Text('启用 HTTPS / WSS 安全传输'),
                  value: useTls,
                  onChanged: (v) => setDialogState(() => useTls = v),
                ),
              ],
            ),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(ctx),
              child: const Text('取消'),
            ),
            FilledButton(
              onPressed: () {
                final host = hostCtrl.text.trim();
                final port = int.tryParse(portCtrl.text.trim()) ?? 18920;
                final token = tokenCtrl.text.trim();
                if (host.isEmpty || token.isEmpty) return;
                Navigator.pop(
                  ctx,
                  RemoteHostConfig(
                    id: '$host:$port',
                    name: nameCtrl.text.trim().isEmpty
                        ? host
                        : nameCtrl.text.trim(),
                    host: host,
                    port: port,
                    token: token,
                    useTls: useTls,
                  ),
                );
              },
              child: const Text('连接'),
            ),
          ],
        ),
      ),
    );
    if (confirmed != null) {
      await widget.controller.connectToRemoteHost(confirmed);
    }
  }

  String _formatHostSubtitle(RemoteHostConfig host) {
    final parts = <String>['${host.host}:${host.port}'];
    if (host.platform.isNotEmpty) parts.add(host.platform);
    if (host.discoverySource.isNotEmpty) parts.add(host.discoverySource);
    return parts.join(' · ');
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final ctrl = widget.controller;

    return ListenableBuilder(
      listenable: ctrl,
      builder: (context, _) {
        return ListView(
          padding: const EdgeInsets.all(16),
          children: [
            HostBridgeCard(controller: ctrl),
            if (ctrl.isDesktopHostSupported) const SizedBox(height: 12),
            Card(
              child: Padding(
                padding: const EdgeInsets.all(16),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        const Icon(Icons.devices_rounded,
                            color: AppColors.coralRed),
                        const SizedBox(width: 8),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                '远程桌面主机连接',
                                style: theme.textTheme.titleMedium
                                    ?.copyWith(fontWeight: FontWeight.bold),
                              ),
                              Text(
                                ctrl.isScanningLan
                                    ? '正在通过 mDNS + UDP 广播 + 子网并发探测搜索...'
                                    : '支持 mDNS / UDP 广播 / HTTP 子网三模自动发现',
                                style: theme.textTheme.bodySmall?.copyWith(
                                  color: ctrl.isScanningLan
                                      ? AppColors.orbitalGold
                                      : theme.colorScheme.onSurfaceVariant,
                                ),
                              ),
                            ],
                          ),
                        ),
                        if (ctrl.isScanningLan)
                          const Padding(
                            padding: EdgeInsets.only(right: 8),
                            child: SizedBox(
                              width: 16,
                              height: 16,
                              child: CircularProgressIndicator(strokeWidth: 2),
                            ),
                          ),
                        IconButton(
                          tooltip: '重新扫描局域网主机',
                          onPressed:
                              ctrl.isScanningLan ? null : ctrl.scanLanHosts,
                          icon: const Icon(Icons.radar_rounded),
                        ),
                      ],
                    ),
                    const SizedBox(height: 12),
                    Wrap(
                      spacing: 8,
                      runSpacing: 8,
                      children: [
                        if (_canUseCameraScanner)
                          FilledButton.icon(
                            onPressed: _scanQrAndConnect,
                            icon: const Icon(Icons.qr_code_scanner_rounded,
                                size: 17),
                            label: const Text('扫码连接电脑'),
                          ),
                        FilledButton.tonalIcon(
                          onPressed:
                              ctrl.isScanningLan ? null : ctrl.scanLanHosts,
                          icon: const Icon(Icons.wifi_find_rounded, size: 17),
                          label: Text(
                            ctrl.isScanningLan ? '正在扫描...' : '扫描局域网',
                          ),
                        ),
                        OutlinedButton.icon(
                          onPressed: () => _showConnectDialog(),
                          icon: const Icon(Icons.add_link_rounded, size: 17),
                          label: const Text('手动 / 粘贴配对链接'),
                        ),
                      ],
                    ),
                    if (ctrl.discoveredHosts.isNotEmpty) ...[
                      const SizedBox(height: 14),
                      Text('局域网发现的主机 (${ctrl.discoveredHosts.length})：',
                          style: theme.textTheme.labelMedium),
                      const SizedBox(height: 6),
                      ...ctrl.discoveredHosts.map(
                        (host) => ListTile(
                          contentPadding: EdgeInsets.zero,
                          leading: const Icon(Icons.laptop_mac_rounded,
                              color: AppColors.mintTeal),
                          title: Text(host.name),
                          subtitle: Text(_formatHostSubtitle(host)),
                          trailing: FilledButton.tonal(
                            onPressed: () => _showConnectDialog(preset: host),
                            child: const Text('配对'),
                          ),
                        ),
                      ),
                    ] else if (!ctrl.isScanningLan) ...[
                      const SizedBox(height: 12),
                      Text(
                        '暂未在局域网发现其他电脑主机。请确保桌面端已运行并开启桥接服务，或点击「扫描局域网」重新探测。',
                        style: theme.textTheme.bodySmall?.copyWith(
                          color: theme.colorScheme.onSurfaceVariant,
                        ),
                      ),
                    ],
                    if (ctrl.savedHosts.isNotEmpty) ...[
                      const SizedBox(height: 14),
                      Text('已保存的主机：', style: theme.textTheme.labelMedium),
                      const SizedBox(height: 6),
                      ...ctrl.savedHosts.map((host) {
                        final isCurrent = ctrl.isUsingRemoteHost &&
                            ctrl.activeRemoteHost?.id == host.id;
                        return ListTile(
                          contentPadding: EdgeInsets.zero,
                          leading: Icon(
                            Icons.dns_rounded,
                            color: isCurrent
                                ? AppColors.mintTeal
                                : theme.colorScheme.onSurfaceVariant,
                          ),
                          title: Text(host.name),
                          subtitle: Text('${host.host}:${host.port}'),
                          trailing: Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              if (!isCurrent)
                                TextButton(
                                  onPressed: () =>
                                      ctrl.connectToRemoteHost(host),
                                  child: const Text('连接'),
                                )
                              else
                                const Chip(label: Text('已连接')),
                              IconButton(
                                icon: const Icon(Icons.delete_outline_rounded,
                                    size: 19),
                                onPressed: () => ctrl.removeSavedHost(host.id),
                              ),
                            ],
                          ),
                        );
                      }),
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
