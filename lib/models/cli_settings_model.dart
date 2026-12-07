class CliSettingsModel {
  const CliSettingsModel({
    this.agentMode = 'auto',
    this.toolPermission = 'request-review',
    this.enableTerminalSandbox = false,
    this.allowNonWorkspaceAccess = false,
    this.useG1Credits = false,
    this.verbosity = 'medium',
    this.model = '',
  });

  final String agentMode;
  final String toolPermission;
  final bool enableTerminalSandbox;
  final bool allowNonWorkspaceAccess;
  final bool useG1Credits;
  final String verbosity;
  final String model;

  CliSettingsModel copyWith({
    String? agentMode,
    String? toolPermission,
    bool? enableTerminalSandbox,
    bool? allowNonWorkspaceAccess,
    bool? useG1Credits,
    String? verbosity,
    String? model,
  }) {
    return CliSettingsModel(
      agentMode: agentMode ?? this.agentMode,
      toolPermission: toolPermission ?? this.toolPermission,
      enableTerminalSandbox:
          enableTerminalSandbox ?? this.enableTerminalSandbox,
      allowNonWorkspaceAccess:
          allowNonWorkspaceAccess ?? this.allowNonWorkspaceAccess,
      useG1Credits: useG1Credits ?? this.useG1Credits,
      verbosity: verbosity ?? this.verbosity,
      model: model ?? this.model,
    );
  }

  factory CliSettingsModel.fromJson(Map<String, dynamic> json) {
    return CliSettingsModel(
      agentMode: json['agentMode']?.toString() ?? '',
      toolPermission: json['toolPermission']?.toString() ?? 'request-review',
      enableTerminalSandbox: json['enableTerminalSandbox'] == true,
      allowNonWorkspaceAccess: json['allowNonWorkspaceAccess'] == true,
      useG1Credits: json['useG1Credits'] == true,
      verbosity: json['verbosity']?.toString() ?? 'medium',
      model: json['model']?.toString() ?? '',
    );
  }

  Map<String, dynamic> toJson() => {
        if (agentMode.isNotEmpty) 'agentMode': agentMode,
        'toolPermission': toolPermission,
        'enableTerminalSandbox': enableTerminalSandbox,
        'allowNonWorkspaceAccess': allowNonWorkspaceAccess,
        'useG1Credits': useG1Credits,
        'verbosity': verbosity,
        if (model.isNotEmpty) 'model': model,
      };
}
