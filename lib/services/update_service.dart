import 'dart:convert';
import 'package:flutter/material.dart';
import 'package:http/http.dart' as http;
import 'package:package_info_plus/package_info_plus.dart';
import 'package:url_launcher/url_launcher.dart';

import '../models/browser_config.dart';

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

      await showDialog<void>(
        context: context,
        barrierDismissible: false,
        builder: (BuildContext dialogContext) {
          return PopScope(
            canPop: false,
            child: AlertDialog(
              backgroundColor: BrowserConfig.cardColor,
              shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
              title: const Text(
                'New update available',
                style: TextStyle(
                  color: BrowserConfig.textColor,
                  fontSize: 18,
                  fontWeight: FontWeight.bold,
                ),
              ),
              content: SingleChildScrollView(
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      'Latest version: $latestVersion',
                      style: const TextStyle(
                        color: BrowserConfig.accentColor,
                        fontSize: 14,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                    const SizedBox(height: 4),
                    Text(
                      'Current version: $currentVersion',
                      style: const TextStyle(color: Colors.white70, fontSize: 13),
                    ),
                    if (releaseNotes.isNotEmpty) ...[
                      const SizedBox(height: 12),
                      const Text(
                        'Release notes:',
                        style: TextStyle(
                          color: BrowserConfig.textColor,
                          fontSize: 13,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                      const SizedBox(height: 4),
                      Text(
                        releaseNotes,
                        style: const TextStyle(color: Colors.white70, fontSize: 13),
                      ),
                    ],
                  ],
                ),
              ),
              actions: [
                TextButton(
                  onPressed: () => Navigator.of(dialogContext).pop(),
                  child: const Text(
                    'Use current version',
                    style: TextStyle(color: Colors.white70),
                  ),
                ),
                ElevatedButton(
                  style: ElevatedButton.styleFrom(
                    backgroundColor: BrowserConfig.accentColor,
                    foregroundColor: Colors.black,
                    shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(8)),
                  ),
                  onPressed: () async {
                    Navigator.of(dialogContext).pop();
                    try {
                      final Uri? uri = Uri.tryParse(downloadUrl);
                      if (uri != null) {
                        await launchUrl(uri, mode: LaunchMode.externalApplication);
                      }
                    } catch (_) {}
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
