import 'package:flutter/foundation.dart';

import '../models/account_profile.dart';
import '../services/antigravity_client.dart';

/// 管理多 Gemini Pro 会员账号池状态、账号切换与额度检测。
class AccountPoolState extends ChangeNotifier {
  List<AccountProfile> accounts = const [];
  bool busy = false;

  AccountProfile? get activeAccount {
    for (final acc in accounts) {
      if (acc.isActive) return acc;
    }
    return null;
  }

  Future<void> refresh(AntigravityClient? client) async {
    if (client == null) return;
    accounts = await client.listAccounts();
    notifyListeners();
  }

  Future<void> runBusy(Future<void> Function() task) async {
    busy = true;
    notifyListeners();
    try {
      await task();
    } finally {
      busy = false;
      notifyListeners();
    }
  }

  Future<void> saveCurrent(
    AntigravityClient client, {
    String label = '',
    String tier = 'Gemini Pro',
  }) async {
    await runBusy(() async {
      await client.saveCurrentAccount(label: label, tier: tier);
      accounts = await client.listAccounts();
    });
  }

  Future<void> loginNew(
    AntigravityClient client, {
    String label = '',
    String tier = 'Gemini Pro',
  }) async {
    await runBusy(() async {
      await client.loginNewAccount(label: label, tier: tier);
      accounts = await client.listAccounts();
    });
  }

  Future<void> switchAccount(
    AntigravityClient client,
    String accountId,
  ) async {
    await runBusy(() async {
      await client.switchAccount(accountId);
      accounts = await client.listAccounts();
    });
  }

  Future<void> switchToBest(AntigravityClient client) async {
    await runBusy(() async {
      await client.switchToBestAccount();
      accounts = await client.listAccounts();
    });
  }

  Future<void> refreshOneQuota(
    AntigravityClient client,
    String accountId,
  ) async {
    await runBusy(() async {
      await client.refreshAccountQuota(accountId);
      accounts = await client.listAccounts();
    });
  }

  Future<void> refreshAllQuotas(AntigravityClient client) async {
    await runBusy(() async {
      accounts = await client.refreshAllQuotas();
    });
  }
}
