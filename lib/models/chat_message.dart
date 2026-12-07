import 'chat_step.dart';
import 'token_usage.dart';

class ChatMessage {
  const ChatMessage({
    required this.id,
    required this.role,
    required this.content,
    required this.timestamp,
    this.steps = const [],
    this.isStreaming = false,
    this.status,
    this.model,
    this.accountEmail,
    this.usage,
    this.durationSeconds,
    this.errorText,
  });

  final String id;
  final String role;
  final String content;
  final DateTime timestamp;
  final List<ChatStep> steps;
  final bool isStreaming;
  final String? status;
  final String? model;
  final String? accountEmail;
  final TokenUsage? usage;
  final double? durationSeconds;
  final String? errorText;

  ChatMessage copyWith({
    String? content,
    List<ChatStep>? steps,
    bool? isStreaming,
    String? status,
    String? model,
    String? accountEmail,
    TokenUsage? usage,
    double? durationSeconds,
    String? errorText,
  }) {
    return ChatMessage(
      id: id,
      role: role,
      content: content ?? this.content,
      timestamp: timestamp,
      steps: steps ?? this.steps,
      isStreaming: isStreaming ?? this.isStreaming,
      status: status ?? this.status,
      model: model ?? this.model,
      accountEmail: accountEmail ?? this.accountEmail,
      usage: usage ?? this.usage,
      durationSeconds: durationSeconds ?? this.durationSeconds,
      errorText: errorText ?? this.errorText,
    );
  }

  Map<String, dynamic> toJson() => {
        'id': id,
        'role': role,
        'content': content,
        'timestamp': timestamp.toUtc().toIso8601String(),
        'steps': steps.map((e) => e.toJson()).toList(),
        'is_streaming': isStreaming,
        if (status != null) 'status': status,
        if (model != null) 'model': model,
        if (accountEmail != null) 'account_email': accountEmail,
        if (usage != null) 'usage': usage!.toJson(),
        if (durationSeconds != null) 'duration_seconds': durationSeconds,
        if (errorText != null) 'error_text': errorText,
      };

  factory ChatMessage.fromJson(Map<String, dynamic> json) {
    final rawSteps = json['steps'] as List<dynamic>? ?? const [];
    return ChatMessage(
      id: json['id']?.toString() ?? '',
      role: json['role']?.toString() ?? 'assistant',
      content: json['content']?.toString() ?? '',
      timestamp: DateTime.tryParse(json['timestamp']?.toString() ?? '') ??
          DateTime.now().toUtc(),
      steps: rawSteps
          .whereType<Map<String, dynamic>>()
          .map(ChatStep.fromJson)
          .toList(),
      isStreaming: json['is_streaming'] == true,
      status: json['status']?.toString(),
      model: json['model']?.toString(),
      accountEmail: json['account_email']?.toString(),
      usage: json['usage'] is Map<String, dynamic>
          ? TokenUsage.fromJson(json['usage'] as Map<String, dynamic>)
          : null,
      durationSeconds: (json['duration_seconds'] as num?)?.toDouble(),
      errorText: json['error_text']?.toString(),
    );
  }
}
