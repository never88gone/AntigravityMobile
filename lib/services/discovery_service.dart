import 'dart:async';

import 'package:nsd/nsd.dart' as nsd;

import '../models/remote_host_config.dart';
import 'lan_subnet_scanner.dart';
import 'lan_udp_responder.dart';
import 'lan_udp_scanner.dart';

/// 局域网多模服务发现：联合 mDNS/Bonjour、UDP 局域网广播信标与 HTTP 子网快扫发现桌面主机。
class DiscoveryService {
  DiscoveryService({
    int udpPort = LanUdpResponder.defaultUdpPort,
    int httpPort = 18920,
    bool enableMdns = true,
  })  : _enableMdns = enableMdns,
        _udpScanner = LanUdpScanner(targetUdpPort: udpPort),
        _subnetScanner = LanSubnetScanner(targetPort: httpPort);

  final bool _enableMdns;
  final LanUdpScanner _udpScanner;
  final LanSubnetScanner _subnetScanner;
  nsd.Discovery? _discovery;

  final StreamController<List<RemoteHostConfig>> _controller =
      StreamController<List<RemoteHostConfig>>.broadcast();
  final StreamController<bool> _scanningController =
      StreamController<bool>.broadcast();

  final Map<String, RemoteHostConfig> _found = {};
  bool _isScanning = false;
  bool _disposed = false;

  Stream<List<RemoteHostConfig>> get hostsStream => _controller.stream;
  Stream<bool> get scanningStream => _scanningController.stream;
  List<RemoteHostConfig> get currentHosts => _found.values.toList();
  bool get isScanning => _isScanning;

  Future<void> startDiscovery({bool includeSubnetScan = true}) async {
    if (_disposed) return;
    await stopDiscovery();
    _found.clear();
    _emitHosts();
    _setScanning(true);

    try {
      await _udpScanner.startListening(onHostFound: _upsertHost);
      final tasks = <Future<void>>[
        _udpScanner.sendProbeBurst(),
      ];
      if (_enableMdns) {
        tasks.add(_startMdnsDiscovery());
      }
      if (includeSubnetScan) {
        tasks.add(_subnetScanner.scanSubnets(onHostFound: _upsertHost));
      }
      await Future.wait(tasks);
    } finally {
      _setScanning(false);
    }
  }

  void _upsertHost(RemoteHostConfig host) {
    if (_disposed) return;
    final prev = _found[host.id];
    if (prev == null) {
      _found[host.id] = host;
    } else {
      // 保留最先或更完整的平台与多来源标注
      final sources = <String>{
        if (prev.discoverySource.isNotEmpty) prev.discoverySource,
        if (host.discoverySource.isNotEmpty) host.discoverySource,
      }.join(' / ');
      _found[host.id] = prev.copyWith(
        name: host.name.isNotEmpty ? host.name : prev.name,
        platform: host.platform.isNotEmpty ? host.platform : prev.platform,
        discoverySource: sources,
      );
    }
    _emitHosts();
  }

  Future<void> _startMdnsDiscovery() async {
    try {
      _discovery = await nsd.startDiscovery('_thl-agy._tcp');
      _discovery!.addServiceListener((service, status) {
        final host = service.host;
        final port = service.port;
        if (host == null || port == null) return;
        final id = '$host:$port';
        if (status == nsd.ServiceStatus.found) {
          _upsertHost(
            RemoteHostConfig(
              id: id,
              name: service.name ?? host,
              host: host,
              port: port,
              token: '',
              isDiscovered: true,
              discoverySource: 'mDNS',
            ),
          );
        } else {
          _found.remove(id);
          _emitHosts();
        }
      });
    } catch (_) {
      // 忽略无 Bonjour 权限或系统限制异常，由 UDP 广播与子网扫描兜底
    }
  }

  void _emitHosts() {
    if (!_controller.isClosed) {
      _controller.add(_found.values.toList());
    }
  }

  void _setScanning(bool value) {
    _isScanning = value;
    if (!_scanningController.isClosed) {
      _scanningController.add(value);
    }
  }

  Future<void> stopDiscovery() async {
    _subnetScanner.cancel();
    await _udpScanner.stop();
    if (_discovery != null) {
      try {
        await nsd.stopDiscovery(_discovery!);
      } catch (_) {}
      _discovery = null;
    }
  }

  void dispose() {
    _disposed = true;
    stopDiscovery();
    _controller.close();
    _scanningController.close();
  }
}
