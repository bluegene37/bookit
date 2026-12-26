// Gene - Dec, 25, 2026: pluggable key-value local store backed by SharedPreferences in runtime and in-memory map in tests
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:shared_preferences/shared_preferences.dart';

abstract class LocalKeyValueStore {
  Future<String?> getString(String key);
  Future<void> setString(String key, String value);
  Future<void> remove(String key);
}

class SharedPreferencesStore implements LocalKeyValueStore {
  SharedPreferences? _cached;

  Future<SharedPreferences?> _instance() async {
    try {
      _cached ??= await SharedPreferences.getInstance();
      return _cached;
    } catch (_) {
      return null;
    }
  }

  @override
  Future<String?> getString(String key) async {
    final prefs = await _instance();
    return prefs?.getString(key);
  }

  @override
  Future<void> setString(String key, String value) async {
    final prefs = await _instance();
    await prefs?.setString(key, value);
  }

  @override
  Future<void> remove(String key) async {
    final prefs = await _instance();
    await prefs?.remove(key);
  }
}

class InMemoryKeyValueStore implements LocalKeyValueStore {
  final Map<String, String> _data = {};

  @override
  Future<String?> getString(String key) async => _data[key];

  @override
  Future<void> setString(String key, String value) async {
    _data[key] = value;
  }

  @override
  Future<void> remove(String key) async {
    _data.remove(key);
  }

  Map<String, String> snapshot() => Map<String, String>.unmodifiable(_data);
}

final localKeyValueStoreProvider = Provider<LocalKeyValueStore>(
  (ref) => SharedPreferencesStore(),
);
