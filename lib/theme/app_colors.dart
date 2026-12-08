import 'package:flutter/material.dart';

/// 全局唯一颜色定义中心，项目其余文件均从本类或 Theme ColorScheme 读取颜色。
class AppColors {
  const AppColors._();

  // 糖葫芦品牌核心色
  static const Color coralRed = Color(0xFFF05454);
  static const Color coralGlow = Color(0xFFFF7582);
  static const Color orbitalGold = Color(0xFFF5B971);
  static const Color amberDeep = Color(0xFFD97706);
  static const Color mintTeal = Color(0xFF3FD4A7);
  static const Color tealDeep = Color(0xFF0D9488);
  static const Color dangerRed = Color(0xFFEF4444);
  static const Color warningOrange = Color(0xFFF59E0B);

  // 深空暗夜主题表面色
  static const Color spaceNavy = Color(0xFF101522);
  static const Color spaceCard = Color(0xFF182032);
  static const Color spaceElevated = Color(0xFF212B42);
  static const Color spaceBorder = Color(0xFF2B3854);
  static const Color workbenchSidebar = Color(0xFF131A29);
  static const Color workbenchToolbar = Color(0xFF151D2E);
  static const Color workbenchStatusBar = Color(0xFF0C101B);
  static const Color workbenchHover = Color(0xFF1D263B);

  // 代码块终端色
  static const Color codeBlockBg = Color(0xFF0B0F19);
  static const Color codeBlockHeaderBg = Color(0xFF151C2C);
  static const Color codeBlockFallbackBg = Color(0xFF0D1117);
  static const Color codeTextLight = Color(0xFFE2E8F0);

  // 浅色主题表面色
  static const Color lightBackground = Color(0xFFF6F7FB);
  static const Color lightSurface = Color(0xFFFFFFFF);
  static const Color lightCardBorder = Color(0xFFE5E7EB);
  static const Color lightInputFill = Color(0xFFF1F5F9);
  static const Color lightInputBorder = Color(0xFFE2E8F0);
  static const Color lightTextPrimary = Color(0xFF111827);
  static const Color lightWorkbenchSidebar = Color(0xFFF8FAFC);
  static const Color lightWorkbenchStatusBar = Color(0xFFEFF2F7);

  // 通用透明与中性色
  static const Color pureWhite = Colors.white;
  static const Color white70 = Colors.white70;
  static const Color white60 = Colors.white60;
  static const Color white12 = Colors.white12;
  static const Color pureBlack = Colors.black;
  static const Color transparent = Colors.transparent;
}
