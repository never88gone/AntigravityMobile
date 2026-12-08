import 'package:flutter/material.dart';

import '../../state/app_controller.dart';
import '../../widgets/cli_path_picker_card.dart';

/// 设置子页面：本机 Antigravity CLI (`agy`) 目录扫描、系统路径选择与沙盒书签授权。
class SettingsCliPathScreen extends StatelessWidget {
  const SettingsCliPathScreen({
    super.key,
    required this.controller,
  });

  final AppController controller;

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('本地 Antigravity CLI 目录')),
      body: ListenableBuilder(
        listenable: controller,
        builder: (context, _) {
          return ListView(
            padding: const EdgeInsets.all(16),
            children: [
              CliPathPickerCard(controller: controller),
            ],
          );
        },
      ),
    );
  }
}
