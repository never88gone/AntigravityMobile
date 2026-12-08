class ConversationSummary {
  const ConversationSummary({
    required this.id,
    required this.title,
    this.workspace = '',
    this.updatedAt,
    this.sizeLabel = '',
    this.preview = '',
    this.source = 'ide',
    this.isRunning = false,
  });

  final String id;
  final String title;
  final String workspace;
  final DateTime? updatedAt;
  final String sizeLabel;
  final String preview;
  final String source; // 'cli' 或 'ide'
  final bool isRunning;

  bool get isCli => source == 'cli';

  factory ConversationSummary.fromJson(Map<String, dynamic> json) {
    final rawSource = json['source']?.toString().trim().toLowerCase() ?? '';
    return ConversationSummary(
      id: json['id']?.toString() ?? '',
      title: json['title']?.toString() ?? '未命名对话',
      workspace: json['workspace']?.toString() ?? '',
      updatedAt: json['updated_at'] != null
          ? DateTime.tryParse(json['updated_at'].toString())
          : null,
      sizeLabel: json['size_label']?.toString() ?? '',
      preview: json['preview']?.toString() ?? '',
      source: rawSource == 'cli' ? 'cli' : 'ide',
      isRunning: json['is_running'] == true,
    );
  }

  Map<String, dynamic> toJson() => {
        'id': id,
        'title': title,
        'workspace': workspace,
        if (updatedAt != null)
          'updated_at': updatedAt!.toUtc().toIso8601String(),
        'size_label': sizeLabel,
        'preview': preview,
        'source': source,
        if (isRunning) 'is_running': true,
      };
}
