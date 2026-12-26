// Gene - Nov, 03, 2026: Theme mode state notifier (Light / Dark mode toggle)
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../storage/local_key_value_store.dart';

/*
class ThemeModeNotifier extends StateNotifier<ThemeMode> {
  ThemeModeNotifier() : super(ThemeMode.light);

  void toggleTheme() {
    state = state == ThemeMode.light ? ThemeMode.dark : ThemeMode.light;
  }

  void setTheme(ThemeMode mode) {
    state = mode;
  }
}

final themeModeProvider = StateNotifierProvider<ThemeModeNotifier, ThemeMode>((
  ref,
) {
  return ThemeModeNotifier();
});
*/
// Gene - Dec, 25, 2026: persist theme mode across reloads via LocalKeyValueStore
class ThemeModeNotifier extends StateNotifier<ThemeMode> {
  static const String storageKey = 'bookit_theme_mode';
  final LocalKeyValueStore? _store;

  ThemeModeNotifier([this._store, bool autoLoad = true])
    : super(ThemeMode.light) {
    if (autoLoad && _store != null) {
      loadSavedTheme();
    }
  }

  Future<void> loadSavedTheme() async {
    final saved = await _store?.getString(storageKey);
    if (saved == 'dark') {
      state = ThemeMode.dark;
    } else if (saved == 'light') {
      state = ThemeMode.light;
    }
  }

  void toggleTheme() {
    final next = state == ThemeMode.light ? ThemeMode.dark : ThemeMode.light;
    state = next;
    _store?.setString(storageKey, next == ThemeMode.dark ? 'dark' : 'light');
  }

  void setTheme(ThemeMode mode) {
    state = mode;
    _store?.setString(storageKey, mode == ThemeMode.dark ? 'dark' : 'light');
  }
}

final themeModeProvider = StateNotifierProvider<ThemeModeNotifier, ThemeMode>((
  ref,
) {
  final store = ref.watch(localKeyValueStoreProvider);
  return ThemeModeNotifier(store);
});
