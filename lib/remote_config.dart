import 'dart:convert';

import 'package:http/http.dart' as http;
import 'package:package_info_plus/package_info_plus.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'app_config.dart';

/// Loads feature switches from a JSON file on a server (for example a
/// file in a GitHub repo, so every change has history and can be rolled
/// back). Format:
///
/// ```json
/// {
///   "configVersion": 3,
///   "defaults": { "showAdBanner": true, "showWatchAdToUnlock": true },
///   "rules": [
///     { "minAppVersion": "1.0.0", "maxAppVersion": "1.0.9",
///       "set": { "showWatchAdToUnlock": false } }
///   ]
/// }
/// ```
///
/// "defaults" applies to every app version; then each rule whose app
/// version range matches is applied in order (later rules win). Either
/// end of a range may be left out.
///
/// Startup never waits on the network: the last good config is applied
/// from the device first, and a fresh copy is fetched in the background,
/// taking effect on screens opened after it arrives.
class RemoteConfig {
  RemoteConfig._();

  static const _cacheKey = 'remote_config_json';

  /// Applies the cached config, then refreshes from the server.
  static Future<void> start() async {
    final url = AppConfig.remoteConfigUrl;
    String appVersion = '0.0.0';
    try {
      appVersion = (await PackageInfo.fromPlatform()).version;
    } catch (_) {}
    SharedPreferences? prefs;
    try {
      prefs = await SharedPreferences.getInstance();
      final cached = prefs.getString(_cacheKey);
      if (cached != null) _applyJson(cached, appVersion);
    } catch (_) {}
    if (url.isEmpty) return;
    // Fire and forget: never block the first screen.
    _fetch(url, appVersion, prefs);
  }

  static Future<void> _fetch(
      String url, String appVersion, SharedPreferences? prefs) async {
    try {
      final uri = Uri.parse(url).replace(queryParameters: {
        // Skip stale CDN copies.
        't': '${DateTime.now().millisecondsSinceEpoch ~/ 60000}',
      });
      final res = await http.get(uri).timeout(const Duration(seconds: 8));
      if (res.statusCode != 200) return;
      if (_applyJson(res.body, appVersion)) {
        await prefs?.setString(_cacheKey, res.body);
      }
    } catch (_) {
      // Offline or bad file: keep what we have.
    }
  }

  /// Returns false (and changes nothing) if [body] isn't a valid config.
  static bool _applyJson(String body, String appVersion) {
    try {
      final json = jsonDecode(body);
      if (json is! Map<String, dynamic>) return false;
      final flags = resolveFlags(json, appVersion);
      final v = json['configVersion'];
      AppConfig.apply(flags, configVersion: v is int ? v : null);
      return true;
    } catch (_) {
      return false;
    }
  }
}

/// Works out the flags for [appVersion] from a config document.
Map<String, bool> resolveFlags(Map<String, dynamic> json, String appVersion) {
  final out = <String, bool>{};
  void merge(Object? m) {
    if (m is! Map) return;
    m.forEach((k, v) {
      if (k is String && v is bool) out[k] = v;
    });
  }

  merge(json['defaults']);
  final rules = json['rules'];
  if (rules is List) {
    for (final r in rules) {
      if (r is! Map) continue;
      final min = r['minAppVersion'];
      final max = r['maxAppVersion'];
      if (min is String && compareVersions(appVersion, min) < 0) continue;
      if (max is String && compareVersions(appVersion, max) > 0) continue;
      merge(r['set']);
    }
  }
  return out;
}

/// Compares "1.2.10" style versions numerically (build suffixes ignored).
int compareVersions(String a, String b) {
  List<int> parts(String s) => [
        for (final p in s.split('+').first.split('.'))
          int.tryParse(p.replaceAll(RegExp(r'[^0-9]'), '')) ?? 0
      ];
  final x = parts(a), y = parts(b);
  for (var i = 0; i < 3; i++) {
    final d = (i < x.length ? x[i] : 0) - (i < y.length ? y[i] : 0);
    if (d != 0) return d.sign;
  }
  return 0;
}
