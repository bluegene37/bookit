// Gene - Dec, 30, 2026: persisted PHP/USD display currency notifier defaulting to PHP
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../models/platform_config.dart';
import '../storage/local_key_value_store.dart';

class DisplayCurrencyNotifier extends StateNotifier<String> {
  static const String storageKey = 'bookit_display_currency';
  static const String defaultCurrency = 'PHP';
  static const List<String> supported = ['PHP', 'USD'];

  final LocalKeyValueStore _store;

  DisplayCurrencyNotifier(this._store, {bool autoLoad = true})
    : super(defaultCurrency) {
    if (autoLoad) {
      loadSavedCurrency();
    }
  }

  static String normalize(String? raw) {
    final upper = (raw ?? '').trim().toUpperCase();
    return upper == 'USD' ? 'USD' : 'PHP';
  }

  Future<void> loadSavedCurrency() async {
    final saved = await _store.getString(storageKey);
    if (saved == null || saved.trim().isEmpty) return;
    final normalized = normalize(saved);
    state = normalized;
    if (PlatformConfig.activeDisplayCurrency != null) {
      PlatformConfig.activeDisplayCurrency = normalized;
    }
  }

  Future<void> setCurrency(String code) async {
    final normalized = normalize(code);
    PlatformConfig.activeDisplayCurrency = normalized;
    state = normalized;
    await _store.setString(storageKey, normalized);
  }

  Future<void> toggleCurrency() {
    return setCurrency(state == 'PHP' ? 'USD' : 'PHP');
  }
}

final displayCurrencyProvider =
    StateNotifierProvider<DisplayCurrencyNotifier, String>((ref) {
      final store = ref.watch(localKeyValueStoreProvider);
      return DisplayCurrencyNotifier(store);
    });
