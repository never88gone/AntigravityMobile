class WorkspaceEntry {
  const WorkspaceEntry({
    required this.name,
    required this.path,
    required this.isDirectory,
    this.sizeBytes = 0,
    this.modifiedAt,
  });

  final String name;
  final String path;
  final bool isDirectory;
  final int sizeBytes;
  final DateTime? modifiedAt;

  factory WorkspaceEntry.fromJson(Map<String, dynamic> json) {
    return WorkspaceEntry(
      name: json['name']?.toString() ?? '',
      path: json['path']?.toString() ?? '',
      isDirectory: json['is_directory'] == true,
      sizeBytes: (json['size_bytes'] as num?)?.toInt() ?? 0,
      modifiedAt: json['modified_at'] != null
          ? DateTime.tryParse(json['modified_at'].toString())
          : null,
    );
  }

  Map<String, dynamic> toJson() => {
        'name': name,
        'path': path,
        'is_directory': isDirectory,
        'size_bytes': sizeBytes,
        if (modifiedAt != null)
          'modified_at': modifiedAt!.toUtc().toIso8601String(),
      };
}
