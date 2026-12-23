import 'dart:math' as math;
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

    final Offset bottomLeft =
        box.localToGlobal(Offset(0, box.size.height), ancestor: overlay);
    final double menuWidth = box.size.width;
    final List<String> allowedDomains = List<String>.from(settings.allowedDomains);

    final String? selectedDomain = await Navigator.of(boxContext).push<String>(
      _AllowlistDropdownRoute(
        anchorLeft: bottomLeft.dx,
        anchorTop: bottomLeft.dy,
        width: menuWidth,
        overlaySize: overlay.size,
        allowedDomains: allowedDomains,
        selectedValue: selectedValue,
        isFetchingAllowlist: settings.isFetchingAllowlist,
        refreshSentinel: _refreshSentinel,
      ),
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

class _AllowlistDropdownRoute extends PopupRoute<String> {
  final double anchorLeft;
  final double anchorTop;
  final double width;
  final Size overlaySize;
  final List<String> allowedDomains;
  final String? selectedValue;
  final bool isFetchingAllowlist;
  final String refreshSentinel;

  _AllowlistDropdownRoute({
    required this.anchorLeft,
    required this.anchorTop,
    required this.width,
    required this.overlaySize,
    required this.allowedDomains,
    required this.selectedValue,
    required this.isFetchingAllowlist,
    required this.refreshSentinel,
  });

  @override
  Color? get barrierColor => Colors.transparent;

  @override
  bool get barrierDismissible => true;

  @override
  String? get barrierLabel => 'Dismiss';

  @override
  Duration get transitionDuration => const Duration(milliseconds: 220);

  @override
  Duration get reverseTransitionDuration => const Duration(milliseconds: 180);

  @override
  Widget buildPage(
    BuildContext context,
    Animation<double> animation,
    Animation<double> secondaryAnimation,
  ) {
    final EdgeInsets padding = MediaQuery.paddingOf(context);
    final double bottomMargin = math.max(8.0, padding.bottom + 8.0);
    final double clampedLeft = anchorLeft.clamp(
      4.0,
      math.max(4.0, overlaySize.width - width - 4.0),
    );
    final double clampedTop = anchorTop.clamp(
      0.0,
      math.max(0.0, overlaySize.height - bottomMargin - 48.0),
    );
    final double availableHeight = math.max(
      48.0,
      overlaySize.height - clampedTop - bottomMargin,
    );
    final double maxHeight = math.min(280.0, availableHeight);

    return Stack(
      children: [
        Positioned(
          left: clampedLeft,
          top: clampedTop,
          width: width,
          child: _AllowlistDropdownPanel(
            animation: animation,
            width: width,
            maxHeight: maxHeight,
            allowedDomains: allowedDomains,
            selectedValue: selectedValue,
            isFetchingAllowlist: isFetchingAllowlist,
            refreshSentinel: refreshSentinel,
            onSelected: (String value) {
              Navigator.of(context).pop(value);
            },
          ),
        ),
      ],
    );
  }
}

class _AllowlistDropdownPanel extends StatefulWidget {
  final Animation<double> animation;
  final double width;
  final double maxHeight;
  final List<String> allowedDomains;
  final String? selectedValue;
  final bool isFetchingAllowlist;
  final String refreshSentinel;
  final ValueChanged<String> onSelected;

  const _AllowlistDropdownPanel({
    required this.animation,
    required this.width,
    required this.maxHeight,
    required this.allowedDomains,
    required this.selectedValue,
    required this.isFetchingAllowlist,
    required this.refreshSentinel,
    required this.onSelected,
  });

  @override
  State<_AllowlistDropdownPanel> createState() =>
      _AllowlistDropdownPanelState();
}

class _AllowlistDropdownPanelState extends State<_AllowlistDropdownPanel> {
  static const double _itemHeight = 40.0;
  static const double _verticalPadding = 4.0;

  late final CurvedAnimation _curvedAnimation;
  late final ScrollController _scrollController;
  late final double _panelHeight;

  @override
  void initState() {
    super.initState();
    _curvedAnimation = CurvedAnimation(
      parent: widget.animation,
      curve: Curves.easeOutCubic,
      reverseCurve: Curves.easeInCubic,
    );

    final int totalRows = 1 + widget.allowedDomains.length;
    final double totalContentHeight =
        (_verticalPadding * 2) + (totalRows * _itemHeight);
    _panelHeight = math.min(widget.maxHeight, totalContentHeight);

    double initialOffset = 0.0;
    if (widget.selectedValue != null && totalContentHeight > _panelHeight) {
      final int selectedIndex =
          widget.allowedDomains.indexOf(widget.selectedValue!);
      if (selectedIndex >= 0) {
        final int rowIndex = selectedIndex + 1; // +1 for Refresh row
        final double itemTop = _verticalPadding + (rowIndex * _itemHeight);
        final double maxScroll = math.max(0.0, totalContentHeight - _panelHeight);
        initialOffset =
            (itemTop - (_panelHeight - _itemHeight) / 2.0).clamp(0.0, maxScroll);
      }
    }

    _scrollController = ScrollController(initialScrollOffset: initialOffset);
  }

  @override
  void dispose() {
    _curvedAnimation.dispose();
    _scrollController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final AppColors colors = context.colors;
    final bool isLight = Theme.of(context).brightness == Brightness.light;
    final double shadowAlpha = isLight ? 0.16 : 0.45;
    final BorderRadius borderRadius = BorderRadius.circular(10);

    final Widget panelBody = SizedBox(
      width: widget.width,
      height: _panelHeight,
      child: Material(
        color: colors.card,
        child: ListView.builder(
          controller: _scrollController,
          padding: const EdgeInsets.symmetric(vertical: _verticalPadding),
          itemExtent: _itemHeight,
          itemCount: 1 + widget.allowedDomains.length,
          itemBuilder: (BuildContext context, int index) {
            if (index == 0) {
              return _buildRefreshItem(colors);
            }
            final int domainIndex = index - 1;
            return _buildDomainItem(
              colors,
              domainIndex + 1,
              widget.allowedDomains[domainIndex],
            );
          },
        ),
      ),
    );

    return AnimatedBuilder(
      animation: _curvedAnimation,
      builder: (BuildContext context, Widget? child) {
        final double factor = _curvedAnimation.value.clamp(0.0, 1.0);
        if (factor <= 0.001) {
          return const SizedBox.shrink();
        }
        return Container(
          decoration: BoxDecoration(
            color: colors.card,
            borderRadius: borderRadius,
            boxShadow: [
              BoxShadow(
                color: Colors.black.withValues(
                  alpha: shadowAlpha * math.min(1.0, factor * 4.0),
                ),
                blurRadius: 12,
                offset: const Offset(0, 4),
              ),
            ],
          ),
          foregroundDecoration: BoxDecoration(
            borderRadius: borderRadius,
            border: Border.all(color: colors.border, width: 1.0),
          ),
          child: ClipRRect(
            borderRadius: borderRadius,
            child: Align(
              alignment: Alignment.topCenter,
              heightFactor: factor,
              child: child,
            ),
          ),
        );
      },
      child: panelBody,
    );
  }

  Widget _buildRefreshItem(AppColors colors) {
    return InkWell(
      onTap: () => widget.onSelected(widget.refreshSentinel),
      child: Container(
        height: _itemHeight,
        padding: const EdgeInsets.symmetric(horizontal: 12),
        child: Row(
          children: [
            if (widget.isFetchingAllowlist)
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
                widget.isFetchingAllowlist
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
                '${widget.allowedDomains.length}',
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
    );
  }

  Widget _buildDomainItem(AppColors colors, int sn, String domain) {
    final bool isSelected = domain == widget.selectedValue;
    return InkWell(
      onTap: () => widget.onSelected(domain),
      child: Ink(
        height: _itemHeight,
        padding: const EdgeInsets.symmetric(horizontal: 12),
        color: isSelected
            ? colors.accent.withValues(alpha: 0.14)
            : Colors.transparent,
        child: Row(
          children: [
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
                  fontWeight: isSelected ? FontWeight.bold : FontWeight.w500,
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
  }
}
