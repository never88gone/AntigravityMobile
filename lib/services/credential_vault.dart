import 'dart:convert';
import 'dart:io';
import 'dart:math';

import 'package:crypto/crypto.dart';
import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';

import '../models/account_profile.dart';

/// 负责桌面端多 Gemini Pro 会员凭据的本地安全保管与系统钥匙串读写。
class CredentialVault {
  CredentialVault({this.overrideSupportDir});

  final Directory? overrideSupportDir;
  static const String _serviceName = 'gemini';
  static const String _accountName = 'antigravity';

  Future<Directory> _supportDir() async {
    if (overrideSupportDir != null) {
      if (!await overrideSupportDir!.exists()) {
        await overrideSupportDir!.create(recursive: true);
      }
      return overrideSupportDir!;
    }
    final dir = await getApplicationSupportDirectory();
    if (!await dir.exists()) {
      await dir.create(recursive: true);
    }
    return dir;
  }

  Future<File> _vaultFile() async {
    final dir = await _supportDir();
    return File(p.join(dir.path, 'account_vault_v1.enc'));
  }

  Future<File> _keyFile() async {
    final dir = await _supportDir();
    return File(p.join(dir.path, '.vault_key'));
  }

  Future<List<int>> _getOrCreateMasterKey() async {
    final kf = await _keyFile();
    if (await kf.exists()) {
      final raw = (await kf.readAsString()).trim();
      if (raw.isNotEmpty) {
        return base64Decode(raw);
      }
    }
    final rng = Random.secure();
    final key = List<int>.generate(32, (_) => rng.nextInt(256));
    await kf.writeAsString(base64Encode(key), flush: true);
    if (!Platform.isWindows) {
      await Process.run('chmod', ['600', kf.path]);
    }
    return key;
  }

  /// 使用基于 SHA-256 密钥流的轻量化加密保护落盘账号快照，确保磁盘非明文存储
  String _xorStreamCipher(List<int> data, List<int> key, List<int> nonce) {
    final out = List<int>.filled(data.length, 0);
    var counter = 0;
    var offset = 0;
    while (offset < data.length) {
      final blockInput = <int>[...key, ...nonce, counter & 0xff, (counter >> 8) & 0xff];
      final digest = sha256.convert(blockInput).bytes;
      for (var i = 0; i < digest.length && offset < data.length; i++, offset++) {
        out[offset] = data[offset] ^ digest[i];
      }
      counter++;
    }
    return base64Encode([...nonce, ...out]);
  }

  List<int> _xorStreamDecipher(String encoded, List<int> key) {
    final raw = base64Decode(encoded);
    if (raw.length < 16) {
      throw const FormatException('Invalid vault payload');
    }
    final nonce = raw.sublist(0, 16);
    final cipher = raw.sublist(16);
    final out = List<int>.filled(cipher.length, 0);
    var counter = 0;
    var offset = 0;
    while (offset < cipher.length) {
      final blockInput = <int>[...key, ...nonce, counter & 0xff, (counter >> 8) & 0xff];
      final digest = sha256.convert(blockInput).bytes;
      for (var i = 0; i < digest.length && offset < cipher.length; i++, offset++) {
        out[offset] = cipher[offset] ^ digest[i];
      }
      counter++;
    }
    return out;
  }

  Future<List<AccountProfile>> loadProfiles() async {
    final vf = await _vaultFile();
    if (!await vf.exists()) return [];
    try {
      final content = (await vf.readAsString()).trim();
      if (content.isEmpty) return [];
      final key = await _getOrCreateMasterKey();
      final bytes = _xorStreamDecipher(content, key);
      final jsonText = utf8.decode(bytes);
      return AccountProfile.decodeList(jsonText);
    } catch (_) {
      return [];
    }
  }

  Future<void> saveProfiles(List<AccountProfile> profiles) async {
    final vf = await _vaultFile();
    final key = await _getOrCreateMasterKey();
    final rng = Random.secure();
    final nonce = List<int>.generate(16, (_) => rng.nextInt(256));
    final plain = utf8.encode(AccountProfile.encodeList(profiles));
    final encrypted = _xorStreamCipher(plain, key, nonce);
    await vf.writeAsString(encrypted, flush: true);
    if (!Platform.isWindows) {
      await Process.run('chmod', ['600', vf.path]);
    }
  }

  /// 从操作系统安全钥匙串读取当前 `agy` 活跃凭据载荷
  Future<String?> readSystemActiveCredential() async {
    if (Platform.isMacOS) {
      final res = await Process.run(
        'security',
        ['find-generic-password', '-s', _serviceName, '-a', _accountName, '-w'],
      );
      if (res.exitCode == 0) {
        final val = res.stdout.toString().trim();
        return val.isEmpty ? null : val;
      }
      return null;
    }

    if (Platform.isWindows) {
      // 通过 PowerShell 读取 Windows Credential Manager 中的通用凭据
      const psScript = r'''
$ErrorActionPreference = 'Stop'
Add-Type -TypeDefinition @"
using System;
using System.Runtime.InteropServices;
using System.Text;
public class CredHelper {
    [StructLayout(LayoutKind.Sequential, CharSet = CharSet.Unicode)]
    public struct CREDENTIAL {
        public uint Flags;
        public uint Type;
        public string TargetName;
        public string Comment;
        public long LastWritten;
        public uint CredentialBlobSize;
        public IntPtr CredentialBlob;
        public uint Persist;
        public uint AttributeCount;
        public IntPtr Attributes;
        public string TargetAlias;
        public string UserName;
    }
    [DllImport("advapi32.dll", SetLastError = true, CharSet = CharSet.Unicode)]
    public static extern bool CredRead(string target, uint type, int flags, out IntPtr credential);
    [DllImport("advapi32.dll", SetLastError = true)]
    public static extern void CredFree(IntPtr cred);
    public static string ReadSecret(string target) {
        IntPtr ptr;
        if (!CredRead(target, 1, 0, out ptr)) return "";
        try {
            CREDENTIAL cred = (CREDENTIAL)Marshal.PtrToStructure(ptr, typeof(CREDENTIAL));
            if (cred.CredentialBlobSize == 0 || cred.CredentialBlob == IntPtr.Zero) return "";
            byte[] bytes = new byte[cred.CredentialBlobSize];
            Marshal.Copy(cred.CredentialBlob, bytes, 0, (int)cred.CredentialBlobSize);
            return Encoding.UTF8.GetString(bytes);
        } finally {
            CredFree(ptr);
        }
    }
}
"@
[CredHelper]::ReadSecret("gemini")
''';
      final res = await Process.run(
        'powershell',
        ['-NoProfile', '-NonInteractive', '-Command', psScript],
      );
      if (res.exitCode == 0) {
        final val = res.stdout.toString().trim();
        return val.isEmpty ? null : val;
      }
      return null;
    }

    return null;
  }

  /// 将指定凭据写回操作系统钥匙串以实现秒级账号切换
  Future<bool> writeSystemActiveCredential(String credentialPayload) async {
    if (Platform.isMacOS) {
      final res = await Process.run(
        'security',
        [
          'add-generic-password',
          '-U',
          '-s',
          _serviceName,
          '-a',
          _accountName,
          '-w',
          credentialPayload,
        ],
      );
      return res.exitCode == 0;
    }

    if (Platform.isWindows) {
      final b64 = base64Encode(utf8.encode(credentialPayload));
      final psScript = '''
\$ErrorActionPreference = 'Stop'
\$secret = [System.Text.Encoding]::UTF8.GetString([System.Convert]::FromBase64String('$b64'))
Add-Type -TypeDefinition @"
using System;
using System.Runtime.InteropServices;
using System.Text;
public class CredWriter {
    [StructLayout(LayoutKind.Sequential, CharSet = CharSet.Unicode)]
    public struct CREDENTIAL {
        public uint Flags;
        public uint Type;
        public string TargetName;
        public string Comment;
        public long LastWritten;
        public uint CredentialBlobSize;
        public IntPtr CredentialBlob;
        public uint Persist;
        public uint AttributeCount;
        public IntPtr Attributes;
        public string TargetAlias;
        public string UserName;
    }
    [DllImport("advapi32.dll", SetLastError = true, CharSet = CharSet.Unicode)]
    public static extern bool CredWrite(ref CREDENTIAL userCredential, uint flags);
    public static bool WriteSecret(string target, string user, string secret) {
        byte[] bytes = Encoding.UTF8.GetBytes(secret);
        IntPtr blob = Marshal.AllocHGlobal(bytes.Length);
        Marshal.Copy(bytes, 0, blob, bytes.Length);
        try {
            CREDENTIAL cred = new CREDENTIAL();
            cred.Type = 1;
            cred.TargetName = target;
            cred.UserName = user;
            cred.CredentialBlobSize = (uint)bytes.Length;
            cred.CredentialBlob = blob;
            cred.Persist = 2;
            return CredWrite(ref cred, 0);
        } finally {
            Marshal.FreeHGlobal(blob);
        }
    }
}
"@
[CredWriter]::WriteSecret("gemini", "antigravity", \$secret)
''';
      final res = await Process.run(
        'powershell',
        ['-NoProfile', '-NonInteractive', '-Command', psScript],
      );
      return res.exitCode == 0 && res.stdout.toString().trim().toLowerCase() == 'true';
    }

    return false;
  }

  /// 清除当前活跃凭据（用于触发全新 Google OAuth 登录）
  Future<void> clearSystemActiveCredential() async {
    if (Platform.isMacOS) {
      await Process.run(
        'security',
        ['delete-generic-password', '-s', _serviceName, '-a', _accountName],
      );
    } else if (Platform.isWindows) {
      await Process.run('cmdkey', ['/delete:gemini']);
    }
  }

  /// 尝试从凭据载荷或最新 CLI 日志中提取当前账号邮箱
  Future<String> detectEmailFromCredentialOrLog(String? payload) async {
    if (payload != null && payload.isNotEmpty) {
      final parsed = _extractEmailFromRawPayload(payload);
      if (parsed.isNotEmpty) return parsed;
    }

    // 回退从 ~/.gemini/antigravity-cli/cli.log 读取最近一次 OAuth applyAuthResult
    final home = Platform.environment['HOME'] ?? Platform.environment['USERPROFILE'] ?? '';
    if (home.isNotEmpty) {
      final logFile = File(p.join(home, '.gemini', 'antigravity-cli', 'cli.log'));
      if (await logFile.exists()) {
        try {
          final lines = await logFile.readAsLines();
          for (final line in lines.reversed) {
            final match = RegExp(r'applyAuthResult:\s*email=([^\s,]+)').firstMatch(line);
            if (match != null && match.group(1) != null && match.group(1)!.isNotEmpty) {
              return match.group(1)!;
            }
          }
        } catch (_) {}
      }
    }
    return '';
  }

  String _extractEmailFromRawPayload(String raw) {
    try {
      final trimmed = raw.trim();
      if (trimmed.startsWith('{')) {
        final map = jsonDecode(trimmed) as Map<String, dynamic>;
        for (final key in ['email', 'account_email', 'user_email', 'account']) {
          final v = map[key]?.toString() ?? '';
          if (v.contains('@')) return v;
        }
        final idToken = map['id_token']?.toString() ?? '';
        if (idToken.split('.').length == 3) {
          final email = _extractEmailFromJwt(idToken);
          if (email.isNotEmpty) return email;
        }
      }
      final emailMatch =
          RegExp(r'[A-Za-z0-9._%+-]+@[A-Za-z0-9.-]+\.[A-Za-z]{2,}').firstMatch(trimmed);
      return emailMatch?.group(0) ?? '';
    } catch (_) {
      return '';
    }
  }

  String _extractEmailFromJwt(String jwt) {
    try {
      final parts = jwt.split('.');
      if (parts.length != 3) return '';
      var payload = parts[1].replaceAll('-', '+').replaceAll('_', '/');
      while (payload.length % 4 != 0) {
        payload += '=';
      }
      final decoded = jsonDecode(utf8.decode(base64Decode(payload))) as Map<String, dynamic>;
      return decoded['email']?.toString() ?? '';
    } catch (_) {
      return '';
    }
  }
}
