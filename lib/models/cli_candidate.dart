/// 本地检测到的 Antigravity CLI (`agy`) 候选路径信息。
class CliCandidate {
  const CliCandidate({
    required this.path,
    required this.directory,
    required this.source,
    this.version = '',
    this.isSelected = false,
  });

  final String path;
  final String directory;
  final String source;
  final String version;
  final bool isSelected;

  CliCandidate copyWith({
    String? path,
    String? directory,
    String? source,
    String? version,
    bool? isSelected,
  }) {
    return CliCandidate(
      path: path ?? this.path,
      directory: directory ?? this.directory,
      source: source ?? this.source,
      version: version ?? this.version,
      isSelected: isSelected ?? this.isSelected,
    );
  }
}
