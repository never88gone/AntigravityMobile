import 'quota_bucket.dart';

class QuotaSummary {
  const QuotaSummary({
    required this.groupName,
    required this.buckets,
    required this.fetchedAt,
    this.groupDescription = '',
  });

  final String groupName;
  final String groupDescription;
  final List<QuotaBucket> buckets;
  final DateTime fetchedAt;

  QuotaBucket? get fiveHourBucket {
    for (final b in buckets) {
      if (b.window == '5h' || b.id.contains('5h')) return b;
    }
    return null;
  }

  QuotaBucket? get weeklyBucket {
    for (final b in buckets) {
      if (b.window == 'weekly' || b.id.contains('weekly')) return b;
    }
    return null;
  }

  /// 综合可用分：优先衡量 5 小时额度，其次周额度
  double get availabilityScore {
    final h5 = fiveHourBucket?.remainingFraction ?? 0.0;
    final wk = weeklyBucket?.remainingFraction ?? 0.0;
    if (h5 <= 0.001 || wk <= 0.001) return 0.0;
    return h5 * 0.7 + wk * 0.3;
  }

  factory QuotaSummary.fromCliUsageJson(Map<String, dynamic> root) {
    final command = root['command'] as Map<String, dynamic>? ?? const {};
    final data = command['data'] as Map<String, dynamic>? ?? const {};
    final groups = data['groups'] as List<dynamic>? ?? const [];
    final firstGroup = groups.isNotEmpty
        ? (groups.first as Map<String, dynamic>)
        : const <String, dynamic>{};
    final rawBuckets = firstGroup['buckets'] as List<dynamic>? ?? const [];
    return QuotaSummary(
      groupName: firstGroup['name']?.toString() ?? 'Gemini Models',
      groupDescription: firstGroup['description']?.toString() ?? '',
      buckets: rawBuckets
          .whereType<Map<String, dynamic>>()
          .map(QuotaBucket.fromJson)
          .toList(),
      fetchedAt: DateTime.now().toUtc(),
    );
  }

  factory QuotaSummary.fromJson(Map<String, dynamic> json) {
    final rawBuckets = json['buckets'] as List<dynamic>? ?? const [];
    return QuotaSummary(
      groupName: json['group_name']?.toString() ?? 'Gemini Models',
      groupDescription: json['group_description']?.toString() ?? '',
      buckets: rawBuckets
          .whereType<Map<String, dynamic>>()
          .map(QuotaBucket.fromJson)
          .toList(),
      fetchedAt: DateTime.tryParse(json['fetched_at']?.toString() ?? '') ??
          DateTime.now().toUtc(),
    );
  }

  Map<String, dynamic> toJson() => {
        'group_name': groupName,
        'group_description': groupDescription,
        'buckets': buckets.map((e) => e.toJson()).toList(),
        'fetched_at': fetchedAt.toUtc().toIso8601String(),
      };
}
