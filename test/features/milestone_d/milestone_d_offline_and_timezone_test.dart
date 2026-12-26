// Gene - Dec, 25, 2026: TDD tests for LocalKeyValueStore, LocaleNotifier, OfflineSyncQueueNotifier, and TimezoneDisplayHelper
import 'package:bookit/core/constants/demo_data.dart';
import 'package:bookit/core/l10n/locale_provider.dart';
import 'package:bookit/core/storage/local_key_value_store.dart';
import 'package:bookit/core/theme/theme_mode_provider.dart';
import 'package:bookit/core/utils/timezone_display_helper.dart';
import 'package:bookit/l10n/app_localizations_en.dart';
import 'package:bookit/l10n/app_localizations_fil.dart';
import 'package:bookit/services/offline_sync_queue_service.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  group('LocalKeyValueStore, LocaleNotifier, ThemeModeNotifier & ARB l10n', () {
    test('persists locale and theme across notifier reloads and renders EN + FIL strings', () async {
      final store = InMemoryKeyValueStore();

      final locale1 = LocaleNotifier(store, autoLoad: false);
      expect(locale1.state.languageCode, 'en');
      await locale1.toggleLocale();
      expect(locale1.state.languageCode, 'fil');

      final locale2 = LocaleNotifier(store, autoLoad: false);
      await locale2.loadSavedLocale();
      expect(locale2.state.languageCode, 'fil');

      final theme1 = ThemeModeNotifier(store, false);
      theme1.toggleTheme();
      expect(theme1.state, ThemeMode.dark);

      final theme2 = ThemeModeNotifier(store, false);
      await theme2.loadSavedTheme();
      expect(theme2.state, ThemeMode.dark);

      final en = AppLocalizationsEn();
      final fil = AppLocalizationsFil();
      expect(en.bookAgain, 'Book Again');
      expect(fil.bookAgain, 'Mag-book Muli');
      expect(en.offlineSyncQueued(2), '2 offline updates queued');
      expect(fil.offlineSyncQueued(2), '2 offline na update ang nakapila');
    });
  });

  group('OfflineSyncQueueNotifier', () {
    test('persists queued reception mutations across reload and replays FIFO with retry error handling', () async {
      final store = InMemoryKeyValueStore();
      final queue1 = OfflineSyncQueueNotifier(store, autoLoad: false);

      await queue1.enqueue(
        bookingId: 'bk-1',
        businessId: 'biz-1',
        operation: 'check_in',
        summary: 'Check in Michael Chen',
      );
      await queue1.enqueue(
        bookingId: 'bk-2',
        businessId: 'biz-1',
        operation: 'complete',
        summary: 'Complete Elena Cruz',
      );
      expect(queue1.state.length, 2);

      // Simulate cold restart by hydrating a fresh notifier from the same store
      final queue2 = OfflineSyncQueueNotifier(store, autoLoad: false);
      await queue2.loadPersisted();
      expect(queue2.state.length, 2);
      expect(queue2.state.first.bookingId, 'bk-1');

      // Replay: first succeeds, second throws transient error -> stays failed with retryCount 1
      final replayedOrder = <String>[];
      final result = await queue2.replayPending(
        executor: (mutation) async {
          replayedOrder.add(mutation.bookingId);
          if (mutation.bookingId == 'bk-2') {
            throw Exception('Network timeout');
          }
        },
      );

      expect(replayedOrder, ['bk-1', 'bk-2']);
      expect(result.syncedCount, 1);
      expect(result.failedCount, 1);
      expect(queue2.state.length, 1);
      expect(queue2.state.first.bookingId, 'bk-2');
      expect(queue2.state.first.status, OfflineMutationStatus.failed);
      expect(queue2.state.first.retryCount, 1);
      expect(queue2.state.first.lastError, contains('Network timeout'));

      // Second replay succeeds -> queue empties cleanly
      final secondResult = await queue2.replayPending(executor: (_) async {});
      expect(secondResult.syncedCount, 1);
      expect(secondResult.failedCount, 0);
      expect(queue2.state, isEmpty);
    });
  });

  group('TimezoneDisplayHelper', () {
    test('resolves clinic timezone and shows dual-timezone conversion when viewer offset differs', () {
      final phClinic = DemoData.freshBusinesses.first.copyWith(
        city: 'Makati',
        settings: const {'currency': 'PHP', 'timezone': 'Asia/Manila'},
      );
      final tz = TimezoneDisplayHelper.resolveForBusiness(phClinic);
      expect(tz.ianaName, 'Asia/Manila');
      expect(tz.shortLabel, 'PHT');
      expect(tz.utcOffset, const Duration(hours: 8));

      final slot = DateTime(2027, 2, 1, 14, 0);

      // Same offset (UTC+8 viewer) -> crisp single timezone label
      final sameTz = TimezoneDisplayHelper.formatSlotWithTimezone(
        slot,
        business: phClinic,
        viewerOffsetOverride: const Duration(hours: 8),
      );
      expect(sameTz, '2:00 PM PHT');

      // Different offset (UTC-8 viewer, 16 hours behind Manila) -> shows both clinic & viewer time
      final diffTz = TimezoneDisplayHelper.formatSlotWithTimezone(
        slot,
        business: phClinic,
        viewerOffsetOverride: const Duration(hours: -8),
      );
      expect(diffTz, contains('2:00 PM PHT'));
      expect(diffTz, contains('10:00 PM your time'));
    });
  });
}
