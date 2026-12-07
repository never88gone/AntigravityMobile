import 'dart:async';
import 'dart:convert';
import 'dart:io';

import '../models/remote_host_config.dart';
import 'lan_udp_responder.dart';

/// 局域网 UDP 广播/信标扫描器：向局域网发送探测报文并监听桌面主机回复。
class LanUdpScanner {
  LanUdpScanner({this.targetUdpPort = LanUdpResponder.defaultUdpPort});

  final int targetUdpPort;
  RawDatagramSocket? _socket;

  Future<void> startListening({
    required void Function(RemoteHostConfig host) onHostFound,
  }) async {
    await stop();
    try {
      _socket = await RawDatagramSocket.bind(InternetAddress.anyIPv4, 0);
      _socket!.broadcastEnabled = true;
      _socket!.listen((event) {
        if (event != RawSocketEvent.read) return;
        while (true) {
          final dg = _socket?.receive();
          if (dg == null) break;
          final parsed = _parseBeacon(dg);
          if (parsed != null) onHostFound(parsed);
        }
      });
    } catch (_) {
      _socket = null;
    }
  }

  Future<void> sendProbeBurst() async {
    final socket = _socket;
    if (socket == null) return;
    final probeBytes = utf8.encode(LanUdpResponder.discoverMagic);
    final targets = await _collectBroadcastTargets();
    for (var round = 0; round < 3; round++) {
      for (final target in targets) {
        try {
          socket.send(probeBytes, target, targetUdpPort);
        } catch (_) {}
      }
      if (round < 2) {
        await Future<void>.delayed(const Duration(milliseconds: 220));
      }
    }
  }

  Future<List<InternetAddress>> _collectBroadcastTargets() async {
    final ips = <String>{'255.255.255.255', '127.0.0.1'};
    try {
      final ifaces = await NetworkInterface.list(
        type: InternetAddressType.IPv4,
        includeLoopback: false,
      );
      for (final iface in ifaces) {
        for (final addr in iface.addresses) {
          final parts = addr.address.split('.');
          if (parts.length == 4 &&
              !addr.address.startsWith('169.254.') &&
              !addr.address.startsWith('198.18.')) {
            ips.add('${parts[0]}.${parts[1]}.${parts[2]}.255');
          }
        }
      }
    } catch (_) {}
    return ips.map(InternetAddress.new).toList();
  }

  RemoteHostConfig? _parseBeacon(Datagram dg) {
    try {
      final text = utf8.decode(dg.data, allowMalformed: true).trim();
      if (!text.startsWith('{')) return null;
      final map = jsonDecode(text);
      if (map is! Map<String, dynamic>) return null;
      if (map['magic'] != LanUdpResponder.beaconMagic) return null;
      final port = (map['port'] as num?)?.toInt() ?? 18920;
      final senderIp = dg.address.address;
      final addresses = (map['addresses'] as List<dynamic>? ?? const [])
          .map((e) => e.toString())
          .where((e) => e.isNotEmpty)
          .toList();
      final host = senderIp.isNotEmpty && senderIp != '0.0.0.0'
          ? senderIp
          : (addresses.isNotEmpty ? addresses.first : '');
      if (host.isEmpty) return null;
      final name = map['name']?.toString() ?? host;
      final platform = map['platform']?.toString() ?? '';
      return RemoteHostConfig(
        id: '$host:$port',
        name: name,
        host: host,
        port: port,
        token: '',
        isDiscovered: true,
        discoverySource: 'UDP 广播',
        platform: platform,
      );
    } catch (_) {
      return null;
    }
  }

  Future<void> stop() async {
    _socket?.close();
    _socket = null;
  }
}
