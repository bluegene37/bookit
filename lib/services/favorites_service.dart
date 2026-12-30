// Gene - Dec, 25, 2026: synced client favorites service with optimistic toggle and Demo Sandbox parity
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../core/constants/supabase_config.dart';
import '../core/utils/app_error_logger.dart';
import 'auth_service.dart';
import 'supabase_service.dart';

class FavoritesNotifier extends StateNotifier<Set<String>> {
  final Ref? _ref;

  /*
  FavoritesNotifier({Ref? ref, bool autoLoad = true})
    : _ref = ref,
      super(
  */
  // Gene - Dec, 30, 2026: use initializing formal for optional _ref field
  FavoritesNotifier({this._ref, bool autoLoad = true})
    : super(
        (SupabaseService.client == null && SupabaseConfig.isDemoModeEnabled)
            ? Set<String>.from(SupabaseService.mockFavoriteBusinessIds)
            : const <String>{},
      ) {
    if (autoLoad) {
      loadFavorites();
    }
  }

  bool isFavorite(String businessId) => state.contains(businessId);

  Future<void> loadFavorites() async {
    final client = SupabaseService.client;
    if (client == null) {
      if (SupabaseConfig.isDemoModeEnabled) {
        state = Set<String>.from(SupabaseService.mockFavoriteBusinessIds);
      }
      return;
    }

    final userId =
        _ref?.read(authProvider).user?.id ?? client.auth.currentUser?.id;
    if (userId == null) {
      state = const <String>{};
      return;
    }

    try {
      final rows = await client
          .from('client_favorites')
          .select('business_id')
          .eq('user_id', userId)
          .order('created_at', ascending: false);
      final ids = (rows as List)
          .whereType<Map>()
          .map((r) => r['business_id']?.toString() ?? '')
          .where((id) => id.isNotEmpty)
          .toSet();
      state = ids;
    } catch (e, st) {
      AppErrorLogger.report(
        service: 'FavoritesNotifier',
        operation: 'loadFavorites',
        error: e,
        stackTrace: st,
      );
    }
  }

  Future<bool> toggleFavorite(String businessId) async {
    final previous = Set<String>.from(state);
    final shouldSave = !previous.contains(businessId);

    final client = SupabaseService.client;
    if (client != null) {
      final userId =
          _ref?.read(authProvider).user?.id ?? client.auth.currentUser?.id;
      if (userId == null) {
        throw StateError('Sign in to save favorite businesses.');
      }

      // Optimistic UI update
      final optimistic = Set<String>.from(previous);
      if (shouldSave) {
        optimistic.add(businessId);
      } else {
        optimistic.remove(businessId);
      }
      state = optimistic;

      try {
        if (shouldSave) {
          await client.from('client_favorites').upsert({
            'user_id': userId,
            'business_id': businessId,
          });
        } else {
          await client
              .from('client_favorites')
              .delete()
              .eq('user_id', userId)
              .eq('business_id', businessId);
        }
        return shouldSave;
      } catch (e, st) {
        state = previous;
        AppErrorLogger.report(
          service: 'FavoritesNotifier',
          operation: 'toggleFavorite',
          error: e,
          stackTrace: st,
        );
        rethrow;
      }
    }

    if (!SupabaseConfig.isDemoModeEnabled) {
      throw StateError('Saving favorites requires an active connection.');
    }

    final next = Set<String>.from(previous);
    if (shouldSave) {
      next.add(businessId);
      SupabaseService.mockFavoriteBusinessIds.add(businessId);
    } else {
      next.remove(businessId);
      SupabaseService.mockFavoriteBusinessIds.remove(businessId);
    }
    state = next;
    return shouldSave;
  }

  void syncFromDemoStore() {
    if (SupabaseService.client == null && SupabaseConfig.isDemoModeEnabled) {
      state = Set<String>.from(SupabaseService.mockFavoriteBusinessIds);
    }
  }
}

final favoritesProvider = StateNotifierProvider<FavoritesNotifier, Set<String>>(
  (ref) {
    return FavoritesNotifier(ref: ref);
  },
);

/*
final isBusinessFavoriteProvider = Provider.family<bool, String>((
  ref,
  businessId,
) {
  return ref.watch(favoritesProvider).contains(businessId);
});
*/
// Gene - Dec, 25, 2026: use .select() so toggling one business does not rebuild every other card heart
final isBusinessFavoriteProvider = Provider.family<bool, String>((
  ref,
  businessId,
) {
  return ref.watch(favoritesProvider.select((ids) => ids.contains(businessId)));
});
