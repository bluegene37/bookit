// Gene - Dec, 25, 2026: clinic-scoped promo code validation, redemption, and admin CRUD service
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:uuid/uuid.dart';

import '../core/constants/supabase_config.dart';
import '../core/utils/app_error_logger.dart';
import '../models/promo_code.dart';
import 'supabase_service.dart';

class PromoNotifier extends StateNotifier<List<PromoCode>> {
  PromoNotifier({bool autoLoad = true})
    : super(
        (SupabaseService.client == null && SupabaseConfig.isDemoModeEnabled)
            ? List<PromoCode>.from(SupabaseService.mockPromoCodes)
            : const [],
      ) {
    if (autoLoad) {
      loadPromoCodes();
    }
  }

  Future<void> loadPromoCodes({String? businessId}) async {
    final client = SupabaseService.client;
    if (client == null) {
      if (SupabaseConfig.isDemoModeEnabled) {
        final all = List<PromoCode>.from(SupabaseService.mockPromoCodes);
        state = businessId == null
            ? all
            : all.where((p) => p.businessId == businessId).toList();
      }
      return;
    }

    try {
      var query = client.from('promo_codes').select();
      if (businessId != null) {
        query = query.eq('business_id', businessId);
      }
      final data = await query.order('created_at', ascending: false);
      state = (data as List)
          .whereType<Map>()
          .map((row) => PromoCode.fromJson(Map<String, dynamic>.from(row)))
          .toList();
    } catch (e, st) {
      AppErrorLogger.report(
        service: 'PromoNotifier',
        operation: 'loadPromoCodes',
        error: e,
        stackTrace: st,
      );
    }
  }

  Future<PromoValidationResult> validatePromoCode({
    required String businessId,
    required String code,
    required double subtotal,
    List<String> serviceIds = const [],
    String? clientId,
  }) async {
    final cleaned = code.trim().toUpperCase();
    if (cleaned.isEmpty) {
      return PromoValidationResult.invalid('empty', 'Enter a promo code.');
    }

    final client = SupabaseService.client;
    if (client != null) {
      try {
        final res = await client.rpc(
          'validate_promo_code',
          params: {
            'p_business_id': businessId,
            'p_code': cleaned,
            'p_subtotal': subtotal,
            'p_service_ids': serviceIds.isEmpty ? null : serviceIds,
          },
        );
        if (res is Map) {
          return PromoValidationResult.fromJson(Map<String, dynamic>.from(res));
        }
      } catch (e, st) {
        AppErrorLogger.report(
          service: 'PromoNotifier',
          operation: 'validatePromoCode',
          error: e,
          stackTrace: st,
        );
        return PromoValidationResult.invalid(
          'server_error',
          'Could not verify promo code right now.',
        );
      }
    }

    if (!SupabaseConfig.isDemoModeEnabled) {
      return PromoValidationResult.invalid(
        'offline',
        'Promo verification requires an active backend connection.',
      );
    }

    return _validateLocal(
      businessId: businessId,
      code: cleaned,
      subtotal: subtotal,
      serviceIds: serviceIds,
      clientId: clientId,
    );
  }

  PromoValidationResult _validateLocal({
    required String businessId,
    required String code,
    required double subtotal,
    List<String> serviceIds = const [],
    String? clientId,
  }) {
    final pool = state.isNotEmpty ? state : SupabaseService.mockPromoCodes;
    final matches = pool.where(
      (p) => p.businessId == businessId && p.normalizedCode == code,
    );
    if (matches.isEmpty) {
      return PromoValidationResult.invalid(
        'not_found',
        'Promo code is invalid or inactive.',
      );
    }
    final promo = matches.first;
    final now = DateTime.now();

    if (!promo.isActive) {
      return PromoValidationResult.invalid(
        'not_found',
        'Promo code is invalid or inactive.',
      );
    }
    if (promo.startsAt != null && now.isBefore(promo.startsAt!)) {
      return PromoValidationResult.invalid(
        'not_started',
        'This promo code is not active yet.',
      );
    }
    if (promo.expiresAt != null && now.isAfter(promo.expiresAt!)) {
      return PromoValidationResult.invalid(
        'expired',
        'This promo code has expired.',
      );
    }
    if (promo.maxUses != null && promo.currentUses >= promo.maxUses!) {
      return PromoValidationResult.invalid(
        'limit_reached',
        'This promo code has reached its usage limit.',
      );
    }
    if (clientId != null && clientId.isNotEmpty) {
      final key = '${promo.id}:$clientId';
      final clientUses = SupabaseService.mockPromoRedemptions[key] ?? 0;
      if (clientUses >= promo.maxUsesPerClient) {
        return PromoValidationResult.invalid(
          'client_limit_reached',
          'You have already redeemed this promo code.',
        );
      }
    }
    if (subtotal < promo.minSpend) {
      return PromoValidationResult.invalid(
        'min_spend',
        'Minimum spend of ${promo.minSpend.toStringAsFixed(0)} is required for this code.',
      );
    }
    if (promo.applicableServiceIds.isNotEmpty) {
      final overlaps = serviceIds.any(promo.applicableServiceIds.contains);
      if (!overlaps) {
        return PromoValidationResult.invalid(
          'service_ineligible',
          'This promo code does not apply to the selected services.',
        );
      }
    }

    final discount = promo.calculateDiscount(subtotal);
    final finalTotal = double.parse(
      (subtotal - discount).clamp(0.0, double.infinity).toStringAsFixed(2),
    );
    return PromoValidationResult(
      valid: true,
      promoCodeId: promo.id,
      code: promo.normalizedCode,
      discountType: promo.discountType,
      discountValue: promo.discountValue,
      discountAmount: discount,
      finalTotal: finalTotal,
    );
  }

  Future<PromoValidationResult> redeemPromoCode({
    required String businessId,
    required String bookingId,
    required String clientId,
    required String code,
    required double subtotal,
    List<String> serviceIds = const [],
  }) async {
    final cleaned = code.trim().toUpperCase();
    final client = SupabaseService.client;
    if (client != null) {
      try {
        final res = await client.rpc(
          'redeem_promo_code',
          params: {'p_booking_id': bookingId, 'p_code': cleaned},
        );
        if (res is Map) {
          final map = Map<String, dynamic>.from(res);
          return PromoValidationResult(
            valid: true,
            promoCodeId: map['promo_code_id'] as String?,
            code: map['code'] as String? ?? cleaned,
            discountAmount: (map['discount_amount'] as num?)?.toDouble() ?? 0.0,
            finalTotal: (map['total_price'] as num?)?.toDouble() ?? subtotal,
          );
        }
      } catch (e, st) {
        AppErrorLogger.report(
          service: 'PromoNotifier',
          operation: 'redeemPromoCode',
          error: e,
          stackTrace: st,
        );
        return PromoValidationResult.invalid('redeem_failed', e.toString());
      }
    }

    if (!SupabaseConfig.isDemoModeEnabled) {
      return PromoValidationResult.invalid(
        'offline',
        'Promo redemption requires an active backend connection.',
      );
    }

    final check = _validateLocal(
      businessId: businessId,
      code: cleaned,
      subtotal: subtotal,
      serviceIds: serviceIds,
      clientId: clientId,
    );
    if (!check.valid || check.promoCodeId == null) return check;

    final promoId = check.promoCodeId!;
    final key = '$promoId:$clientId';
    SupabaseService.mockPromoRedemptions[key] =
        (SupabaseService.mockPromoRedemptions[key] ?? 0) + 1;

    final idx = SupabaseService.mockPromoCodes.indexWhere(
      (p) => p.id == promoId,
    );
    if (idx != -1) {
      final prev = SupabaseService.mockPromoCodes[idx];
      SupabaseService.mockPromoCodes[idx] = prev.copyWith(
        currentUses: prev.currentUses + 1,
      );
    }
    state = state
        .map(
          (p) =>
              p.id == promoId ? p.copyWith(currentUses: p.currentUses + 1) : p,
        )
        .toList();

    return check;
  }

  Future<PromoCode> createPromoCode(PromoCode promo) async {
    final normalized = promo.copyWith(
      id: promo.id.isEmpty ? const Uuid().v4() : promo.id,
      code: promo.normalizedCode,
      createdAt: promo.createdAt ?? DateTime.now(),
    );

    final client = SupabaseService.client;
    if (client != null) {
      final res = await client
          .from('promo_codes')
          .insert(normalized.toJson())
          .select()
          .single();
      final created = PromoCode.fromJson(Map<String, dynamic>.from(res));
      state = [created, ...state];
      return created;
    }

    if (!SupabaseConfig.isDemoModeEnabled) {
      throw StateError('Creating promo codes requires a Supabase connection.');
    }

    final duplicate = state.any(
      (p) =>
          p.businessId == normalized.businessId &&
          p.normalizedCode == normalized.normalizedCode,
    );
    if (duplicate) {
      throw StateError(
        'Promo code "${normalized.normalizedCode}" already exists.',
      );
    }

    SupabaseService.mockPromoCodes.insert(0, normalized);
    state = [normalized, ...state];
    return normalized;
  }

  Future<void> togglePromoActive(String promoId, bool isActive) async {
    final client = SupabaseService.client;
    if (client != null) {
      await client
          .from('promo_codes')
          .update({'is_active': isActive})
          .eq('id', promoId);
      state = state
          .map((p) => p.id == promoId ? p.copyWith(isActive: isActive) : p)
          .toList();
      return;
    }

    if (!SupabaseConfig.isDemoModeEnabled) {
      throw StateError('Updating promo codes requires a Supabase connection.');
    }

    final idx = SupabaseService.mockPromoCodes.indexWhere(
      (p) => p.id == promoId,
    );
    if (idx != -1) {
      SupabaseService.mockPromoCodes[idx] = SupabaseService.mockPromoCodes[idx]
          .copyWith(isActive: isActive);
    }
    state = state
        .map((p) => p.id == promoId ? p.copyWith(isActive: isActive) : p)
        .toList();
  }

  Future<void> deletePromoCode(String promoId) async {
    final client = SupabaseService.client;
    if (client != null) {
      await client.from('promo_codes').delete().eq('id', promoId);
      state = state.where((p) => p.id != promoId).toList();
      return;
    }

    if (!SupabaseConfig.isDemoModeEnabled) {
      throw StateError('Deleting promo codes requires a Supabase connection.');
    }

    SupabaseService.mockPromoCodes.removeWhere((p) => p.id == promoId);
    state = state.where((p) => p.id != promoId).toList();
  }

  void syncFromDemoStore() {
    if (SupabaseService.client == null && SupabaseConfig.isDemoModeEnabled) {
      state = List<PromoCode>.from(SupabaseService.mockPromoCodes);
    }
  }
}

final promoCodesProvider =
    StateNotifierProvider<PromoNotifier, List<PromoCode>>((ref) {
      return PromoNotifier();
    });

final businessPromoCodesProvider = Provider.family<List<PromoCode>, String>((
  ref,
  businessId,
) {
  final all = ref.watch(promoCodesProvider);
  return all.where((p) => p.businessId == businessId).toList();
});
