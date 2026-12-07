import 'dart:convert';

import 'quota_summary.dart';

class AccountProfile {
  const AccountProfile({
    required this.id,
    required this.email,
    required this.label,
    this.tier = 'Gemini Pro',
    this.isActive = false,
    this.hasCredential = false,
    this.credentialPayload,
    this.quota,
    this.lastError,
    this.updatedAt,
  });

  final String id;
  final String email;
  final String label;
  final String tier;
  final bool isActive;
  final bool hasCredential;

  /// 仅保存在桌面宿主机本地加密库，不向远程客户端下发
  final String? credentialPayload;
  final QuotaSummary? quota;
  final String? lastError;
  final DateTime? updatedAt;

  String get displayName => label.trim().isNotEmpty ? label.trim() : email;

  AccountProfile copyWith({
    String? id,
    String? email,
    String? label,
    String? tier,
    bool? isActive,
    bool? hasCredential,
    String? credentialPayload,
    bool clearCredential = false,
    QuotaSummary? quota,
    String? lastError,
    bool clearError = false,
    DateTime? updatedAt,
  }) {
    return AccountProfile(
      id: id ?? this.id,
      email: email ?? this.email,
      label: label ?? this.label,
      tier: tier ?? this.tier,
      isActive: isActive ?? this.isActive,
      hasCredential: hasCredential ?? this.hasCredential,
      credentialPayload:
          clearCredential ? null : (credentialPayload ?? this.credentialPayload),
      quota: quota ?? this.quota,
      lastError: clearError ? null : (lastError ?? this.lastError),
      updatedAt: updatedAt ?? this.updatedAt,
    );
  }

  /// 脱敏版 DTO（供远程控制接口下发）
  Map<String, dynamic> toPublicJson() => {
        'id': id,
        'email': email,
        'label': label,
        'tier': tier,
        'is_active': isActive,
        'has_credential':
            hasCredential || (credentialPayload?.isNotEmpty ?? false),
        if (quota != null) 'quota': quota!.toJson(),
        if (lastError != null) 'last_error': lastError,
        if (updatedAt != null) 'updated_at': updatedAt!.toUtc().toIso8601String(),
      };

  /// 桌面端本地完整存储序列化
  Map<String, dynamic> toStorageJson() => {
        ...toPublicJson(),
        if (credentialPayload != null) 'credential_payload': credentialPayload,
      };

  factory AccountProfile.fromJson(Map<String, dynamic> json) {
    return AccountProfile(
      id: json['id']?.toString() ?? '',
      email: json['email']?.toString() ?? '',
      label: json['label']?.toString() ?? '',
      tier: json['tier']?.toString() ?? 'Gemini Pro',
      isActive: json['is_active'] == true,
      hasCredential: json['has_credential'] == true ||
          (json['credential_payload']?.toString().isNotEmpty ?? false),
      credentialPayload: json['credential_payload']?.toString(),
      quota: json['quota'] is Map<String, dynamic>
          ? QuotaSummary.fromJson(json['quota'] as Map<String, dynamic>)
          : null,
      lastError: json['last_error']?.toString(),
      updatedAt: json['updated_at'] != null
          ? DateTime.tryParse(json['updated_at'].toString())
          : null,
    );
  }

  static String encodeList(List<AccountProfile> list) =>
      jsonEncode(list.map((e) => e.toStorageJson()).toList());

  static List<AccountProfile> decodeList(String raw) {
    final decoded = jsonDecode(raw) as List<dynamic>;
    return decoded
        .whereType<Map<String, dynamic>>()
        .map(AccountProfile.fromJson)
        .toList();
  }
}
