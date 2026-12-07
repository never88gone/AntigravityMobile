import 'dart:async';
import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../models/host_status.dart';
import '../models/remote_host_config.dart';
import '../services/antigravity_client.dart';
import '../services/desktop_cli_engine.dart';
import '../services/discovery_service.dart';
import '../services/host_bridge_server.dart';
import '../services/remote_bridge_client.dart';

/// 管理桌面宿主机直连、Host Bridge 服务端及局域网/远程主机发现与连接状态。
class HostConnectionState extends ChangeNotifier {
  static const _prefSavedHostsKey = 'thl_saved_hosts';
  static const _prefActiveHostIdKey = 'thl_active_host_id';

  final DiscoveryService discovery = DiscoveryService();
  StreamSubscription<List<RemoteHostConfig>>? _discoverySub;
  StreamSubscription<bool>? _scanningSub;

  DesktopCliEngine? localEngine;
  HostBridgeServer? bridgeServer;
  AntigravityClient? activeClient;

  List<RemoteHostConfig> savedHosts = const [];
  List<RemoteHostConfig> discoveredHosts = const [];
  bool isScanningLan = false;
  RemoteHostConfig? activeRemoteHost;
  HostStatus? hostStatus;

  bool get isUsingRemoteHost => activeClient?.isRemote ?? false;

  void loadSavedHosts(SharedPreferences prefs) {
    final raw = prefs.getString(_prefSavedHostsKey);
    if (raw == null || raw.isEmpty) {
      savedHosts = [];
      return;
    }
    try {
      final list = jsonDecode(raw) as List<dynamic>;
      savedHosts = list
          .whereType<Map<String, dynamic>>()
          .map(RemoteHostConfig.fromJson)
          .toList();
    } catch (_) {
      savedHosts = [];
    }
  }

  Future<void> persistSavedHosts() async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(
      _prefSavedHostsKey,
      jsonEncode(savedHosts.map((e) => e.toJson()).toList()),
    );
  }

  Future<void> startDiscovery({bool includeSubnetScan = true}) async {
    _discoverySub ??= discovery.hostsStream.listen((list) {
      discoveredHosts = list;
      notifyListeners();
    });
    _scanningSub ??= discovery.scanningStream.listen((scanning) {
      isScanningLan = scanning;
      notifyListeners();
    });
    await discovery.startDiscovery(includeSubnetScan: includeSubnetScan);
  }

  Future<void> initDesktopHost() async {
    localEngine = DesktopCliEngine();
    await localEngine!.init();
    bridgeServer = HostBridgeServer(engine: localEngine!);
    await bridgeServer!.start();
    activeClient = localEngine;
  }

  Future<RemoteHostConfig?> findLastConnectedHost(SharedPreferences prefs) async {
    final lastHostId = prefs.getString(_prefActiveHostIdKey) ?? '';
    if (lastHostId.isEmpty) return null;
    for (final h in savedHosts) {
      if (h.id == lastHostId) return h;
    }
    return null;
  }

  Future<void> switchToLocalHost() async {
    if (localEngine == null) return;
    activeRemoteHost = null;
    activeClient = localEngine;
    final prefs = await SharedPreferences.getInstance();
    await prefs.remove(_prefActiveHostIdKey);
    notifyListeners();
  }

  Future<HostStatus> connectRemote(RemoteHostConfig config) async {
    final remote = RemoteBridgeClient(hostConfig: config);
    final status = await remote.fetchStatus();
    activeClient = remote;
    activeRemoteHost = config.copyWith(
      name: status.hostName.isNotEmpty ? status.hostName : config.name,
      lastConnectedAt: DateTime.now().toUtc(),
    );
    final updatedList = List<RemoteHostConfig>.from(savedHosts);
    final idx = updatedList.indexWhere((e) => e.id == activeRemoteHost!.id);
    if (idx >= 0) {
      updatedList[idx] = activeRemoteHost!;
    } else {
      updatedList.insert(0, activeRemoteHost!);
    }
    savedHosts = updatedList;
    await persistSavedHosts();
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(_prefActiveHostIdKey, activeRemoteHost!.id);
    hostStatus = status;
    notifyListeners();
    return status;
  }

  Future<bool> removeSavedHost(String hostId, bool desktopSupported) async {
    savedHosts = savedHosts.where((e) => e.id != hostId).toList();
    await persistSavedHosts();
    if (activeRemoteHost?.id == hostId) {
      if (desktopSupported && localEngine != null) {
        await switchToLocalHost();
        return true;
      }
      activeRemoteHost = null;
      activeClient = null;
      hostStatus = null;
    }
    notifyListeners();
    return false;
  }

  Future<void> refreshStatus() async {
    if (activeClient == null) return;
    hostStatus = await activeClient!.fetchStatus();
    notifyListeners();
  }

  @override
  void dispose() {
    _discoverySub?.cancel();
    _scanningSub?.cancel();
    discovery.dispose();
    bridgeServer?.stop();
    super.dispose();
  }
}
