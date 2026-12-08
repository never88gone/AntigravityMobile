import 'package:flutter/material.dart';

import '../../state/app_controller.dart';
import '../../widgets/cli_settings_card.dart';

/// 设置子页面：Antigravity CLI 全局权限策略与沙盒运行参数配置。
class SettingsCliPolicyScreen extends StatelessWidget {
  const SettingsCliPolicyScreen({
    super.key,
    required this.controller,
  });

  final AppController controller;

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('CLI 运行策略')),
      body: ListenableBuilder(
        listenable: controller,
        builder: (context, _) {
          return ListView(
            padding: const EdgeInsets.all(16),
            children: [
              CliSettingsCard(controller: controller),
            ],
          );
        },
      ),
    );
  }
}
