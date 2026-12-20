import 'dart:convert';
import 'dart:io';
import 'package:flutter/foundation.dart';
import 'package:path_provider/path_provider.dart';
import 'package:shared_preferences/shared_preferences.dart';

class LocalStorageHelper {
  static SharedPreferences? _prefs;
  static final Map<String, String> _mem = {};
  static File? _sessionFile;
  static bool _initialized = false;

  /// Pre-initialize storage and load cached session from disk file & SharedPreferences
  static Future<void> init() async {
    if (_initialized) return;
    try {
      // 1. Initialize file-based backup store from app's internal documents directory
      try {
        final docsDir = await getApplicationDocumentsDirectory();
        _sessionFile = File('${docsDir.path}/tokenx_session.json');
        if (await _sessionFile!.exists()) {
          final content = await _sessionFile!.readAsString();
          if (content.isNotEmpty) {
            final decoded = jsonDecode(content);
            if (decoded is Map) {
              decoded.forEach((k, v) {
                if (k != null && v != null) {
                  _mem[k.toString()] = v.toString();
                }
              });
            }
          }
        }
      } catch (e) {
        debugPrint('LocalStorageHelper file init error: $e');
      }

      // 2. Initialize SharedPreferences
      try {
        _prefs = await SharedPreferences.getInstance();
        await _prefs?.reload();
        final keys = _prefs?.getKeys() ?? {};
        for (final k in keys) {
          final val = _prefs?.getString(k);
          if (val != null) {
            _mem[k] = val;
          }
        }
      } catch (e) {
        debugPrint('LocalStorageHelper SharedPreferences init error: $e');
      }

      _initialized = true;
    } catch (e) {
      debugPrint('LocalStorageHelper.init error: $e');
    }
  }

  static Future<void> _flushToFile() async {
    try {
      if (_sessionFile == null) {
        final docsDir = await getApplicationDocumentsDirectory();
        _sessionFile = File('${docsDir.path}/tokenx_session.json');
      }
      final jsonStr = jsonEncode(_mem);
      await _sessionFile!.writeAsString(jsonStr, flush: true);
    } catch (e) {
      debugPrint('LocalStorageHelper._flushToFile error: $e');
    }
  }

  static Future<void> setString(String key, String value) async {
    _mem[key] = value;
    // 1. Immediately write to disk file with flush: true (atomic OS sync)
    await _flushToFile();

    // 2. Also write to SharedPreferences
    try {
      _prefs ??= await SharedPreferences.getInstance();
      await _prefs?.setString(key, value);
    } catch (e) {
      debugPrint('LocalStorageHelper.setString($key) error: $e');
    }
  }

  static Future<String?> getString(String key) async {
    // 1. First check in-memory cache
    if (_mem.containsKey(key)) {
      return _mem[key];
    }

    // 2. Try SharedPreferences
    try {
      _prefs ??= await SharedPreferences.getInstance();
      final val = _prefs?.getString(key);
      if (val != null) {
        _mem[key] = val;
        return val;
      }
    } catch (e) {
      debugPrint('LocalStorageHelper.getString($key) SharedPreferences error: $e');
    }

    // 3. Try reading disk file directly if not found
    try {
      if (_sessionFile == null) {
        final docsDir = await getApplicationDocumentsDirectory();
        _sessionFile = File('${docsDir.path}/tokenx_session.json');
      }
      if (await _sessionFile!.exists()) {
        final content = await _sessionFile!.readAsString();
        if (content.isNotEmpty) {
          final decoded = jsonDecode(content);
          if (decoded is Map && decoded.containsKey(key)) {
            final fileVal = decoded[key]?.toString();
            if (fileVal != null) {
              _mem[key] = fileVal;
              return fileVal;
            }
          }
        }
      }
    } catch (e) {
      debugPrint('LocalStorageHelper.getString($key) file error: $e');
    }

    return _mem[key];
  }

  static Future<void> remove(String key) async {
    _mem.remove(key);
    await _flushToFile();
    try {
      _prefs ??= await SharedPreferences.getInstance();
      await _prefs?.remove(key);
    } catch (e) {
      debugPrint('LocalStorageHelper.remove($key) error: $e');
    }
  }

  static Future<void> removeByPrefix(String prefix) async {
    final matching = _mem.keys.where((k) => k.startsWith(prefix)).toList();
    for (final k in matching) {
      _mem.remove(k);
    }
    try {
      _prefs ??= await SharedPreferences.getInstance();
      final prefKeys =
          _prefs?.getKeys().where((k) => k.startsWith(prefix)).toList() ?? [];
      for (final k in prefKeys) {
        await _prefs?.remove(k);
      }
    } catch (e) {
      debugPrint('LocalStorageHelper.removeByPrefix($prefix) error: $e');
    }
    await _flushToFile();
  }
}
