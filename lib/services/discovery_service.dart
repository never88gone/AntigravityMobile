import 'dart:async';

import 'package:nsd/nsd.dart' as nsd;

import '../models/remote_host_config.dart';

/// 局域网 mDNS / Bonjour 服务发现（发现运行糖葫芦重力桌面端的电脑主机）。
class DiscoveryService {
  nsd.Discovery? _discovery;
  final StreamController<List<RemoteHostConfig>> _controller =
      StreamController<List<RemoteHostConfig>>.broadcast();
  final Map<String, RemoteHostConfig> _found = {};

  Stream<List<RemoteHostConfig>> get hostsStream => _controller.stream;
  List<RemoteHostConfig> get currentHosts => _found.values.toList();

  Future<void> startDiscovery() async {
    await stopDiscovery();
    _found.clear();
    try {
      _discovery = await nsd.startDiscovery('_thl-agy._tcp');
      _discovery!.addServiceListener((service, status) {
        final host = service.host;
        final port = service.port;
        if (host == null || port == null) return;
        final id = '$host:$port';
        if (status == nsd.ServiceStatus.found) {
          _found[id] = RemoteHostConfig(
            id: id,
            name: service.name ?? host,
            host: host,
            port: port,
            token: '',
            isDiscovered: true,
          );
        } else {
          _found.remove(id);
        }
        if (!_controller.isClosed) {
          _controller.add(_found.values.toList());
        }
      });
    } catch (_) {
      // 忽略权限或系统限制异常，用户仍可手动输入或扫码连接
    }
  }

  Future<void> stopDiscovery() async {
    if (_discovery != null) {
      try {
        await nsd.stopDiscovery(_discovery!);
      } catch (_) {}
      _discovery = null;
    }
  }

  void dispose() {
    stopDiscovery();
    _controller.close();
  }
}
