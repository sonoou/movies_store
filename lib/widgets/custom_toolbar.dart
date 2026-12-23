import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import '../models/browser_settings.dart';
import '../theme/app_colors.dart';
import '../utils/url_utils.dart';
import 'settings_menu.dart';

class CustomToolbar extends StatelessWidget implements PreferredSizeWidget {
  static const String _refreshSentinel = '__REFRESH_ALLOWLIST__';

  final String currentUrl;
  final Function(String) onNavigate;
  final VoidCallback onRefresh;
  final VoidCallback onHome;

  const CustomToolbar({
    super.key,
    required this.currentUrl,
    required this.onNavigate,
    required this.onRefresh,
    required this.onHome,
  });

  @override
  Size get preferredSize => const Size.fromHeight(42.0);

  String? _findSelectedDomain(List<String> allowedDomains) {
    final String currentDomain = UrlUtils.extractDomain(currentUrl);
    for (final String domain in allowedDomains) {
      final String cleanDomain = domain.toLowerCase().trim();
      final String baseDomain =
          cleanDomain.startsWith('www.') ? cleanDomain.substring(4) : cleanDomain;
      if (currentDomain == cleanDomain ||
          currentDomain == baseDomain ||
          currentDomain.endsWith('.$baseDomain')) {
        return domain;
      }
    }
    return null;
  }

  Future<void> _showAllowlistMenu(
    BuildContext outerContext,
    BuildContext boxContext,
    BrowserSettings settings,
    String? selectedValue,
  ) async {
    final RenderBox? box = boxContext.findRenderObject() as RenderBox?;
    final RenderBox? overlay =
        Overlay.of(boxContext).context.findRenderObject() as RenderBox?;
    if (box == null || overlay == null) return;

    final AppColors colors = outerContext.colors;
    final Offset bottomLeft =
        box.localToGlobal(Offset(0, box.size.height), ancestor: overlay);
    final Offset bottomRight =
        box.localToGlobal(Offset(box.size.width, box.size.height), ancestor: overlay);
    final double menuWidth = box.size.width;
    final List<String> allowedDomains = settings.allowedDomains;

    final String? selectedDomain = await showMenu<String>(
      context: boxContext,
      position: RelativeRect.fromRect(
        Rect.fromPoints(bottomLeft, bottomRight),
        Offset.zero & overlay.size,
      ),
      constraints: BoxConstraints(
        minWidth: menuWidth,
        maxWidth: menuWidth,
        maxHeight: 280.0,
      ),
      color: colors.card,
      menuPadding: const EdgeInsets.symmetric(vertical: 4),
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(10),
        side: BorderSide(color: colors.border, width: 1.0),
      ),
      items: [
        PopupMenuItem<String>(
          value: _refreshSentinel,
          height: 40.0,
          padding: const EdgeInsets.symmetric(horizontal: 12),
          child: Row(
            children: [
              if (settings.isFetchingAllowlist)
                SizedBox(
                  width: 14,
                  height: 14,
                  child: CircularProgressIndicator(
                    strokeWidth: 2,
                    valueColor: AlwaysStoppedAnimation<Color>(colors.accent),
                  ),
                )
              else
                Icon(Icons.sync, color: colors.accent, size: 18),
              const SizedBox(width: 8),
              Expanded(
                child: Text(
                  settings.isFetchingAllowlist
                      ? 'Updating allowlist...'
                      : 'Refresh Allowlist',
                  style: TextStyle(
                    color: colors.accent,
                    fontWeight: FontWeight.bold,
                    fontSize: 12,
                  ),
                  overflow: TextOverflow.ellipsis,
                  maxLines: 1,
                ),
              ),
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                decoration: BoxDecoration(
                  color: colors.background,
                  borderRadius: BorderRadius.circular(4),
                  border: Border.all(
                    color: colors.accent.withValues(alpha: 0.6),
                    width: 0.5,
                  ),
                ),
                child: Text(
                  '${allowedDomains.length}',
                  style: TextStyle(
                    color: colors.text,
                    fontSize: 10,
                    fontWeight: FontWeight.bold,
                  ),
                ),
              ),
            ],
          ),
        ),
        ...allowedDomains.asMap().entries.map<PopupMenuItem<String>>((entry) {
          final int sn = entry.key + 1;
          final String domain = entry.value;
          final bool isSelected = domain == selectedValue;

          return PopupMenuItem<String>(
            value: domain,
            height: 40.0,
            padding: EdgeInsets.zero,
            child: Container(
              height: 40.0,
              padding: const EdgeInsets.symmetric(horizontal: 12),
              color: isSelected
                  ? colors.accent.withValues(alpha: 0.14)
                  : Colors.transparent,
              child: Row(
                children: [
                  Container(
                    padding:
                        const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                    decoration: BoxDecoration(
                      color: colors.background,
                      borderRadius: BorderRadius.circular(4),
                      border: Border.all(
                        color: colors.accent.withValues(alpha: 0.6),
                        width: 0.5,
                      ),
                    ),
                    child: Text(
                      '$sn.',
                      style: TextStyle(
                        color: colors.accent,
                        fontSize: 11,
                        fontWeight: FontWeight.bold,
                      ),
                    ),
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Text(
                      domain,
                      style: TextStyle(
                        color: colors.text,
                        fontSize: 12,
                        fontWeight:
                            isSelected ? FontWeight.bold : FontWeight.w500,
                      ),
                      overflow: TextOverflow.ellipsis,
                      maxLines: 1,
                    ),
                  ),
                  if (isSelected)
                    Icon(
                      Icons.check,
                      color: colors.accent,
                      size: 16,
                    ),
                ],
              ),
            ),
          );
        }),
      ],
    );

    if (!outerContext.mounted || selectedDomain == null) return;

    if (selectedDomain == _refreshSentinel) {
      final AppColors currentColors = outerContext.colors;
      ScaffoldMessenger.of(outerContext).hideCurrentSnackBar();
      ScaffoldMessenger.of(outerContext).showSnackBar(
        SnackBar(
          content: Row(
            children: [
              SizedBox(
                width: 14,
                height: 14,
                child: CircularProgressIndicator(
                  strokeWidth: 2,
                  color: currentColors.accent,
                ),
              ),
              const SizedBox(width: 12),
              Text(
                'Fetching latest allowlist...',
                style: TextStyle(color: currentColors.text),
              ),
            ],
          ),
          backgroundColor: currentColors.card,
          duration: const Duration(seconds: 10),
        ),
      );
      final success = await settings.fetchRemoteAllowlist(force: true);
      if (outerContext.mounted) {
        final AppColors resultColors = outerContext.colors;
        ScaffoldMessenger.of(outerContext).hideCurrentSnackBar();
        ScaffoldMessenger.of(outerContext).showSnackBar(
          SnackBar(
            content: Text(
              success
                  ? 'Allowlist updated successfully (${settings.allowedDomains.length} sites)!'
                  : 'Could not fetch remote list. Using cached list.',
              style: TextStyle(color: resultColors.onAccent),
            ),
            backgroundColor:
                success ? resultColors.accent : resultColors.error,
            duration: const Duration(seconds: 2),
          ),
        );
      }
      return;
    }

    if (selectedDomain.isNotEmpty) {
      onNavigate(UrlUtils.formatUrl(selectedDomain));
    }
  }

  @override
  Widget build(BuildContext context) {
    final settings = Provider.of<BrowserSettings>(context);
    final AppColors colors = context.colors;
    final allowedDomains = settings.allowedDomains;
    final isHttps = UrlUtils.isHttps(currentUrl);
    final topInset = MediaQuery.of(context).padding.top;
    final selectedValue = _findSelectedDomain(allowedDomains);

    return Container(
      color: colors.card,
      padding: EdgeInsets.only(top: topInset, left: 6, right: 6, bottom: 4),
      child: SizedBox(
        height: 38.0,
        child: Row(
          children: [
            // Unified read-only URL bar + allowlist popup selector
            Expanded(
              child: Builder(
                builder: (BuildContext boxContext) {
                  return Material(
                    color: colors.background,
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(12),
                      side: BorderSide(
                        color: isHttps
                            ? colors.accent.withValues(alpha: 0.5)
                            : colors.warning.withValues(alpha: 0.7),
                        width: 1.0,
                      ),
                    ),
                    clipBehavior: Clip.antiAlias,
                    child: InkWell(
                      onTap: () => _showAllowlistMenu(
                        context,
                        boxContext,
                        settings,
                        selectedValue,
                      ),
                      child: Container(
                        height: 34,
                        padding: const EdgeInsets.symmetric(horizontal: 8),
                        child: Row(
                          children: [
                            Icon(
                              isHttps ? Icons.lock : Icons.lock_open,
                              color: isHttps ? colors.accent : colors.warning,
                              size: 14,
                            ),
                            const SizedBox(width: 6),
                            Expanded(
                              child: Text(
                                currentUrl,
                                style: TextStyle(
                                  color: colors.text,
                                  fontSize: 12,
                                  fontWeight: FontWeight.w400,
                                ),
                                overflow: TextOverflow.ellipsis,
                                maxLines: 1,
                              ),
                            ),
                            const SizedBox(width: 4),
                            if (settings.isFetchingAllowlist)
                              SizedBox(
                                width: 14,
                                height: 14,
                                child: CircularProgressIndicator(
                                  strokeWidth: 1.5,
                                  valueColor: AlwaysStoppedAnimation<Color>(
                                    colors.accent,
                                  ),
                                ),
                              )
                            else
                              Icon(
                                Icons.arrow_drop_down,
                                color: colors.text,
                                size: 20,
                              ),
                          ],
                        ),
                      ),
                    ),
                  );
                },
              ),
            ),

            const SizedBox(width: 4),

            // RIGHT: Three Vertical Dots (Settings Menu)
            SettingsMenu(
              currentUrl: currentUrl,
              onRefresh: onRefresh,
              onHome: onHome,
            ),
          ],
        ),
      ),
    );
  }
}
