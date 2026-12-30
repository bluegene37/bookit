// Gene - Nov, 03, 2026: Refactored HomeDiscoveryScreen with Client Profile navigation and 4-tab mobile BottomNavigationBar
import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../core/theme/neumorphic_colors.dart';
// Gene - Nov, 22, 2026: Added AppErrorFormatter import for user-friendly business list load error display
import '../../../core/utils/app_error_formatter.dart';
import '../../../core/theme/theme_mode_provider.dart';
import '../../../core/widgets/neumorphic_container.dart';
import '../../../core/widgets/neumorphic_text_field.dart';
import '../../../core/widgets/neumorphic_chip.dart';
import '../../../services/business_service.dart';
import '../../../services/notification_service.dart';
import '../../../services/auth_service.dart';
// Gene - Nov, 22, 2026: Added PlatformConfigService import for DB-driven marketplace branding & placeholders
import '../../../services/platform_config_service.dart';
// Gene - Nov, 05, 2026: Added demo_persona_switcher and safe_network_image imports
import '../../../core/widgets/demo_persona_switcher.dart';
import '../../../core/widgets/safe_network_image.dart';
// Gene - Nov 06, 2026: Added DiscoveryMapView import for interactive map view toggle
import 'widgets/discovery_map_view.dart';
// Gene - Nov, 08, 2026: Added BookItLogo import for minimalist Geometric 'B' + Checkmark brand mark
import '../../../core/widgets/bookit_logo.dart';
// Gene - Dec, 25, 2026: import Milestone C discovery filters, next-slot badges, favorites, Book Again strip, and shimmers
import '../../../core/widgets/shimmer_skeleton.dart';
// Gene - Dec, 25, 2026: import persisted EN/FIL locale switcher
import '../../../core/l10n/locale_provider.dart';
// Gene - Dec, 30, 2026: import persisted PHP/USD display currency switcher
import '../../../core/currency/currency_provider.dart';
import '../../../services/blockout_service.dart';
import '../../../services/booking_service.dart';
import '../../../services/favorites_service.dart';
import '../../../services/supabase_service.dart';
import '../domain/discovery_filter_helper.dart';
import '../domain/next_slot_availability_helper.dart';
import 'widgets/book_again_strip.dart';
import 'widgets/discovery_filter_bar.dart';
import 'widgets/favorite_heart_button.dart';
import 'widgets/next_slot_badge.dart';

/*
class HomeDiscoveryScreen extends ConsumerWidget {
  const HomeDiscoveryScreen({super.key});
  ...
*/

// Gene - Nov, 22, 2026: Converted to ConsumerStatefulWidget to keep Search TextEditingController synchronized on Clear/Reset Filters & consume DB branding config
class HomeDiscoveryScreen extends ConsumerStatefulWidget {
  const HomeDiscoveryScreen({super.key});

  @override
  ConsumerState<HomeDiscoveryScreen> createState() =>
      _HomeDiscoveryScreenState();
}

class _HomeDiscoveryScreenState extends ConsumerState<HomeDiscoveryScreen> {
  late final TextEditingController _searchController;
  // Gene - December, 2, 2026: Debounce discovery search input (300ms) to avoid hammering Supabase on every keystroke (#33)
  Timer? _searchDebounce;

  @override
  void initState() {
    super.initState();
    _searchController = TextEditingController(
      text: ref.read(searchQueryProvider),
    );
  }

  @override
  void dispose() {
    _searchDebounce?.cancel();
    _searchController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    // Gene - Nov, 03, 2026: Watch authProvider for profile icon and state reactivity
    final authState = ref.watch(authProvider);
    // Gene - Dec, 30, 2026: rebuild discovery cards when PHP/USD display currency or EN/FIL locale changes
    ref.watch(displayCurrencyProvider);
    final activeLocale = ref.watch(localeProvider);
    final l10n = context.l10nOrNull;
    final isFil = activeLocale.languageCode == 'fil';
    final businessesAsync = ref.watch(businessListProvider);
    final selectedCategory = ref.watch(selectedCategoryProvider);
    // Gene - Nov, 7, 2026: Watch searchQueryProvider to render an interactive clear search button and filter reset state
    final searchQuery = ref.watch(searchQueryProvider);
    if (_searchController.text != searchQuery && searchQuery.isEmpty) {
      _searchController.clear();
    }
    final platformConfig = ref.watch(activePlatformConfigProvider);
    final branding = platformConfig.branding;
    final unreadCount = ref.watch(unreadNotificationCountProvider);
    final isMapView = ref.watch(isDiscoveryMapViewProvider);
    // final themeMode = ref.watch(themeModeProvider);

    final isDark = Theme.of(context).brightness == Brightness.dark;
    final accent = isDark
        ? NeumorphicColors.tealLight
        : NeumorphicColors.tealPrimary;
    // Gene - Nov, 14, 2026: Detect compact mobile widths so header consolidates secondary actions and avoids 320px/375px horizontal crowding
    final screenWidth = MediaQuery.sizeOf(context).width;
    final isCompactHeader = screenWidth < 460;

    /*
    // Gene - Nov, 03, 2026: Hardcoded static categories
    final categories = ['All', 'Dental', 'Medical', 'Recovery Stay', 'Wellness'];
    */
    // Gene - Nov, 04, 2026: Dynamic categories loaded from businessCategoriesProvider
    final categoriesAsync = ref.watch(businessCategoriesProvider);

    return Scaffold(
      body: SafeArea(
        child: CustomScrollView(
          slivers: [
            // App Bar with Brand Logo, Theme Toggle, and Notifications (Client Only)
            SliverToBoxAdapter(
              child: Padding(
                // padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 12),
                // Gene - Nov, 14, 2026: Responsive header padding & compact overflow menu (< 460px) to prevent 320px@1.5x overflow and preserve crisp 'BookIt' header width
                padding: EdgeInsets.symmetric(
                  horizontal: screenWidth < 360 ? 12 : 20,
                  vertical: 12,
                ),
                child: Row(
                  children: [
                    /*
                    // Gene - Nov, 03, 2026: Placeholder health_and_safety_rounded brand icon
                    // Brand Icon
                    NeumorphicContainer(
                      isCircle: true,
                      width: 44,
                      height: 44,
                      child: Icon(Icons.health_and_safety_rounded, color: accent, size: 24),
                    ),
                    */
                    // Gene - Nov, 08, 2026: Replaced placeholder icon with minimalist Geometric 'B' + Checkmark BookItLogo
                    BookItLogo(size: isCompactHeader ? 36 : 44),
                    SizedBox(width: isCompactHeader ? 8 : 12),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            branding.appName,
                            // Gene - Nov, 14, 2026: Added ellipsis overflow guard for narrow 320px @ 1.5x viewports
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: TextStyle(
                              fontSize: 22,
                              fontWeight: FontWeight.w800,
                              letterSpacing: -0.5,
                              color: isDark
                                  ? NeumorphicColors.darkTextPrimary
                                  : NeumorphicColors.lightTextPrimary,
                            ),
                          ),
                          Text(
                            // branding.discoverySubtitle,
                            isFil
                                ? (l10n?.discoverySubtitle ??
                                      branding.discoverySubtitle)
                                : branding.discoverySubtitle,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: TextStyle(
                              fontSize: 12,
                              color: isDark
                                  ? NeumorphicColors.darkTextSecondary
                                  : NeumorphicColors.lightTextSecondary,
                            ),
                          ),
                        ],
                      ),
                    ),

                    if (!isCompactHeader) ...[
                      // Web Only: Link to Admin Portal
                      // Gene - Nov, 03, 2026: Unconditional wide TextButton.icon replaced by role-gated responsive entry
                      // if (kIsWeb) ...

                      // Gene - Nov, 05, 2026: Universal cross-platform Admin Portal entrypoint (updated to canAccessAdminPortal for RBAC clarity)
                      // if (authState.canAccessAdminPortal || kIsWeb) ...[
                      // Gene - December, 2, 2026: Hide Admin Portal link from authenticated 'client' role on Web (#35)
                      if (authState.canAccessAdminPortal ||
                          (kIsWeb && !authState.isAuthenticated)) ...[
                        if (screenWidth < 600)
                          IconButton(
                            tooltip: 'Admin Portal',
                            icon: Icon(
                              Icons.admin_panel_settings_outlined,
                              color: accent,
                            ),
                            onPressed: () => context.go('/admin'),
                          )
                        else ...[
                          TextButton.icon(
                            icon: const Icon(
                              Icons.admin_panel_settings_outlined,
                              size: 16,
                            ),
                            label: const Text('Admin Portal'),
                            style: TextButton.styleFrom(
                              foregroundColor: accent,
                            ),
                            onPressed: () => context.go('/admin'),
                          ),
                          const SizedBox(width: 4),
                        ],
                      ],

                      // Gene - Nov, 14, 2026: Gate Demo Persona Switcher button behind AuthNotifier.isDemoModeEnabled
                      if (AuthNotifier.isDemoModeEnabled)
                        IconButton(
                          tooltip: 'Switch Demo Persona',
                          icon: Icon(
                            Icons.switch_account_outlined,
                            color: accent,
                          ),
                          onPressed: () =>
                              DemoPersonaSwitcherDialog.show(context),
                        ),

                      // Theme Toggle Button (Light/Dark Mode)
                      IconButton(
                        tooltip: isDark
                            ? 'Switch to Light Mode'
                            : 'Switch to Dark Mode',
                        icon: Icon(
                          isDark
                              ? Icons.light_mode_outlined
                              : Icons.dark_mode_outlined,
                          color: isDark
                              ? Colors.amber
                              : NeumorphicColors.lightTextSecondary,
                        ),
                        onPressed: () {
                          ref.read(themeModeProvider.notifier).toggleTheme();
                        },
                      ),

                      // Gene - Dec, 25, 2026: compact EN/FIL language toggle in desktop/tablet header
                      IconButton(
                        tooltip: 'Switch Language (EN / FIL)',
                        icon: Text(
                          ref.watch(localeProvider).languageCode.toUpperCase(),
                          style: TextStyle(
                            fontSize: 12,
                            fontWeight: FontWeight.w800,
                            color: accent,
                          ),
                        ),
                        onPressed: () {
                          ref.read(localeProvider.notifier).toggleLocale();
                        },
                      ),

                      // Gene - Dec, 30, 2026: compact PHP/USD currency toggle in desktop/tablet header
                      Builder(
                        builder: (context) {
                          final activeCurrency = ref.watch(
                            displayCurrencyProvider,
                          );
                          final sym = activeCurrency == 'USD' ? '\$' : '₱';
                          return IconButton(
                            tooltip: 'Switch Currency (PHP / USD)',
                            icon: Text(
                              '$sym $activeCurrency',
                              style: TextStyle(
                                fontSize: 12,
                                fontWeight: FontWeight.w800,
                                color: accent,
                              ),
                            ),
                            onPressed: () {
                              ref
                                  .read(displayCurrencyProvider.notifier)
                                  .toggleCurrency();
                            },
                          );
                        },
                      ),
                    ],

                    // Notifications Button with Unread Badge
                    Stack(
                      clipBehavior: Clip.none,
                      children: [
                        // IconButton(icon: const Icon(Icons.notifications_outlined), onPressed: () => context.push('/notifications')),
                        // Gene - Nov, 14, 2026: Added accessible tooltip and ExcludeSemantics on decorative badge count
                        IconButton(
                          tooltip: unreadCount > 0
                              ? 'Notifications ($unreadCount unread)'
                              : 'Notifications',
                          icon: const Icon(Icons.notifications_outlined),
                          onPressed: () => context.push('/notifications'),
                        ),
                        if (unreadCount > 0) ...[
                          Positioned(
                            right: 8,
                            top: 8,
                            child: ExcludeSemantics(
                              child: IgnorePointer(
                                child: Container(
                                  padding: const EdgeInsets.all(4),
                                  decoration: const BoxDecoration(
                                    color: NeumorphicColors.error,
                                    shape: BoxShape.circle,
                                  ),
                                  child: Text(
                                    '$unreadCount',
                                    style: const TextStyle(
                                      color: Colors.white,
                                      fontSize: 10,
                                      fontWeight: FontWeight.bold,
                                    ),
                                  ),
                                ),
                              ),
                            ),
                          ),
                        ],
                      ],
                    ),

                    // Gene - Nov, 03, 2026: Profile icon button in top discovery bar
                    IconButton(
                      tooltip: 'My Profile',
                      icon: CircleAvatar(
                        radius: 14,
                        backgroundColor: accent.withValues(alpha: 0.18),
                        child: Icon(
                          authState.isAuthenticated
                              ? Icons.person
                              : Icons.person_outline,
                          size: 18,
                          color: accent,
                        ),
                      ),
                      onPressed: () => context.push('/profile'),
                    ),

                    if (isCompactHeader)
                      PopupMenuButton<String>(
                        tooltip: 'More options',
                        icon: Icon(
                          Icons.more_vert_rounded,
                          color: isDark
                              ? NeumorphicColors.darkTextSecondary
                              : NeumorphicColors.lightTextSecondary,
                        ),
                        onSelected: (value) {
                          if (value == 'admin') {
                            context.go('/admin');
                          } else if (value == 'demo') {
                            DemoPersonaSwitcherDialog.show(context);
                          } else if (value == 'theme') {
                            ref.read(themeModeProvider.notifier).toggleTheme();
                          } else if (value == 'language') {
                            ref.read(localeProvider.notifier).toggleLocale();
                          } else if (value == 'currency') {
                            // Gene - Dec, 30, 2026: toggle PHP/USD from compact mobile menu
                            ref
                                .read(displayCurrencyProvider.notifier)
                                .toggleCurrency();
                          }
                        },
                        itemBuilder: (_) => [
                          // if (authState.canAccessAdminPortal || kIsWeb)
                          // Gene - December, 2, 2026: Hide Admin Portal menu option from authenticated 'client' role on Web (#35)
                          if (authState.canAccessAdminPortal ||
                              (kIsWeb && !authState.isAuthenticated))
                            const PopupMenuItem(
                              value: 'admin',
                              child: ListTile(
                                dense: true,
                                leading: Icon(
                                  Icons.admin_panel_settings_outlined,
                                ),
                                title: Text('Admin Portal'),
                              ),
                            ),
                          if (AuthNotifier.isDemoModeEnabled)
                            const PopupMenuItem(
                              value: 'demo',
                              child: ListTile(
                                dense: true,
                                leading: Icon(Icons.switch_account_outlined),
                                title: Text('Switch Demo Persona'),
                              ),
                            ),
                          PopupMenuItem(
                            value: 'theme',
                            child: ListTile(
                              dense: true,
                              leading: Icon(
                                isDark
                                    ? Icons.light_mode_outlined
                                    : Icons.dark_mode_outlined,
                              ),
                              title: Text(
                                isDark
                                    ? 'Switch to Light Mode'
                                    : 'Switch to Dark Mode',
                              ),
                            ),
                          ),
                          PopupMenuItem(
                            value: 'language',
                            child: ListTile(
                              dense: true,
                              leading: const Icon(Icons.translate_rounded),
                              title: Text(
                                ref.watch(localeProvider).languageCode == 'en'
                                    ? 'Switch to Filipino (FIL)'
                                    : 'Switch to English (EN)',
                              ),
                            ),
                          ),
                          // Gene - Dec, 30, 2026: add PHP/USD switch inside compact mobile menu
                          PopupMenuItem(
                            value: 'currency',
                            child: ListTile(
                              dense: true,
                              leading: const Icon(
                                Icons.currency_exchange_rounded,
                              ),
                              title: Text(
                                ref.watch(displayCurrencyProvider) == 'PHP'
                                    ? 'Switch Currency to USD (\$)'
                                    : 'Switch Currency to PHP (₱)',
                              ),
                            ),
                          ),
                        ],
                      ),
                  ],
                ),
              ),
            ),

            // Inset Search Field
            SliverToBoxAdapter(
              child: Padding(
                padding: const EdgeInsets.symmetric(
                  horizontal: 20,
                  vertical: 8,
                ),
                /*
                child: NeumorphicTextField(
                  hintText: 'Search clinic, procedure (e.g. Dental Cleaning)...',
                  prefixIcon: Icon(Icons.search, color: isDark ? Colors.white54 : Colors.black45),
                  // Gene - December, 2, 2026: 300ms debounce on discovery search input (#33)
                  onChanged: (val) {
                    _searchDebounce?.cancel();
                    if (val.isEmpty) {
                      ref.read(searchQueryProvider.notifier).state = '';
                      return;
                    }
                    _searchDebounce = Timer(const Duration(milliseconds: 300), () {
                      if (mounted) {
                        ref.read(searchQueryProvider.notifier).state = val;
                      }
                    });
                  },
                ),
                */
                // Gene - Nov, 22, 2026: Bind _searchController + DB branding searchPlaceholder so Clear/Reset Filters wipes visible text field cleanly
                child: NeumorphicTextField(
                  controller: _searchController,
                  // hintText: branding.searchPlaceholder,
                  hintText: isFil
                      ? (l10n?.searchPlaceholder ?? branding.searchPlaceholder)
                      : branding.searchPlaceholder,
                  prefixIcon: Icon(
                    Icons.search,
                    color: isDark ? Colors.white54 : Colors.black45,
                  ),
                  suffixIcon: searchQuery.isNotEmpty
                      ? IconButton(
                          tooltip: 'Clear search',
                          icon: Icon(
                            Icons.clear_rounded,
                            size: 18,
                            color: isDark ? Colors.white54 : Colors.black45,
                          ),
                          onPressed: () {
                            _searchDebounce?.cancel();
                            _searchController.clear();
                            ref.read(searchQueryProvider.notifier).state = '';
                          },
                        )
                      : null,
                  onChanged: (val) {
                    ref.read(searchQueryProvider.notifier).state = val;
                  },
                ),
              ),
            ),

            // Categories Filter Bar
            /*
            // Gene - Nov, 03, 2026: Static ListView of categories
            SliverToBoxAdapter(
              child: SizedBox(
                height: 58,
                child: ListView.builder(
                  scrollDirection: Axis.horizontal,
                  padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 8),
                  itemCount: categories.length,
                  itemBuilder: (context, index) {
                    final cat = categories[index];
                    final isSelected = selectedCategory == cat;
                    return Padding(
                      padding: const EdgeInsets.only(right: 10),
                      child: NeumorphicChip(
                        label: cat,
                        isSelected: isSelected,
                        onTap: () {
                          ref.read(selectedCategoryProvider.notifier).state = cat;
                        },
                      ),
                    );
                  },
                ),
              ),
            ),
            */
            // Gene - Nov, 04, 2026: Dynamic categories filter bar loaded from businessCategoriesProvider
            /*
            // Gene - Nov, 04, 2026: Fixed 58px height clipped 48dp chips + shadows when scaled to 1.5x
            SliverToBoxAdapter(
              child: SizedBox(
                height: 58,
            */
            // Gene - Nov, 14, 2026: Dynamically scale category chip strip height with TextScaler so 48dp+ chips never overflow vertically at 1.5x
            SliverToBoxAdapter(
              child: SizedBox(
                height: (68 * MediaQuery.textScalerOf(context).scale(1.0))
                    .clamp(68.0, 96.0),
                child: categoriesAsync.when(
                  loading: () => const Center(child: LinearProgressIndicator()),
                  error: (_, _) => const SizedBox.shrink(),
                  data: (categories) {
                    final allItems = ['All', ...categories.map((c) => c.name)];
                    return ListView.builder(
                      scrollDirection: Axis.horizontal,
                      padding: const EdgeInsets.symmetric(
                        horizontal: 20,
                        vertical: 8,
                      ),
                      itemCount: allItems.length,
                      itemBuilder: (context, index) {
                        final cat = allItems[index];
                        final isSelected = selectedCategory == cat;
                        return Padding(
                          padding: const EdgeInsets.only(right: 10),
                          child: NeumorphicChip(
                            label: cat,
                            isSelected: isSelected,
                            onTap: () {
                              ref
                                      .read(selectedCategoryProvider.notifier)
                                      .state =
                                  cat;
                            },
                          ),
                        );
                      },
                    );
                  },
                ),
              ),
            ),

            // Gene - Dec, 25, 2026: multi-facet quick filter chips and smart sort menu
            const SliverToBoxAdapter(child: DiscoveryFilterBar()),

            // Section Header
            SliverToBoxAdapter(
              child: Padding(
                padding: const EdgeInsets.fromLTRB(20, 16, 20, 8),
                /*
                // Original section header Row
                child: Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    Text(
                      'Available Clinics & Services',
                      style: TextStyle(
                        fontSize: 16,
                        fontWeight: FontWeight.w700,
                        color: isDark ? NeumorphicColors.darkTextPrimary : NeumorphicColors.lightTextPrimary,
                      ),
                    ),
                    Text(
                      'Showing active',
                      style: TextStyle(fontSize: 12, color: isDark ? Colors.white38 : Colors.black38),
                    ),
                  ],
                ),
                */
                // Gene - Nov 06, 2026: Wrapped section header title in Expanded with ellipsis to prevent RenderFlex overflow on constrained mobile viewports
                /*
                // Gene - Nov 06, 2026: Sub-48dp List/Map InkWell toggle pills failed WCAG tap target and contrast checks in dark mode
                child: Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    Expanded(...),
                    const SizedBox(width: 8),
                    Container(... 'List' / 'Map' ...)
                  ],
                ),
                */
                // Gene - Nov, 14, 2026: Responsive Wrap header + 48dp min-height List/Map segmented pills with >= 4.5:1 active (#0A665E / #FFFFFF) and inactive contrast & Semantics
                /*
                // Gene - Nov, 14, 2026: Wrap capped title at width-170 so 375px truncated "Available Businesses & S..."
                child: Wrap(
                  alignment: WrapAlignment.spaceBetween,
                  crossAxisAlignment: WrapCrossAlignment.center,
                  spacing: 8,
                  runSpacing: 8,
                  children: [
                    ConstrainedBox(
                      constraints: BoxConstraints(
                        maxWidth: (MediaQuery.sizeOf(context).width - 170)
                            .clamp(120.0, 600.0),
                      ),
                      child: Text(
                        'Available Businesses & Services',
                        style: TextStyle(
                          fontSize: 16,
                          fontWeight: FontWeight.w700,
                          color: isDark
                              ? NeumorphicColors.darkTextPrimary
                              : NeumorphicColors.lightTextPrimary,
                        ),
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                      ),
                    ),
                    // viewToggle ...
                  ],
                ),
                */
                // Gene - Dec, 19, 2026: stack title above List/Map toggle under 430px so the heading fits cleanly on mobile
                child: LayoutBuilder(
                  builder: (context, constraints) {
                    final sectionTitle = Text(
                      // 'Available Businesses & Services',
                      l10n?.exploreTitle ?? 'Available Businesses & Services',
                      style: TextStyle(
                        fontSize: 16,
                        fontWeight: FontWeight.w700,
                        color: isDark
                            ? NeumorphicColors.darkTextPrimary
                            : NeumorphicColors.lightTextPrimary,
                      ),
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                    );
                    final viewToggle = Container(
                      decoration: BoxDecoration(
                        color: isDark
                            ? const Color(0xFF1E2330)
                            : const Color(0xFFE2E8F0),
                        borderRadius: BorderRadius.circular(12),
                      ),
                      padding: const EdgeInsets.all(2),
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Semantics(
                            button: true,
                            selected: !isMapView,
                            label: 'List view',
                            child: GestureDetector(
                              behavior: HitTestBehavior.opaque,
                              onTap: () =>
                                  ref
                                          .read(
                                            isDiscoveryMapViewProvider.notifier,
                                          )
                                          .state =
                                      false,
                              child: Container(
                                constraints: const BoxConstraints(
                                  minWidth: 56,
                                  minHeight: 48,
                                ),
                                alignment: Alignment.center,
                                padding: const EdgeInsets.symmetric(
                                  horizontal: 10,
                                  vertical: 6,
                                ),
                                decoration: BoxDecoration(
                                  color: !isMapView
                                      ? NeumorphicColors.tealPrimary
                                      : Colors.transparent,
                                  borderRadius: BorderRadius.circular(10),
                                ),
                                child: Row(
                                  mainAxisSize: MainAxisSize.min,
                                  children: [
                                    Icon(
                                      Icons.view_list_rounded,
                                      size: 16,
                                      color: !isMapView
                                          ? Colors.white
                                          : (isDark
                                                ? NeumorphicColors
                                                      .darkTextSecondary
                                                : NeumorphicColors
                                                      .lightTextSecondary),
                                    ),
                                    const SizedBox(width: 4),
                                    Text(
                                      // 'List',
                                      l10n?.listLabel ?? 'List',
                                      style: TextStyle(
                                        fontSize: 12,
                                        fontWeight: !isMapView
                                            ? FontWeight.w700
                                            : FontWeight.w500,
                                        color: !isMapView
                                            ? Colors.white
                                            : (isDark
                                                  ? NeumorphicColors
                                                        .darkTextSecondary
                                                  : NeumorphicColors
                                                        .lightTextSecondary),
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                            ),
                          ),
                          Semantics(
                            button: true,
                            selected: isMapView,
                            label: 'Map view',
                            child: GestureDetector(
                              behavior: HitTestBehavior.opaque,
                              onTap: () =>
                                  ref
                                          .read(
                                            isDiscoveryMapViewProvider.notifier,
                                          )
                                          .state =
                                      true,
                              child: Container(
                                constraints: const BoxConstraints(
                                  minWidth: 56,
                                  minHeight: 48,
                                ),
                                alignment: Alignment.center,
                                padding: const EdgeInsets.symmetric(
                                  horizontal: 10,
                                  vertical: 6,
                                ),
                                decoration: BoxDecoration(
                                  color: isMapView
                                      ? NeumorphicColors.tealPrimary
                                      : Colors.transparent,
                                  borderRadius: BorderRadius.circular(10),
                                ),
                                child: Row(
                                  mainAxisSize: MainAxisSize.min,
                                  children: [
                                    Icon(
                                      Icons.map_rounded,
                                      size: 16,
                                      color: isMapView
                                          ? Colors.white
                                          : (isDark
                                                ? NeumorphicColors
                                                      .darkTextSecondary
                                                : NeumorphicColors
                                                      .lightTextSecondary),
                                    ),
                                    const SizedBox(width: 4),
                                    Text(
                                      // 'Map',
                                      l10n?.mapLabel ?? 'Map',
                                      style: TextStyle(
                                        fontSize: 12,
                                        fontWeight: isMapView
                                            ? FontWeight.w700
                                            : FontWeight.w500,
                                        color: isMapView
                                            ? Colors.white
                                            : (isDark
                                                  ? NeumorphicColors
                                                        .darkTextSecondary
                                                  : NeumorphicColors
                                                        .lightTextSecondary),
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                            ),
                          ),
                        ],
                      ),
                    );
                    if (constraints.maxWidth >= 430) {
                      return Row(
                        mainAxisAlignment: MainAxisAlignment.spaceBetween,
                        crossAxisAlignment: CrossAxisAlignment.center,
                        children: [
                          Expanded(child: sectionTitle),
                          const SizedBox(width: 12),
                          viewToggle,
                        ],
                      );
                    }
                    return Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        sectionTitle,
                        const SizedBox(height: 10),
                        viewToggle,
                      ],
                    );
                  },
                ),
              ),
            ),

            // Business Cards List or Interactive Map View
            businessesAsync.when(
              /*
              loading: () => const SliverFillRemaining(
                child: Center(child: CircularProgressIndicator()),
              ),
              */
              // Gene - Dec, 25, 2026: replace raw loading spinner with shimmer skeleton cards
              loading: () =>
                  const SliverFillRemaining(child: DiscoveryCardSkeletonList()),
              /*
              // Gene - Nov, 03, 2026: Raw error string leaked DB/network exception details in HomeDiscoveryScreen
              error: (err, _) => SliverFillRemaining(child: Center(child: Text('Error: $err'))),
              */
              // Gene - Nov, 22, 2026: Display user-friendly error text when business directory fails to load
              error: (err, _) => SliverFillRemaining(
                child: Center(
                  child: Padding(
                    padding: const EdgeInsets.all(24),
                    child: Text(
                      AppErrorFormatter.format(
                        err,
                        fallback: 'Unable to load businesses right now. Please try again.',
                      ),
                      textAlign: TextAlign.center,
                    ),
                  ),
                ),
              ),
              data: (rawBusinesses) {
                // Gene - Dec, 25, 2026: compute next-available slots and apply multi-facet filters & sort
                final filterState = ref.watch(discoveryFilterProvider);
                final favoriteIds = ref.watch(favoritesProvider);
                final allBookings = ref.watch(bookingsProvider);
                final allBlockouts = ref.watch(blockoutsProvider);
                final clientBookings = ref.watch(clientBookingsProvider);

                final nextSlotsByBusiness = <String, NextAvailableSlotInfo>{};
                final minPriceByBusiness = <String, double>{};
                for (final b in rawBusinesses) {
                  final staffCount = SupabaseService.mockStaff
                      .where((s) => s.businessId == b.id && s.isActive)
                      .length;
                  nextSlotsByBusiness[b.id] =
                      NextSlotAvailabilityHelper.computeNextAvailable(
                        business: b,
                        existingBookings: allBookings,
                        blockouts: allBlockouts,
                        activeStaffCount: staffCount > 0 ? staffCount : 1,
                      );
                  final svcPrices = SupabaseService.mockServices
                      .where((s) => s.businessId == b.id && s.isActive)
                      .map((s) => s.price)
                      .toList();
                  if (svcPrices.isNotEmpty) {
                    svcPrices.sort();
                    minPriceByBusiness[b.id] = svcPrices.first;
                  }
                }

                final businesses = DiscoveryFilterHelper.apply(
                  businesses: rawBusinesses,
                  filter: filterState,
                  favoriteIds: favoriteIds,
                  nextSlotsByBusiness: nextSlotsByBusiness,
                  minPriceByBusiness: minPriceByBusiness,
                );

                final completedForRebook = clientBookings
                    .where((b) => b.status == 'completed')
                    .toList();
                final businessesById = {for (final b in rawBusinesses) b.id: b};

                if (businesses.isEmpty) {
                  /*
                  return const SliverFillRemaining(
                    child: Center(child: Text('No clinics matching your search criteria.')),
                  );
                  */
                  // Gene - Nov, 7, 2026: Enhanced empty search/category state with Reset Filters CTA button
                  return SliverFillRemaining(
                    hasScrollBody: false,
                    child: Center(
                      child: Padding(
                        padding: const EdgeInsets.all(24),
                        child: Column(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Icon(
                              Icons.search_off_rounded,
                              size: 48,
                              color: isDark ? Colors.white24 : Colors.black26,
                            ),
                            const SizedBox(height: 12),
                            const Text(
                              'No matching businesses found.',
                              textAlign: TextAlign.center,
                              style: TextStyle(
                                fontSize: 15,
                                fontWeight: FontWeight.w600,
                              ),
                            ),
                            if (searchQuery.isNotEmpty ||
                                selectedCategory != 'All' ||
                                filterState.hasActiveFilters) ...[
                              const SizedBox(height: 14),
                              OutlinedButton.icon(
                                icon: const Icon(
                                  Icons.filter_alt_off_rounded,
                                  size: 16,
                                ),
                                label: const Text('Reset Filters'),
                                style: OutlinedButton.styleFrom(
                                  foregroundColor: accent,
                                  side: BorderSide(
                                    color: accent.withValues(alpha: 0.5),
                                  ),
                                  shape: RoundedRectangleBorder(
                                    borderRadius: BorderRadius.circular(12),
                                  ),
                                ),
                                onPressed: () {
                                  _searchController.clear();
                                  ref.read(searchQueryProvider.notifier).state =
                                      '';
                                  ref
                                          .read(
                                            selectedCategoryProvider.notifier,
                                          )
                                          .state =
                                      'All';
                                  ref
                                          .read(
                                            discoveryFilterProvider.notifier,
                                          )
                                          .state =
                                      const DiscoveryFilterState();
                                },
                              ),
                            ],
                          ],
                        ),
                      ),
                    ),
                  );
                }

                // Gene - Nov 06, 2026: Render DiscoveryMapView when Map toggle is selected
                if (isMapView) {
                  return SliverFillRemaining(
                    hasScrollBody: true,
                    child: DiscoveryMapView(businesses: businesses),
                  );
                }

                final showBookAgainStrip =
                    completedForRebook.isNotEmpty &&
                    searchQuery.isEmpty &&
                    !filterState.hasActiveFilters;

                return SliverPadding(
                  padding: const EdgeInsets.fromLTRB(20, 8, 20, 80),
                  sliver: SliverList(
                    delegate: SliverChildBuilderDelegate((context, index) {
                      if (showBookAgainStrip && index == 0) {
                        return Padding(
                          padding: const EdgeInsets.only(bottom: 14),
                          child: BookAgainStrip(
                            completedBookings: completedForRebook,
                            businessesById: businessesById,
                            onBookAgain: (b) => context.push(
                              '/book/${b.businessId}?rebook=${Uri.encodeQueryComponent(b.id)}',
                            ),
                          ),
                        );
                      }
                      final bizIdx = showBookAgainStrip ? index - 1 : index;
                      final business = businesses[bizIdx];
                      final nextSlotInfo = nextSlotsByBusiness[business.id];
                      return Padding(
                        padding: const EdgeInsets.only(bottom: 18),
                        /*
                          // Gene - Nov, 05, 2026: Direct GestureDetector without semantic label
                          child: GestureDetector(
                            onTap: () => context.push('/business/${business.id}'),
                            child: NeumorphicContainer(
                          */
                        // Gene - Nov, 14, 2026: Added Semantics label + onTap forwarding on NeumorphicContainer for accessible business card activation
                        child: NeumorphicContainer(
                          semanticLabel:
                              '${business.name}, ${business.category}, rated ${business.ratingAvg.toStringAsFixed(1)}',
                          onTap: () => context.push('/business/${business.id}'),
                          borderRadius: 22.0,
                          padding: const EdgeInsets.all(16),
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              // Banner image with category pill
                              ClipRRect(
                                borderRadius: BorderRadius.circular(16),
                                child: Stack(
                                  children: [
                                    /*
                                        // Gene - Nov, 03, 2026: Raw Image.network
                                        Image.network(
                                          business.bannerUrl ?? 'https://images.unsplash.com/photo-1629909613654-28e377c37b09?w=800',
                                          height: 150,
                                          width: double.infinity,
                                          fit: BoxFit.cover,
                                          errorBuilder: (context, error, stackTrace) => Container(
                                            height: 150,
                                            color: Colors.grey.shade400,
                                            child: const Icon(Icons.local_hospital, size: 40),
                                          ),
                                        ),
                                        */
                                    // Gene - Nov, 22, 2026: Universal storefront fallback icon
                                    // Gene - Dec, 25, 2026: Hero banner transition into BusinessDetailScreen
                                    Hero(
                                      tag: 'business-banner-${business.id}',
                                      child: SafeNetworkImage(
                                        imageUrl: business.bannerUrl,
                                        height: 150,
                                        width: double.infinity,
                                        fit: BoxFit.cover,
                                        fallbackIcon: Icons.storefront_rounded,
                                      ),
                                    ),
                                    Positioned(
                                      top: 12,
                                      left: 12,
                                      child: Container(
                                        padding: const EdgeInsets.symmetric(
                                          horizontal: 10,
                                          vertical: 4,
                                        ),
                                        decoration: BoxDecoration(
                                          color: Colors.black.withValues(
                                            alpha: 0.7,
                                          ),
                                          borderRadius: BorderRadius.circular(
                                            20,
                                          ),
                                        ),
                                        child: Text(
                                          business.category.toUpperCase(),
                                          style: const TextStyle(
                                            color: Colors.white,
                                            fontSize: 10,
                                            fontWeight: FontWeight.w700,
                                            letterSpacing: 0.5,
                                          ),
                                        ),
                                      ),
                                    ),
                                    Positioned(
                                      top: 12,
                                      right: 12,
                                      child: Container(
                                        padding: const EdgeInsets.symmetric(
                                          horizontal: 8,
                                          vertical: 4,
                                        ),
                                        decoration: BoxDecoration(
                                          color: Colors.white,
                                          borderRadius: BorderRadius.circular(
                                            12,
                                          ),
                                        ),
                                        child: Row(
                                          mainAxisSize: MainAxisSize.min,
                                          children: [
                                            const Icon(
                                              Icons.star,
                                              color: Colors.amber,
                                              size: 14,
                                            ),
                                            const SizedBox(width: 4),
                                            Text(
                                              business.ratingAvg
                                                  .toStringAsFixed(1),
                                              style: const TextStyle(
                                                color: Colors.black,
                                                fontWeight: FontWeight.w700,
                                                fontSize: 12,
                                              ),
                                            ),
                                          ],
                                        ),
                                      ),
                                    ),
                                    // Gene - Dec, 25, 2026: synced favorite heart button over bottom-right banner corner
                                    Positioned(
                                      bottom: 8,
                                      right: 8,
                                      child: FavoriteHeartButton(
                                        businessId: business.id,
                                        overlayOnPhoto: true,
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                              const SizedBox(height: 14),

                              Text(
                                business.name,
                                style: TextStyle(
                                  fontSize: 17,
                                  fontWeight: FontWeight.w700,
                                  color: isDark
                                      ? NeumorphicColors.darkTextPrimary
                                      : NeumorphicColors.lightTextPrimary,
                                ),
                              ),
                              if (business.address != null) ...[
                                const SizedBox(height: 4),
                                Row(
                                  children: [
                                    Icon(
                                      Icons.location_on_outlined,
                                      size: 14,
                                      color: isDark
                                          ? NeumorphicColors.darkTextSecondary
                                          : NeumorphicColors.lightTextSecondary,
                                    ),
                                    const SizedBox(width: 4),
                                    Expanded(
                                      child: Text(
                                        '${business.address!}, ${business.city ?? ''}',
                                        // Gene - Nov, 14, 2026: Upgraded address caption contrast to WCAG AA secondary tokens
                                        style: TextStyle(
                                          fontSize: 12,
                                          color: isDark
                                              ? NeumorphicColors
                                                    .darkTextSecondary
                                              : NeumorphicColors
                                                    .lightTextSecondary,
                                        ),
                                        maxLines: 1,
                                        overflow: TextOverflow.ellipsis,
                                      ),
                                    ),
                                  ],
                                ),
                              ],
                              const SizedBox(height: 12),

                              // Template Model Pill & Book CTA
                              /*
                                  // Original Template Model Pill & Book CTA
                                  Row(
                                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                                    children: [
                                      Container(
                                        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                                        decoration: BoxDecoration(
                                          color: accent.withValues(alpha: 0.12),
                                          borderRadius: BorderRadius.circular(10),
                                        ),
                                        child: Text(
                                          business.bookingModel.displayName.split('(').first.trim(),
                                          style: TextStyle(fontSize: 11, fontWeight: FontWeight.w600, color: accent),
                                        ),
                                      ),
                                      Row(
                                        children: [
                                          Text(
                                            'Book Now',
                                            style: TextStyle(
                                              fontSize: 13,
                                              fontWeight: FontWeight.w700,
                                              color: accent,
                                            ),
                                          ),
                                          const SizedBox(width: 4),
                                          Icon(Icons.arrow_forward, size: 14, color: accent),
                                        ],
                                      ),
                                    ],
                                  ),
                                  */
                              // Gene - Nov 06, 2026: Wrapped booking model badge in Flexible with text ellipsis to prevent RenderFlex overflow on narrow mobile screens
                              // Gene - Dec, 01, 2026: Added compact Home Service / Home & Venue pill alongside booking model pill inside Wrap
                              Row(
                                mainAxisAlignment:
                                    MainAxisAlignment.spaceBetween,
                                children: [
                                  Expanded(
                                    child: Wrap(
                                      spacing: 6,
                                      runSpacing: 4,
                                      crossAxisAlignment:
                                          WrapCrossAlignment.center,
                                      children: [
                                        if (nextSlotInfo != null)
                                          NextSlotBadge(slotInfo: nextSlotInfo),
                                        Container(
                                          padding: const EdgeInsets.symmetric(
                                            horizontal: 10,
                                            vertical: 4,
                                          ),
                                          decoration: BoxDecoration(
                                            color: accent.withValues(
                                              alpha: 0.12,
                                            ),
                                            borderRadius: BorderRadius.circular(
                                              10,
                                            ),
                                          ),
                                          child: Text(
                                            business.bookingModel.displayName
                                                .split('(')
                                                .first
                                                .trim(),
                                            style: TextStyle(
                                              fontSize: 11,
                                              fontWeight: FontWeight.w600,
                                              color: accent,
                                            ),
                                            maxLines: 1,
                                            overflow: TextOverflow.ellipsis,
                                          ),
                                        ),
                                        if (business.supportsHomeService)
                                          Container(
                                            padding: const EdgeInsets.symmetric(
                                              horizontal: 8,
                                              vertical: 4,
                                            ),
                                            decoration: BoxDecoration(
                                              color:
                                                  NeumorphicColors.successFor(
                                                    isDark,
                                                  ).withValues(alpha: 0.14),
                                              borderRadius:
                                                  BorderRadius.circular(10),
                                            ),
                                            child: Row(
                                              mainAxisSize: MainAxisSize.min,
                                              children: [
                                                Icon(
                                                  Icons.home_work_outlined,
                                                  size: 12,
                                                  color:
                                                      NeumorphicColors.successFor(
                                                        isDark,
                                                      ),
                                                ),
                                                const SizedBox(width: 4),
                                                Text(
                                                  business.isHybridFulfillment
                                                      ? 'Home & Venue'
                                                      : 'Home Service',
                                                  style: TextStyle(
                                                    fontSize: 10.5,
                                                    fontWeight: FontWeight.w700,
                                                    color:
                                                        NeumorphicColors.successFor(
                                                          isDark,
                                                        ),
                                                  ),
                                                ),
                                              ],
                                            ),
                                          ),
                                      ],
                                    ),
                                  ),
                                  const SizedBox(width: 8),
                                  Row(
                                    mainAxisSize: MainAxisSize.min,
                                    children: [
                                      Text(
                                        // 'Book Now',
                                        l10n?.bookNow ?? 'Book Now',
                                        style: TextStyle(
                                          fontSize: 13,
                                          fontWeight: FontWeight.w700,
                                          color: accent,
                                        ),
                                      ),
                                      const SizedBox(width: 4),
                                      Icon(
                                        Icons.arrow_forward,
                                        size: 14,
                                        color: accent,
                                      ),
                                    ],
                                  ),
                                ],
                              ),
                            ],
                          ),
                        ),
                      );
                    }, childCount: businesses.length + (showBookAgainStrip ? 1 : 0)),
                  ),
                );
              },
            ),
          ],
        ),
      ),
      // Gene - Nov, 03, 2026: 4-destination mobile BottomNavigationBar with Profile & Auth support
      // Gene - Nov, 14, 2026: Clamped NavigationBar text scaling (max 1.15x) to avoid label clipping at 1.5x and added ExcludeSemantics on badge dot
      bottomNavigationBar: MediaQuery.withClampedTextScaling(
        maxScaleFactor: 1.15,
        child: NavigationBar(
          selectedIndex: 0,
          indicatorColor: accent.withValues(alpha: 0.18),
          onDestinationSelected: (index) {
            if (index == 1) {
              context.push('/my-bookings');
            } else if (index == 2) {
              context.push('/notifications');
            } else if (index == 3) {
              context.push('/profile');
            }
          },
          destinations: [
            NavigationDestination(
              icon: const Icon(Icons.explore_outlined),
              selectedIcon: Icon(Icons.explore, color: accent),
              // label: 'Explore',
              label: l10n?.navExplore ?? 'Explore',
            ),
            NavigationDestination(
              icon: const Icon(Icons.calendar_month_outlined),
              selectedIcon: Icon(Icons.calendar_month, color: accent),
              // label: 'Appointments',
              label: l10n?.navAppointments ?? 'Appointments',
            ),
            NavigationDestination(
              icon: Stack(
                clipBehavior: Clip.none,
                children: [
                  const Icon(Icons.notifications_outlined),
                  if (unreadCount > 0)
                    Positioned(
                      top: -2,
                      right: -2,
                      child: ExcludeSemantics(
                        child: Container(
                          width: 8,
                          height: 8,
                          decoration: const BoxDecoration(
                            color: NeumorphicColors.error,
                            shape: BoxShape.circle,
                          ),
                        ),
                      ),
                    ),
                ],
              ),
              selectedIcon: Icon(Icons.notifications, color: accent),
              // label: 'Alerts',
              label: l10n?.navAlerts ?? 'Alerts',
            ),
            NavigationDestination(
              icon: const Icon(Icons.person_outline),
              selectedIcon: Icon(Icons.person, color: accent),
              // label: 'Profile',
              label: l10n?.navProfile ?? 'Profile',
            ),
          ],
        ),
      ),
    );
    /*
    // Gene - Nov, 03, 2026: Previous 3-destination navigation bar
    return Scaffold(
      body: SafeArea(...),
      bottomNavigationBar: NavigationBar(
        selectedIndex: 0,
        destinations: [Explore, Appointments, Alerts],
      ),
    );
    */
    /*
    // Gene - Nov, 03, 2026: Previous Scaffold without client BottomNavigationBar
    return Scaffold(
      body: SafeArea(...),
    );
    */
  }
}
