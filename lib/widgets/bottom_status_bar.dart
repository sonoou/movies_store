import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import '../models/browser_settings.dart';
import '../theme/app_colors.dart';

class BottomStatusBar extends StatelessWidget {
  final String pageTitle;

  const BottomStatusBar({
    super.key,
    required this.pageTitle,
  });

  void _showStatsDialog(BuildContext context, BrowserSettings settings) {
    final stats = settings.blockedStats;
    showModalBottomSheet(
      context: context,
      backgroundColor: context.colors.card,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
      ),
      builder: (sheetContext) {
        final AppColors colors = sheetContext.colors;
        return Padding(
          padding: const EdgeInsets.all(20.0),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  Icon(Icons.shield, color: colors.accent, size: 24),
                  const SizedBox(width: 8),
                  Text(
                    'Blocking Protection Stats',
                    style: TextStyle(
                      color: colors.text,
                      fontSize: 18,
                      fontWeight: FontWeight.bold,
                    ),
                  ),
                ],
              ),
              Divider(color: colors.border, height: 24),
              _buildStatRow(colors, 'Ads Blocked', stats['ads'] ?? 0, Icons.ad_units),
              _buildStatRow(colors, 'Trackers Blocked', stats['trackers'] ?? 0, Icons.track_changes),
              _buildStatRow(colors, 'Popups Blocked', stats['popups'] ?? 0, Icons.open_in_new_off),
              _buildStatRow(colors, 'Redirects Blocked', stats['redirects'] ?? 0, Icons.alt_route),
              _buildStatRow(colors, 'External Intents Blocked', stats['externalIntents'] ?? 0, Icons.launch),
              const SizedBox(height: 16),
              Align(
                alignment: Alignment.centerRight,
                child: TextButton.icon(
                  onPressed: () {
                    settings.resetAdCount();
                    Navigator.pop(sheetContext);
                  },
                  icon: Icon(Icons.refresh, color: colors.error, size: 18),
                  label: Text('Reset Stats', style: TextStyle(color: colors.error)),
                ),
              ),
            ],
          ),
        );
      },
    );
  }

  Widget _buildStatRow(AppColors colors, String label, int value, IconData icon) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 6.0),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.spaceBetween,
        children: [
          Row(
            children: [
              Icon(icon, color: colors.textSecondary, size: 18),
              const SizedBox(width: 10),
              Text(label, style: TextStyle(color: colors.text, fontSize: 14)),
            ],
          ),
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 2),
            decoration: BoxDecoration(
              color: colors.background,
              borderRadius: BorderRadius.circular(12),
              border: Border.all(color: colors.border, width: 0.5),
            ),
            child: Text(
              '$value',
              style: TextStyle(
                color: colors.text,
                fontWeight: FontWeight.bold,
                fontSize: 13,
              ),
            ),
          ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final settings = Provider.of<BrowserSettings>(context);
    final AppColors colors = context.colors;
    final stats = settings.blockedStats;
    int totalBlocked = (stats['ads'] ?? 0) + (stats['popups'] ?? 0) + (stats['redirects'] ?? 0);

    return Container(
      height: 40,
      padding: const EdgeInsets.symmetric(horizontal: 14),
      color: colors.card,
      child: Row(
        mainAxisAlignment: MainAxisAlignment.spaceBetween,
        children: [
          // Left side: Current Page Title
          Expanded(
            child: Text(
              pageTitle.isEmpty ? 'Secure Browser' : pageTitle,
              style: TextStyle(
                color: colors.text,
                fontSize: 13,
                fontWeight: FontWeight.w500,
              ),
              overflow: TextOverflow.ellipsis,
              maxLines: 1,
            ),
          ),

          const SizedBox(width: 10),

          // Right side: Interactive Ad & Redirect Counter Badge
          InkWell(
            onTap: () => _showStatsDialog(context, settings),
            child: Container(
              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
              decoration: BoxDecoration(
                color: colors.background,
                borderRadius: BorderRadius.circular(12),
                border: Border.all(color: colors.border, width: 0.8),
              ),
              child: Text(
                '🛑 Blocked: $totalBlocked',
                style: TextStyle(
                  color: colors.text,
                  fontSize: 12,
                  fontWeight: FontWeight.bold,
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}
