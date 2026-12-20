// ignore: avoid_web_libraries_in_flutter
import 'dart:html' as html;

class LocalStorageHelper {
  static Future<void> init() async {}

  static Future<void> setString(String key, String value) async {
    try {
      html.window.localStorage[key] = value;
    } catch (_) {}
  }

  static Future<String?> getString(String key) async {
    try {
      return html.window.localStorage[key];
    } catch (_) {
      return null;
    }
  }

  static Future<void> remove(String key) async {
    try {
      html.window.localStorage.remove(key);
    } catch (_) {}
  }

  static Future<void> removeByPrefix(String prefix) async {
    try {
      final toRemove = html.window.localStorage.keys
          .where((k) => k.startsWith(prefix))
          .toList();
      for (final k in toRemove) {
        html.window.localStorage.remove(k);
      }
    } catch (_) {}
  }
}
