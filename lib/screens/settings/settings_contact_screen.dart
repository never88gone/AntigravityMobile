import 'package:flutter/material.dart';

import '../../widgets/contact_links_card.dart';

/// 设置子页面：独立官方联系方式页面（官网、邮箱、Telegram 频道）。
class SettingsContactScreen extends StatelessWidget {
  const SettingsContactScreen({super.key});

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('联系方式')),
      body: ListView(
        padding: const EdgeInsets.all(16),
        children: const [
          ContactLinksCard(),
        ],
      ),
    );
  }
}
