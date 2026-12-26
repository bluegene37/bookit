// Gene - Dec, 25, 2026: persisted EN/FIL locale state notifier and null-safe l10n lookup helper
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../l10n/app_localizations.dart';
import '../storage/local_key_value_store.dart';

class LocaleNotifier extends StateNotifier<Locale> {
  static const String storageKey = 'bookit_locale_code';
  static const List<Locale> supported = [Locale('en'), Locale('fil')];

  final LocalKeyValueStore _store;

  LocaleNotifier(this._store, {bool autoLoad = true})
    : super(const Locale('en')) {
    if (autoLoad) {
      loadSavedLocale();
    }
  }

  Future<void> loadSavedLocale() async {
    final saved = await _store.getString(storageKey);
    if (saved == 'fil') {
      state = const Locale('fil');
    } else if (saved == 'en') {
      state = const Locale('en');
    }
  }

  Future<void> setLocale(Locale locale) async {
    final code = locale.languageCode == 'fil' ? 'fil' : 'en';
    state = Locale(code);
    await _store.setString(storageKey, code);
  }

  Future<void> toggleLocale() {
    return setLocale(
      state.languageCode == 'en' ? const Locale('fil') : const Locale('en'),
    );
  }
}

final localeProvider = StateNotifierProvider<LocaleNotifier, Locale>((ref) {
  final store = ref.watch(localKeyValueStoreProvider);
  return LocaleNotifier(store);
});

extension L10nContextX on BuildContext {
  AppLocalizations? get l10nOrNull => AppLocalizations.of(this);
}
