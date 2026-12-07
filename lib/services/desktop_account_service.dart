import 'dart:async';
import 'dart:convert';
import 'dart:io';

import '../models/account_profile.dart';
import '../models/quota_summary.dart';
import 'cli_environment_service.dart';
import 'credential_vault.dart';

/// 负责桌面端多 Gemini Pro 会员账号池、OAuth 登录捕获、钥匙串切换与额度刷新。
class DesktopAccountService {
  DesktopAccountService({
    required CredentialVault vault,
    required CliEnvironmentService envService,
    required bool Function() hasActiveRuns,
  })  : _vault = vault,
        _envService = envService,
        _hasActiveRuns = hasActiveRuns;

  final CredentialVault _vault;
  final CliEnvironmentService _envService;
  final bool Function() _hasActiveRuns;
  Future<void> _opChain = Future.value();

  Future<T> _serialized<T>(Future<T> Function() action) {
    final completer = Completer<T>();
    _opChain = _opChain.then((_) async {
      try {
        completer.complete(await action());
      } catch (e, st) {
        completer.completeError(e, st);
      }
    });
    return completer.future;
  }

  Future<List<AccountProfile>> listAccounts() async {
    var profiles = await _vault.loadProfiles();
    final currentCred = await _vault.readSystemActiveCredential();
    if (currentCred != null && currentCred.isNotEmpty) {
      final matchedIdx =
          profiles.indexWhere((e) => e.credentialPayload == currentCred);
      if (matchedIdx >= 0) {
        profiles = [
          for (var i = 0; i < profiles.length; i++)
            profiles[i].copyWith(isActive: i == matchedIdx),
        ];
        await _vault.saveProfiles(profiles);
      } else if (profiles.isEmpty) {
        final email = await _vault.detectEmailFromCredentialOrLog(currentCred);
        final initial = AccountProfile(
          id: DateTime.now().microsecondsSinceEpoch.toString(),
          email: email.isNotEmpty ? email : '当前已登录账号',
          label: '主账号',
          tier: 'Gemini Pro',
          isActive: true,
          hasCredential: true,
          credentialPayload: currentCred,
          updatedAt: DateTime.now().toUtc(),
        );
        profiles = [initial];
        await _vault.saveProfiles(profiles);
      }
    }
    return profiles;
  }

  Future<AccountProfile> saveCurrentAccount({
    String label = '',
    String tier = 'Gemini Pro',
  }) {
    return _serialized(() async {
      final currentCred = await _vault.readSystemActiveCredential();
      if (currentCred == null || currentCred.isEmpty) {
        throw StateError('当前系统钥匙串中没有已登录的 Antigravity 账号，请先添加新账号登录');
      }
      var profiles = await _vault.loadProfiles();
      var email = await _vault.detectEmailFromCredentialOrLog(currentCred);
      QuotaSummary? quota;
      try {
        quota = await fetchActiveCliQuota();
        if (email.isEmpty) {
          email = await _vault.detectEmailFromCredentialOrLog(currentCred);
        }
      } catch (_) {}

      final now = DateTime.now().toUtc();
      final existingIdx = profiles.indexWhere(
        (e) =>
            e.credentialPayload == currentCred ||
            (email.isNotEmpty && e.email.toLowerCase() == email.toLowerCase()),
      );

      late AccountProfile saved;
      if (existingIdx >= 0) {
        final prev = profiles[existingIdx];
        saved = prev.copyWith(
          email: email.isNotEmpty ? email : prev.email,
          label: label.isNotEmpty ? label : prev.label,
          tier: tier.isNotEmpty ? tier : prev.tier,
          isActive: true,
          hasCredential: true,
          credentialPayload: currentCred,
          quota: quota ?? prev.quota,
          clearError: true,
          updatedAt: now,
        );
        profiles = [
          for (var i = 0; i < profiles.length; i++)
            i == existingIdx ? saved : profiles[i].copyWith(isActive: false),
        ];
      } else {
        saved = AccountProfile(
          id: now.microsecondsSinceEpoch.toString(),
          email:
              email.isNotEmpty ? email : 'gemini-account-${profiles.length + 1}',
          label: label.isNotEmpty ? label : 'Gemini Pro #${profiles.length + 1}',
          tier: tier,
          isActive: true,
          hasCredential: true,
          credentialPayload: currentCred,
          quota: quota,
          updatedAt: now,
        );
        profiles = [
          for (final item in profiles) item.copyWith(isActive: false),
          saved,
        ];
      }
      await _vault.saveProfiles(profiles);
      return saved;
    });
  }

  Future<AccountProfile> loginNewAccount({
    String label = '',
    String tier = 'Gemini Pro',
  }) {
    return _serialized(() async {
      final cliPath = await _envService.requireCliPath();
      final previousCred = await _vault.readSystemActiveCredential();
      var profiles = await _vault.loadProfiles();
      if (previousCred != null &&
          previousCred.isNotEmpty &&
          !profiles.any((e) => e.credentialPayload == previousCred)) {
        final prevEmail =
            await _vault.detectEmailFromCredentialOrLog(previousCred);
        profiles = [
          ...profiles,
          AccountProfile(
            id: '${DateTime.now().microsecondsSinceEpoch}_prev',
            email: prevEmail.isNotEmpty ? prevEmail : '原登录账号',
            label: '原账号备份',
            tier: 'Gemini Pro',
            isActive: false,
            hasCredential: true,
            credentialPayload: previousCred,
            updatedAt: DateTime.now().toUtc(),
          ),
        ];
        await _vault.saveProfiles(profiles);
      }

      await _vault.clearSystemActiveCredential();
      final loginRes = await Process.run(
        cliPath,
        ['acp', '--login'],
        environment: await _envService.buildCliEnv(),
      );

      final newCred = await _vault.readSystemActiveCredential();
      if (loginRes.exitCode != 0 || newCred == null || newCred.isEmpty) {
        if (previousCred != null && previousCred.isNotEmpty) {
          await _vault.writeSystemActiveCredential(previousCred);
        }
        final errDetail = loginRes.stderr.toString().trim();
        throw StateError(
          errDetail.isNotEmpty ? '登录未完成: $errDetail' : 'Google OAuth 登录已取消或未获取到凭据',
        );
      }

      QuotaSummary? quota;
      try {
        quota = await fetchActiveCliQuota();
      } catch (_) {}
      final email = await _vault.detectEmailFromCredentialOrLog(newCred);
      final now = DateTime.now().toUtc();

      profiles = await _vault.loadProfiles();
      final existingIdx = profiles.indexWhere(
        (e) =>
            e.credentialPayload == newCred ||
            (email.isNotEmpty && e.email.toLowerCase() == email.toLowerCase()),
      );

      late AccountProfile saved;
      if (existingIdx >= 0) {
        final prev = profiles[existingIdx];
        saved = prev.copyWith(
          email: email.isNotEmpty ? email : prev.email,
          label: label.isNotEmpty ? label : prev.label,
          tier: tier,
          isActive: true,
          hasCredential: true,
          credentialPayload: newCred,
          quota: quota ?? prev.quota,
          clearError: true,
          updatedAt: now,
        );
        profiles = [
          for (var i = 0; i < profiles.length; i++)
            i == existingIdx ? saved : profiles[i].copyWith(isActive: false),
        ];
      } else {
        saved = AccountProfile(
          id: now.microsecondsSinceEpoch.toString(),
          email: email.isNotEmpty ? email : 'gemini-pro-${profiles.length + 1}',
          label: label.isNotEmpty ? label : 'Gemini Pro #${profiles.length + 1}',
          tier: tier,
          isActive: true,
          hasCredential: true,
          credentialPayload: newCred,
          quota: quota,
          updatedAt: now,
        );
        profiles = [
          for (final item in profiles) item.copyWith(isActive: false),
          saved,
        ];
      }

      await _vault.saveProfiles(profiles);
      return saved;
    });
  }

  Future<AccountProfile> switchAccount(String accountId) {
    return _serialized(() async {
      if (_hasActiveRuns()) {
        throw StateError('当前有正在执行的对话任务，请等待完成或先中止后再切换账号');
      }
      var profiles = await _vault.loadProfiles();
      final idx = profiles.indexWhere((e) => e.id == accountId);
      if (idx < 0) throw StateError('找不到指定账号档案');
      final target = profiles[idx];
      final payload = target.credentialPayload;
      if (payload == null || payload.isEmpty) {
        throw StateError('该账号缺少本地凭据快照，请重新登录');
      }

      final ok = await _vault.writeSystemActiveCredential(payload);
      if (!ok) throw StateError('写入系统钥匙串失败');

      QuotaSummary? quota = target.quota;
      String? lastError;
      var resolvedEmail = target.email;
      try {
        quota = await fetchActiveCliQuota();
        final detected = await _vault.detectEmailFromCredentialOrLog(payload);
        if (detected.isNotEmpty) resolvedEmail = detected;
      } catch (e) {
        lastError = e.toString();
      }

      final updated = target.copyWith(
        email: resolvedEmail,
        isActive: true,
        quota: quota,
        lastError: lastError,
        clearError: lastError == null,
        updatedAt: DateTime.now().toUtc(),
      );

      profiles = [
        for (var i = 0; i < profiles.length; i++)
          i == idx ? updated : profiles[i].copyWith(isActive: false),
      ];
      await _vault.saveProfiles(profiles);
      return updated;
    });
  }

  Future<void> updateAccountLabel(
    String accountId,
    String label, {
    String? tier,
  }) {
    return _serialized(() async {
      final profiles = await _vault.loadProfiles();
      final updated = profiles.map((item) {
        if (item.id != accountId) return item;
        return item.copyWith(
          label: label,
          tier: tier ?? item.tier,
          updatedAt: DateTime.now().toUtc(),
        );
      }).toList();
      await _vault.saveProfiles(updated);
    });
  }

  Future<void> deleteAccount(String accountId) {
    return _serialized(() async {
      final profiles = await _vault.loadProfiles();
      profiles.removeWhere((e) => e.id == accountId);
      await _vault.saveProfiles(profiles);
    });
  }

  Future<AccountProfile> refreshAccountQuota(String accountId) {
    return _serialized(() async {
      var profiles = await _vault.loadProfiles();
      final idx = profiles.indexWhere((e) => e.id == accountId);
      if (idx < 0) throw StateError('账号不存在');
      final target = profiles[idx];
      final previousCred = await _vault.readSystemActiveCredential();

      final needRestore = target.credentialPayload != null &&
          target.credentialPayload!.isNotEmpty &&
          target.credentialPayload != previousCred;

      if (needRestore && _hasActiveRuns()) {
        throw StateError('正在执行对话任务，暂无法临时切换检测非活跃账号额度');
      }

      try {
        if (needRestore) {
          await _vault.writeSystemActiveCredential(target.credentialPayload!);
        }
        final quota = await fetchActiveCliQuota();
        final detected =
            await _vault.detectEmailFromCredentialOrLog(target.credentialPayload);
        final updated = target.copyWith(
          email: detected.isNotEmpty ? detected : target.email,
          quota: quota,
          clearError: true,
          updatedAt: DateTime.now().toUtc(),
        );
        profiles[idx] = updated;
        await _vault.saveProfiles(profiles);
        return updated;
      } catch (e) {
        final failed = target.copyWith(
          lastError: e.toString(),
          updatedAt: DateTime.now().toUtc(),
        );
        profiles[idx] = failed;
        await _vault.saveProfiles(profiles);
        return failed;
      } finally {
        if (needRestore && previousCred != null && previousCred.isNotEmpty) {
          await _vault.writeSystemActiveCredential(previousCred);
        }
      }
    });
  }

  Future<List<AccountProfile>> refreshAllQuotas() {
    return _serialized(() async {
      if (_hasActiveRuns()) {
        throw StateError('正在执行对话任务，请待完成后再批量刷新全部账号额度');
      }
      final profiles = await _vault.loadProfiles();
      if (profiles.isEmpty) return profiles;

      final previousCred = await _vault.readSystemActiveCredential();
      final result = <AccountProfile>[];
      try {
        for (final profile in profiles) {
          final cred = profile.credentialPayload;
          if (cred == null || cred.isEmpty) {
            result.add(profile.copyWith(lastError: '缺少凭据'));
            continue;
          }
          try {
            await _vault.writeSystemActiveCredential(cred);
            final quota = await fetchActiveCliQuota();
            final detected = await _vault.detectEmailFromCredentialOrLog(cred);
            result.add(profile.copyWith(
              email: detected.isNotEmpty ? detected : profile.email,
              quota: quota,
              clearError: true,
              updatedAt: DateTime.now().toUtc(),
            ));
          } catch (e) {
            result.add(profile.copyWith(
              lastError: e.toString(),
              updatedAt: DateTime.now().toUtc(),
            ));
          }
        }
      } finally {
        if (previousCred != null && previousCred.isNotEmpty) {
          await _vault.writeSystemActiveCredential(previousCred);
        }
      }
      await _vault.saveProfiles(result);
      return result;
    });
  }

  Future<AccountProfile?> switchToBestAccount() async {
    final refreshed = await refreshAllQuotas();
    final candidates = refreshed
        .where(
            (e) => (e.credentialPayload?.isNotEmpty ?? false) && e.quota != null)
        .toList();
    if (candidates.isEmpty) return null;
    candidates.sort((a, b) => (b.quota?.availabilityScore ?? 0)
        .compareTo(a.quota?.availabilityScore ?? 0));
    return switchAccount(candidates.first.id);
  }

  Future<QuotaSummary> fetchActiveCliQuota() async {
    final cliPath = await _envService.requireCliPath();
    final res = await Process.run(
      cliPath,
      ['usage', '--json'],
      environment: await _envService.buildCliEnv(),
    );
    final rawOut = res.stdout.toString().trim();
    if (res.exitCode != 0 || rawOut.isEmpty) {
      final err = res.stderr.toString().trim();
      throw StateError(err.isNotEmpty ? err : '获取账号配额失败 (exit ${res.exitCode})');
    }
    final jsonLine = rawOut
        .split(RegExp(r'\r?\n'))
        .firstWhere((l) => l.trim().startsWith('{'), orElse: () => rawOut);
    final map = jsonDecode(jsonLine) as Map<String, dynamic>;
    if (map['status'] != 'SUCCESS') {
      throw StateError(map['error']?.toString() ?? '获取配额失败');
    }
    return QuotaSummary.fromCliUsageJson(map);
  }

  Future<String> detectActiveAccountEmail() async {
    final cred = await _vault.readSystemActiveCredential();
    if (cred == null) return '';
    return _vault.detectEmailFromCredentialOrLog(cred);
  }
}
