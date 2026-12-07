import 'chat_step.dart';
import 'token_usage.dart';

class AgentStreamEvent {
  const AgentStreamEvent({
    required this.type,
    required this.runId,
    this.conversationId,
    this.step,
    this.finalResponse,
    this.status,
    this.error,
    this.durationSeconds,
    this.usage,
    this.rawInit,
  });

  final String type;
  final String runId;
  final String? conversationId;
  final ChatStep? step;
  final String? finalResponse;
  final String? status;
  final String? error;
  final double? durationSeconds;
  final TokenUsage? usage;
  final Map<String, dynamic>? rawInit;

  Map<String, dynamic> toJson() => {
        'type': type,
        'run_id': runId,
        if (conversationId != null) 'conversation_id': conversationId,
        if (step != null) 'step': step!.toJson(),
        if (finalResponse != null) 'final_response': finalResponse,
        if (status != null) 'status': status,
        if (error != null) 'error': error,
        if (durationSeconds != null) 'duration_seconds': durationSeconds,
        if (usage != null) 'usage': usage!.toJson(),
        if (rawInit != null) 'raw_init': rawInit,
      };

  factory AgentStreamEvent.fromJson(Map<String, dynamic> json) {
    return AgentStreamEvent(
      type: json['type']?.toString() ?? 'error',
      runId: json['run_id']?.toString() ?? '',
      conversationId: json['conversation_id']?.toString(),
      step: json['step'] is Map<String, dynamic>
          ? ChatStep.fromJson(json['step'] as Map<String, dynamic>)
          : null,
      finalResponse: json['final_response']?.toString(),
      status: json['status']?.toString(),
      error: json['error']?.toString(),
      durationSeconds: (json['duration_seconds'] as num?)?.toDouble(),
      usage: json['usage'] is Map<String, dynamic>
          ? TokenUsage.fromJson(json['usage'] as Map<String, dynamic>)
          : null,
      rawInit: json['raw_init'] as Map<String, dynamic>?,
    );
  }
}
