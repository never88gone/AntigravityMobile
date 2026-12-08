import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';

/// macOS 原生文件/目录选择与 Security-Scoped Bookmark 持久化服务，同时兼容 Mac App Store 沙盒与 DMG 版。
class MacosBookmarkService {
  static const MethodChannel _channel =
      MethodChannel('com.never88gone.antigravitymobile/sandbox_bookmark');

  bool get _isSupported => !kIsWeb && Platform.isMacOS;

  Future<bool> isSandboxed() async {
    if (!_isSupported) return false;
    try {
      return await _channel.invokeMethod<bool>('isSandboxed') ?? false;
    } catch (_) {
      return false;
    }
  }

  Future<String?> pickDirectoryAndBookmark({
    String? initialDirectory,
    String title = '选择目录并授权访问',
  }) async {
    if (!_isSupported) return null;
    try {
      return await _channel.invokeMethod<String>('pickAndBookmark', {
        'canChooseDirectories': true,
        'canChooseFiles': false,
        'initialDirectory': initialDirectory ?? '',
        'title': title,
      });
    } catch (_) {
      return null;
    }
  }

  Future<String?> pickExecutableAndBookmark({
    String? initialDirectory,
    String title = '选择 agy 可执行文件',
  }) async {
    if (!_isSupported) return null;
    try {
      return await _channel.invokeMethod<String>('pickAndBookmark', {
        'canChooseDirectories': true,
        'canChooseFiles': true,
        'initialDirectory': initialDirectory ?? '',
        'title': title,
      });
    } catch (_) {
      return null;
    }
  }
}
