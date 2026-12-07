import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:package_info_plus/package_info_plus.dart';

import '../models/remote_host_config.dart';
import '../state/app_controller.dart';
import '../theme/app_colors.dart';
import '../widgets/cli_settings_card.dart';
import '../widgets/host_bridge_card.dart';
import 'qr_scanner_screen.dart';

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
                          child: Text(
                            '远程桌面主机连接',
                            style: theme.textTheme.titleMedium
                                ?.copyWith(fontWeight: FontWeight.bold),
                          ),
                        ),
                        IconButton(
                          tooltip: '重新扫描局域网主机',
                          onPressed: ctrl.restartDiscovery,
                          icon: const Icon(Icons.radar_rounded),
                        ),
                      ],
                    ),
                    const SizedBox(height: 10),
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
                        OutlinedButton.icon(
                          onPressed: () => _showConnectDialog(),
                          icon: const Icon(Icons.add_link_rounded, size: 17),
                          label: const Text('手动 / 粘贴配对链接'),
                        ),
                      ],
                    ),
                    if (ctrl.discoveredHosts.isNotEmpty) ...[
                      const SizedBox(height: 14),
                      Text('局域网发现的电脑：', style: theme.textTheme.labelMedium),
                      const SizedBox(height: 6),
                      ...ctrl.discoveredHosts.map(
                        (host) => ListTile(
                          contentPadding: EdgeInsets.zero,
                          leading: const Icon(Icons.laptop_mac_rounded,
                              color: AppColors.mintTeal),
                          title: Text(host.name),
                          subtitle: Text('${host.host}:${host.port}'),
                          trailing: FilledButton.tonal(
                            onPressed: () => _showConnectDialog(preset: host),
                            child: const Text('配对'),
                          ),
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
            const SizedBox(height: 12),
            CliSettingsCard(controller: ctrl),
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
                              fontFamily: 'monospace', fontSize: 11.5),
                        ),
                    ],
                    if (ctrl.isDesktopHostSupported && !ctrl.isUsingRemoteHost) ...[
                      const SizedBox(height: 8),
                      OutlinedButton.icon(
                        onPressed: _showCustomCliPathDialog,
                        icon: const Icon(Icons.terminal_rounded, size: 17),
                        label: const Text('自定义 agy 可执行路径'),
                      ),
                    ],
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
          ],
        );
      },
    );
  }
}
