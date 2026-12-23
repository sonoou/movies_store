import 'package:flutter/material.dart';
import '../screens/settings_screen.dart';
import '../theme/app_colors.dart';

class SettingsMenu extends StatelessWidget {
  final String currentUrl;
  final VoidCallback onRefresh;
  final VoidCallback onHome;

  const SettingsMenu({
    super.key,
    required this.currentUrl,
    required this.onRefresh,
    required this.onHome,
  });

  @override
  Widget build(BuildContext context) {
    final AppColors colors = context.colors;

    return PopupMenuButton<String>(
      icon: Icon(Icons.more_vert, color: colors.text),
      color: colors.card,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(12),
        side: BorderSide(color: colors.border, width: 1),
      ),
      onSelected: (value) {
        if (value == 'refresh') {
          onRefresh();
        } else if (value == 'home') {
          onHome();
        } else if (value == 'settings') {
          Navigator.push(
            context,
            MaterialPageRoute(builder: (context) => const SettingsScreen()),
          );
        }
      },
      itemBuilder: (BuildContext context) {
        final AppColors itemColors = context.colors;
        return [
          // Settings Option
          PopupMenuItem<String>(
            value: 'settings',
            child: Row(
              children: [
                Icon(Icons.settings, color: itemColors.accent, size: 20),
                const SizedBox(width: 12),
                Text(
                  'Settings',
                  style: TextStyle(color: itemColors.text, fontWeight: FontWeight.bold),
                ),
              ],
            ),
          ),

          PopupMenuDivider(color: itemColors.border),

          // Refresh Item
          PopupMenuItem<String>(
            value: 'refresh',
            child: Row(
              children: [
                Icon(Icons.refresh, color: itemColors.text, size: 20),
                const SizedBox(width: 12),
                Text('Refresh', style: TextStyle(color: itemColors.text)),
              ],
            ),
          ),

          // Go Home Item
          PopupMenuItem<String>(
            value: 'home',
            child: Row(
              children: [
                Icon(Icons.home, color: itemColors.text, size: 20),
                const SizedBox(width: 12),
                Text('Go Home', style: TextStyle(color: itemColors.text)),
              ],
            ),
          ),
        ];
      },
    );
  }
}
