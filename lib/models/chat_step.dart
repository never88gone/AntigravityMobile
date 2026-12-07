import 'token_usage.dart';

class ChatStep {
  const ChatStep({
    required this.stepIndex,
    required this.stepType,
    required this.state,
    this.textDelta = '',
    this.toolName,
    this.toolParameters,
    this.toolOutput,
    this.toolError,
    this.durationSeconds,
    this.usage,
  });

  final int stepIndex;
  final String stepType;
  final String state;
  final String textDelta;
  final String? toolName;
  final Map<String, dynamic>? toolParameters;
  final String? toolOutput;
  final String? toolError;
  final double? durationSeconds;
  final TokenUsage? usage;

  bool get isTool => stepType == 'tool';
  bool get isResponse => stepType == 'agent_response';
  bool get isThinking =>
      stepType == 'thought' ||
      stepType == 'thinking' ||
      stepType == 'reasoning';

  ChatStep copyWith({
    String? state,
    String? textDelta,
    String? toolOutput,
    String? toolError,
    double? durationSeconds,
    TokenUsage? usage,
  }) {
    return ChatStep(
      stepIndex: stepIndex,
      stepType: stepType,
      state: state ?? this.state,
      textDelta: textDelta ?? this.textDelta,
      toolName: toolName,
      toolParameters: toolParameters,
      toolOutput: toolOutput ?? this.toolOutput,
      toolError: toolError ?? this.toolError,
      durationSeconds: durationSeconds ?? this.durationSeconds,
      usage: usage ?? this.usage,
    );
  }

  factory ChatStep.fromStreamPayload(Map<String, dynamic> payload) {
    final toolInfo = payload['tool_info'] as Map<String, dynamic>?;
    final errObj = toolInfo?['error'] as Map<String, dynamic>?;
    return ChatStep(
      stepIndex: (payload['step_index'] as num?)?.toInt() ?? 0,
      stepType: payload['step_type']?.toString() ?? 'unknown',
      state: payload['state']?.toString() ?? 'DONE',
      textDelta: payload['text_delta']?.toString() ?? '',
      toolName:
          payload['tool_name']?.toString() ?? toolInfo?['name']?.toString(),
      toolParameters: toolInfo?['parameters'] as Map<String, dynamic>?,
      toolOutput: toolInfo?['output']?.toString(),
      toolError: errObj?['message']?.toString(),
      durationSeconds: (payload['duration_seconds'] as num?)?.toDouble(),
      usage: payload['usage'] is Map<String, dynamic>
          ? TokenUsage.fromJson(payload['usage'] as Map<String, dynamic>)
          : null,
    );
  }

  Map<String, dynamic> toJson() => {
        'step_index': stepIndex,
        'step_type': stepType,
        'state': state,
        'text_delta': textDelta,
        if (toolName != null) 'tool_name': toolName,
        if (toolParameters != null) 'tool_parameters': toolParameters,
        if (toolOutput != null) 'tool_output': toolOutput,
        if (toolError != null) 'tool_error': toolError,
        if (durationSeconds != null) 'duration_seconds': durationSeconds,
        if (usage != null) 'usage': usage!.toJson(),
      };

  factory ChatStep.fromJson(Map<String, dynamic> json) {
    return ChatStep(
      stepIndex: (json['step_index'] as num?)?.toInt() ?? 0,
      stepType: json['step_type']?.toString() ?? 'unknown',
      state: json['state']?.toString() ?? 'DONE',
      textDelta: json['text_delta']?.toString() ?? '',
      toolName: json['tool_name']?.toString(),
      toolParameters: json['tool_parameters'] as Map<String, dynamic>?,
      toolOutput: json['tool_output']?.toString(),
      toolError: json['tool_error']?.toString(),
      durationSeconds: (json['duration_seconds'] as num?)?.toDouble(),
      usage: json['usage'] is Map<String, dynamic>
          ? TokenUsage.fromJson(json['usage'] as Map<String, dynamic>)
          : null,
    );
  }
}
