class QuotaBucket {
  const QuotaBucket({
    required this.id,
    required this.name,
    required this.window,
    required this.remainingFraction,
    this.resetTime,
    this.description = '',
  });

  final String id;
  final String name;
  final String window;
  final double remainingFraction;
  final DateTime? resetTime;
  final String description;

  int get remainingPercent =>
      (remainingFraction.clamp(0.0, 1.0) * 100).round();

  factory QuotaBucket.fromJson(Map<String, dynamic> json) {
    return QuotaBucket(
      id: json['id']?.toString() ?? '',
      name: json['name']?.toString() ?? '',
      window: json['window']?.toString() ?? '',
      remainingFraction:
          (json['remaining_fraction'] as num?)?.toDouble() ?? 0.0,
      resetTime: json['reset_time'] != null
          ? DateTime.tryParse(json['reset_time'].toString())
          : null,
      description: json['description']?.toString() ?? '',
    );
  }

  Map<String, dynamic> toJson() => {
        'id': id,
        'name': name,
        'window': window,
        'remaining_fraction': remainingFraction,
        if (resetTime != null)
          'reset_time': resetTime!.toUtc().toIso8601String(),
        'description': description,
      };
}
