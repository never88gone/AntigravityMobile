import 'dart:async';
import 'dart:convert';
import 'dart:io';

import '../models/remote_host_config.dart';

/// 局域网 HTTP 子网并发探测器：在 mDNS 与 UDP 广播受阻时通过 /health 快速兜底发现桌面主机。
class LanSubnetScanner {
  LanSubnetScanner({this.targetPort = 18920});

  final int targetPort;
  int _scanEpoch = 0;

  void cancel() {
    _scanEpoch++;
  }

  Future<void> scanSubnets({
    required void Function(RemoteHostConfig host) onHostFound,
  }) async {
    final epoch = ++_scanEpoch;
    final candidates = await _buildCandidateHosts();
    if (candidates.isEmpty || epoch != _scanEpoch) return;

    final client = HttpClient()
      ..connectionTimeout = const Duration(milliseconds: 500);
    // 确保扫描请求直连局域网，不经过系统 HTTP 代理
    client.findProxy = (_) => 'DIRECT';

    try {
      const batchSize = 32;
      for (var i = 0; i < candidates.length; i += batchSize) {
        if (epoch != _scanEpoch) break;
        final end = (i + batchSize < candidates.length)
            ? i + batchSize
            : candidates.length;
        final batch = candidates.sublist(i, end);
        await Future.wait(
          batch.map((ip) => _probeSingleHost(client, ip, epoch, onHostFound)),
        );
      }
    } finally {
      client.close(force: true);
    }
  }

  Future<void> _probeSingleHost(
    HttpClient client,
    String ip,
    int epoch,
    void Function(RemoteHostConfig host) onHostFound,
  ) async {
    if (epoch != _scanEpoch) return;
    try {
      final req = await client
          .getUrl(Uri.parse('http://$ip:$targetPort/health'))
          .timeout(const Duration(milliseconds: 550));
      final resp =
          await req.close().timeout(const Duration(milliseconds: 550));
      if (resp.statusCode != HttpStatus.ok) {
        await resp.drain<void>();
        return;
      }
      final body = await utf8.decoder
          .bind(resp)
          .join()
          .timeout(const Duration(milliseconds: 550));
      final map = jsonDecode(body);
      if (map is! Map<String, dynamic>) return;
      if (map['ok'] != true || map['app'] != '糖葫芦重力') return;
      if (epoch != _scanEpoch) return;

      final port = (map['port'] as num?)?.toInt() ?? targetPort;
      final name = map['host']?.toString() ?? ip;
      final platform = map['platform']?.toString() ?? '';
      onHostFound(
        RemoteHostConfig(
          id: '$ip:$port',
          name: name,
          host: ip,
          port: port,
          token: '',
          isDiscovered: true,
          discoverySource: '子网扫描',
          platform: platform,
        ),
      );
    } catch (_) {
      // 目标 IP 无服务或超时属正常现象，忽略即可
    }
  }

  Future<List<String>> _buildCandidateHosts() async {
    final result = <String>{'127.0.0.1'};
    if (Platform.isAndroid) {
      // Android 模拟器宿主机回环映射地址
      result.add('10.0.2.2');
    }

    final subnets = <String>{};
    try {
      final ifaces = await NetworkInterface.list(
        type: InternetAddressType.IPv4,
        includeLoopback: false,
      );
      for (final iface in ifaces) {
        for (final addr in iface.addresses) {
          final ip = addr.address;
          if (_isPrivateLanIp(ip)) {
            final parts = ip.split('.');
            if (parts.length == 4) {
              subnets.add('${parts[0]}.${parts[1]}.${parts[2]}');
            }
          }
        }
      }
    } catch (_) {}

    // 最多扫描前 2 个私网 /24 网段，避免虚拟网卡过多导致扫描耗时过长
    for (final prefix in subnets.take(2)) {
      for (var host = 1; host <= 254; host++) {
        result.add('$prefix.$host');
      }
    }
    return result.toList();
  }

  bool _isPrivateLanIp(String ip) {
    if (ip.startsWith('192.168.')) return true;
    if (ip.startsWith('10.')) return true;
    if (ip.startsWith('172.')) {
      final parts = ip.split('.');
      if (parts.length == 4) {
        final second = int.tryParse(parts[1]) ?? -1;
        return second >= 16 && second <= 31;
      }
    }
    return false;
  }
}
