import 'package:flutter/material.dart';

import '../state/app_controller.dart';
import '../theme/app_colors.dart';
import 'accounts_screen.dart';
import 'chat_screen.dart';
import 'settings_hosts_screen.dart';
import 'settings_screen.dart';
import 'workspace_screen.dart';

class HomeShell extends StatefulWidget {
  const HomeShell({super.key, required this.controller});

  final AppController controller;

  @override
  State<HomeShell> createState() => _HomeShellState();
}

class _HomeShellState extends State<HomeShell> {
  int _selectedIndex = 0;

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
                      width: 88,
                      height: 88,
                    ),
                  ),
                  const SizedBox(height: 18),
                  const Text(
                    '糖葫芦重力',
                    style: TextStyle(fontSize: 20, fontWeight: FontWeight.bold),
                  ),
                  const SizedBox(height: 14),
                  const SizedBox(
                    width: 24,
                    height: 24,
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
          return Scaffold(
            body: SafeArea(
              child: Row(
                children: [
                  NavigationRail(
                    selectedIndex: _selectedIndex,
                    onDestinationSelected: (idx) =>
                        setState(() => _selectedIndex = idx),
                    labelType: NavigationRailLabelType.all,
                    leading: Padding(
                      padding: const EdgeInsets.symmetric(vertical: 12),
                      child: ClipRRect(
                        borderRadius: BorderRadius.circular(12),
                        child: Image.asset(
                          'assets/branding/app_icon_1024.png',
                          width: 40,
                          height: 40,
                        ),
                      ),
                    ),
                    destinations: const [
                      NavigationRailDestination(
                        icon: Icon(Icons.chat_bubble_outline_rounded),
                        selectedIcon: Icon(
                          Icons.chat_bubble_rounded,
                          color: AppColors.coralRed,
                        ),
                        label: Text('对话台'),
                      ),
                      NavigationRailDestination(
                        icon: Icon(Icons.switch_account_outlined),
                        selectedIcon: Icon(
                          Icons.switch_account_rounded,
                          color: AppColors.coralRed,
                        ),
                        label: Text('会员池'),
                      ),
                      NavigationRailDestination(
                        icon: Icon(Icons.folder_copy_outlined),
                        selectedIcon: Icon(
                          Icons.folder_copy_rounded,
                          color: AppColors.coralRed,
                        ),
                        label: Text('工作区'),
                      ),
                      NavigationRailDestination(
                        icon: Icon(Icons.settings_ethernet_rounded),
                        selectedIcon: Icon(
                          Icons.settings_ethernet_rounded,
                          color: AppColors.coralRed,
                        ),
                        label: Text('主机'),
                      ),
                      NavigationRailDestination(
                        icon: Icon(Icons.settings_outlined),
                        selectedIcon: Icon(
                          Icons.settings_rounded,
                          color: AppColors.coralRed,
                        ),
                        label: Text('设置'),
                      ),
                    ],
                  ),
                  const VerticalDivider(width: 1),
                  Expanded(
                    child: IndexedStack(
                      index: _selectedIndex,
                      children: pages,
                    ),
                  ),
                ],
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
            destinations: const [
              NavigationDestination(
                icon: Icon(Icons.chat_bubble_outline_rounded),
                selectedIcon:
                    Icon(Icons.chat_bubble_rounded, color: AppColors.coralRed),
                label: '对话台',
              ),
              NavigationDestination(
                icon: Icon(Icons.switch_account_outlined),
                selectedIcon: Icon(Icons.switch_account_rounded,
                    color: AppColors.coralRed),
                label: '会员池',
              ),
              NavigationDestination(
                icon: Icon(Icons.folder_copy_outlined),
                selectedIcon:
                    Icon(Icons.folder_copy_rounded, color: AppColors.coralRed),
                label: '工作区',
              ),
              NavigationDestination(
                icon: Icon(Icons.settings_ethernet_rounded),
                selectedIcon: Icon(Icons.settings_ethernet_rounded,
                    color: AppColors.coralRed),
                label: '主机',
              ),
              NavigationDestination(
                icon: Icon(Icons.settings_outlined),
                selectedIcon:
                    Icon(Icons.settings_rounded, color: AppColors.coralRed),
                label: '设置',
              ),
            ],
          ),
        );
      },
    );
  }
}
