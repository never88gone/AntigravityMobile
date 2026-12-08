import 'package:flutter/material.dart';

import '../../state/app_controller.dart';
import '../../theme/app_colors.dart';

/// 设置子页面：外观与主题模式切换。
class SettingsAppearanceScreen extends StatelessWidget {
  const SettingsAppearanceScreen({
    super.key,
    required this.controller,
  });

  final AppController controller;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);

    return Scaffold(
      appBar: AppBar(title: const Text('外观与主题')),
      body: ListenableBuilder(
        listenable: controller,
        builder: (context, _) {
          return ListView(
            padding: const EdgeInsets.all(16),
            children: [
              Card(
                child: Padding(
                  padding: const EdgeInsets.all(16),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        children: [
                          const Icon(
                            Icons.palette_outlined,
                            color: AppColors.coralRed,
                          ),
                          const SizedBox(width: 8),
                          Text(
                            '主题配色模式',
                            style: theme.textTheme.titleMedium
                                ?.copyWith(fontWeight: FontWeight.bold),
                          ),
                        ],
                      ),
                      const SizedBox(height: 8),
                      Text(
                        '选择「糖葫芦重力」界面的视觉模式，修改后立即全局生效。',
                        style: theme.textTheme.bodySmall?.copyWith(
                          color: theme.colorScheme.onSurfaceVariant,
                        ),
                      ),
                      const SizedBox(height: 16),
                      SegmentedButton<ThemeMode>(
                        segments: const [
                          ButtonSegment(
                            value: ThemeMode.dark,
                            icon: Icon(Icons.dark_mode_outlined, size: 16),
                            label: Text('深空暗色'),
                          ),
                          ButtonSegment(
                            value: ThemeMode.light,
                            icon: Icon(Icons.light_mode_outlined, size: 16),
                            label: Text('极简浅色'),
                          ),
                          ButtonSegment(
                            value: ThemeMode.system,
                            icon:
                                Icon(Icons.brightness_auto_outlined, size: 16),
                            label: Text('跟随系统'),
                          ),
                        ],
                        selected: {controller.themeMode},
                        onSelectionChanged: (s) =>
                            controller.setThemeMode(s.first),
                      ),
                    ],
                  ),
                ),
              ),
            ],
          );
        },
      ),
    );
  }
}
