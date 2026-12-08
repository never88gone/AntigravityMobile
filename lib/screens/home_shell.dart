import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../state/app_controller.dart';
import '../theme/app_colors.dart';
import 'accounts_screen.dart';
import 'chat_screen.dart';
import 'settings_hosts_screen.dart';
import 'settings_screen.dart';
import 'workspace_screen.dart';

/// 应用顶层导航壳层：宽屏桌面渲染紧凑 IDE 活动栏并接入快捷键，窄屏移动端渲染底部导航栏。
class HomeShell extends StatefulWidget {
  const HomeShell({super.key, required this.controller});

  final AppController controller;

  @override
  State<HomeShell> createState() => _HomeShellState();
}

class _HomeShellState extends State<HomeShell> {
  int _selectedIndex = 0;

  static const _navItems = <({IconData icon, IconData selectedIcon, String label})>[
    (
      icon: Icons.chat_bubble_outline_rounded,
      selectedIcon: Icons.chat_bubble_rounded,
      label: '工作台',
    ),
    (
      icon: Icons.switch_account_outlined,
      selectedIcon: Icons.switch_account_rounded,
      label: '会员池',
    ),
    (
      icon: Icons.folder_copy_outlined,
      selectedIcon: Icons.folder_copy_rounded,
      label: '工作区',
    ),
    (
      icon: Icons.settings_ethernet_rounded,
      selectedIcon: Icons.settings_ethernet_rounded,
      label: '主机',
    ),
    (
      icon: Icons.settings_outlined,
      selectedIcon: Icons.settings_rounded,
      label: '设置',
    ),
  ];

  @override
  Widget build(BuildContext context) {
    final ctrl = widget.controller;

    return ListenableBuilder(
      listenable: ctrl,
      builder: (context, _) {
        if (ctrl.initializing) {
          return Scaffold(
            body: Center(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  ClipRRect(
                    borderRadius: BorderRadius.circular(24),
                    child: Image.asset(
                      'assets/branding/app_icon_1024.png',
                      width: 84,
                      height: 84,
                    ),
                  ),
                  const SizedBox(height: 16),
                  const Text(
                    '糖葫芦重力',
                    style: TextStyle(fontSize: 19, fontWeight: FontWeight.bold),
                  ),
                  const SizedBox(height: 12),
                  const SizedBox(
                    width: 22,
                    height: 22,
                    child: CircularProgressIndicator(strokeWidth: 2.5),
                  ),
                ],
              ),
            ),
          );
        }

        final pages = <Widget>[
          ChatScreen(
            controller: ctrl,
            onJumpToHosts: () => setState(() => _selectedIndex = 3),
          ),
          AccountsScreen(controller: ctrl),
          WorkspaceScreen(
            controller: ctrl,
            onResumeToChat: () => setState(() => _selectedIndex = 0),
          ),
          SettingsHostsScreen(controller: ctrl),
          SettingsScreen(controller: ctrl),
        ];

        final isWide = MediaQuery.sizeOf(context).width >= 880;
        if (isWide) {
          return CallbackShortcuts(
            bindings: {
              const SingleActivator(LogicalKeyboardKey.keyN, meta: true): () {
                setState(() => _selectedIndex = 0);
                if (!ctrl.isSending) ctrl.startNewConversation();
              },
              const SingleActivator(LogicalKeyboardKey.keyB, meta: true): () {
                setState(() => _selectedIndex = 0);
                ctrl.workbench.toggleLeftDock();
              },
              const SingleActivator(LogicalKeyboardKey.keyI, meta: true): () {
                setState(() => _selectedIndex = 0);
                ctrl.workbench.toggleRightInspector();
              },
              const SingleActivator(LogicalKeyboardKey.keyL, meta: true): () {
                setState(() => _selectedIndex = 0);
                ctrl.workbench.setRightTab(1);
              },
            },
            child: Focus(
              autofocus: true,
              child: Scaffold(
                body: SafeArea(
                  child: Row(
                    children: [
                      _buildActivityBar(context, ctrl),
                      Expanded(
                        child: IndexedStack(
                          index: _selectedIndex,
                          children: pages,
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ),
          );
        }

        return Scaffold(
          body: SafeArea(
            child: IndexedStack(
              index: _selectedIndex,
              children: pages,
            ),
          ),
          bottomNavigationBar: NavigationBar(
            selectedIndex: _selectedIndex,
            onDestinationSelected: (idx) =>
                setState(() => _selectedIndex = idx),
            destinations: _navItems
                .map(
                  (item) => NavigationDestination(
                    icon: Icon(item.icon),
                    selectedIcon:
                        Icon(item.selectedIcon, color: AppColors.coralRed),
                    label: item.label,
                  ),
                )
                .toList(),
          ),
        );
      },
    );
  }

  Widget _buildActivityBar(BuildContext context, AppController ctrl) {
    final theme = Theme.of(context);
    final isDark = theme.brightness == Brightness.dark;
    final cliOk = ctrl.hostStatus?.cliInstalled == true;
    final bridgeRunning = ctrl.bridgeServer?.isRunning == true;

    return Container(
      width: 58,
      decoration: BoxDecoration(
        color: isDark ? AppColors.workbenchStatusBar : AppColors.lightWorkbenchStatusBar,
        border: Border(
          right: BorderSide(color: theme.dividerColor.withValues(alpha: 0.45)),
        ),
      ),
      child: Column(
        children: [
          const SizedBox(height: 10),
          Tooltip(
            message: '糖葫芦重力 · Antigravity 桌面控制台',
            child: ClipRRect(
              borderRadius: BorderRadius.circular(10),
              child: Image.asset(
                'assets/branding/app_icon_1024.png',
                width: 32,
                height: 32,
              ),
            ),
          ),
          const SizedBox(height: 12),
          for (var i = 0; i < _navItems.length; i++)
            Padding(
              padding: const EdgeInsets.symmetric(vertical: 3),
              child: Tooltip(
                message: _navItems[i].label,
                child: InkWell(
                  onTap: () => setState(() => _selectedIndex = i),
                  borderRadius: BorderRadius.circular(10),
                  child: Container(
                    width: 44,
                    padding: const EdgeInsets.symmetric(vertical: 7),
                    decoration: BoxDecoration(
                      color: _selectedIndex == i
                          ? AppColors.coralRed.withValues(alpha: 0.16)
                          : AppColors.transparent,
                      borderRadius: BorderRadius.circular(10),
                      border: _selectedIndex == i
                          ? Border.all(
                              color: AppColors.coralRed.withValues(alpha: 0.4),
                            )
                          : null,
                    ),
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Icon(
                          _selectedIndex == i
                              ? _navItems[i].selectedIcon
                              : _navItems[i].icon,
                          size: 20,
                          color: _selectedIndex == i
                              ? AppColors.coralRed
                              : theme.colorScheme.onSurfaceVariant,
                        ),
                        const SizedBox(height: 2),
                        Text(
                          _navItems[i].label,
                          style: TextStyle(
                            fontSize: 9.5,
                            fontWeight: _selectedIndex == i
                                ? FontWeight.bold
                                : FontWeight.w500,
                            color: _selectedIndex == i
                                ? AppColors.coralRed
                                : theme.colorScheme.onSurfaceVariant,
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              ),
            ),
          const Spacer(),
          Tooltip(
            message: cliOk ? '本机 Antigravity CLI 已就绪' : '未定位 Antigravity CLI',
            child: Icon(
              Icons.terminal_rounded,
              size: 16,
              color: cliOk ? AppColors.mintTeal : AppColors.dangerRed,
            ),
          ),
          const SizedBox(height: 10),
          if (!ctrl.isUsingRemoteHost)
            Tooltip(
              message: bridgeRunning ? '手机遥控代理运行中' : '手机遥控代理已暂停',
              child: Icon(
                Icons.wifi_tethering_rounded,
                size: 16,
                color: bridgeRunning
                    ? AppColors.mintTeal
                    : theme.colorScheme.onSurfaceVariant,
              ),
            ),
          const SizedBox(height: 12),
        ],
      ),
    );
  }
}
