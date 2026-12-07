class HostStatus {
  const HostStatus({
    required this.cliInstalled,
    this.cliPath = '',
    this.cliVersion = '',
    this.hostName = '',
    this.platform = '',
    this.activeAccountEmail = '',
    this.activeAccountLabel = '',
    this.activeModel = '',
    this.workspacePath = '',
    this.remoteControlStatus = '',
    this.bridgeRunning = false,
    this.bridgePort = 18920,
    this.lanAddresses = const [],
  });

  final bool cliInstalled;
  final String cliPath;
  final String cliVersion;
  final String hostName;
  final String platform;
  final String activeAccountEmail;
  final String activeAccountLabel;
  final String activeModel;
  final String workspacePath;
  final String remoteControlStatus;
  final bool bridgeRunning;
  final int bridgePort;
  final List<String> lanAddresses;

  factory HostStatus.fromJson(Map<String, dynamic> json) {
    return HostStatus(
      cliInstalled: json['cli_installed'] == true,
      cliPath: json['cli_path']?.toString() ?? '',
      cliVersion: json['cli_version']?.toString() ?? '',
      hostName: json['host_name']?.toString() ?? '',
      platform: json['platform']?.toString() ?? '',
      activeAccountEmail: json['active_account_email']?.toString() ?? '',
      activeAccountLabel: json['active_account_label']?.toString() ?? '',
      activeModel: json['active_model']?.toString() ?? '',
      workspacePath: json['workspace_path']?.toString() ?? '',
      remoteControlStatus: json['remote_control_status']?.toString() ?? '',
      bridgeRunning: json['bridge_running'] == true,
      bridgePort: (json['bridge_port'] as num?)?.toInt() ?? 18920,
      lanAddresses: (json['lan_addresses'] as List<dynamic>? ?? const [])
          .map((e) => e.toString())
          .toList(),
    );
  }

  Map<String, dynamic> toJson() => {
        'cli_installed': cliInstalled,
        'cli_path': cliPath,
        'cli_version': cliVersion,
        'host_name': hostName,
        'platform': platform,
        'active_account_email': activeAccountEmail,
        'active_account_label': activeAccountLabel,
        'active_model': activeModel,
        'workspace_path': workspacePath,
        'remote_control_status': remoteControlStatus,
        'bridge_running': bridgeRunning,
        'bridge_port': bridgePort,
        'lan_addresses': lanAddresses,
      };
}
