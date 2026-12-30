// Gene - Dec, 30, 2026: unit and widget tests for default PHP currency and live PHP/USD switch
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:bookit/core/currency/currency_provider.dart';
import 'package:bookit/core/storage/local_key_value_store.dart';
import 'package:bookit/features/admin/presentation/admin_shell_screen.dart';
import 'package:bookit/features/auth/presentation/profile_screen.dart';
import 'package:bookit/features/discovery/domain/discovery_filter_helper.dart';
import 'package:bookit/features/discovery/presentation/widgets/discovery_filter_bar.dart';
import 'package:bookit/main.dart';
import 'package:bookit/models/client_crm_profile.dart';
import 'package:bookit/models/platform_config.dart';

void main() {
  tearDown(() {
    PlatformConfig.activeDisplayCurrency = null;
  });

  group('DisplayCurrencyNotifier & PlatformConfig PHP/USD switching', () {
    test('defaults to PHP and persists switches between PHP and USD', () async {
      final store = InMemoryKeyValueStore();
      final notifier = DisplayCurrencyNotifier(store, autoLoad: false);

      expect(notifier.state, 'PHP');

      await notifier.toggleCurrency();
      expect(notifier.state, 'USD');
      expect(PlatformConfig.activeDisplayCurrency, 'USD');
      expect(await store.getString(DisplayCurrencyNotifier.storageKey), 'USD');

      // Reload from persistence
      final reloaded = DisplayCurrencyNotifier(store, autoLoad: false);
      await reloaded.loadSavedCurrency();
      expect(reloaded.state, 'USD');

      await reloaded.setCurrency('php');
      expect(reloaded.state, 'PHP');
      expect(PlatformConfig.activeDisplayCurrency, 'PHP');
      expect(await store.getString(DisplayCurrencyNotifier.storageKey), 'PHP');
    });

    test('PlatformConfig resolves PHP/USD override while keeping explicit third currencies', () {
      PlatformConfig.activeDisplayCurrency = 'PHP';
      expect(PlatformConfig.symbolFor('USD'), '₱');
      expect(PlatformConfig.symbolFor('PHP'), '₱');
      expect(
        PlatformConfig.formatCurrency(120, currencyCode: 'USD'),
        '₱120.00',
      );
      expect(PlatformConfig.symbolFor('JPY'), '¥');
      expect(
        PlatformConfig.formatCurrency(3000, currencyCode: 'JPY', decimals: 0),
        '¥3000',
      );

      const crm = ClientCrmProfile(
        id: 'c-1',
        name: 'Test Client',
        totalSpend: 470,
        totalVisits: 2,
        statusTag: 'VIP',
      );
      expect(crm.formattedSpend, '₱470.00');

      PlatformConfig.activeDisplayCurrency = 'USD';
      expect(PlatformConfig.symbolFor('PHP'), '\$');
      expect(
        PlatformConfig.formatCurrency(380, currencyCode: 'PHP'),
        '\$380.00',
      );
      expect(crm.formattedSpend, '\$470.00');
    });

    test('PlatformConfig defaults list PHP first', () {
      final defaults = PlatformConfig.defaults();
      expect(defaults.supportedCurrencies.first.code, 'PHP');
      expect(defaults.supportedCurrencies.first.symbol, '₱');
      expect(defaults.supportedCurrencies[1].code, 'USD');
    });

    test('DiscoveryPriceTier formats symbols dynamically', () {
      expect(DiscoveryPriceTier.budget.displayLabelFor('₱'), '₱ Budget');
      expect(DiscoveryPriceTier.mid.displayLabelFor('₱'), '₱₱ Mid');
      expect(DiscoveryPriceTier.premium.displayLabelFor('₱'), '₱₱₱ Premium');
      expect(DiscoveryPriceTier.budget.displayLabelFor('\$'), '\$ Budget');
    });
  });

  group('UI currency switch widgets', () {
    testWidgets('BookItApp defaults active display currency to PHP', (
      tester,
    ) async {
      await tester.binding.setSurfaceSize(const Size(1440, 900));
      tester.view.physicalSize = const Size(1440, 900);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(() async {
        await tester.binding.setSurfaceSize(null);
        tester.view.resetPhysicalSize();
        tester.view.resetDevicePixelRatio();
      });

      final store = InMemoryKeyValueStore();
      await tester.pumpWidget(
        ProviderScope(
          overrides: [localKeyValueStoreProvider.overrideWithValue(store)],
          child: const BookItApp(),
        ),
      );
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 300));

      expect(PlatformConfig.activeDisplayCurrency, 'PHP');
      expect(find.text('₱ PHP'), findsWidgets);

      await tester.tap(find.byTooltip('Switch Currency (PHP / USD)').first);
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 200));

      expect(PlatformConfig.activeDisplayCurrency, 'USD');
      expect(find.text('\$ USD'), findsWidgets);
    });

    testWidgets(
      'AdminShellScreen switches rendered amounts between ₱ PHP and \$ USD',
      (tester) async {
        await tester.binding.setSurfaceSize(const Size(1440, 900));
        tester.view.physicalSize = const Size(1440, 900);
        tester.view.devicePixelRatio = 1.0;
        addTearDown(() async {
          await tester.binding.setSurfaceSize(null);
          tester.view.resetPhysicalSize();
          tester.view.resetDevicePixelRatio();
        });

        final store = InMemoryKeyValueStore();
        PlatformConfig.activeDisplayCurrency = 'PHP';

        await tester.pumpWidget(
          ProviderScope(
            overrides: [localKeyValueStoreProvider.overrideWithValue(store)],
            child: const MaterialApp(home: AdminShellScreen()),
          ),
        );
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 300));

        expect(find.text('₱ PHP'), findsOneWidget);
        expect(find.textContaining('₱'), findsWidgets);

        await tester.tap(find.byTooltip('Switch Currency (PHP / USD)'));
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 200));

        expect(PlatformConfig.activeDisplayCurrency, 'USD');
        expect(find.text('\$ USD'), findsOneWidget);
        expect(find.textContaining('\$'), findsWidgets);
      },
    );

    testWidgets('ProfileScreen exposes segmented PHP / USD selector', (
      tester,
    ) async {
      await tester.binding.setSurfaceSize(const Size(1280, 900));
      tester.view.physicalSize = const Size(1280, 900);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(() async {
        await tester.binding.setSurfaceSize(null);
        tester.view.resetPhysicalSize();
        tester.view.resetDevicePixelRatio();
      });

      final store = InMemoryKeyValueStore();
      PlatformConfig.activeDisplayCurrency = 'PHP';

      await tester.pumpWidget(
        ProviderScope(
          overrides: [localKeyValueStoreProvider.overrideWithValue(store)],
          child: const MaterialApp(home: ProfileScreen()),
        ),
      );
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 200));

      expect(find.text('Display Currency'), findsOneWidget);
      expect(find.text('Philippine Peso (₱ PHP)'), findsOneWidget);

      final usdOption = find.text('\$ USD');
      await tester.ensureVisible(usdOption);
      await tester.pump();
      await tester.tap(usdOption);
      await tester.pump();

      expect(PlatformConfig.activeDisplayCurrency, 'USD');
      expect(find.text('US Dollar (\$ USD)'), findsOneWidget);
    });

    testWidgets(
      'DiscoveryFilterBar switches price tier labels on currency toggle',
      (tester) async {
        final store = InMemoryKeyValueStore();
        final container = ProviderContainer(
          overrides: [localKeyValueStoreProvider.overrideWithValue(store)],
        );
        addTearDown(container.dispose);

        PlatformConfig.activeDisplayCurrency = 'PHP';
        await tester.pumpWidget(
          UncontrolledProviderScope(
            container: container,
            child: const MaterialApp(
              home: Scaffold(body: DiscoveryFilterBar()),
            ),
          ),
        );
        await tester.pump();

        final priceTrigger = find.byTooltip('Filter by price tier');
        await tester.ensureVisible(priceTrigger);
        await tester.pump();
        await tester.tap(priceTrigger);
        await tester.pumpAndSettle();
        expect(find.text('₱ Budget'), findsOneWidget);
        await tester.tap(find.text('₱ Budget'));
        await tester.pumpAndSettle();
        expect(find.text('₱ Budget'), findsOneWidget);

        await container
            .read(displayCurrencyProvider.notifier)
            .setCurrency('USD');
        await tester.pump();
        expect(find.text('\$ Budget'), findsOneWidget);
      },
    );
  });
}
