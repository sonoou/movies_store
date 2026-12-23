import 'dart:convert';
import 'package:flutter/material.dart';
import 'package:http/http.dart' as http;
import 'package:package_info_plus/package_info_plus.dart';
import 'package:url_launcher/url_launcher.dart';

import '../theme/app_colors.dart';
import '../widgets/release_notes_view.dart';

/// Checks GitHub Releases for a newer app version and prompts the user to update.
class UpdateService {
  static const String _latestReleaseUrl =
      'https://api.github.com/repos/sonoou/movies_store/releases/latest';

  /// Queries the latest GitHub release and displays an update dialog if a newer version exists.
  static Future<void> checkForUpdate(BuildContext context) async {
    try {
      final response = await http
          .get(
            Uri.parse(_latestReleaseUrl),
            headers: const {'Accept': 'application/vnd.github+json'},
          )
          .timeout(const Duration(seconds: 10));

      if (response.statusCode != 200) return;

      final dynamic decoded = jsonDecode(response.body);
      if (decoded is! Map<String, dynamic>) return;

      final String rawTag = (decoded['tag_name'] as String?)?.trim() ?? '';
      if (rawTag.isEmpty) return;

      final String latestVersion = _stripLeadingV(rawTag);
      final String releaseNotes = (decoded['body'] as String?)?.trim() ?? '';
      final String htmlUrl = (decoded['html_url'] as String?)?.trim() ?? '';
      final String downloadUrl = _findApkDownloadUrl(decoded['assets']) ?? htmlUrl;

      if (downloadUrl.isEmpty) return;

      final PackageInfo packageInfo = await PackageInfo.fromPlatform();
      final String currentVersion = _stripLeadingV(packageInfo.version.trim());

      if (!_isNewerVersion(latestVersion, currentVersion)) return;
      if (!context.mounted) return;
      final ScaffoldMessengerState messenger = ScaffoldMessenger.of(context);

      await showDialog<void>(
        context: context,
        barrierDismissible: false,
        builder: (BuildContext dialogContext) {
          final AppColors colors = dialogContext.colors;
          return PopScope(
            canPop: false,
            child: AlertDialog(
              backgroundColor: colors.card,
              shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
              title: Text(
                'New update available',
                style: TextStyle(
                  color: colors.text,
                  fontSize: 18,
                  fontWeight: FontWeight.bold,
                ),
              ),
              content: _UpdateDialogContent(
                latestVersion: latestVersion,
                currentVersion: currentVersion,
                releaseNotes: releaseNotes,
              ),
              actions: [
                TextButton(
                  onPressed: () => Navigator.of(dialogContext).pop(),
                  child: Text(
                    'Use current version',
                    style: TextStyle(color: colors.textSecondary),
                  ),
                ),
                ElevatedButton(
                  style: ElevatedButton.styleFrom(
                    backgroundColor: colors.accent,
                    foregroundColor: colors.onAccent,
                    shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(8)),
                  ),
                  onPressed: () async {
                    Navigator.of(dialogContext).pop();
                    bool launched = false;
                    try {
                      final Uri? uri = Uri.tryParse(downloadUrl);
                      if (uri != null) {
                        launched = await launchUrl(uri, mode: LaunchMode.externalApplication);
                      }
                    } catch (_) {
                      launched = false;
                    }
                    if (!launched && context.mounted) {
                      final AppColors errorColors = context.colors;
                      messenger.showSnackBar(
                        SnackBar(
                          content: Text(
                            "Couldn't open the download link. Please try again or download it from the GitHub releases page.",
                            style: TextStyle(color: errorColors.onAccent),
                          ),
                          backgroundColor: errorColors.error,
                        ),
                      );
                    }
                  },
                  child: const Text('Update', style: TextStyle(fontWeight: FontWeight.bold)),
                ),
              ],
            ),
          );
        },
      );
    } catch (_) {
      // Fail silently on network, parsing, or platform errors
    }
  }

  static String? _findApkDownloadUrl(dynamic assets) {
    if (assets is! List) return null;
    for (final dynamic item in assets) {
      if (item is! Map) continue;
      final String name = (item['name'] as String?)?.trim() ?? '';
      final String url = (item['browser_download_url'] as String?)?.trim() ?? '';
      if (name.toLowerCase().endsWith('.apk') && url.isNotEmpty) {
        return url;
      }
    }
    return null;
  }

  static String _stripLeadingV(String version) {
    return version.startsWith('v') || version.startsWith('V')
        ? version.substring(1)
        : version;
  }

  static List<int> _parseMajorMinorPatch(String version) {
    final String core = _stripLeadingV(version).split('+').first.split('-').first;
    final List<String> parts = core.split('.');
    return List<int>.generate(3, (int index) {
      if (index >= parts.length) return 0;
      return int.tryParse(parts[index].trim()) ?? 0;
    });
  }

  static bool _isNewerVersion(String latest, String current) {
    final List<int> latestParts = _parseMajorMinorPatch(latest);
    final List<int> currentParts = _parseMajorMinorPatch(current);
    for (int i = 0; i < 3; i++) {
      if (latestParts[i] > currentParts[i]) return true;
      if (latestParts[i] < currentParts[i]) return false;
    }
    return false;
  }
}

class _UpdateDialogContent extends StatefulWidget {
  final String latestVersion;
  final String currentVersion;
  final String releaseNotes;

  const _UpdateDialogContent({
    required this.latestVersion,
    required this.currentVersion,
    required this.releaseNotes,
  });

  @override
  State<_UpdateDialogContent> createState() => _UpdateDialogContentState();
}

class _UpdateDialogContentState extends State<_UpdateDialogContent> {
  final ScrollController _scrollController = ScrollController();

  @override
  void dispose() {
    _scrollController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final AppColors colors = context.colors;
    final double maxNotesHeight = MediaQuery.of(context).size.height * 0.45;

    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          'Latest version: ${widget.latestVersion}',
          style: TextStyle(
            color: colors.accent,
            fontSize: 14,
            fontWeight: FontWeight.w600,
          ),
        ),
        const SizedBox(height: 4),
        Text(
          'Current version: ${widget.currentVersion}',
          style: TextStyle(color: colors.textSecondary, fontSize: 13),
        ),
        if (widget.releaseNotes.isNotEmpty) ...[
          const SizedBox(height: 12),
          Flexible(
            child: ConstrainedBox(
              constraints: BoxConstraints(maxHeight: maxNotesHeight),
              child: Scrollbar(
                controller: _scrollController,
                thumbVisibility: true,
                child: SingleChildScrollView(
                  controller: _scrollController,
                  child: Padding(
                    padding: const EdgeInsets.only(right: 10),
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          'Release notes:',
                          style: TextStyle(
                            color: colors.text,
                            fontSize: 13,
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                        const SizedBox(height: 4),
                        ReleaseNotesView(notes: widget.releaseNotes),
                      ],
                    ),
                  ),
                ),
              ),
            ),
          ),
        ],
      ],
    );
  }
}
