import 'dart:async';
import 'dart:convert';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:secure_browser/models/browser_config.dart';
import 'package:secure_browser/models/browser_settings.dart';
import 'package:secure_browser/services/allowlist_service.dart';
import 'package:secure_browser/utils/url_utils.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  test('AllowlistService allows domains in default allowlist', () {
    expect(
      AllowlistService.isUrlAllowed('https://onlyflix.to/movie', BrowserConfig.defaultAllowlist),
      isTrue,
    );
    expect(
      AllowlistService.isUrlAllowed('https://bingr.one/', BrowserConfig.defaultAllowlist),
      isTrue,
    );
    expect(
      AllowlistService.isUrlAllowed('https://malicious-ad-domain.com', BrowserConfig.defaultAllowlist),
      isFalse,
    );
  });

  test('UrlUtils strips tracking parameters correctly', () {
    const dirtyUrl = 'https://onlyflix.to/?utm_source=ad&fbclid=123&clean=1';
    final cleaned = UrlUtils.sanitizeUrl(dirtyUrl);
    expect(cleaned.contains('utm_source'), isFalse);
    expect(cleaned.contains('fbclid'), isFalse);
    expect(cleaned.contains('clean=1'), isTrue);
  });

  test('fetchRemoteAllowlist resolves commit SHA and bypasses branch CDN cache', () async {
    SharedPreferences.setMockInitialValues({});
    const latestSha = 'e3e45dc193ae23c7d026e661bb65ca4607aed4c2';
    final List<Uri> requestedUris = [];

    final mockClient = MockClient((request) async {
      requestedUris.add(request.url);
      expect(request.headers['Cache-Control'], contains('no-cache'));
      expect(request.headers['Pragma'], 'no-cache');

      if (request.url.toString() == BrowserConfig.remoteGitRefsUrl) {
        return http.Response(
          '001e# service=git-upload-pack\n'
          '003d$latestSha refs/heads/main\n'
          '0000',
          200,
        );
      }

      if (request.url.path == '/sonoou/movies_store/$latestSha/allowlist.txt') {
        return http.Response.bytes(
          utf8.encode('\uFEFF# comment\r\nhttps://1shows.watch/\r\nbingr.st\r\nbingr.st\r\nonlyflix.to\r\n'),
          200,
        );
      }

      return http.Response('Not Found', 404);
    });

    final settings = BrowserSettings(loadOnInit: false);
    final success = await settings.fetchRemoteAllowlist(force: true, client: mockClient);

    expect(success, isTrue);
    expect(settings.isFetchingAllowlist, isFalse);
    expect(settings.allowedDomains, equals(['1shows.watch', 'bingr.st', 'onlyflix.to']));
    expect(
      requestedUris.any((uri) => uri.path == '/sonoou/movies_store/$latestSha/allowlist.txt'),
      isTrue,
    );

    final prefs = await SharedPreferences.getInstance();
    expect(prefs.getStringList('allowed_domains'), equals(['1shows.watch', 'bingr.st', 'onlyflix.to']));
  });

  test('fetchRemoteAllowlist falls back to commits atom SHA when git-upload-pack fails', () async {
    SharedPreferences.setMockInitialValues({});
    const atomSha = '0123456789abcdef0123456789abcdef01234567';

    final mockClient = MockClient((request) async {
      if (request.url.toString() == BrowserConfig.remoteGitRefsUrl) {
        return http.Response('Server Error', 503);
      }
      if (request.url.toString().startsWith(BrowserConfig.remoteCommitsAtomUrl)) {
        return http.Response(
          '<feed><entry><id>tag:github.com,2008:Grit::Commit/$atomSha</id></entry></feed>',
          200,
        );
      }
      if (request.url.path == '/sonoou/movies_store/$atomSha/allowlist.txt') {
        return http.Response('flixer.gd\nhydrahd.app\n', 200);
      }
      return http.Response('Not Found', 404);
    });

    final settings = BrowserSettings(loadOnInit: false);
    final success = await settings.fetchRemoteAllowlist(force: true, client: mockClient);

    expect(success, isTrue);
    expect(settings.allowedDomains, equals(['flixer.gd', 'hydrahd.app']));
  });

  test('forced fetch supersedes stale in-flight fetch without returning false', () async {
    SharedPreferences.setMockInitialValues({});
    const oldSha = 'aaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaa';
    const newSha = 'bbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbb';
    final Completer<void> releaseOldFetch = Completer<void>();
    int callCount = 0;

    final mockClient = MockClient((request) async {
      if (request.url.toString() == BrowserConfig.remoteGitRefsUrl) {
        callCount++;
        if (callCount == 1) {
          await releaseOldFetch.future;
          return http.Response('003d$oldSha refs/heads/main\n', 200);
        }
        return http.Response('003d$newSha refs/heads/main\n', 200);
      }
      if (request.url.path == '/sonoou/movies_store/$oldSha/allowlist.txt') {
        return http.Response('old.example\n', 200);
      }
      if (request.url.path == '/sonoou/movies_store/$newSha/allowlist.txt') {
        return http.Response('new.example\n', 200);
      }
      return http.Response('Not Found', 404);
    });

    final settings = BrowserSettings(loadOnInit: false);
    final firstFetch = settings.fetchRemoteAllowlist(client: mockClient);
    final forcedFetch = settings.fetchRemoteAllowlist(force: true, client: mockClient);

    expect(await forcedFetch, isTrue);
    releaseOldFetch.complete();
    expect(await firstFetch, isFalse);
    expect(settings.allowedDomains, equals(['new.example']));
    expect(settings.isFetchingAllowlist, isFalse);
  });

  test('toggleLockPhoneOnKill requests device admin and persists state', () async {
    SharedPreferences.setMockInitialValues({});
    const MethodChannel channel = MethodChannel('com.sonoou.movies/adblock');
    bool adminActive = false;

    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger.setMockMethodCallHandler(
      channel,
      (MethodCall call) async {
        if (call.method == 'isDeviceAdminActive') return adminActive;
        if (call.method == 'requestDeviceAdmin') {
          adminActive = true;
          return true;
        }
        return null;
      },
    );
    addTearDown(() {
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger.setMockMethodCallHandler(channel, null);
    });

    final settings = BrowserSettings(loadOnInit: false);
    expect(settings.lockPhoneOnKill, isFalse);

    final bool enabled = await settings.toggleLockPhoneOnKill(true);
    expect(enabled, isTrue);
    expect(settings.lockPhoneOnKill, isTrue);
    expect(settings.isDeviceAdminActive, isTrue);

    final prefs = await SharedPreferences.getInstance();
    expect(prefs.getBool('lock_phone_on_kill'), isTrue);

    final bool disabled = await settings.toggleLockPhoneOnKill(false);
    expect(disabled, isTrue);
    expect(settings.lockPhoneOnKill, isFalse);
    expect(prefs.getBool('lock_phone_on_kill'), isFalse);
  });

  test('toggleLockPhoneOnKill stays disabled when device admin is declined', () async {
    SharedPreferences.setMockInitialValues({});
    const MethodChannel channel = MethodChannel('com.sonoou.movies/adblock');

    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger.setMockMethodCallHandler(
      channel,
      (MethodCall call) async {
        if (call.method == 'isDeviceAdminActive') return false;
        if (call.method == 'requestDeviceAdmin') return false;
        return null;
      },
    );
    addTearDown(() {
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger.setMockMethodCallHandler(channel, null);
    });

    final settings = BrowserSettings(loadOnInit: false);
    final bool enabled = await settings.toggleLockPhoneOnKill(true);
    expect(enabled, isFalse);
    expect(settings.lockPhoneOnKill, isFalse);
    expect(settings.isDeviceAdminActive, isFalse);
  });
}
