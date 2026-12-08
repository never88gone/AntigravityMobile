import 'dart:async';
import 'dart:convert';
import 'dart:io';

/// 桌面端局域网 UDP 信标应答器：响应手机端广播探测并主动发送上线心跳通知。
class LanUdpResponder {
  LanUdpResponder({
    required int Function() httpPortProvider,
    required List<String> Function() addressesProvider,
    this.listenPort = defaultUdpPort,
  })  : _httpPortProvider = httpPortProvider,
        _addressesProvider = addressesProvider;

  static const int defaultUdpPort = 18921;
  static const String discoverMagic = 'THL_AGY_DISCOVER_V1';
  static const String beaconMagic = 'THL_AGY_BEACON_V1';

  final int Function() _httpPortProvider;
  final List<String> Function() _addressesProvider;
  final int listenPort;

  RawDatagramSocket? _socket;
  Timer? _heartbeatTimer;

  bool get isRunning => _socket != null;

  Future<void> start() async {
    if (_socket != null) return;
    try {
      _socket = await RawDatagramSocket.bind(
        InternetAddress.anyIPv4,
        listenPort,
        reuseAddress: true,
        reusePort: !Platform.isWindows,
      );
      _socket!.broadcastEnabled = true;
      _socket!.listen((event) {
        if (event != RawSocketEvent.read) return;
        while (true) {
          final datagram = _socket?.receive();
          if (datagram == null) break;
          _handleDatagram(datagram);
        }
      });
      // 启动时主动向局域网广播上线信标，后续周期广播保持被发现能力
      broadcastBeacon();
      _heartbeatTimer = Timer.periodic(
        const Duration(seconds: 12),
        (_) => broadcastBeacon(),
      );
    } catch (_) {
      // 若端口占用或系统限制 UDP 绑定，静默降级为 mDNS + HTTP 子网扫描
      _socket = null;
    }
  }

  Future<void> stop() async {
    _heartbeatTimer?.cancel();
    _heartbeatTimer = null;
    _socket?.close();
    _socket = null;
  }

  void _handleDatagram(Datagram datagram) {
    final text = utf8.decode(datagram.data, allowMalformed: true).trim();
    if (!text.startsWith(discoverMagic)) return;
    final bytes = _buildBeaconBytes();
    try {
      _socket?.send(bytes, datagram.address, datagram.port);
    } catch (_) {}
  }

  void broadcastBeacon() {
    final socket = _socket;
    if (socket == null) return;
    final bytes = _buildBeaconBytes();
    final targets = <String>{'255.255.255.255'};
    for (final ip in _addressesProvider()) {
      final parts = ip.split('.');
      if (parts.length == 4) {
        targets.add('${parts[0]}.${parts[1]}.${parts[2]}.255');
      }
    }
    for (final target in targets) {
      try {
        socket.send(bytes, InternetAddress(target), listenPort);
      } catch (_) {}
    }
  }

  List<int> _buildBeaconBytes() {
    final payload = jsonEncode({
      'magic': beaconMagic,
      'app': '糖葫芦重力',
      'name': Platform.localHostname,
      'port': _httpPortProvider(),
      'platform': Platform.operatingSystem,
      'addresses': _addressesProvider(),
    });
    return utf8.encode(payload);
  }
}
