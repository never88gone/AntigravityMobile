class CliModelInfo {
  const CliModelInfo({
    required this.id,
    required this.displayName,
  });

  final String id;
  final String displayName;

  factory CliModelInfo.fromJson(Map<String, dynamic> json) => CliModelInfo(
        id: json['id']?.toString() ?? '',
        displayName: json['display_name']?.toString() ?? '',
      );

  Map<String, dynamic> toJson() => {
        'id': id,
        'display_name': displayName,
      };
}
