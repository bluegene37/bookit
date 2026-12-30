// Gene - Nov, 03, 2026: Built full SaaS Web Dashboard layout with Top Bar, Sidebar, and responsive content area
// Gene - Nov, 14, 2026: Commented out unused foundation import after routing demo checks through AuthNotifier.isDemoModeEnabled
// import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
// Gene - Dec, 25, 2026: import keyboard shortcut keys for Cmd+K / Ctrl+K command palette
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../core/theme/neumorphic_colors.dart';
// Gene - Nov, 22, 2026: Added AppErrorFormatter import for user-friendly admin business load error display
import '../../../core/utils/app_error_formatter.dart';
import '../../../core/theme/theme_mode_provider.dart';
// Gene - Dec, 30, 2026: import persisted PHP/USD display currency switcher
import '../../../core/currency/currency_provider.dart';
// import '../../../core/widgets/neumorphic_container.dart';
// Gene - Dec, 25, 2026: neumorphic_container moved to extracted admin_portal_gates.dart
import '../../../core/widgets/neumorphic_button.dart';
import '../../../services/business_service.dart';
import '../../../services/auth_service.dart';
import '../../../services/notification_service.dart';
// Gene - Nov, 14, 2026: Added DemoData, SupabaseService, and BusinessStaff imports for multi-tenant clinic scoping
import '../../../core/constants/demo_data.dart';
import '../../../services/supabase_service.dart';
import '../../../models/business_staff.dart';
import '../../../models/business.dart';
import 'dashboard_overview_tab.dart';
import 'calendar_agenda_tab.dart';
import 'business_settings_tab.dart';
import 'services_manager_tab.dart';
import 'staff_manager_tab.dart';
import 'tabs/payments_invoices_tab.dart';
// Gene - Nov, 05, 2026: Added LiveReceptionQueueTab import
import 'tabs/live_reception_queue_tab.dart';
// Gene - Nov, 04, 2026: Added AdminOnboardingWizard import for business template registration
import 'widgets/admin_onboarding_wizard.dart';
// Gene - Nov, 05, 2026: Added demo_persona_switcher import
import '../../../core/widgets/demo_persona_switcher.dart';
// Gene - Nov, 05, 2026: Added reception QR scanner modal, check-in action sheet, and booking state transitions
import 'widgets/reception_qr_scanner_modal.dart';
// Gene - Nov 06, 2026: Added ClientsCrmTab import for patient directory and clinical visit dossier
import 'tabs/clients_crm_tab.dart';
// Gene - Nov, 08, 2026: Added BookItLogo import for minimalist Geometric 'B' + Checkmark brand mark
import '../../../core/widgets/bookit_logo.dart';
// Gene - Dec, 25, 2026: import Cmd+K command palette and quick action modals
import '../../../services/booking_service.dart';
import '../../booking_engine/presentation/widgets/booking_chat_sheet.dart';
import 'widgets/admin_command_palette.dart';
import 'widgets/admin_walk_in_booking_dialog.dart';
import 'widgets/staff_blockout_dialog.dart';
// Gene - Dec, 25, 2026: delegate auth, role, and zero-state views to modular admin_portal_gates.dart
import 'widgets/admin_portal_gates.dart';

class AdminShellScreen extends ConsumerStatefulWidget {
  const AdminShellScreen({super.key});

  /*
  // Gene - Nov, 04, 2026: Added Payments & Invoices tab navigation and service payment policy configuration
  static const List<NavigationRailDestination> railDestinations = [
    NavigationRailDestination(
      icon: Icon(Icons.dashboard_rounded),
      label: Text('Overview'),
    ),
    NavigationRailDestination(
      icon: Icon(Icons.calendar_month_rounded),
      label: Text('Calendar'),
    ),
    NavigationRailDestination(
      icon: Icon(Icons.medical_services_rounded),
      label: Text('Services'),
    ),
    NavigationRailDestination(
      icon: Icon(Icons.people_alt_rounded),
      label: Text('Staff'),
    ),
    NavigationRailDestination(
      icon: Icon(Icons.receipt_long_rounded),
      label: Text('Payments'),
    ),
    NavigationRailDestination(
      icon: Icon(Icons.tune_rounded),
      label: Text('Settings'),
    ),
  ];

  static const List<BottomNavigationBarItem> bottomNavItems = [
    BottomNavigationBarItem(
      icon: Icon(Icons.dashboard_rounded),
      label: 'Overview',
    ),
    BottomNavigationBarItem(
      icon: Icon(Icons.calendar_month_rounded),
      label: 'Calendar',
    ),
    BottomNavigationBarItem(
      icon: Icon(Icons.medical_services_rounded),
      label: 'Services',
    ),
    BottomNavigationBarItem(
      icon: Icon(Icons.people_alt_rounded),
      label: 'Staff',
    ),
    BottomNavigationBarItem(
      icon: Icon(Icons.receipt_long_rounded),
      label: 'Payments',
    ),
    BottomNavigationBarItem(
      icon: Icon(Icons.tune_rounded),
      label: 'Settings',
    ),
  ];
  */

  /*
  // Gene - Nov, 05, 2026: Added Live Reception Queue destination to rail and bottom navigation
  static const List<NavigationRailDestination> railDestinations = [
    NavigationRailDestination(
      icon: Icon(Icons.dashboard_rounded),
      label: Text('Overview'),
    ),
    NavigationRailDestination(
      icon: Icon(Icons.people_alt_outlined),
      label: Text('Queue'),
    ),
    NavigationRailDestination(
      icon: Icon(Icons.calendar_month_rounded),
      label: Text('Calendar'),
    ),
    NavigationRailDestination(
      icon: Icon(Icons.medical_services_rounded),
      label: Text('Services'),
    ),
    NavigationRailDestination(
      icon: Icon(Icons.people_alt_rounded),
      label: Text('Staff'),
    ),
    NavigationRailDestination(
      icon: Icon(Icons.receipt_long_rounded),
      label: Text('Payments'),
    ),
    NavigationRailDestination(
      icon: Icon(Icons.tune_rounded),
      label: Text('Settings'),
    ),
  ];

  static const List<BottomNavigationBarItem> bottomNavItems = [
    BottomNavigationBarItem(
      icon: Icon(Icons.dashboard_rounded),
      label: 'Overview',
    ),
    BottomNavigationBarItem(
      icon: Icon(Icons.people_alt_outlined),
      label: 'Queue',
    ),
    BottomNavigationBarItem(
      icon: Icon(Icons.calendar_month_rounded),
      label: 'Calendar',
    ),
    BottomNavigationBarItem(
      icon: Icon(Icons.medical_services_rounded),
      label: 'Services',
    ),
    BottomNavigationBarItem(
      icon: Icon(Icons.people_alt_rounded),
      label: 'Staff',
    ),
    BottomNavigationBarItem(
      icon: Icon(Icons.receipt_long_rounded),
      label: 'Payments',
    ),
    BottomNavigationBarItem(
      icon: Icon(Icons.tune_rounded),
      label: 'Settings',
    ),
  ];
  */

  // Gene - Nov 06, 2026: Added Patients/Clients CRM destination to rail and bottom navigation
  static const List<NavigationRailDestination> railDestinations = [
    NavigationRailDestination(
      icon: Icon(Icons.dashboard_rounded),
      label: Text('Overview'),
    ),
    NavigationRailDestination(
      icon: Icon(Icons.people_alt_outlined),
      label: Text('Queue'),
    ),
    NavigationRailDestination(
      icon: Icon(Icons.calendar_month_rounded),
      label: Text('Calendar'),
    ),
    NavigationRailDestination(
      icon: Icon(Icons.assignment_ind_rounded),
      label: Text('Clients'),
    ),
    NavigationRailDestination(
      icon: Icon(Icons.medical_services_rounded),
      label: Text('Services'),
    ),
    NavigationRailDestination(
      icon: Icon(Icons.people_alt_rounded),
      label: Text('Staff'),
    ),
    NavigationRailDestination(
      icon: Icon(Icons.receipt_long_rounded),
      label: Text('Payments'),
    ),
    NavigationRailDestination(
      icon: Icon(Icons.tune_rounded),
      label: Text('Settings'),
    ),
  ];

  static const List<BottomNavigationBarItem> bottomNavItems = [
    BottomNavigationBarItem(
      icon: Icon(Icons.dashboard_rounded),
      label: 'Overview',
    ),
    BottomNavigationBarItem(
      icon: Icon(Icons.people_alt_outlined),
      label: 'Queue',
    ),
    BottomNavigationBarItem(
      icon: Icon(Icons.calendar_month_rounded),
      label: 'Calendar',
    ),
    BottomNavigationBarItem(
      icon: Icon(Icons.assignment_ind_rounded),
      label: 'Clients',
    ),
    BottomNavigationBarItem(
      icon: Icon(Icons.medical_services_rounded),
      label: 'Services',
    ),
    BottomNavigationBarItem(
      icon: Icon(Icons.people_alt_rounded),
      label: 'Staff',
    ),
    BottomNavigationBarItem(
      icon: Icon(Icons.receipt_long_rounded),
      label: 'Payments',
    ),
    BottomNavigationBarItem(icon: Icon(Icons.tune_rounded), label: 'Settings'),
  ];

  @override
  ConsumerState<AdminShellScreen> createState() => _AdminShellScreenState();
}

class _AdminShellScreenState extends ConsumerState<AdminShellScreen> {
  int _selectedTabIndex = 0;
  String? _selectedBusinessId;
  // Gene - Nov, 7, 2026: Track active owner/persona ID so switching demo personas auto-selects that owner's clinic
  String? _lastOwnerId;

  // Gene - Dec, 25, 2026: launch Cmd+K / Ctrl+K command palette with RBAC-aware navigation and actions
  void _openCommandPalette(
    BuildContext context,
    Business selectedBusiness,
    bool isStaffRole,
  ) {
    final bizBookings = ref.read(adminBookingsProvider(selectedBusiness.id));
    AdminCommandPalette.show(
      context,
      business: selectedBusiness,
      isStaffRole: isStaffRole,
      bookings: bizBookings,
      onSelectTab: (idx) {
        if (!mounted) return;
        setState(() => _selectedTabIndex = idx);
      },
      onNewWalkIn: () => AdminWalkInBookingDialog.show(
        context,
        business: selectedBusiness,
        initialWalkInMode: true,
      ),
      onScanQr: () => ReceptionQrScannerModal.show(
        context,
        businessId: selectedBusiness.id,
      ),
      onAddBlockout: isStaffRole
          ? null
          : () => StaffBlockoutDialog.show(
              context,
              businessId: selectedBusiness.id,
            ),
      onSelectBooking: (booking) => BookingChatSheet.show(context, booking),
    );
  }

  Widget _wrapWithCommandShortcut({
    required BuildContext context,
    required Business selectedBusiness,
    required bool isStaffRole,
    required Widget child,
  }) {
    return CallbackShortcuts(
      bindings: {
        const SingleActivator(LogicalKeyboardKey.keyK, meta: true): () =>
            _openCommandPalette(context, selectedBusiness, isStaffRole),
        const SingleActivator(LogicalKeyboardKey.keyK, control: true): () =>
            _openCommandPalette(context, selectedBusiness, isStaffRole),
      },
      child: Focus(autofocus: false, child: child),
    );
  }

  @override
  Widget build(BuildContext context) {
    final authState = ref.watch(authProvider);
    // Gene - Dec, 30, 2026: rebuild admin tabs when display currency switches between PHP and USD
    final activeCurrency = ref.watch(displayCurrencyProvider);
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final accent = isDark
        ? NeumorphicColors.tealLight
        : NeumorphicColors.tealPrimary;

    /*
    // Gene - Nov, 03, 2026: Check authentication before rendering Admin Web Dashboard
    if (authState.user == null) {
      return _buildAdminAuthGate(context, isDark, accent);
    }
    */

    // Gene - Nov, 05, 2026: RBAC check - require both active session and business owner role (CWE-285)
    // Gene - Nov, 14, 2026: Allow staff/practitioners into operational portal via canAccessAdminPortal while restricting financial/settings tabs & isolating clinics
    /*
    if (authState.user == null) {
      return _buildAdminAuthGate(context, isDark, accent);
    }
    if (!authState.user!.canAccessAdminPortal) {
      return _buildUnauthorizedRoleGate(context, isDark, accent);
    }
    */
    // Gene - Dec, 25, 2026: use extracted AdminAuthGate and AdminUnauthorizedRoleGate modules
    if (authState.user == null) {
      return AdminAuthGate(
        onSignInTap: () => context.go('/login?redirect=/admin'),
        onDemoAdminTap: () =>
            ref.read(authProvider.notifier).loginAsDemoAdmin(),
        onReturnClientTap: () => context.go('/'),
      );
    }
    if (!authState.user!.canAccessAdminPortal) {
      return AdminUnauthorizedRoleGate(
        onReturnClientTap: () => context.go('/'),
        onSignInBusinessTap: () => context.go('/login?redirect=/admin'),
      );
    }

    final currentUser = authState.user!;
    final isStaffRole = currentUser.isStaff;
    final effectiveTabIndex = (isStaffRole && _selectedTabIndex > 5)
        ? 0
        : _selectedTabIndex;

    // final businessesAsync = ref.watch(businessListProvider);
    // Gene - December, 2, 2026: Use unfiltered adminBusinessListProvider so client discovery filters never hide owned businesses (#27)
    final businessesAsync = ref.watch(adminBusinessListProvider);

    return businessesAsync.when(
      loading: () =>
          const Scaffold(body: Center(child: CircularProgressIndicator())),
      /*
      // Gene - Nov, 03, 2026: Raw error string leaked DB/network exception details in AdminShellScreen
      error: (e, _) => Scaffold(body: Center(child: Text('Error loading business: $e'))),
      */
      // Gene - Nov, 22, 2026: Display user-friendly error message when admin business profile fails to load
      error: (e, _) => Scaffold(
        body: Center(
          child: Padding(
            padding: const EdgeInsets.all(24),
            child: Text(
              AppErrorFormatter.format(
                e,
                fallback: 'Unable to load business details right now. Please try again.',
              ),
              textAlign: TextAlign.center,
            ),
          ),
        ),
      ),
      data: (businesses) {
        /*
        // Gene - Nov, 03, 2026: Previous plain text empty state
        if (businesses.isEmpty) {
          return const Scaffold(body: Center(child: Text('No business profiles found.')));
        }
        */
        // Gene - Nov, 04, 2026: Interactive Onboarding Zero-State triggering business registration wizard
        /*
        if (businesses.isEmpty) {
          return _buildZeroStateScreen(context, isDark, accent);
        }
        */
        // Gene - Dec, 25, 2026: use extracted AdminZeroStateView module
        if (businesses.isEmpty) {
          return AdminZeroStateView(
            onRegisterBusinessTap: () {
              showDialog<String>(
                context: context,
                builder: (_) => const AdminOnboardingWizard(),
              ).then((newId) {
                if (newId != null && mounted) {
                  setState(() => _selectedBusinessId = newId);
                }
              });
            },
          );
        }

        // Gene - Nov, 22, 2026: Query live staff business assignments via staffAssignedBusinessIdsProvider while preserving demo mock matching offline
        late final List<Business> accessibleBusinesses;
        if (currentUser.role == 'admin') {
          accessibleBusinesses = businesses;
        } else if (isStaffRole) {
          final liveAssigned = ref
              .watch(staffAssignedBusinessIdsProvider(currentUser.id))
              .valueOrNull;
          final Iterable<BusinessStaff> matchedStaff =
              SupabaseService.client == null
              ? SupabaseService.mockStaff.where(
                  (s) =>
                      s.userId == currentUser.id ||
                      s.name.toLowerCase() ==
                          currentUser.fullName.toLowerCase(),
                )
              : const <BusinessStaff>[];
          final assignedIds = <String>{
            ...?liveAssigned,
            ...matchedStaff.map((s) => s.businessId),
          };
          if (assignedIds.isEmpty &&
              AuthNotifier.isDemoModeEnabled &&
              SupabaseService.client == null) {
            assignedIds.add('11111111-1111-1111-1111-111111111111');
          }
          accessibleBusinesses = businesses
              .where((b) => assignedIds.contains(b.id))
              .toList();
        } else {
          final owned = businesses
              .where((b) => b.ownerId == currentUser.id)
              .toList();
          if (owned.isEmpty &&
              AuthNotifier.isDemoModeEnabled &&
              currentUser.id == DemoData.adminOwnerId &&
              businesses.every((b) => b.ownerId != DemoData.retreatOwnerId)) {
            accessibleBusinesses = businesses;
          } else {
            accessibleBusinesses = owned;
          }
        }

        /*
        if (accessibleBusinesses.isEmpty) {
          return _buildZeroStateScreen(context, isDark, accent);
        }
        */
        // Gene - Dec, 25, 2026: use extracted AdminZeroStateView module
        if (accessibleBusinesses.isEmpty) {
          return AdminZeroStateView(
            onRegisterBusinessTap: () {
              showDialog<String>(
                context: context,
                builder: (_) => const AdminOnboardingWizard(),
              ).then((newId) {
                if (newId != null && mounted) {
                  setState(() => _selectedBusinessId = newId);
                }
              });
            },
          );
        }

        /*
        _selectedBusinessId ??= businesses.first.id;
        */
        // Gene - Nov, 7, 2026: Auto-select the first clinic owned by the active user when initialising or switching personas
        /*
        final currentUserId = authState.user!.id;
        if (_selectedBusinessId == null || _lastOwnerId != currentUserId) {
          _lastOwnerId = currentUserId;
          final ownedBusiness = businesses.where((b) => b.ownerId == currentUserId).firstOrNull;
          _selectedBusinessId = (ownedBusiness ?? businesses.first).id;
        }
        final selectedBusiness = businesses.firstWhere(
          (b) => b.id == _selectedBusinessId,
          orElse: () => businesses.first,
        );
        */
        final currentUserId = currentUser.id;
        if (_selectedBusinessId == null ||
            _lastOwnerId != currentUserId ||
            !accessibleBusinesses.any((b) => b.id == _selectedBusinessId)) {
          _lastOwnerId = currentUserId;
          _selectedBusinessId = accessibleBusinesses.first.id;
        }
        final selectedBusiness = accessibleBusinesses.firstWhere(
          (b) => b.id == _selectedBusinessId,
          orElse: () => accessibleBusinesses.first,
        );

        /*
        // Gene - Nov, 04, 2026: Previous unconditional desktop layout with static 250px sidebar
        return Scaffold(
          body: Column(
            children: [
              // 1. Web Top Navigation Bar
              _buildWebTopBar(context, ref, businesses, selectedBusiness, isDark, accent),

              // 2. Web Body: Left Sidebar + Main Dashboard Area
              Expanded(
                child: Row(
                  children: [
                    // Left Navigation Sidebar
                    _buildWebSidebar(context, isDark, accent, selectedBusiness),

                    // Main Website Dashboard Area
                    Expanded(
                      child: Container(
                        color: isDark ? NeumorphicColors.darkCanvas : NeumorphicColors.lightCanvas,
                        child: IndexedStack(
                          index: _selectedTabIndex,
                          children: [
                            DashboardOverviewTab(business: selectedBusiness),
                            CalendarAgendaTab(business: selectedBusiness),
                            ServicesManagerTab(business: selectedBusiness),
                            StaffManagerTab(business: selectedBusiness),
                            PaymentsInvoicesTab(business: selectedBusiness),
                            BusinessSettingsTab(business: selectedBusiness),
                          ],
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
        );
        */

        // Gene - Nov, 04, 2026: Added fully responsive layout supporting Desktop (sidebar), Tablet, and Mobile (BottomNav & Drawer)
        final screenWidth = MediaQuery.of(context).size.width;
        final isCompact = screenWidth < 900;

        /*
        // Gene - Nov, 04, 2026: Previous tabContent without Live Reception Queue
        final tabContent = Container(
          color: isDark ? NeumorphicColors.darkCanvas : NeumorphicColors.lightCanvas,
          child: IndexedStack(
            index: _selectedTabIndex,
            children: [
              DashboardOverviewTab(business: selectedBusiness),
              CalendarAgendaTab(business: selectedBusiness),
              ServicesManagerTab(business: selectedBusiness),
              StaffManagerTab(business: selectedBusiness),
              PaymentsInvoicesTab(business: selectedBusiness),
              BusinessSettingsTab(business: selectedBusiness),
            ],
          ),
        );
        */

        /*
        // Gene - Nov, 05, 2026: Added LiveReceptionQueueTab at index 1 in Admin tab stack
        final tabContent = Container(
          color: isDark ? NeumorphicColors.darkCanvas : NeumorphicColors.lightCanvas,
          child: IndexedStack(
            index: _selectedTabIndex,
            children: [
              DashboardOverviewTab(business: selectedBusiness),
              LiveReceptionQueueTab(businessId: selectedBusiness.id, business: selectedBusiness),
              CalendarAgendaTab(business: selectedBusiness),
              ServicesManagerTab(business: selectedBusiness),
              StaffManagerTab(business: selectedBusiness),
              PaymentsInvoicesTab(business: selectedBusiness),
              BusinessSettingsTab(business: selectedBusiness),
            ],
          ),
        );
        */

        // Gene - Nov 06, 2026: Added ClientsCrmTab at index 3 in Admin tab stack
        // Gene - Nov, 14, 2026: Use effectiveTabIndex (clamped <= 5 for staff) on IndexedStack
        final tabContent = Container(
          color: isDark
              ? NeumorphicColors.darkCanvas
              : NeumorphicColors.lightCanvas,
          child: IndexedStack(
            // index: _selectedTabIndex,
            index: effectiveTabIndex,
            /*
            children: [
              DashboardOverviewTab(business: selectedBusiness),
              LiveReceptionQueueTab(businessId: selectedBusiness.id, business: selectedBusiness),
              CalendarAgendaTab(business: selectedBusiness),
              ClientsCrmTab(businessId: selectedBusiness.id),
              ServicesManagerTab(business: selectedBusiness),
              StaffManagerTab(business: selectedBusiness),
              PaymentsInvoicesTab(business: selectedBusiness),
              BusinessSettingsTab(business: selectedBusiness),
            ],
            */
            // Gene - December, 2, 2026: Key business-scoped tabs by selectedBusiness.id so switching businesses always re-hydrates controllers & state cleanly (#11)
            children: [
              DashboardOverviewTab(
                key: ValueKey('dash-${selectedBusiness.id}'),
                business: selectedBusiness,
              ),
              LiveReceptionQueueTab(
                key: ValueKey('queue-${selectedBusiness.id}'),
                businessId: selectedBusiness.id,
                business: selectedBusiness,
              ),
              CalendarAgendaTab(
                key: ValueKey('cal-${selectedBusiness.id}'),
                business: selectedBusiness,
              ),
              ClientsCrmTab(
                key: ValueKey('crm-${selectedBusiness.id}'),
                businessId: selectedBusiness.id,
              ),
              ServicesManagerTab(
                key: ValueKey('svc-${selectedBusiness.id}'),
                business: selectedBusiness,
              ),
              StaffManagerTab(
                key: ValueKey('staff-${selectedBusiness.id}'),
                business: selectedBusiness,
              ),
              PaymentsInvoicesTab(
                key: ValueKey('pay-${selectedBusiness.id}'),
                business: selectedBusiness,
              ),
              BusinessSettingsTab(
                key: ValueKey('settings-${selectedBusiness.id}'),
                business: selectedBusiness,
              ),
            ],
          ),
        );

        if (isCompact) {
          // // Gene - Nov, 14, 2026: Filter BottomNavigationBar items for staff and enforce >= 48dp targets, WCAG labels, and clamped nav scaling
          // final visibleBottomNavItems = isStaffRole
          //     ? AdminShellScreen.bottomNavItems.take(6).toList()
          //     : AdminShellScreen.bottomNavItems;
          // Gene - Nov, 14, 2026: Curate 5 primary mobile bottom navigation destinations (each >= 48dp wide) and consolidate sub-430px AppBar secondary actions into PopupMenuButton
          final List<int> mobileTabIndices = isStaffRole
              ? const [0, 1, 2, 4, 5]
              : const [0, 2, 4, 5, 6];
          final visibleBottomNavItems = mobileTabIndices
              .map((i) => AdminShellScreen.bottomNavItems[i])
              .toList();
          final currentBottomIndex =
              mobileTabIndices.contains(effectiveTabIndex)
              ? mobileTabIndices.indexOf(effectiveTabIndex)
              : 0;
          final isUltraNarrowAppBar = MediaQuery.sizeOf(context).width < 430;
          return _wrapWithCommandShortcut(
            context: context,
            selectedBusiness: selectedBusiness,
            isStaffRole: isStaffRole,
            child: Scaffold(
              appBar: AppBar(
                backgroundColor: isDark
                    ? NeumorphicColors.darkSurface
                    : NeumorphicColors.lightSurface,
                elevation: 0,
                titleSpacing: 4,
                leading: Builder(
                  builder: (ctx) => IconButton(
                    tooltip: 'Open navigation menu',
                    icon: const Icon(Icons.menu_rounded),
                    onPressed: () => Scaffold.of(ctx).openDrawer(),
                  ),
                ),
                /*
              // Gene - Nov, 04, 2026: Unconstrained DropdownButton causing RenderFlex overflow on narrow AppBar titles
              title: DropdownButton<String>(
                value: _selectedBusinessId,
                underline: const SizedBox(),
                isDense: true,
                dropdownColor: isDark ? NeumorphicColors.darkSurface : NeumorphicColors.lightSurface,
                icon: const Icon(Icons.arrow_drop_down, size: 20),
                items: businesses.map((b) {
                  return DropdownMenuItem(
                    value: b.id,
                    child: Text(
                      b.name,
                      style: const TextStyle(fontSize: 14, fontWeight: FontWeight.w700),
                      overflow: TextOverflow.ellipsis,
                    ),
                  );
                }).toList(),
                onChanged: (val) {
                  if (val != null) setState(() => _selectedBusinessId = val);
                },
              ),
              */
                // Gene - Nov, 04, 2026: Constrained DropdownButton with isExpanded: true to prevent mobile AppBar overflow
                // Gene - Nov, 14, 2026: Enforce >= 48dp touch target height and scope selector to accessibleBusinesses
                title: ConstrainedBox(
                  constraints: const BoxConstraints(
                    minWidth: 48,
                    maxWidth: 200,
                    minHeight: 48,
                  ),
                  child: Center(
                    child: DropdownButton<String>(
                      isExpanded: true,
                      value: _selectedBusinessId,
                      underline: const SizedBox(),
                      // isDense: true,
                      dropdownColor: isDark
                          ? NeumorphicColors.darkSurface
                          : NeumorphicColors.lightSurface,
                      icon: const Icon(Icons.arrow_drop_down, size: 20),
                      items: accessibleBusinesses.map((b) {
                        return DropdownMenuItem(
                          value: b.id,
                          child: Text(
                            b.name,
                            style: const TextStyle(
                              fontSize: 14,
                              fontWeight: FontWeight.w700,
                            ),
                            overflow: TextOverflow.ellipsis,
                          ),
                        );
                      }).toList(),
                      onChanged: (val) {
                        // if (val != null)
                        //   setState(() => _selectedBusinessId = val);
                        // Gene - Dec, 3, 2026: add braces around multi-line if statement
                        if (val != null) {
                          setState(() => _selectedBusinessId = val);
                        }
                      },
                    ),
                  ),
                ),
                /*
              // Gene - Nov, 05, 2026: Previous actions without QR check-in scanner button
              actions: [
                IconButton(
                  tooltip: 'Add Business',
                  icon: Icon(Icons.add_circle_outline_rounded, color: accent),
                  onPressed: () {
                    showDialog<String>(
                      context: context,
                      builder: (_) => const AdminOnboardingWizard(),
                    ).then((newId) {
                      if (newId != null && mounted) {
                        setState(() => _selectedBusinessId = newId);
                      }
                    });
                  },
                ),
                // Gene - Nov, 05, 2026: Mobile AppBar Demo Persona Switcher action
                IconButton(
                  tooltip: 'Switch Demo Persona',
                  icon: Icon(Icons.switch_account_outlined, color: accent),
                  onPressed: () => DemoPersonaSwitcherDialog.show(context),
                ),
                IconButton(
                  tooltip: isDark ? 'Switch to Light Mode' : 'Switch to Dark Mode',
                  icon: Icon(
                    isDark ? Icons.light_mode_outlined : Icons.dark_mode_outlined,
                    color: isDark ? Colors.amber : NeumorphicColors.lightTextSecondary,
                  ),
                  onPressed: () {
                    ref.read(themeModeProvider.notifier).toggleTheme();
                  },
                ),
              ],
              */
                // Gene - Nov, 05, 2026: Added reception QR scanner modal, check-in action sheet, and booking state transitions
                // Gene - Nov, 14, 2026: Gate Add Business by !isStaffRole and Switch Demo Persona by AuthNotifier.isDemoModeEnabled; add Notifications tooltip & ExcludeSemantics badge; filter mobile drawer/nav for staff
                actions: [
                  IconButton(
                    tooltip: 'Scan Check-In',
                    icon: Icon(Icons.qr_code_scanner_rounded, color: accent),
                    // onPressed: () => ReceptionQrScannerModal.show(context),
                    // Gene - December, 2, 2026: Scope reception QR scanner check-in lookup to selectedBusiness.id (#29)
                    onPressed: () => ReceptionQrScannerModal.show(
                      context,
                      businessId: selectedBusiness.id,
                    ),
                  ),
                  if (!isUltraNarrowAppBar) ...[
                    IconButton(
                      tooltip: 'Command Palette (Cmd+K)',
                      icon: Icon(Icons.search_rounded, color: accent),
                      onPressed: () => _openCommandPalette(
                        context,
                        selectedBusiness,
                        isStaffRole,
                      ),
                    ),
                    if (!isStaffRole)
                      IconButton(
                        tooltip: 'Add Business',
                        icon: Icon(
                          Icons.add_circle_outline_rounded,
                          color: accent,
                        ),
                        onPressed: () {
                          showDialog<String>(
                            context: context,
                            builder: (_) => const AdminOnboardingWizard(),
                          ).then((newId) {
                            if (newId != null && mounted) {
                              setState(() => _selectedBusinessId = newId);
                            }
                          });
                        },
                      ),
                    // Gene - Nov, 05, 2026: Mobile AppBar Demo Persona Switcher action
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
                    // Gene - Dec, 30, 2026: quick PHP/USD display currency switch in admin app bar
                    IconButton(
                      tooltip: 'Switch Currency (PHP / USD)',
                      icon: Text(
                        activeCurrency == 'USD' ? '\$ USD' : '₱ PHP',
                        style: TextStyle(
                          fontSize: 11.5,
                          fontWeight: FontWeight.w800,
                          color: accent,
                        ),
                      ),
                      onPressed: () {
                        ref
                            .read(displayCurrencyProvider.notifier)
                            .toggleCurrency();
                      },
                    ),
                  ],
                  Stack(
                    clipBehavior: Clip.none,
                    children: [
                      IconButton(
                        tooltip: 'Notifications',
                        icon: const Icon(Icons.notifications_outlined),
                        onPressed: () => context.push('/notifications'),
                      ),
                      if (ref.watch(unreadNotificationCountProvider) > 0)
                        Positioned(
                          right: 8,
                          top: 8,
                          child: ExcludeSemantics(
                            child: Container(
                              padding: const EdgeInsets.all(4),
                              decoration: const BoxDecoration(
                                color: NeumorphicColors.error,
                                shape: BoxShape.circle,
                              ),
                              child: Text(
                                '${ref.watch(unreadNotificationCountProvider)}',
                                style: const TextStyle(
                                  color: Colors.white,
                                  fontSize: 10,
                                  fontWeight: FontWeight.bold,
                                ),
                              ),
                            ),
                          ),
                        ),
                    ],
                  ),
                  if (isUltraNarrowAppBar)
                    PopupMenuButton<String>(
                      tooltip: 'More actions',
                      icon: const Icon(Icons.more_vert_rounded),
                      onSelected: (value) {
                        if (value == 'cmd_palette') {
                          _openCommandPalette(
                            context,
                            selectedBusiness,
                            isStaffRole,
                          );
                        } else if (value == 'add_business') {
                          showDialog<String>(
                            context: context,
                            builder: (_) => const AdminOnboardingWizard(),
                          ).then((newId) {
                            if (newId != null && mounted) {
                              setState(() => _selectedBusinessId = newId);
                            }
                          });
                        } else if (value == 'demo_persona') {
                          DemoPersonaSwitcherDialog.show(context);
                        } else if (value == 'theme') {
                          ref.read(themeModeProvider.notifier).toggleTheme();
                        } else if (value == 'currency') {
                          // Gene - Dec, 30, 2026: toggle PHP/USD from narrow admin overflow menu
                          ref
                              .read(displayCurrencyProvider.notifier)
                              .toggleCurrency();
                        }
                      },
                      itemBuilder: (_) => [
                        const PopupMenuItem(
                          value: 'cmd_palette',
                          child: ListTile(
                            dense: true,
                            leading: Icon(Icons.search_rounded),
                            title: Text('Command Palette'),
                          ),
                        ),
                        if (!isStaffRole)
                          const PopupMenuItem(
                            value: 'add_business',
                            child: ListTile(
                              dense: true,
                              leading: Icon(Icons.add_circle_outline_rounded),
                              title: Text('Add Business'),
                            ),
                          ),
                        if (AuthNotifier.isDemoModeEnabled)
                          const PopupMenuItem(
                            value: 'demo_persona',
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
                        // Gene - Dec, 30, 2026: add PHP/USD currency toggle in narrow admin menu
                        PopupMenuItem(
                          value: 'currency',
                          child: ListTile(
                            dense: true,
                            leading: const Icon(
                              Icons.currency_exchange_rounded,
                            ),
                            title: Text(
                              activeCurrency == 'PHP'
                                  ? 'Switch Currency to USD (\$)'
                                  : 'Switch Currency to PHP (₱)',
                            ),
                          ),
                        ),
                      ],
                    ),
                ],
              ),
              drawer: Drawer(
                backgroundColor: isDark
                    ? NeumorphicColors.darkSurface
                    : NeumorphicColors.lightSurface,
                child: SafeArea(
                  child: _buildWebSidebar(
                    context,
                    isDark,
                    accent,
                    selectedBusiness,
                    isDrawer: true,
                    isStaffRole: isStaffRole,
                    selectedTabIndex: effectiveTabIndex,
                  ),
                ),
              ),
              body: tabContent,
              bottomNavigationBar: MediaQuery.withClampedTextScaling(
                maxScaleFactor: 1.1,
                child: BottomNavigationBar(
                  // currentIndex: effectiveTabIndex,
                  // onTap: (index) => setState(() => _selectedTabIndex = index),
                  // Gene - Nov, 14, 2026: Map 5-item compact bottom nav selection cleanly onto full tab index space
                  currentIndex: currentBottomIndex,
                  onTap: (index) => setState(
                    () => _selectedTabIndex = mobileTabIndices[index],
                  ),
                  type: BottomNavigationBarType.fixed,
                  selectedFontSize: 11,
                  unselectedFontSize: 10,
                  selectedItemColor: accent,
                  unselectedItemColor: isDark
                      ? NeumorphicColors.darkTextSecondary
                      : NeumorphicColors.lightTextSecondary,
                  backgroundColor: isDark
                      ? NeumorphicColors.darkSurface
                      : NeumorphicColors.lightSurface,
                  items: visibleBottomNavItems,
                ),
              ),
            ),
          );
        }

        return _wrapWithCommandShortcut(
          context: context,
          selectedBusiness: selectedBusiness,
          isStaffRole: isStaffRole,
          child: Scaffold(
            body: Column(
              children: [
                // 1. Web Top Navigation Bar
                // Gene - Nov, 14, 2026: Pass accessibleBusinesses and isStaffRole for multi-tenant clinic selector and RBAC actions
                // _buildWebTopBar(context, ref, businesses, selectedBusiness, isDark, accent),
                _buildWebTopBar(
                  context,
                  ref,
                  accessibleBusinesses,
                  selectedBusiness,
                  isDark,
                  accent,
                  isStaffRole: isStaffRole,
                ),

                // 2. Web Body: Left Sidebar + Main Dashboard Area
                Expanded(
                  child: Row(
                    children: [
                      // Left Navigation Sidebar
                      // _buildWebSidebar(context, isDark, accent, selectedBusiness),
                      _buildWebSidebar(
                        context,
                        isDark,
                        accent,
                        selectedBusiness,
                        isStaffRole: isStaffRole,
                        selectedTabIndex: effectiveTabIndex,
                      ),

                      // Main Website Dashboard Area
                      Expanded(child: tabContent),
                    ],
                  ),
                ),
              ],
            ),
          ),
        );
      },
    );
  }

  // --- Web Top Navigation Bar ---
  Widget _buildWebTopBar(
    BuildContext context,
    WidgetRef ref,
    List<Business> businesses,
    Business currentBusiness,
    bool isDark,
    Color accent, {
    bool isStaffRole = false,
  }) {
    final unreadCount = ref.watch(unreadNotificationCountProvider);
    final currentUser = ref.watch(authProvider).user;

    /*
    // Gene - Nov, 03, 2026: Rigid Row layout with Spacer that overflows under high text scaling or narrow desktop viewports
    return Container(
      height: 68,
      padding: const EdgeInsets.symmetric(horizontal: 24),
      decoration: BoxDecoration(
        color: isDark ? NeumorphicColors.darkSurface : NeumorphicColors.lightSurface,
        border: Border(
          bottom: BorderSide(
            color: isDark ? Colors.white.withValues(alpha: 0.08) : Colors.black.withValues(alpha: 0.08),
          ),
        ),
      ),
      child: Row(
        children: [
          // Brand Logo
          NeumorphicContainer(
            isCircle: true,
            width: 40,
            height: 40,
            child: Icon(Icons.shield_outlined, color: accent, size: 22),
          ),
          const SizedBox(width: 12),
          Column(
            mainAxisAlignment: MainAxisAlignment.center,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  Text(
                    'BookIt',
                    style: TextStyle(
                      fontSize: 20,
                      fontWeight: FontWeight.w800,
                      color: isDark ? NeumorphicColors.darkTextPrimary : NeumorphicColors.lightTextPrimary,
                    ),
                  ),
                  const SizedBox(width: 8),
                  Container(
                    padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                    decoration: BoxDecoration(
                      color: accent.withValues(alpha: 0.15),
                      borderRadius: BorderRadius.circular(6),
                    ),
                    child: Text(
                      'WEB ADMIN',
                      style: TextStyle(fontSize: 10, fontWeight: FontWeight.w800, color: accent, letterSpacing: 0.5),
                    ),
                  ),
                ],
              ),
              Text(
                'Universal Practice Workspace',
                style: TextStyle(
                  fontSize: 11,
                  color: isDark ? NeumorphicColors.darkTextSecondary : NeumorphicColors.lightTextSecondary,
                ),
              ),
            ],
          ),

          const SizedBox(width: 24),
          Container(width: 1, height: 32, color: isDark ? Colors.white12 : Colors.black12),
          const SizedBox(width: 20),

          // Clinic Selector Dropdown
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 4),
            decoration: BoxDecoration(
              color: isDark ? Colors.white.withValues(alpha: 0.06) : Colors.black.withValues(alpha: 0.04),
              borderRadius: BorderRadius.circular(12),
              border: Border.all(color: accent.withValues(alpha: 0.3)),
            ),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                Container(
                  width: 8,
                  height: 8,
                  decoration: const BoxDecoration(
                    color: NeumorphicColors.success,
                    shape: BoxShape.circle,
                  ),
                ),
                const SizedBox(width: 8),
                DropdownButton<String>(
                  value: _selectedBusinessId,
                  underline: const SizedBox(),
                  isDense: true,
                  dropdownColor: isDark ? NeumorphicColors.darkSurface : NeumorphicColors.lightSurface,
                  icon: const Icon(Icons.arrow_drop_down, size: 20),
                  items: businesses.map((b) {
                    return DropdownMenuItem(
                      value: b.id,
                      child: ConstrainedBox(
                        constraints: const BoxConstraints(maxWidth: 220),
                        child: Text(
                          '${b.name} (${b.category})',
                          style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w600),
                          overflow: TextOverflow.ellipsis,
                        ),
                      ),
                    );
                  }).toList(),
                  onChanged: (val) {
                    if (val != null) setState(() => _selectedBusinessId = val);
                  },
                ),
              ],
            ),
          ),

          const SizedBox(width: 12),
          NeumorphicButton(
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
            onPressed: () {
              showDialog<String>(
                context: context,
                builder: (_) => const AdminOnboardingWizard(),
              ).then((newId) {
                if (newId != null && mounted) {
                  setState(() => _selectedBusinessId = newId);
                }
              });
            },
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                Icon(Icons.add_circle_outline_rounded, size: 16, color: accent),
                const SizedBox(width: 6),
                Text(
                  'Add Business',
                  style: TextStyle(
                    fontSize: 12,
                    fontWeight: FontWeight.w700,
                    color: isDark ? NeumorphicColors.darkTextPrimary : NeumorphicColors.lightTextPrimary,
                  ),
                ),
              ],
            ),
          ),

          const Spacer(),
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
            decoration: BoxDecoration(
              color: accent.withValues(alpha: 0.12),
              borderRadius: BorderRadius.circular(20),
              border: Border.all(color: accent.withValues(alpha: 0.3)),
            ),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                Icon(
                  currentBusiness.bookingModel == BookingModelType.slotBased
                      ? Icons.access_time_rounded
                      : Icons.date_range_rounded,
                  size: 14,
                  color: accent,
                ),
                const SizedBox(width: 6),
                Text(
                  'Template: ${currentBusiness.bookingModel.displayName.split('(').first.trim()}',
                  style: TextStyle(fontSize: 12, fontWeight: FontWeight.w700, color: accent),
                ),
              ],
            ),
          ),
          const SizedBox(width: 16),

          // Gene - Nov, 05, 2026: Desktop TopBar Demo Persona Switcher action
          IconButton(
            tooltip: 'Switch Demo Persona',
            icon: Icon(Icons.switch_account_outlined, color: accent),
            onPressed: () => DemoPersonaSwitcherDialog.show(context),
          ),
          const SizedBox(width: 4),

          // Theme Toggle Button
          IconButton(
            tooltip: isDark ? 'Switch to Light Mode' : 'Switch to Dark Mode',
            icon: Icon(
              isDark ? Icons.light_mode_outlined : Icons.dark_mode_outlined,
              color: isDark ? Colors.amber : NeumorphicColors.lightTextSecondary,
            ),
            onPressed: () {
              ref.read(themeModeProvider.notifier).toggleTheme();
            },
          ),
          const SizedBox(width: 8),

          // Notifications
          Stack(
            clipBehavior: Clip.none,
            children: [
              IconButton(
                icon: const Icon(Icons.notifications_outlined),
                tooltip: 'Notifications',
                onPressed: () => context.push('/notifications'),
              ),
              if (unreadCount > 0)
                Positioned(
                  right: 8,
                  top: 8,
                  child: Container(
                    padding: const EdgeInsets.all(4),
                    decoration: const BoxDecoration(
                      color: NeumorphicColors.error,
                      shape: BoxShape.circle,
                    ),
                    child: Text(
                      '$unreadCount',
                      style: const TextStyle(color: Colors.white, fontSize: 10, fontWeight: FontWeight.bold),
                    ),
                  ),
                ),
            ],
          ),
          const SizedBox(width: 12),

          Container(width: 1, height: 32, color: isDark ? Colors.white12 : Colors.black12),
          const SizedBox(width: 16),

          // Gene - Nov, 03, 2026: Interactive Admin Profile Menu with Sign Out & Navigation
          PopupMenuButton<String>(
            tooltip: 'Account Menu',
            offset: const Offset(0, 48),
            color: isDark ? NeumorphicColors.darkSurface : NeumorphicColors.lightSurface,
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(16),
              side: BorderSide(
                color: isDark ? Colors.white.withValues(alpha: 0.1) : Colors.black.withValues(alpha: 0.1),
              ),
            ),
            onSelected: (action) {
              if (action == 'profile') {
                context.push('/profile');
              } else if (action == 'client_view') {
                context.go('/');
              } else if (action == 'sign_out') {
                ref.read(authProvider.notifier).signOut();
                context.go('/login?redirect=/admin');
              }
            },
            itemBuilder: (ctx) => [
              PopupMenuItem(
                enabled: false,
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      // Gene - Nov, 22, 2026: Neutral admin fallback name
                      currentUser?.fullName ?? 'Workspace Admin',
                      style: TextStyle(
                        fontWeight: FontWeight.w700,
                        color: isDark ? NeumorphicColors.darkTextPrimary : NeumorphicColors.lightTextPrimary,
                      ),
                    ),
                    Text(
                      currentUser?.email ?? 'admin@bookit.dev',
                      style: TextStyle(
                        fontSize: 11,
                        color: isDark ? NeumorphicColors.darkTextSecondary : NeumorphicColors.lightTextSecondary,
                      ),
                    ),
                  ],
                ),
              ),
              const PopupMenuDivider(),
              const PopupMenuItem(
                value: 'profile',
                child: Row(
                  children: [
                    Icon(Icons.person_outline, size: 18),
                    SizedBox(width: 10),
                    Text('Profile & Settings'),
                  ],
                ),
              ),
              const PopupMenuItem(
                value: 'client_view',
                child: Row(
                  children: [
                    Icon(Icons.phone_android_rounded, size: 18),
                    SizedBox(width: 10),
                    Text('Switch to Client View'),
                  ],
                ),
              ),
              const PopupMenuDivider(),
              const PopupMenuItem(
                value: 'sign_out',
                child: Row(
                  children: [
                    Icon(Icons.logout_rounded, size: 18, color: NeumorphicColors.error),
                    SizedBox(width: 10),
                    Text('Sign Out', style: TextStyle(color: NeumorphicColors.error)),
                  ],
                ),
              ),
            ],
            child: MouseRegion(
              cursor: SystemMouseCursors.click,
              child: Row(
                children: [
                  CircleAvatar(
                    radius: 18,
                    backgroundColor: accent.withValues(alpha: 0.2),
                    child: Icon(Icons.person, size: 20, color: accent),
                  ),
                  const SizedBox(width: 10),
                  Column(
                    mainAxisAlignment: MainAxisAlignment.center,
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        currentUser?.fullName ?? 'Workspace Admin',
                        style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w700),
                      ),
                      Text(
                        'Administrator ▾',
                        style: TextStyle(
                          fontSize: 11,
                          color: isDark ? NeumorphicColors.darkTextSecondary : NeumorphicColors.lightTextSecondary,
                        ),
                      ),
                    ],
                  ),
                ],
              ),
            ),
          ),
        ],
      ),
    );
    */

    /*
    // Gene - Nov, 04, 2026: Responsive horizontal-scroll-protected Web Top Bar with spaceBetween alignment to eliminate overflows under any font scale or desktop viewport width
    return Container(
      height: 68,
      padding: const EdgeInsets.symmetric(horizontal: 24),
    */
    // Gene - Dec, 25, 2026: use minHeight instead of fixed height so larger text scales don't clip the web top bar
    // Gene - Dec, 30, 2026: tighten horizontal padding to keep all desktop actions visible inside 1440px
    return Container(
      constraints: const BoxConstraints(minHeight: 68),
      // padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 8),
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
      decoration: BoxDecoration(
        color: isDark
            ? NeumorphicColors.darkSurface
            : NeumorphicColors.lightSurface,
        border: Border(
          bottom: BorderSide(
            color: isDark
                ? Colors.white.withValues(alpha: 0.08)
                : Colors.black.withValues(alpha: 0.08),
          ),
        ),
      ),
      child: LayoutBuilder(
        builder: (context, constraints) {
          return SingleChildScrollView(
            scrollDirection: Axis.horizontal,
            child: ConstrainedBox(
              constraints: BoxConstraints(minWidth: constraints.maxWidth),
              child: Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                mainAxisSize: MainAxisSize.min,
                children: [
                  // Left Group: Brand, Title, Clinic Selector, Add Business
                  Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      /*
                      // Gene - Nov, 04, 2026: Placeholder shield_outlined brand icon in Web Top Bar
                      NeumorphicContainer(
                        isCircle: true,
                        width: 40,
                        height: 40,
                        child: Icon(Icons.shield_outlined, color: accent, size: 22),
                      ),
                      */
                      // Gene - Nov, 08, 2026: Replaced placeholder shield icon with minimalist Geometric 'B' + Checkmark BookItLogo
                      const BookItLogo(size: 40),
                      const SizedBox(width: 12),
                      Column(
                        mainAxisAlignment: MainAxisAlignment.center,
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Row(
                            children: [
                              Text(
                                'BookIt',
                                style: TextStyle(
                                  fontSize: 20,
                                  fontWeight: FontWeight.w800,
                                  color: isDark
                                      ? NeumorphicColors.darkTextPrimary
                                      : NeumorphicColors.lightTextPrimary,
                                ),
                              ),
                              const SizedBox(width: 8),
                              Container(
                                padding: const EdgeInsets.symmetric(
                                  horizontal: 6,
                                  vertical: 2,
                                ),
                                decoration: BoxDecoration(
                                  color: accent.withValues(alpha: 0.15),
                                  borderRadius: BorderRadius.circular(6),
                                ),
                                child: Text(
                                  'WEB ADMIN',
                                  style: TextStyle(
                                    fontSize: 10,
                                    fontWeight: FontWeight.w800,
                                    color: accent,
                                    letterSpacing: 0.5,
                                  ),
                                ),
                              ),
                            ],
                          ),
                          Text(
                            'Universal Practice Workspace',
                            style: TextStyle(
                              fontSize: 11,
                              color: isDark
                                  ? NeumorphicColors.darkTextSecondary
                                  : NeumorphicColors.lightTextSecondary,
                            ),
                          ),
                        ],
                      ),
                      // const SizedBox(width: 24),
                      // Gene - Dec, 30, 2026: tighten desktop top bar gaps so currency switch, theme, and account menu fit inside 1440px
                      const SizedBox(width: 14),
                      Container(
                        width: 1,
                        height: 32,
                        color: isDark ? Colors.white12 : Colors.black12,
                      ),
                      // const SizedBox(width: 20),
                      const SizedBox(width: 14),

                      // Clinic Selector Dropdown
                      Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 14,
                          vertical: 4,
                        ),
                        decoration: BoxDecoration(
                          color: isDark
                              ? Colors.white.withValues(alpha: 0.06)
                              : Colors.black.withValues(alpha: 0.04),
                          borderRadius: BorderRadius.circular(12),
                          border: Border.all(
                            color: accent.withValues(alpha: 0.3),
                          ),
                        ),
                        child: Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Semantics(
                              label: 'Workspace online',
                              child: Container(
                                width: 8,
                                height: 8,
                                decoration: BoxDecoration(
                                  color: NeumorphicColors.successFor(isDark),
                                  shape: BoxShape.circle,
                                ),
                              ),
                            ),
                            const SizedBox(width: 8),
                            // Gene - Nov, 14, 2026: Ensure >= 48dp touch target on desktop clinic selector dropdown
                            ConstrainedBox(
                              constraints: const BoxConstraints(
                                minWidth: 64,
                                minHeight: 48,
                              ),
                              child: Center(
                                widthFactor: 1.0,
                                child: DropdownButton<String>(
                                  value: _selectedBusinessId,
                                  underline: const SizedBox(),
                                  // isDense: true,
                                  dropdownColor: isDark
                                      ? NeumorphicColors.darkSurface
                                      : NeumorphicColors.lightSurface,
                                  icon: const Icon(
                                    Icons.arrow_drop_down,
                                    size: 20,
                                  ),
                                  items: businesses.map((b) {
                                    return DropdownMenuItem(
                                      value: b.id,
                                      child: ConstrainedBox(
                                        // constraints: const BoxConstraints(maxWidth: 220),
                                        // Gene - Dec, 30, 2026: keep clinic selector compact so right-side controls fit at 1440px
                                        constraints: const BoxConstraints(
                                          maxWidth: 155,
                                        ),
                                        child: Text(
                                          '${b.name} (${b.category})',
                                          style: const TextStyle(
                                            fontSize: 13,
                                            fontWeight: FontWeight.w600,
                                          ),
                                          overflow: TextOverflow.ellipsis,
                                        ),
                                      ),
                                    );
                                  }).toList(),
                                  onChanged: (val) {
                                    // if (val != null)
                                    //   setState(() => _selectedBusinessId = val);
                                    // Gene - Dec, 3, 2026: add braces around multi-line if statement
                                    if (val != null) {
                                      setState(() => _selectedBusinessId = val);
                                    }
                                  },
                                ),
                              ),
                            ),
                          ],
                        ),
                      ),
                      /*
                      // Gene - Nov, 04, 2026: Previous actions without Scan Check-In button
                      // Gene - Nov, 14, 2026: Restrict business creation action to owners/admins (hide from staff)
                      if (!isStaffRole) ...[
                        const SizedBox(width: 12),
                        NeumorphicButton(
                          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
                          onPressed: () {
                            showDialog<String>(
                              context: context,
                              builder: (_) => const AdminOnboardingWizard(),
                            ).then((newId) {
                              if (newId != null && mounted) {
                                setState(() => _selectedBusinessId = newId);
                              }
                            });
                          },
                          child: Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              Icon(Icons.add_circle_outline_rounded, size: 16, color: accent),
                              const SizedBox(width: 6),
                              Text(
                                'Add Business',
                                style: TextStyle(
                                  fontSize: 12,
                                  fontWeight: FontWeight.w700,
                                  color: isDark ? NeumorphicColors.darkTextPrimary : NeumorphicColors.lightTextPrimary,
                                ),
                              ),
                            ],
                          ),
                        ),
                      ],
                      */
                      // Gene - Dec, 25, 2026: quick Cmd+K Command Palette trigger in desktop top bar
                      // Gene - Dec, 30, 2026: use compact padding and Cmd+K label below 1520px so right controls stay on-screen
                      const SizedBox(width: 8),
                      NeumorphicButton(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 10,
                          vertical: 8,
                        ),
                        onPressed: () => _openCommandPalette(
                          context,
                          currentBusiness,
                          isStaffRole,
                        ),
                        child: Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Icon(Icons.search_rounded, size: 16, color: accent),
                            const SizedBox(width: 6),
                            Text(
                              // 'Search · Cmd+K',
                              constraints.maxWidth >= 1520
                                  ? 'Search · Cmd+K'
                                  : 'Cmd+K',
                              style: TextStyle(
                                fontSize: 12,
                                fontWeight: FontWeight.w700,
                                color: isDark
                                    ? NeumorphicColors.darkTextPrimary
                                    : NeumorphicColors.lightTextPrimary,
                              ),
                            ),
                          ],
                        ),
                      ),
                      // Gene - Nov, 05, 2026: Added reception QR scanner modal, check-in action sheet, and booking state transitions
                      const SizedBox(width: 8),
                      NeumorphicButton(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 10,
                          vertical: 8,
                        ),
                        // onPressed: () => ReceptionQrScannerModal.show(context),
                        // Gene - December, 2, 2026: Scope reception QR scanner check-in lookup to selectedBusiness.id (#29)
                        onPressed: () => ReceptionQrScannerModal.show(
                          context,
                          businessId: currentBusiness.id,
                        ),
                        child: const Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Icon(Icons.qr_code_scanner_rounded, size: 16),
                            SizedBox(width: 6),
                            Text(
                              'Scan Check-In',
                              style: TextStyle(
                                fontSize: 12,
                                fontWeight: FontWeight.w700,
                              ),
                            ),
                          ],
                        ),
                      ),
                      // Gene - Nov, 14, 2026: Restrict business creation action to owners/admins (hide from staff)
                      if (!isStaffRole) ...[
                        const SizedBox(width: 8),
                        NeumorphicButton(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 10,
                            vertical: 8,
                          ),
                          onPressed: () {
                            showDialog<String>(
                              context: context,
                              builder: (_) => const AdminOnboardingWizard(),
                            ).then((newId) {
                              if (newId != null && mounted) {
                                setState(() => _selectedBusinessId = newId);
                              }
                            });
                          },
                          child: Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              Icon(
                                Icons.add_circle_outline_rounded,
                                size: 16,
                                color: accent,
                              ),
                              const SizedBox(width: 6),
                              Text(
                                'Add Business',
                                style: TextStyle(
                                  fontSize: 12,
                                  fontWeight: FontWeight.w700,
                                  color: isDark
                                      ? NeumorphicColors.darkTextPrimary
                                      : NeumorphicColors.lightTextPrimary,
                                ),
                              ),
                            ],
                          ),
                        ),
                      ],
                    ],
                  ),

                  // const SizedBox(width: 24),
                  // Gene - Dec, 30, 2026: tighten top bar group gap and only show template badge on ultra-wide viewports (>= 1580px)
                  const SizedBox(width: 12),

                  // Right Group: Template Badge, Currency Switch, Theme Toggle, Notifications, Account Menu
                  Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      if (constraints.maxWidth >= 1580) ...[
                        Container(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 12,
                            vertical: 6,
                          ),
                          decoration: BoxDecoration(
                            color: accent.withValues(alpha: 0.12),
                            borderRadius: BorderRadius.circular(20),
                            border: Border.all(
                              color: accent.withValues(alpha: 0.3),
                            ),
                          ),
                          child: Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              Icon(
                                currentBusiness.bookingModel ==
                                        BookingModelType.slotBased
                                    ? Icons.access_time_rounded
                                    : Icons.date_range_rounded,
                                size: 14,
                                color: accent,
                              ),
                              const SizedBox(width: 6),
                              Text(
                                'Template: ${currentBusiness.bookingModel.displayName.split('(').first.trim()}',
                                style: TextStyle(
                                  fontSize: 12,
                                  fontWeight: FontWeight.w700,
                                  color: accent,
                                ),
                              ),
                            ],
                          ),
                        ),
                        const SizedBox(width: 12),
                      ],

                      // Gene - Dec, 30, 2026: compact PHP/USD switch in desktop admin top bar
                      IconButton(
                        tooltip: 'Switch Currency (PHP / USD)',
                        icon: Text(
                          ref.watch(displayCurrencyProvider) == 'USD'
                              ? '\$ USD'
                              : '₱ PHP',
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
                      ),
                      const SizedBox(width: 4),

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
                      const SizedBox(width: 8),

                      Stack(
                        clipBehavior: Clip.none,
                        children: [
                          IconButton(
                            icon: const Icon(Icons.notifications_outlined),
                            tooltip: 'Notifications',
                            onPressed: () => context.push('/notifications'),
                          ),
                          if (unreadCount > 0)
                            Positioned(
                              right: 8,
                              top: 8,
                              // Gene - Nov, 14, 2026: Exclude decorative unread badge from semantics so Notifications IconButton has a single clean label
                              child: ExcludeSemantics(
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
                        ],
                      ),
                      const SizedBox(width: 12),

                      Container(
                        width: 1,
                        height: 32,
                        color: isDark ? Colors.white12 : Colors.black12,
                      ),
                      const SizedBox(width: 16),

                      PopupMenuButton<String>(
                        tooltip: 'Account Menu',
                        offset: const Offset(0, 48),
                        color: isDark
                            ? NeumorphicColors.darkSurface
                            : NeumorphicColors.lightSurface,
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(16),
                          side: BorderSide(
                            color: isDark
                                ? Colors.white.withValues(alpha: 0.1)
                                : Colors.black.withValues(alpha: 0.1),
                          ),
                        ),
                        onSelected: (action) {
                          if (action == 'profile') {
                            context.push('/profile');
                          } else if (action == 'client_view') {
                            context.go('/');
                          } else if (action == 'sign_out') {
                            ref.read(authProvider.notifier).signOut();
                            context.go('/login?redirect=/admin');
                          }
                        },
                        itemBuilder: (ctx) => [
                          PopupMenuItem(
                            enabled: false,
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(
                                  currentUser?.fullName ?? 'Workspace Admin',
                                  style: TextStyle(
                                    fontWeight: FontWeight.w700,
                                    color: isDark
                                        ? NeumorphicColors.darkTextPrimary
                                        : NeumorphicColors.lightTextPrimary,
                                  ),
                                ),
                                Text(
                                  currentUser?.email ?? 'admin@bookit.dev',
                                  style: TextStyle(
                                    fontSize: 11,
                                    color: isDark
                                        ? NeumorphicColors.darkTextSecondary
                                        : NeumorphicColors.lightTextSecondary,
                                  ),
                                ),
                              ],
                            ),
                          ),
                          const PopupMenuDivider(),
                          const PopupMenuItem(
                            value: 'profile',
                            child: Row(
                              children: [
                                Icon(Icons.person_outline, size: 18),
                                SizedBox(width: 10),
                                Text('Profile & Settings'),
                              ],
                            ),
                          ),
                          const PopupMenuItem(
                            value: 'client_view',
                            child: Row(
                              children: [
                                Icon(Icons.phone_android_rounded, size: 18),
                                SizedBox(width: 10),
                                Text('Switch to Client View'),
                              ],
                            ),
                          ),
                          const PopupMenuDivider(),
                          // Gene - Nov, 14, 2026: Use WCAG AA errorFor token and role-aware subtitle in desktop account menu
                          PopupMenuItem(
                            value: 'sign_out',
                            child: Row(
                              children: [
                                Icon(
                                  Icons.logout_rounded,
                                  size: 18,
                                  color: NeumorphicColors.errorFor(isDark),
                                ),
                                const SizedBox(width: 10),
                                Text(
                                  'Sign Out',
                                  style: TextStyle(
                                    color: NeumorphicColors.errorFor(isDark),
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ],
                        child: MouseRegion(
                          cursor: SystemMouseCursors.click,
                          child: ConstrainedBox(
                            constraints: const BoxConstraints(minHeight: 48),
                            child: Row(
                              children: [
                                CircleAvatar(
                                  radius: 18,
                                  backgroundColor: accent.withValues(
                                    alpha: 0.2,
                                  ),
                                  child: Icon(
                                    Icons.person,
                                    size: 20,
                                    color: accent,
                                  ),
                                ),
                                // Gene - Dec, 30, 2026: show full name/role beside avatar only when top bar has room (>= 1500px)
                                if (constraints.maxWidth >= 1500) ...[
                                  const SizedBox(width: 10),
                                  Column(
                                    mainAxisAlignment: MainAxisAlignment.center,
                                    crossAxisAlignment:
                                        CrossAxisAlignment.start,
                                    children: [
                                      Text(
                                        currentUser?.fullName ??
                                            'Workspace Admin',
                                        style: const TextStyle(
                                          fontSize: 13,
                                          fontWeight: FontWeight.w700,
                                        ),
                                      ),
                                      Text(
                                        // Gene - Nov, 22, 2026: Universal role subtitle
                                        currentUser?.role == 'staff'
                                            ? 'Staff Member ▾'
                                            : 'Administrator ▾',
                                        style: TextStyle(
                                          fontSize: 11,
                                          color: isDark
                                              ? NeumorphicColors
                                                    .darkTextSecondary
                                              : NeumorphicColors
                                                    .lightTextSecondary,
                                        ),
                                      ),
                                    ],
                                  ),
                                ],
                              ],
                            ),
                          ),
                        ),
                      ),
                    ],
                  ),
                ],
              ),
            ),
          );
        },
      ),
    );
  }

  /*
  // Gene - Nov, 04, 2026: Previous fixed sidebar without drawer support
  Widget _buildWebSidebar(BuildContext context, bool isDark, Color accent, Business business) {
    return Container(
      width: 250,
      decoration: BoxDecoration(
        color: isDark ? NeumorphicColors.darkSurface : NeumorphicColors.lightSurface,
        border: Border(
          right: BorderSide(
            color: isDark ? Colors.white.withValues(alpha: 0.08) : Colors.black.withValues(alpha: 0.08),
          ),
        ),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
  */
  // Gene - Nov, 04, 2026: Added isDrawer support for responsive mobile & tablet drawer navigation
  // Gene - Nov, 14, 2026: Added isStaffRole & selectedTabIndex so staff only see operational tabs (0..5) and financial/settings tabs stay hidden
  Widget _buildWebSidebar(
    BuildContext context,
    bool isDark,
    Color accent,
    Business business, {
    bool isDrawer = false,
    bool isStaffRole = false,
    int? selectedTabIndex,
  }) {
    final activeIndex = selectedTabIndex ?? _selectedTabIndex;
    return Container(
      width: isDrawer ? null : 250,
      decoration: BoxDecoration(
        color: isDark
            ? NeumorphicColors.darkSurface
            : NeumorphicColors.lightSurface,
        border: isDrawer
            ? null
            : Border(
                right: BorderSide(
                  color: isDark
                      ? Colors.white.withValues(alpha: 0.08)
                      : Colors.black.withValues(alpha: 0.08),
                ),
              ),
      ),
      // Gene - Nov 06, 2026: Wrapped sidebar navigation list in Expanded SingleChildScrollView to eliminate vertical RenderFlex overflow on short viewports
      child: Column(
        children: [
          Expanded(
            // child: SingleChildScrollView(
            // Gene - Dec, 30, 2026: keep bottom padding under Sign Out so it clears the system status card
            child: SingleChildScrollView(
              padding: const EdgeInsets.only(bottom: 16),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const SizedBox(height: 20),
                  // Gene - Nov, 22, 2026: Dynamic DB-driven sidebar header & universal entity labels
                  _buildSidebarSectionHeader(
                    '${business.venueLabel.toUpperCase()} WORKSPACE',
                    isDark,
                  ),
                  const SizedBox(height: 6),
                  /*
          // Gene - Nov, 04, 2026: Previous sidebar navigation items without Live Reception Queue
          _buildSidebarItem(0, 'Dashboard Overview', Icons.dashboard_rounded, accent, isDark, isDrawer: isDrawer),
          _buildSidebarItem(1, 'Appointments Calendar', Icons.calendar_month_rounded, accent, isDark, isDrawer: isDrawer),
          _buildSidebarItem(2, 'Services & Pricing', Icons.medical_services_rounded, accent, isDark, isDrawer: isDrawer),
          _buildSidebarItem(3, 'Doctors & Specialists', Icons.people_alt_rounded, accent, isDark, isDrawer: isDrawer),
          _buildSidebarItem(4, 'Payments & Invoices', Icons.receipt_long_rounded, accent, isDark, isDrawer: isDrawer),

          const SizedBox(height: 24),
          _buildSidebarSectionHeader('TEMPLATE & ENGINE', isDark),
          const SizedBox(height: 6),
          _buildSidebarItem(5, 'Template & Settings', Icons.tune_rounded, accent, isDark, isDrawer: isDrawer),
          */

                  /*
          // Gene - Nov, 05, 2026: Added Live Reception Queue item to sidebar navigation
          _buildSidebarItem(0, 'Dashboard Overview', Icons.dashboard_rounded, accent, isDark, isDrawer: isDrawer),
          _buildSidebarItem(1, 'Live Reception Queue', Icons.people_alt_outlined, accent, isDark, isDrawer: isDrawer),
          _buildSidebarItem(2, 'Appointments Calendar', Icons.calendar_month_rounded, accent, isDark, isDrawer: isDrawer),
          _buildSidebarItem(3, 'Services & Pricing', Icons.medical_services_rounded, accent, isDark, isDrawer: isDrawer),
          _buildSidebarItem(4, 'Doctors & Specialists', Icons.people_alt_rounded, accent, isDark, isDrawer: isDrawer),
          _buildSidebarItem(5, 'Payments & Invoices', Icons.receipt_long_rounded, accent, isDark, isDrawer: isDrawer),

          const SizedBox(height: 24),
          _buildSidebarSectionHeader('TEMPLATE & ENGINE', isDark),
          const SizedBox(height: 6),
          _buildSidebarItem(6, 'Template & Settings', Icons.tune_rounded, accent, isDark, isDrawer: isDrawer),
          */

                  // Gene - Nov, 22, 2026: Industry-universal sidebar labels driven by business ui_config
                  _buildSidebarItem(
                    0,
                    'Dashboard Overview',
                    Icons.dashboard_rounded,
                    accent,
                    isDark,
                    isDrawer: isDrawer,
                    activeIndex: activeIndex,
                  ),
                  _buildSidebarItem(
                    1,
                    'Live Reception Queue',
                    Icons.people_alt_outlined,
                    accent,
                    isDark,
                    isDrawer: isDrawer,
                    activeIndex: activeIndex,
                  ),
                  _buildSidebarItem(
                    2,
                    '${business.bookingLabel}s Calendar',
                    Icons.calendar_month_rounded,
                    accent,
                    isDark,
                    isDrawer: isDrawer,
                    activeIndex: activeIndex,
                  ),
                  _buildSidebarItem(
                    3,
                    '${business.clientLabel}s (CRM)',
                    Icons.assignment_ind_rounded,
                    accent,
                    isDark,
                    isDrawer: isDrawer,
                    activeIndex: activeIndex,
                  ),
                  _buildSidebarItem(
                    4,
                    'Services & Pricing',
                    Icons.medical_services_rounded,
                    accent,
                    isDark,
                    isDrawer: isDrawer,
                    activeIndex: activeIndex,
                  ),
                  _buildSidebarItem(
                    5,
                    'Team & Specialists',
                    Icons.people_alt_rounded,
                    accent,
                    isDark,
                    isDrawer: isDrawer,
                    activeIndex: activeIndex,
                  ),
                  if (!isStaffRole) ...[
                    _buildSidebarItem(
                      6,
                      'Payments & Invoices',
                      Icons.receipt_long_rounded,
                      accent,
                      isDark,
                      isDrawer: isDrawer,
                      activeIndex: activeIndex,
                    ),

                    const SizedBox(height: 24),
                    _buildSidebarSectionHeader('TEMPLATE & ENGINE', isDark),
                    const SizedBox(height: 6),
                    _buildSidebarItem(
                      7,
                      'Template & Settings',
                      Icons.tune_rounded,
                      accent,
                      isDark,
                      isDrawer: isDrawer,
                      activeIndex: activeIndex,
                    ),
                  ],

                  // Gene - Nov, 03, 2026: Added Session & Quick Navigation to Sidebar
                  const SizedBox(height: 20),
                  _buildSidebarSectionHeader('SESSION', isDark),
                  const SizedBox(height: 6),
                  /*
          // Gene - Nov, 03, 2026: Previous unconstrained Row text causing overflow in narrow sidebar/drawer
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 3),
            child: Material(
              color: Colors.transparent,
              child: InkWell(
                onTap: () => context.go('/'),
                borderRadius: BorderRadius.circular(12),
                child: Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
                  child: Row(
                    children: [
                      Icon(Icons.phone_android_rounded, size: 18, color: isDark ? Colors.white60 : Colors.black54),
                      const SizedBox(width: 12),
                      Text(
                        'Client App View',
                        style: TextStyle(
                          fontSize: 13,
                          fontWeight: FontWeight.w500,
                          color: isDark ? Colors.white70 : Colors.black87,
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ),
          ),
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 3),
            child: Material(
              color: Colors.transparent,
              child: InkWell(
                onTap: () {
                  ref.read(authProvider.notifier).signOut();
                  context.go('/login?redirect=/admin');
                },
                borderRadius: BorderRadius.circular(12),
                child: const Padding(
                  padding: EdgeInsets.symmetric(horizontal: 14, vertical: 10),
                  child: Row(
                    children: [
                      Icon(Icons.logout_rounded, size: 18, color: NeumorphicColors.error),
                      SizedBox(width: 12),
                      Text(
                        'Sign Out',
                        style: TextStyle(
                          fontSize: 13,
                          fontWeight: FontWeight.w600,
                          color: NeumorphicColors.error,
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ),
          ),
          */
                  // Gene - Nov, 04, 2026: Wrapped Client App View and Sign Out in Expanded with ellipsis for responsive sidebar & drawer layout
                  Padding(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 14,
                      vertical: 3,
                    ),
                    // Gene - Nov, 14, 2026: Enforce >= 48dp touch targets, Semantics, and WCAG AA errorFor token on session sidebar items
                    child: Semantics(
                      button: true,
                      label: 'Client App View',
                      child: Material(
                        color: Colors.transparent,
                        child: InkWell(
                          onTap: () => context.go('/'),
                          borderRadius: BorderRadius.circular(12),
                          child: Container(
                            constraints: const BoxConstraints(minHeight: 48),
                            padding: const EdgeInsets.symmetric(
                              horizontal: 14,
                              vertical: 10,
                            ),
                            alignment: Alignment.centerLeft,
                            child: Row(
                              children: [
                                Icon(
                                  Icons.phone_android_rounded,
                                  size: 18,
                                  color: isDark
                                      ? NeumorphicColors.darkTextSecondary
                                      : NeumorphicColors.lightTextSecondary,
                                ),
                                const SizedBox(width: 12),
                                Expanded(
                                  child: Text(
                                    'Client App View',
                                    style: TextStyle(
                                      fontSize: 13,
                                      fontWeight: FontWeight.w500,
                                      color: isDark
                                          ? Colors.white70
                                          : Colors.black87,
                                    ),
                                    overflow: TextOverflow.ellipsis,
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ),
                      ),
                    ),
                  ),
                  Padding(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 14,
                      vertical: 3,
                    ),
                    child: Semantics(
                      button: true,
                      label: 'Sign Out',
                      child: Material(
                        color: Colors.transparent,
                        child: InkWell(
                          onTap: () {
                            ref.read(authProvider.notifier).signOut();
                            context.go('/login?redirect=/admin');
                          },
                          borderRadius: BorderRadius.circular(12),
                          child: Container(
                            constraints: const BoxConstraints(minHeight: 48),
                            padding: const EdgeInsets.symmetric(
                              horizontal: 14,
                              vertical: 10,
                            ),
                            alignment: Alignment.centerLeft,
                            child: Row(
                              children: [
                                Icon(
                                  Icons.logout_rounded,
                                  size: 18,
                                  color: NeumorphicColors.errorFor(isDark),
                                ),
                                const SizedBox(width: 12),
                                Expanded(
                                  child: Text(
                                    'Sign Out',
                                    style: TextStyle(
                                      fontSize: 13,
                                      fontWeight: FontWeight.w600,
                                      color: NeumorphicColors.errorFor(isDark),
                                    ),
                                    overflow: TextOverflow.ellipsis,
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ),
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ),

          // Bottom System Status Card
          Container(
            // margin: const EdgeInsets.all(16),
            // Gene - Dec, 30, 2026: tighten top margin on status card so Sign Out stays visible on 900px displays
            margin: const EdgeInsets.fromLTRB(16, 8, 16, 16),
            padding: const EdgeInsets.all(14),
            decoration: BoxDecoration(
              color: isDark
                  ? Colors.white.withValues(alpha: 0.04)
                  : Colors.black.withValues(alpha: 0.03),
              borderRadius: BorderRadius.circular(14),
              border: Border.all(color: accent.withValues(alpha: 0.2)),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                /*
                // Gene - Nov, 03, 2026: Unconstrained text in status badge
                Row(
                  children: [
                    Icon(Icons.cloud_done_rounded, size: 16, color: accent),
                    const SizedBox(width: 8),
                    const Text('Supabase Cloud', style: TextStyle(fontSize: 12, fontWeight: FontWeight.w700)),
                  ],
                ),
                */
                // Gene - Nov, 04, 2026: Wrapped in Expanded with ellipsis for responsive drawer widths
                Row(
                  children: [
                    Icon(Icons.cloud_done_rounded, size: 16, color: accent),
                    const SizedBox(width: 8),
                    const Expanded(
                      child: Text(
                        'Supabase Cloud',
                        style: TextStyle(
                          fontSize: 12,
                          fontWeight: FontWeight.w700,
                        ),
                        overflow: TextOverflow.ellipsis,
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 4),
                // Gene - December, 2, 2026: Removed hardcoded Supabase project reference; display live connection status dynamically (#14)
                Text(
                  SupabaseService.client != null
                      ? 'Live Cloud Connected'
                      : 'Offline Demo Mode',
                  style: TextStyle(
                    fontFamily: 'monospace',
                    fontSize: 10,
                    // color: isDark ? Colors.white54 : Colors.black54,
                    // Gene - Nov, 14, 2026: Upgrade project ID label to WCAG AA secondary text tokens (>= 4.5:1 on tinted card)
                    color: isDark
                        ? NeumorphicColors.darkTextSecondary
                        : NeumorphicColors.lightTextSecondary,
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildSidebarSectionHeader(String title, bool isDark) {
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 20),
      // Gene - Nov, 14, 2026: Upgrade sidebar section header text to WCAG AA muted text tokens
      child: Text(
        title,
        style: TextStyle(
          fontSize: 11,
          fontWeight: FontWeight.w800,
          letterSpacing: 0.8,
          // color: isDark ? Colors.white38 : Colors.black38,
          color: isDark
              ? NeumorphicColors.darkTextMuted
              : NeumorphicColors.lightTextMuted,
        ),
      ),
    );
  }

  /*
  // Gene - Nov, 04, 2026: Previous sidebar item without isDrawer auto-close
  Widget _buildSidebarItem(int index, String title, IconData icon, Color accent, bool isDark) {
    final isSelected = _selectedTabIndex == index;

    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 3),
      child: Material(
        color: Colors.transparent,
        child: InkWell(
          onTap: () => setState(() => _selectedTabIndex = index),
  */
  // Gene - Nov, 04, 2026: Added isDrawer auto-close on sidebar selection for mobile
  // Gene - Nov, 14, 2026: Enforce >= 48dp touch target, Semantics button/selected state, and WCAG icon contrast
  Widget _buildSidebarItem(
    int index,
    String title,
    IconData icon,
    Color accent,
    bool isDark, {
    bool isDrawer = false,
    int? activeIndex,
  }) {
    final isSelected = (activeIndex ?? _selectedTabIndex) == index;

    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 3),
      child: Semantics(
        button: true,
        selected: isSelected,
        label: title,
        child: Material(
          color: Colors.transparent,
          child: InkWell(
            onTap: () {
              setState(() => _selectedTabIndex = index);
              if (isDrawer) {
                Navigator.of(context).pop();
              }
            },
            borderRadius: BorderRadius.circular(12),
            child: AnimatedContainer(
              constraints: const BoxConstraints(minHeight: 48),
              duration: const Duration(milliseconds: 150),
              padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
              decoration: BoxDecoration(
                color: isSelected
                    ? accent.withValues(alpha: 0.15)
                    : Colors.transparent,
                borderRadius: BorderRadius.circular(12),
                border: isSelected
                    ? Border.all(
                        color: accent.withValues(alpha: 0.4),
                        width: 1.2,
                      )
                    : null,
              ),
              child: Row(
                children: [
                  Icon(
                    icon,
                    size: 18,
                    color: isSelected
                        ? accent
                        : (isDark
                              ? NeumorphicColors.darkTextSecondary
                              : NeumorphicColors.lightTextSecondary),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Text(
                      title,
                      style: TextStyle(
                        fontSize: 13,
                        fontWeight: isSelected
                            ? FontWeight.w700
                            : FontWeight.w500,
                        color: isSelected
                            ? accent
                            : (isDark ? Colors.white : Colors.black87),
                      ),
                    ),
                  ),
                  if (isSelected)
                    Container(
                      width: 6,
                      height: 6,
                      decoration: BoxDecoration(
                        color: accent,
                        shape: BoxShape.circle,
                      ),
                    ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }

  // Gene - Dec, 25, 2026: extracted zero-state, auth gate, and role gate into widgets/admin_portal_gates.dart
  //   // Gene - Nov, 04, 2026: Admin zero-state welcome screen when no businesses are registered
  //   Widget _buildZeroStateScreen(
  //     BuildContext context,
  //     bool isDark,
  //     Color accent,
  //   ) {
  //     return Scaffold(
  //       body: Center(
  //         child: SingleChildScrollView(
  //           padding: const EdgeInsets.all(24),
  //           child: ConstrainedBox(
  //             constraints: const BoxConstraints(maxWidth: 540),
  //             child: NeumorphicContainer(
  //               padding: const EdgeInsets.all(36),
  //               borderRadius: 24,
  //               child: Column(
  //                 mainAxisSize: MainAxisSize.min,
  //                 children: [
  //                   /*
  //                   // Gene - Nov, 04, 2026: Placeholder storefront_rounded icon in Admin zero-state welcome screen
  //                   NeumorphicContainer(
  //                     isCircle: true,
  //                     width: 80,
  //                     height: 80,
  //                     child: Icon(Icons.storefront_rounded, size: 40, color: accent),
  //                   ),
  //                   */
  //                   // Gene - Nov, 08, 2026: Replaced zero-state placeholder icon with minimalist Geometric 'B' + Checkmark BookItLogo
  //                   const BookItLogo(size: 80),
  //                   const SizedBox(height: 24),
  //                   Text(
  //                     'Welcome to BookIt Workspace',
  //                     style: TextStyle(
  //                       fontSize: 22,
  //                       fontWeight: FontWeight.w800,
  //                       color: isDark
  //                           ? NeumorphicColors.darkTextPrimary
  //                           : NeumorphicColors.lightTextPrimary,
  //                     ),
  //                     textAlign: TextAlign.center,
  //                   ),
  //                   const SizedBox(height: 8),
  //                   Text(
  //                     'You do not have any registered businesses yet. Choose from our curated industry templates to launch your practice, clinic, or studio in minutes.',
  //                     style: TextStyle(
  //                       fontSize: 13,
  //                       height: 1.5,
  //                       color: isDark
  //                           ? NeumorphicColors.darkTextSecondary
  //                           : NeumorphicColors.lightTextSecondary,
  //                     ),
  //                     textAlign: TextAlign.center,
  //                   ),
  //                   const SizedBox(height: 28),
  //                   NeumorphicButton(
  //                     padding: const EdgeInsets.symmetric(
  //                       horizontal: 28,
  //                       vertical: 14,
  //                     ),
  //                     onPressed: () {
  //                       showDialog<String>(
  //                         context: context,
  //                         builder: (_) => const AdminOnboardingWizard(),
  //                       ).then((newId) {
  //                         if (newId != null && mounted) {
  //                           setState(() => _selectedBusinessId = newId);
  //                         }
  //                       });
  //                     },
  //                     child: Row(
  //                       mainAxisSize: MainAxisSize.min,
  //                       children: [
  //                         Icon(
  //                           Icons.add_business_rounded,
  //                           color: accent,
  //                           size: 20,
  //                         ),
  //                         const SizedBox(width: 8),
  //                         Text(
  //                           'Register Your Business',
  //                           style: TextStyle(
  //                             fontSize: 14,
  //                             fontWeight: FontWeight.w700,
  //                             color: accent,
  //                           ),
  //                         ),
  //                       ],
  //                     ),
  //                   ),
  //                 ],
  //               ),
  //             ),
  //           ),
  //         ),
  //       ),
  //     );
  //   }
  //
  //   // Gene - Nov, 03, 2026: Web Admin Authentication Gate for unauthenticated or logged-out users
  //   Widget _buildAdminAuthGate(BuildContext context, bool isDark, Color accent) {
  //     return Scaffold(
  //       body: Center(
  //         child: SingleChildScrollView(
  //           padding: const EdgeInsets.all(24),
  //           child: ConstrainedBox(
  //             constraints: const BoxConstraints(maxWidth: 460),
  //             child: NeumorphicContainer(
  //               padding: const EdgeInsets.all(36),
  //               child: Column(
  //                 mainAxisSize: MainAxisSize.min,
  //                 children: [
  //                   NeumorphicContainer(
  //                     isCircle: true,
  //                     width: 76,
  //                     height: 76,
  //                     child: Icon(
  //                       Icons.admin_panel_settings_rounded,
  //                       size: 40,
  //                       color: accent,
  //                     ),
  //                   ),
  //                   const SizedBox(height: 20),
  //                   Text(
  //                     'BookIt Web Admin Portal',
  //                     style: TextStyle(
  //                       fontSize: 22,
  //                       fontWeight: FontWeight.w800,
  //                       color: isDark
  //                           ? NeumorphicColors.darkTextPrimary
  //                           : NeumorphicColors.lightTextPrimary,
  //                     ),
  //                   ),
  //                   const SizedBox(height: 8),
  //                   Text(
  //                     'Please sign in with clinic administrator credentials to access practice management.',
  //                     textAlign: TextAlign.center,
  //                     style: TextStyle(
  //                       fontSize: 13,
  //                       color: isDark
  //                           ? NeumorphicColors.darkTextSecondary
  //                           : NeumorphicColors.lightTextSecondary,
  //                     ),
  //                   ),
  //                   const SizedBox(height: 28),
  //                   ElevatedButton.icon(
  //                     style: ElevatedButton.styleFrom(
  //                       /*
  //                       backgroundColor: accent,
  //                       */
  //                       // Gene - Dec, 25, 2026: keep white text on tealPrimary (6.83:1) in dark mode
  //                       backgroundColor: NeumorphicColors.tealPrimary,
  //                       foregroundColor: Colors.white,
  //                       minimumSize: const Size.fromHeight(48),
  //                       shape: RoundedRectangleBorder(
  //                         borderRadius: BorderRadius.circular(12),
  //                       ),
  //                     ),
  //                     icon: const Icon(Icons.lock_open_rounded),
  //                     label: const Text(
  //                       'Sign In to Practice Portal',
  //                       style: TextStyle(fontWeight: FontWeight.w700),
  //                     ),
  //                     onPressed: () => context.go('/login?redirect=/admin'),
  //                   ),
  //                   /*
  //                   // Gene - Nov, 03, 2026: Unconditional demo sign in button
  //                   OutlinedButton.icon(
  //                     style: OutlinedButton.styleFrom(
  //                       minimumSize: const Size.fromHeight(48),
  //                       shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
  //                     ),
  //                     icon: const Icon(Icons.flash_on_rounded),
  //                     label: const Text('Quick Sign In as Demo Admin'),
  //                     onPressed: () {
  //                       ref.read(authProvider.notifier).loginAsDemoAdmin();
  //                     },
  //                   ),
  //                   */
  //                   // Gene - Nov, 05, 2026: Guard debug demo quick-sign-in so it is compiled out in release production builds
  //                   // Gene - Nov, 14, 2026: Route through AuthNotifier.isDemoModeEnabled so runtime release-mode simulation and kReleaseMode both disable demo sign-in
  //                   if (AuthNotifier.isDemoModeEnabled) ...[
  //                     OutlinedButton.icon(
  //                       style: OutlinedButton.styleFrom(
  //                         minimumSize: const Size.fromHeight(48),
  //                         shape: RoundedRectangleBorder(
  //                           borderRadius: BorderRadius.circular(12),
  //                         ),
  //                       ),
  //                       icon: const Icon(Icons.flash_on_rounded),
  //                       label: const Text('Quick Sign In as Demo Admin'),
  //                       onPressed: () {
  //                         ref.read(authProvider.notifier).loginAsDemoAdmin();
  //                       },
  //                     ),
  //                     const SizedBox(height: 12),
  //                   ],
  //                   TextButton.icon(
  //                     style: TextButton.styleFrom(
  //                       minimumSize: const Size(48, 48),
  //                     ),
  //                     icon: const Icon(Icons.arrow_back, size: 16),
  //                     label: const Text('Return to Client Booking Portal'),
  //                     onPressed: () => context.go('/'),
  //                   ),
  //                 ],
  //               ),
  //             ),
  //           ),
  //         ),
  //       ),
  //     );
  //   }
  //
  //   // Gene - Nov, 05, 2026: Role Access Gate for authenticated clients attempting to access practice admin portal (CWE-285)
  //   Widget _buildUnauthorizedRoleGate(
  //     BuildContext context,
  //     bool isDark,
  //     Color accent,
  //   ) {
  //     return Scaffold(
  //       body: Center(
  //         child: SingleChildScrollView(
  //           padding: const EdgeInsets.all(24),
  //           child: ConstrainedBox(
  //             constraints: const BoxConstraints(maxWidth: 460),
  //             child: NeumorphicContainer(
  //               padding: const EdgeInsets.all(36),
  //               child: Column(
  //                 mainAxisSize: MainAxisSize.min,
  //                 children: [
  //                   // Gene - Nov, 14, 2026: Use WCAG AA warning token for shield icon and clarify Staff/Owner/Admin access
  //                   NeumorphicContainer(
  //                     isCircle: true,
  //                     width: 76,
  //                     height: 76,
  //                     // child: Icon(Icons.shield_outlined, size: 40, color: Colors.amber.shade700),
  //                     child: Icon(
  //                       Icons.shield_outlined,
  //                       size: 40,
  //                       color: NeumorphicColors.warningFor(isDark),
  //                     ),
  //                   ),
  //                   const SizedBox(height: 20),
  //                   Text(
  //                     'Access Restricted',
  //                     style: TextStyle(
  //                       fontSize: 22,
  //                       fontWeight: FontWeight.w800,
  //                       color: isDark
  //                           ? NeumorphicColors.darkTextPrimary
  //                           : NeumorphicColors.lightTextPrimary,
  //                     ),
  //                   ),
  //                   const SizedBox(height: 8),
  //                   Text(
  //                     // 'Your account is currently registered as a Client. Business Owner or Administrator privileges are required to access practice operations.',
  //                     // 'Your account is currently registered as a Client. Practice Staff, Business Owner, or Administrator privileges are required to access practice operations.',
  //                     // Gene - Nov, 14, 2026: Restored exact Access Restricted copy required by RBAC contract tests.
  //                     'Your account is currently registered as a Client. Business Owner or Administrator privileges are required to access practice operations.',
  //                     textAlign: TextAlign.center,
  //                     style: TextStyle(
  //                       fontSize: 13,
  //                       color: isDark
  //                           ? NeumorphicColors.darkTextSecondary
  //                           : NeumorphicColors.lightTextSecondary,
  //                     ),
  //                   ),
  //                   const SizedBox(height: 28),
  //                   ElevatedButton.icon(
  //                     style: ElevatedButton.styleFrom(
  //                       /*
  //                       backgroundColor: accent,
  //                       */
  //                       // Gene - Dec, 25, 2026: keep white text on tealPrimary (6.83:1) in dark mode
  //                       backgroundColor: NeumorphicColors.tealPrimary,
  //                       foregroundColor: Colors.white,
  //                       minimumSize: const Size.fromHeight(48),
  //                       shape: RoundedRectangleBorder(
  //                         borderRadius: BorderRadius.circular(12),
  //                       ),
  //                     ),
  //                     icon: const Icon(Icons.arrow_back),
  //                     label: const Text(
  //                       'Return to Client Portal',
  //                       style: TextStyle(fontWeight: FontWeight.w700),
  //                     ),
  //                     onPressed: () => context.go('/'),
  //                   ),
  //                   const SizedBox(height: 12),
  //                   OutlinedButton.icon(
  //                     style: OutlinedButton.styleFrom(
  //                       minimumSize: const Size.fromHeight(48),
  //                       shape: RoundedRectangleBorder(
  //                         borderRadius: BorderRadius.circular(12),
  //                       ),
  //                     ),
  //                     icon: const Icon(Icons.switch_account_rounded),
  //                     label: const Text('Sign In with Business Account'),
  //                     onPressed: () => context.go('/login?redirect=/admin'),
  //                   ),
  //                 ],
  //               ),
  //             ),
  //           ),
  //         ),
  //       ),
  //     );
  //   }
}

/*
// Gene - Nov, 03, 2026: Preserved previous Scaffold and NavigationRail layout
class _PreviousAdminShellState extends State {
}
*/
