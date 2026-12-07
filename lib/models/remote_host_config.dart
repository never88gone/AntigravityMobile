import 'dart:convert';

class RemoteHostConfig {
  const RemoteHostConfig({
    required this.id,
    required this.name,
    required this.host,
    required this.port,
    required this.token,
    this.useTls = false,
    this.isDiscovered = false,
    this.discoverySource = '',
    this.platform = '',
    this.lastConnectedAt,
  });

  final String id;
  final String name;
  final String host;
  final int port;
  final String token;
  final bool useTls;
  final bool isDiscovered;
  final String discoverySource;
  final String platform;
  final DateTime? lastConnectedAt;

  String get httpBaseUrl => '${useTls ? 'https' : 'http'}://$host:$port';
  String get wsUrl => '${useTls ? 'wss' : 'ws'}://$host:$port/ws';

  String toPairingUri() {
    final params = <String, String>{
      'host': host,
      'port': port.toString(),
      'token': token,
      'name': name,
      if (useTls) 'tls': '1',
    };
    return Uri(scheme: 'thlagy', host: 'pair', queryParameters: params)
        .toString();
  }

  static RemoteHostConfig? tryParsePairingUri(String raw) {
    final trimmed = raw.trim();
    if (trimmed.isEmpty) return null;
    try {
      if (trimmed.startsWith('{')) {
        final map = jsonDecode(trimmed) as Map<String, dynamic>;
        final host = map['host']?.toString() ?? '';
        final port = (map['port'] as num?)?.toInt() ?? 18920;
        final token = map['token']?.toString() ?? '';
        if (host.isEmpty || token.isEmpty) return null;
        return RemoteHostConfig(
          id: '$host:$port',
          name: map['name']?.toString() ?? host,
          host: host,
          port: port,
          token: token,
          useTls: map['tls'] == true || map['tls'] == 1,
        );
      }
      final uri = Uri.parse(trimmed);
      if (uri.scheme == 'thlagy' && uri.host == 'pair') {
        final host = uri.queryParameters['host'] ?? '';
        final port = int.tryParse(uri.queryParameters['port'] ?? '') ?? 18920;
        final token = uri.queryParameters['token'] ?? '';
        if (host.isEmpty || token.isEmpty) return null;
        return RemoteHostConfig(
          id: '$host:$port',
          name: uri.queryParameters['name'] ?? host,
          host: host,
          port: port,
          token: token,
          useTls: uri.queryParameters['tls'] == '1',
        );
      }
    } catch (_) {
      return null;
    }
    return null;
  }

  RemoteHostConfig copyWith({
    String? id,
    String? name,
    String? host,
    int? port,
    String? token,
    bool? useTls,
    bool? isDiscovered,
    String? discoverySource,
    String? platform,
    DateTime? lastConnectedAt,
  }) {
    return RemoteHostConfig(
      id: id ?? this.id,
      name: name ?? this.name,
      host: host ?? this.host,
      port: port ?? this.port,
      token: token ?? this.token,
      useTls: useTls ?? this.useTls,
      isDiscovered: isDiscovered ?? this.isDiscovered,
      discoverySource: discoverySource ?? this.discoverySource,
      platform: platform ?? this.platform,
      lastConnectedAt: lastConnectedAt ?? this.lastConnectedAt,
    );
  }

  Map<String, dynamic> toJson() => {
        'id': id,
        'name': name,
        'host': host,
        'port': port,
        'token': token,
        'use_tls': useTls,
        if (lastConnectedAt != null)
          'last_connected_at': lastConnectedAt!.toUtc().toIso8601String(),
      };

  factory RemoteHostConfig.fromJson(Map<String, dynamic> json) {
    return RemoteHostConfig(
      id: json['id']?.toString() ?? '${json['host']}:${json['port']}',
      name: json['name']?.toString() ?? json['host']?.toString() ?? '桌面主机',
      host: json['host']?.toString() ?? '',
      port: (json['port'] as num?)?.toInt() ?? 18920,
      token: json['token']?.toString() ?? '',
      useTls: json['use_tls'] == true,
      lastConnectedAt: json['last_connected_at'] != null
          ? DateTime.tryParse(json['last_connected_at'].toString())
          : null,
    );
  }
}
