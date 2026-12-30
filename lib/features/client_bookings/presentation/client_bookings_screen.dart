// Gene - Nov, 03, 2026: Appointments Hub for Clients (Upcoming & Past Bookings with status management)
import 'package:flutter/material.dart';
// Gene - Dec, 01, 2026: Added Clipboard import for 1-tap Condo Guard Gate Pass copying & BusinessStaff lookup
// import 'package:flutter/services.dart';
// Gene - Dec, 25, 2026: Clipboard usage moved to extracted home_service_safety_dialogs.dart
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../models/business_staff.dart';
import '../../../core/theme/neumorphic_colors.dart';
import '../../../core/utils/app_error_formatter.dart';
import '../../../core/widgets/neumorphic_container.dart';
import '../../../core/widgets/neumorphic_chip.dart';
import '../../../core/widgets/status_badge.dart';
import '../../../services/booking_service.dart';
import '../../../models/booking.dart';
// Gene - Nov, 05, 2026: Added dialog imports for rescheduling and leaving customer reviews
import 'widgets/reschedule_dialog.dart';
import 'widgets/review_dialog.dart';
import '../../../core/widgets/demo_persona_switcher.dart';
// Gene - Nov, 05, 2026: Imported CalendarSyncService for 1-Tap Google/Outlook and .ics export
import '../../../services/calendar_sync_service.dart';
// Gene - Nov, 05, 2026: Added digital QR boarding pass modal and pass preview
import 'widgets/booking_qr_pass_modal.dart';
// Gene - Nov 07, 2026: Added business_service and supabase_service imports to check if a completed booking was already reviewed
import '../../../services/business_service.dart';
import '../../../services/supabase_service.dart';
// Gene - Nov, 14, 2026: Added auth_service import for unified release-mode demo gating
import '../../../services/auth_service.dart';
// Gene - Nov, 22, 2026: Added PlatformConfig and SupabaseConfig for multi-currency display and unauthenticated empty states
import '../../../core/constants/supabase_config.dart';
import '../../../models/platform_config.dart';
// Gene - Dec, 30, 2026: watch PHP/USD display currency and EN/FIL locale so client bookings update live
import '../../../core/currency/currency_provider.dart';
import '../../../core/l10n/locale_provider.dart';
// Gene - Dec, 25, 2026: import waitlist offer banner, recurring cancel dialog, and waitlist provider
import '../../../services/waitlist_service.dart';
import 'widgets/recurring_cancel_dialog.dart';
import 'widgets/waitlist_offer_banner.dart';
// Gene - Dec, 25, 2026: import booking chat sheet and en-route live GPS ETA card
import '../../../services/chat_service.dart';
import '../../../services/dispatch_tracking_service.dart';
import '../../booking_engine/presentation/widgets/booking_chat_sheet.dart';
import 'widgets/live_dispatch_tracker_card.dart';
// Gene - Dec, 25, 2026: delegate Gate Pass modal to extracted HomeServiceSafetyDialogs
import 'widgets/home_service_safety_dialogs.dart';

class ClientBookingsScreen extends ConsumerStatefulWidget {
  // Gene - Dec, 23, 2026: accept checkout return, highlight, and reschedule query params
  final String? highlightedBookingId;
  final String? paymentReturnStatus;
  final String? rescheduleBookingId;

  const ClientBookingsScreen({
    super.key,
    this.highlightedBookingId,
    this.paymentReturnStatus,
    this.rescheduleBookingId,
  });

  @override
  ConsumerState<ClientBookingsScreen> createState() =>
      _ClientBookingsScreenState();
}

class _ClientBookingsScreenState extends ConsumerState<ClientBookingsScreen> {
  bool _showUpcoming = true;
  bool _bannerDismissed = false;
  bool _handledRescheduleParam = false;

  @override
  void initState() {
    super.initState();
    /*
    // Gene - Dec, 23, 2026: refresh bookings when returning from Stripe Checkout or deep link
    if (widget.paymentReturnStatus != null && SupabaseService.client != null) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) {
          ref.read(bookingsProvider.notifier).loadBookings();
        }
      });
    }
    */
    // Gene - Dec, 23, 2026: refresh bookings on checkout return or reschedule deep link
    final needsRefresh =
        widget.paymentReturnStatus != null ||
        (widget.rescheduleBookingId?.trim().isNotEmpty ?? false);
    if (needsRefresh && SupabaseService.client != null) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) {
          ref.read(bookingsProvider.notifier).loadBookings();
        }
      });
    }
    if (widget.rescheduleBookingId != null &&
        widget.rescheduleBookingId!.trim().isNotEmpty) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        _tryOpenRescheduleFromParam();
      });
    }
  }

  void _tryOpenRescheduleFromParam() {
    if (_handledRescheduleParam || !mounted) return;
    final targetId = widget.rescheduleBookingId?.trim();
    if (targetId == null || targetId.isEmpty) return;
    final match = ref
        .read(clientBookingsProvider)
        .where((b) => b.id == targetId)
        .firstOrNull;
    if (match != null) {
      _handledRescheduleParam = true;
      // Gene - Dec, 23, 2026: open reschedule dialog for the deep-linked booking
      RescheduleBookingDialog.show(context, match);
    }
  }

  Widget _buildPaymentReturnBanner(bool isDark) {
    final status = widget.paymentReturnStatus?.trim().toLowerCase();
    if (status == null || status.isEmpty || _bannerDismissed) {
      return const SizedBox.shrink();
    }
    final Color color;
    final IconData icon;
    final String message;
    if (status == 'success') {
      color = NeumorphicColors.successFor(isDark);
      icon = Icons.check_circle_rounded;
      message = 'Payment received. Your booking status is updating now.';
    } else if (status == 'cancelled' || status == 'canceled') {
      color = NeumorphicColors.warningFor(isDark);
      icon = Icons.info_outline_rounded;
      message = 'Checkout was cancelled. You can retry payment anytime before the hold expires.';
    } else if (status == 'pending') {
      color = NeumorphicColors.infoFor(isDark);
      icon = Icons.hourglass_top_rounded;
      message = 'Payment reference submitted and awaiting verification.';
    } else {
      return const SizedBox.shrink();
    }
    return Padding(
      padding: const EdgeInsets.fromLTRB(20, 8, 20, 0),
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
        decoration: BoxDecoration(
          color: color.withValues(alpha: 0.14),
          borderRadius: BorderRadius.circular(14),
          border: Border.all(color: color.withValues(alpha: 0.4)),
        ),
        child: Row(
          children: [
            Icon(icon, color: color, size: 20),
            const SizedBox(width: 10),
            Expanded(
              child: Text(
                message,
                style: TextStyle(
                  fontSize: 12.5,
                  fontWeight: FontWeight.w600,
                  color: isDark
                      ? NeumorphicColors.darkTextPrimary
                      : NeumorphicColors.lightTextPrimary,
                ),
              ),
            ),
            IconButton(
              tooltip: 'Dismiss banner',
              icon: const Icon(Icons.close_rounded, size: 18),
              onPressed: () => setState(() => _bannerDismissed = true),
            ),
          ],
        ),
      ),
    );
  }

  // Gene - Dec, 01, 2026: Gate Pass / Verified Provider ID modal with 1-tap copy for condo admin/guards & Safety SOS dialog
  // Gene - Dec, 25, 2026: extracted Gate Pass modal into widgets/home_service_safety_dialogs.dart
  //   void _showGatePassDialog(
  //     BuildContext context,
  //     Booking booking,
  //     BusinessStaff? staff,
  //   ) {
  //     final isDark = Theme.of(context).brightness == Brightness.dark;
  //     final accent = isDark
  //         ? NeumorphicColors.tealLight
  //         : NeumorphicColors.tealPrimary;
  //     final providerName =
  //         staff?.name ?? booking.staffName ?? 'Assigned Verified Provider';
  //     final badges = staff?.verifiedBadges ?? const ['ID Verified'];
  //     final plate = staff?.vehiclePlate;
  //     final vehicle = staff?.vehicleType;
  //     final addr = booking.parsedServiceAddress;
  //     final guardText = StringBuffer()
  //       ..writeln('BOOKIT VERIFIED PROVIDER GATE PASS')
  //       ..writeln(
  //         'Service: ${booking.serviceName ?? 'Home Service'} (${booking.businessName ?? ''})',
  //       )
  //       ..writeln('Provider: $providerName')
  //       ..writeln('Verification: ${badges.join(', ')}')
  //       ..writeln(
  //         plate != null && plate.isNotEmpty
  //             ? 'Vehicle / Plate: ${vehicle ?? 'Vehicle'} ($plate)'
  //             : 'Arrival Mode: ${vehicle ?? 'Foot / Commute'}',
  //       )
  //       ..writeln('Destination: ${addr.singleLineSummary}')
  //       ..writeln('Schedule: ${booking.formattedSchedule}');
  //
  //     showDialog(
  //       context: context,
  //       builder: (dialogCtx) => AlertDialog(
  //         title: Row(
  //           children: [
  //             Icon(Icons.badge_outlined, color: accent),
  //             const SizedBox(width: 8),
  //             const Expanded(
  //               child: Text(
  //                 'Verified Provider Gate Pass',
  //                 style: TextStyle(fontSize: 17, fontWeight: FontWeight.w800),
  //               ),
  //             ),
  //           ],
  //         ),
  //         content: SingleChildScrollView(
  //           child: Column(
  //             mainAxisSize: MainAxisSize.min,
  //             crossAxisAlignment: CrossAxisAlignment.start,
  //             children: [
  //               Text(
  //                 providerName,
  //                 style: const TextStyle(
  //                   fontSize: 16,
  //                   fontWeight: FontWeight.w800,
  //                 ),
  //               ),
  //               if (staff?.specialty != null) ...[
  //                 const SizedBox(height: 2),
  //                 Text(
  //                   staff!.specialty!,
  //                   style: TextStyle(
  //                     fontSize: 12.5,
  //                     color: accent,
  //                     fontWeight: FontWeight.w600,
  //                   ),
  //                 ),
  //               ],
  //               const SizedBox(height: 10),
  //               Wrap(
  //                 spacing: 6,
  //                 runSpacing: 6,
  //                 children: badges
  //                     .map(
  //                       (b) => Chip(
  //                         avatar: Icon(
  //                           Icons.verified_rounded,
  //                           size: 14,
  //                           color: NeumorphicColors.successFor(isDark),
  //                         ),
  //                         label: Text(
  //                           b,
  //                           style: const TextStyle(
  //                             fontSize: 11,
  //                             fontWeight: FontWeight.w600,
  //                           ),
  //                         ),
  //                         visualDensity: VisualDensity.compact,
  //                       ),
  //                     )
  //                     .toList(),
  //               ),
  //               const SizedBox(height: 10),
  //               if (plate != null && plate.isNotEmpty)
  //                 Text(
  //                   'Vehicle / Plate #: ${vehicle ?? ''} • $plate',
  //                   style: const TextStyle(
  //                     fontSize: 13,
  //                     fontWeight: FontWeight.w600,
  //                   ),
  //                 )
  //               else if (vehicle != null && vehicle.isNotEmpty)
  //                 Text(
  //                   'Transport: $vehicle',
  //                   style: const TextStyle(fontSize: 13),
  //                 ),
  //               if (addr.singleLineSummary.isNotEmpty) ...[
  //                 const SizedBox(height: 6),
  //                 Text(
  //                   'Address: ${addr.singleLineSummary}',
  //                   style: const TextStyle(fontSize: 12.5),
  //                 ),
  //               ],
  //               if (booking.arrivalPin != null &&
  //                   booking.arrivalPin!.isNotEmpty) ...[
  //                 const SizedBox(height: 10),
  //                 Text(
  //                   'Your Doorstep Arrival PIN: ${booking.arrivalPin} (Do not include in guard pass — share only in person).',
  //                   style: TextStyle(
  //                     fontSize: 12,
  //                     fontWeight: FontWeight.w700,
  //                     color: accent,
  //                   ),
  //                 ),
  //               ],
  //             ],
  //           ),
  //         ),
  //         actions: [
  //           TextButton(
  //             onPressed: () => Navigator.pop(dialogCtx),
  //             child: const Text('Close'),
  //           ),
  //           ElevatedButton.icon(
  //             icon: const Icon(Icons.copy_rounded, size: 16),
  //             label: const Text('Copy for Condo Guard'),
  //             onPressed: () {
  //               Clipboard.setData(ClipboardData(text: guardText.toString()));
  //               Navigator.pop(dialogCtx);
  //               ScaffoldMessenger.of(context).showSnackBar(
  //                 SnackBar(
  //                   content: const Text(
  //                     'Gate Pass details copied for condo admin / guard!',
  //                   ),
  //                   backgroundColor: accent,
  //                 ),
  //               );
  //             },
  //           ),
  //         ],
  //       ),
  //     );
  //   }
  //
  // Gene - December, 2, 2026: Delegate SOS & Cancel dialogs to dedicated StatefulWidgets ensuring controller disposal & error handling (#36)
  void _showSafetySosDialog(BuildContext context, Booking booking) {
    showDialog(
      context: context,
      builder: (_) => _SafetySosDialog(booking: booking),
    );
  }

  /*
  void _showCancelDialog(BuildContext context, Booking booking) {
    showDialog(
      context: context,
      builder: (_) => _CancelBookingDialog(booking: booking),
    );
  }
  */
  // Gene - Dec, 25, 2026: offer single-visit vs remaining-series cancellation when booking belongs to a recurring series
  void _showCancelDialog(BuildContext context, Booking booking) {
    if (booking.isRecurring && booking.seriesId != null) {
      final all = ref.read(clientBookingsProvider);
      final currentIdx = booking.seriesIndex ?? 1;
      final remaining = all
          .where(
            (b) =>
                b.seriesId == booking.seriesId &&
                (b.seriesIndex ?? 1) >= currentIdx &&
                b.status != 'cancelled' &&
                b.status != 'completed' &&
                b.status != 'rejected' &&
                b.status != 'no_show',
          )
          .length;
      if (remaining > 1) {
        showDialog(
          context: context,
          builder: (_) => RecurringCancelDialog(
            booking: booking,
            remainingCount: remaining,
            onConfirm: (cancelSeries, reason) async {
              if (cancelSeries) {
                await ref
                    .read(bookingsProvider.notifier)
                    .cancelRecurringSeries(
                      seriesId: booking.seriesId!,
                      fromIndex: currentIdx,
                      reason: reason,
                    );
              } else {
                await ref
                    .read(bookingsProvider.notifier)
                    .cancelBooking(booking.id, reason);
              }
            },
          ),
        );
        return;
      }
    }
    showDialog(
      context: context,
      builder: (_) => _CancelBookingDialog(booking: booking),
    );
  }

  @override
  Widget build(BuildContext context) {
    // Gene - Dec, 30, 2026: rebuild appointment cards when PHP/USD currency or EN/FIL locale switches
    ref.watch(displayCurrencyProvider);
    ref.watch(localeProvider);
    final l10n = context.l10nOrNull;
    final bookings = ref.watch(clientBookingsProvider);
    // Gene - Dec, 25, 2026: watch client waitlist entries and active 30-min priority offers
    final clientWaitlist = ref.watch(clientWaitlistProvider);
    final activeOffer = clientWaitlist
        .where((e) => e.isOfferActive)
        .firstOrNull;
    // Gene - Dec, 23, 2026: open reschedule dialog once cold-start bookings finish loading
    ref.listen<List<Booking>>(clientBookingsProvider, (_, next) {
      if (!_handledRescheduleParam &&
          (widget.rescheduleBookingId?.trim().isNotEmpty ?? false) &&
          next.isNotEmpty) {
        WidgetsBinding.instance.addPostFrameCallback((_) {
          _tryOpenRescheduleFromParam();
        });
      }
    });
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final accent = isDark
        ? NeumorphicColors.tealLight
        : NeumorphicColors.tealPrimary;
    final textPrimary = isDark
        ? NeumorphicColors.darkTextPrimary
        : NeumorphicColors.lightTextPrimary;

    /*
    final upcoming = bookings.where((b) => b.status == 'confirmed' || b.status == 'pending').toList();
    */
    /*
    // Gene - Nov, 05, 2026: Included checked_in and in_service statuses in active upcoming bookings
    final upcoming = bookings.where((b) => b.status == 'confirmed' || b.status == 'pending' || b.status == 'checked_in' || b.status == 'in_service').toList();
    */
    /*
    // Gene - Nov, 7, 2026: Include arrived, in_session, and awaiting_payment statuses in active upcoming bookings
    final upcoming = bookings
        .where((b) =>
            b.status == 'confirmed' ||
            b.status == 'pending' ||
            b.status == 'checked_in' ||
            b.status == 'arrived' ||
            b.status == 'in_service' ||
            b.status == 'in_session' ||
            b.status == 'awaiting_payment')
        .toList();
    */
    // Gene - Dec, 01, 2026: Include home-service 'en_route' dispatch status in active upcoming bookings
    final upcoming = bookings
        .where(
          (b) =>
              b.status == 'confirmed' ||
              b.status == 'pending' ||
              b.status == 'en_route' ||
              b.status == 'checked_in' ||
              b.status == 'arrived' ||
              b.status == 'in_service' ||
              b.status == 'in_session' ||
              b.status == 'awaiting_payment',
        )
        .toList();
    // final past = bookings.where((b) => b.status == 'completed' || b.status == 'cancelled' || b.status == 'rejected').toList();
    // Gene - December, 2, 2026: Include 'no_show' bookings in Past tab so they don't vanish from client history (#28)
    final past = bookings
        .where(
          (b) =>
              b.status == 'completed' ||
              b.status == 'cancelled' ||
              b.status == 'rejected' ||
              b.status == 'no_show',
        )
        .toList();
    final displayedList = _showUpcoming ? upcoming : past;

    return Scaffold(
      appBar: AppBar(
        title: Text(
          // 'My Appointments',
          l10n?.myAppointments ?? 'My Appointments',
          style: const TextStyle(fontWeight: FontWeight.w700),
        ),
        /*
        // Gene - Nov, 03, 2026: Back IconButton missing tooltip
        leading: IconButton(
          icon: const Icon(Icons.arrow_back_ios_new, size: 18),
          onPressed: () => context.go('/'),
        ),
        // Gene - Nov, 05, 2026: Quick Demo Persona Switcher action in AppBar
        actions: [
          IconButton(
            tooltip: 'Switch Demo Persona',
            icon: Icon(Icons.switch_account_outlined, color: accent),
            onPressed: () => DemoPersonaSwitcherDialog.show(context),
          ),
        ],
        */
        // Gene - Nov, 14, 2026: Added Back tooltip and gated Demo Persona Switcher behind AuthNotifier.isDemoModeEnabled
        leading: IconButton(
          tooltip: 'Back',
          icon: const Icon(Icons.arrow_back_ios_new, size: 18),
          onPressed: () {
            if (context.canPop()) {
              context.pop();
            } else {
              context.go('/');
            }
          },
        ),
        actions: [
          // Gene - Dec, 23, 2026: manual refresh button for live booking status updates
          IconButton(
            tooltip: 'Refresh bookings',
            icon: const Icon(Icons.refresh_rounded),
            onPressed: () => ref.read(bookingsProvider.notifier).loadBookings(),
          ),
          if (AuthNotifier.isDemoModeEnabled)
            IconButton(
              tooltip: 'Switch Demo Persona',
              icon: Icon(Icons.switch_account_outlined, color: accent),
              onPressed: () => DemoPersonaSwitcherDialog.show(context),
            ),
        ],
      ),
      body: SafeArea(
        child: Column(
          children: [
            _buildPaymentReturnBanner(isDark),
            // Segmented Filter Tabs
            // Gene - Nov, 14, 2026: Stack segmented filter tabs vertically when effective scaled width is narrow (e.g., 320px or 1.5x scaling)
            /*
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 12),
              child: Row(
                children: [
                  Expanded(
                    child: NeumorphicChip(
                      label: 'Upcoming (${upcoming.length})',
                      isSelected: _showUpcoming,
                      onTap: () => setState(() => _showUpcoming = true),
                    ),
                  ),
                  const SizedBox(width: 14),
                  Expanded(
                    child: NeumorphicChip(
                      label: 'Past & Cancelled (${past.length})',
                      isSelected: !_showUpcoming,
                      onTap: () => setState(() => _showUpcoming = false),
                    ),
                  ),
                ],
              ),
            ),
            */
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 12),
              child: LayoutBuilder(
                builder: (context, constraints) {
                  final textScale = MediaQuery.textScalerOf(context).scale(1.0);
                  final isStacked = constraints.maxWidth < 300 * textScale;
                  final upcomingChip = NeumorphicChip(
                    // label: 'Upcoming (${upcoming.length})',
                    label:
                        '${l10n?.upcomingLabel ?? 'Upcoming'} (${upcoming.length})',
                    isSelected: _showUpcoming,
                    onTap: () => setState(() => _showUpcoming = true),
                  );
                  final pastChip = NeumorphicChip(
                    // label: 'Past & Cancelled (${past.length})',
                    label:
                        '${l10n?.pastAndCancelledLabel ?? 'Past & Cancelled'} (${past.length})',
                    isSelected: !_showUpcoming,
                    onTap: () => setState(() => _showUpcoming = false),
                  );
                  if (isStacked) {
                    return Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        upcomingChip,
                        const SizedBox(height: 10),
                        pastChip,
                      ],
                    );
                  }
                  return Row(
                    children: [
                      Expanded(child: upcomingChip),
                      const SizedBox(width: 14),
                      Expanded(child: pastChip),
                    ],
                  );
                },
              ),
            ),

            // Bookings List
            Expanded(
              child:
                  (SupabaseService.client != null ||
                          !SupabaseConfig.isDemoModeEnabled) &&
                      ref.watch(authProvider).user == null
                  ? Center(
                      child: Padding(
                        padding: const EdgeInsets.all(24),
                        child: Column(
                          mainAxisAlignment: MainAxisAlignment.center,
                          children: [
                            Icon(
                              Icons.lock_outline_rounded,
                              size: 48,
                              color: accent,
                            ),
                            const SizedBox(height: 12),
                            Text(
                              'Sign In to View Your Bookings',
                              textAlign: TextAlign.center,
                              style: TextStyle(
                                fontSize: 16,
                                fontWeight: FontWeight.w700,
                                color: textPrimary,
                              ),
                            ),
                            const SizedBox(height: 8),
                            Text(
                              'Sign in to view upcoming schedules, digital QR passes, and payment receipts.',
                              textAlign: TextAlign.center,
                              style: TextStyle(
                                fontSize: 13,
                                color: isDark ? Colors.white60 : Colors.black54,
                              ),
                            ),
                            const SizedBox(height: 16),
                            ElevatedButton.icon(
                              onPressed: () => context.push('/login'),
                              icon: const Icon(Icons.login_rounded, size: 18),
                              label: const Text('Sign In'),
                            ),
                          ],
                        ),
                      ),
                    )
                  : displayedList.isEmpty
                  ? SingleChildScrollView(
                      padding: const EdgeInsets.fromLTRB(20, 8, 20, 32),
                      child: Column(
                        mainAxisAlignment: MainAxisAlignment.center,
                        children: [
                          if (activeOffer != null)
                            WaitlistOfferBanner(
                              offer: activeOffer,
                              onClaim: () => context.push(
                                '/book/${activeOffer.businessId}?waitlist_id=${Uri.encodeQueryComponent(activeOffer.id)}',
                              ),
                              onDecline: () async {
                                final messenger = ScaffoldMessenger.maybeOf(
                                  context,
                                );
                                await ref
                                    .read(waitlistProvider.notifier)
                                    .declineOffer(activeOffer.id);
                                messenger?.showSnackBar(
                                  const SnackBar(
                                    content: Text(
                                      'Waitlist offer declined and passed to the next waiting client.',
                                    ),
                                  ),
                                );
                              },
                            ),
                          const SizedBox(height: 24),
                          Icon(
                            Icons.event_busy,
                            size: 48,
                            color: isDark ? Colors.white24 : Colors.black26,
                          ),
                          const SizedBox(height: 12),
                          Text(
                            _showUpcoming
                                ? 'No upcoming bookings found'
                                : 'No past bookings found',
                            style: TextStyle(
                              fontSize: 16,
                              fontWeight: FontWeight.w600,
                              color: isDark ? Colors.white60 : Colors.black54,
                            ),
                          ),
                          const SizedBox(height: 16),
                          OutlinedButton(
                            onPressed: () => context.go('/'),
                            child: const Text('Browse Businesses & Services'),
                          ),
                        ],
                      ),
                    )
                  : RefreshIndicator(
                      onRefresh: () =>
                          ref.read(bookingsProvider.notifier).loadBookings(),
                      child: ListView.builder(
                        physics: const AlwaysScrollableScrollPhysics(),
                        padding: const EdgeInsets.fromLTRB(20, 8, 20, 40),
                        itemCount:
                            displayedList.length +
                            (activeOffer != null ? 1 : 0),
                        itemBuilder: (context, index) {
                          if (activeOffer != null && index == 0) {
                            return WaitlistOfferBanner(
                              offer: activeOffer,
                              onClaim: () => context.push(
                                '/book/${activeOffer.businessId}?waitlist_id=${Uri.encodeQueryComponent(activeOffer.id)}',
                              ),
                              onDecline: () async {
                                final messenger = ScaffoldMessenger.maybeOf(
                                  context,
                                );
                                await ref
                                    .read(waitlistProvider.notifier)
                                    .declineOffer(activeOffer.id);
                                messenger?.showSnackBar(
                                  const SnackBar(
                                    content: Text(
                                      'Waitlist offer declined and passed to the next waiting client.',
                                    ),
                                  ),
                                );
                              },
                            );
                          }
                          final booking =
                              displayedList[activeOffer != null
                                  ? index - 1
                                  : index];
                          final isHighlighted =
                              widget.highlightedBookingId != null &&
                              booking.id == widget.highlightedBookingId;

                          return Padding(
                            padding: const EdgeInsets.only(bottom: 16),
                            child: NeumorphicContainer(
                              borderRadius: 20.0,
                              padding: const EdgeInsets.all(18),
                              border: isHighlighted
                                  ? Border.all(color: accent, width: 1.8)
                                  : null,
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Row(
                                    mainAxisAlignment:
                                        MainAxisAlignment.spaceBetween,
                                    children: [
                                      /*
                                    Expanded(
                                      child: Text(
                                        booking.businessName ?? 'Clinic',
                                        style: const TextStyle(fontSize: 17, fontWeight: FontWeight.w700),
                                        maxLines: 1,
                                        overflow: TextOverflow.ellipsis,
                                      ),
                                    ),
                                    */
                                      // Gene - Nov, 7, 2026: Make clinic name tappable to open the business storefront page
                                      Expanded(
                                        child: InkWell(
                                          borderRadius: BorderRadius.circular(
                                            6,
                                          ),
                                          onTap: () => context.push(
                                            '/business/${booking.businessId}',
                                          ),
                                          child: Text(
                                            booking.businessName ?? 'Clinic',
                                            style: const TextStyle(
                                              fontSize: 17,
                                              fontWeight: FontWeight.w700,
                                            ),
                                            maxLines: 1,
                                            overflow: TextOverflow.ellipsis,
                                          ),
                                        ),
                                      ),
                                      StatusBadge(status: booking.status),
                                    ],
                                  ),
                                  const SizedBox(height: 4),
                                  Text(
                                    booking.serviceName ??
                                        'General Appointment',
                                    style: TextStyle(
                                      fontSize: 13,
                                      color: isDark
                                          ? NeumorphicColors.darkTextSecondary
                                          : NeumorphicColors.lightTextSecondary,
                                    ),
                                  ),
                                  const Divider(height: 20),

                                  /*
                                // Original unconstrained staff name row
                                if (booking.staffName != null) ...[
                                  Row(
                                    children: [
                                      Icon(Icons.badge_outlined, size: 15, color: accent),
                                      const SizedBox(width: 6),
                                      Text(
                                        booking.staffName!,
                                        style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w500),
                                      ),
                                    ],
                                  ),
                                  const SizedBox(height: 6),
                                ],
                                */
                                  // Gene - Nov 06, 2026: Wrapped staffName in Expanded with ellipsis to prevent overflow on mobile viewport
                                  if (booking.staffName != null) ...[
                                    Row(
                                      children: [
                                        Icon(
                                          Icons.badge_outlined,
                                          size: 15,
                                          color: accent,
                                        ),
                                        const SizedBox(width: 6),
                                        Expanded(
                                          child: Text(
                                            booking.staffName!,
                                            style: const TextStyle(
                                              fontSize: 13,
                                              fontWeight: FontWeight.w500,
                                            ),
                                            maxLines: 1,
                                            overflow: TextOverflow.ellipsis,
                                          ),
                                        ),
                                      ],
                                    ),
                                    const SizedBox(height: 6),
                                  ],

                                  Row(
                                    children: [
                                      Icon(
                                        Icons.schedule,
                                        size: 15,
                                        color: accent,
                                      ),
                                      const SizedBox(width: 6),
                                      Expanded(
                                        child: Text(
                                          booking.formattedSchedule,
                                          style: const TextStyle(
                                            fontSize: 13,
                                            fontWeight: FontWeight.w600,
                                          ),
                                        ),
                                      ),
                                    ],
                                  ),
                                  // Gene - Dec, 25, 2026: show bundled add-ons, promo savings, and recurring series pills
                                  if (booking.hasAddOnServices ||
                                      booking.hasPromoDiscount ||
                                      booking.isRecurring) ...[
                                    const SizedBox(height: 8),
                                    Wrap(
                                      spacing: 8,
                                      runSpacing: 6,
                                      children: [
                                        if (booking.hasAddOnServices)
                                          Container(
                                            padding: const EdgeInsets.symmetric(
                                              horizontal: 9,
                                              vertical: 4,
                                            ),
                                            decoration: BoxDecoration(
                                              color: accent.withValues(
                                                alpha: 0.12,
                                              ),
                                              borderRadius:
                                                  BorderRadius.circular(10),
                                            ),
                                            child: Text(
                                              '${booking.items.length} services · ${booking.totalDurationMinutes} min',
                                              style: TextStyle(
                                                fontSize: 11.5,
                                                fontWeight: FontWeight.w700,
                                                color: accent,
                                              ),
                                            ),
                                          ),
                                        if (booking.hasPromoDiscount)
                                          Container(
                                            padding: const EdgeInsets.symmetric(
                                              horizontal: 9,
                                              vertical: 4,
                                            ),
                                            decoration: BoxDecoration(
                                              color:
                                                  NeumorphicColors.successFor(
                                                    isDark,
                                                  ).withValues(alpha: 0.12),
                                              borderRadius:
                                                  BorderRadius.circular(10),
                                            ),
                                            child: Text(
                                              '${booking.promoCodeSnapshot} -${PlatformConfig.formatCurrency(booking.discountAmount, currencyCode: booking.currency)}',
                                              style: TextStyle(
                                                fontSize: 11.5,
                                                fontWeight: FontWeight.w700,
                                                color:
                                                    NeumorphicColors.successFor(
                                                      isDark,
                                                    ),
                                              ),
                                            ),
                                          ),
                                        if (booking.formattedSeriesLabel !=
                                            null)
                                          Container(
                                            padding: const EdgeInsets.symmetric(
                                              horizontal: 9,
                                              vertical: 4,
                                            ),
                                            decoration: BoxDecoration(
                                              color: NeumorphicColors.infoFor(
                                                isDark,
                                              ).withValues(alpha: 0.12),
                                              borderRadius:
                                                  BorderRadius.circular(10),
                                            ),
                                            child: Text(
                                              booking.formattedSeriesLabel!,
                                              style: TextStyle(
                                                fontSize: 11.5,
                                                fontWeight: FontWeight.w700,
                                                color: NeumorphicColors.infoFor(
                                                  isDark,
                                                ),
                                              ),
                                            ),
                                          ),
                                      ],
                                    ),
                                  ],
                                  // Gene - Dec, 01, 2026: Display Home Service address, Arrival PIN, and payment verification badge
                                  if (booking.isHomeService) ...[
                                    if (booking
                                        .parsedServiceAddress
                                        .singleLineSummary
                                        .isNotEmpty) ...[
                                      const SizedBox(height: 6),
                                      Row(
                                        crossAxisAlignment:
                                            CrossAxisAlignment.start,
                                        children: [
                                          // Icon(Icons.home_pin_outlined, size: 15, color: accent),
                                          Icon(
                                            Icons.location_on_outlined,
                                            size: 15,
                                            color: accent,
                                          ),
                                          const SizedBox(width: 6),
                                          Expanded(
                                            child: Text(
                                              booking
                                                  .parsedServiceAddress
                                                  .singleLineSummary,
                                              style: TextStyle(
                                                fontSize: 12.5,
                                                color: isDark
                                                    ? NeumorphicColors
                                                          .darkTextSecondary
                                                    : NeumorphicColors
                                                          .lightTextSecondary,
                                              ),
                                            ),
                                          ),
                                        ],
                                      ),
                                    ],
                                    if (booking.arrivalPin != null &&
                                        booking.arrivalPin!.isNotEmpty &&
                                        (booking.status == 'confirmed' ||
                                            booking.status == 'en_route' ||
                                            booking.status == 'arrived')) ...[
                                      const SizedBox(height: 8),
                                      Wrap(
                                        spacing: 8,
                                        runSpacing: 6,
                                        crossAxisAlignment:
                                            WrapCrossAlignment.center,
                                        children: [
                                          Container(
                                            padding: const EdgeInsets.symmetric(
                                              horizontal: 10,
                                              vertical: 4,
                                            ),
                                            decoration: BoxDecoration(
                                              color: accent.withValues(
                                                alpha: 0.14,
                                              ),
                                              borderRadius:
                                                  BorderRadius.circular(10),
                                              border: Border.all(
                                                color: accent.withValues(
                                                  alpha: 0.35,
                                                ),
                                              ),
                                            ),
                                            child: Text(
                                              'Arrival PIN: ${booking.arrivalPin}',
                                              style: TextStyle(
                                                fontFamily: 'monospace',
                                                fontSize: 12,
                                                fontWeight: FontWeight.w800,
                                                color: accent,
                                              ),
                                            ),
                                          ),
                                          if (booking
                                              .isPendingPaymentVerification)
                                            const StatusBadge(
                                              status: 'pending_verification',
                                            ),
                                        ],
                                      ),
                                    ] else if (booking
                                        .isPendingPaymentVerification) ...[
                                      const SizedBox(height: 8),
                                      const StatusBadge(
                                        status: 'pending_verification',
                                      ),
                                    ],
                                    // Gene - Dec, 25, 2026: render privacy-first live GPS ETA tracker only while provider is en_route
                                    if (booking.status == 'en_route')
                                      Consumer(
                                        builder: (context, innerRef, _) {
                                          final liveLoc = innerRef.watch(
                                            bookingDispatchLocationProvider(
                                              booking.id,
                                            ),
                                          );
                                          return LiveDispatchTrackerCard(
                                            booking: booking,
                                            location: liveLoc,
                                          );
                                        },
                                      ),
                                  ],
                                  const SizedBox(height: 14),

                                  /*
                                // Gene - Nov, 05, 2026: Outer Row forced nested Wrap unbounded, causing severe horizontal overflows on 320px/375px viewports
                                Row(
                                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                                  children: [
                                    Text(... totalPrice ...),
                                    Wrap(...)
                                  ],
                                ),
                                */
                                  // Gene - Nov, 14, 2026: Converted footer to full-width Wrap with 48dp accessible action buttons and WCAG AA error color on Cancel
                                  SizedBox(
                                    width: double.infinity,
                                    child: Wrap(
                                      spacing: 10,
                                      runSpacing: 10,
                                      alignment: WrapAlignment.spaceBetween,
                                      crossAxisAlignment:
                                          WrapCrossAlignment.center,
                                      children: [
                                        // Gene - Nov, 22, 2026: Use dynamic booking currency symbol in My Bookings price pill
                                        Text(
                                          PlatformConfig.formatCurrency(
                                            booking.totalPrice,
                                            currencyCode: booking.currency,
                                          ),
                                          style: TextStyle(
                                            fontSize: 16,
                                            fontWeight: FontWeight.w800,
                                            color: accent,
                                          ),
                                        ),
                                        // Gene - Nov, 05, 2026: Added digital QR boarding pass modal and pass preview button
                                        // Gene - Dec, 01, 2026: Added Gate Pass / ID modal & Safety SOS actions for active home-service bookings
                                        if (booking.isHomeService &&
                                            (booking.status == 'confirmed' ||
                                                booking.status == 'pending' ||
                                                booking.status == 'en_route' ||
                                                booking.status == 'arrived' ||
                                                booking.status == 'in_service'))
                                          Builder(
                                            builder: (context) {
                                              final staffList =
                                                  ref
                                                      .watch(
                                                        businessStaffProvider(
                                                          booking.businessId,
                                                        ),
                                                      )
                                                      .valueOrNull ??
                                                  const <BusinessStaff>[];
                                              final matchedStaff = staffList
                                                  .where(
                                                    (s) =>
                                                        s.id == booking.staffId,
                                                  )
                                                  .firstOrNull;
                                              return OutlinedButton.icon(
                                                icon: const Icon(
                                                  Icons.badge_outlined,
                                                  size: 14,
                                                ),
                                                label: const Text(
                                                  'Gate Pass / ID',
                                                  style: TextStyle(
                                                    fontSize: 12,
                                                    fontWeight: FontWeight.w700,
                                                  ),
                                                ),
                                                style: OutlinedButton.styleFrom(
                                                  foregroundColor: accent,
                                                  side: BorderSide(
                                                    color: accent,
                                                    width: 1.2,
                                                  ),
                                                  shape: RoundedRectangleBorder(
                                                    borderRadius:
                                                        BorderRadius.circular(
                                                          10,
                                                        ),
                                                  ),
                                                  padding:
                                                      const EdgeInsets.symmetric(
                                                        horizontal: 10,
                                                        vertical: 8,
                                                      ),
                                                  minimumSize: const Size(
                                                    48,
                                                    48,
                                                  ),
                                                ),
                                                /*
                                                onPressed: () =>
                                                    _showGatePassDialog(
                                                      context,
                                                      booking,
                                                      matchedStaff,
                                                    ),
                                                */
                                                // Gene - Dec, 25, 2026: delegate Gate Pass modal to extracted HomeServiceSafetyDialogs
                                                onPressed: () =>
                                                    HomeServiceSafetyDialogs.showGatePassDialog(
                                                      context,
                                                      booking: booking,
                                                      staff: matchedStaff,
                                                    ),
                                              );
                                            },
                                          ),
                                        if (booking.isHomeService &&
                                            (booking.status == 'en_route' ||
                                                booking.status == 'arrived' ||
                                                booking.status == 'in_service'))
                                          OutlinedButton.icon(
                                            icon: Icon(
                                              Icons.emergency_share_rounded,
                                              size: 14,
                                              color: NeumorphicColors.errorFor(
                                                isDark,
                                              ),
                                            ),
                                            label: Text(
                                              booking.safetyStatus ==
                                                      'sos_triggered'
                                                  ? 'SOS Active'
                                                  : 'Safety SOS',
                                              style: TextStyle(
                                                fontSize: 12,
                                                fontWeight: FontWeight.w700,
                                                color:
                                                    NeumorphicColors.errorFor(
                                                      isDark,
                                                    ),
                                              ),
                                            ),
                                            style: OutlinedButton.styleFrom(
                                              foregroundColor:
                                                  NeumorphicColors.errorFor(
                                                    isDark,
                                                  ),
                                              side: BorderSide(
                                                color:
                                                    NeumorphicColors.errorFor(
                                                      isDark,
                                                    ),
                                                width: 1.2,
                                              ),
                                              shape: RoundedRectangleBorder(
                                                borderRadius:
                                                    BorderRadius.circular(10),
                                              ),
                                              padding:
                                                  const EdgeInsets.symmetric(
                                                    horizontal: 10,
                                                    vertical: 8,
                                                  ),
                                              minimumSize: const Size(48, 48),
                                            ),
                                            onPressed: () =>
                                                _showSafetySosDialog(
                                                  context,
                                                  booking,
                                                ),
                                          ),
                                        // Gene - Dec, 25, 2026: allow client to open two-way booking chat with unread counter
                                        if (booking.status != 'cancelled' &&
                                            booking.status != 'rejected')
                                          Consumer(
                                            builder: (context, innerRef, _) {
                                              innerRef.watch(chatProvider);
                                              final viewerId =
                                                  innerRef
                                                      .watch(authProvider)
                                                      .user
                                                      ?.id ??
                                                  booking.clientId;
                                              final unread = innerRef
                                                  .read(chatProvider.notifier)
                                                  .unreadCountForBooking(
                                                    booking.id,
                                                    viewerId: viewerId,
                                                  );
                                              return OutlinedButton.icon(
                                                icon: const Icon(
                                                  Icons
                                                      .chat_bubble_outline_rounded,
                                                  size: 14,
                                                ),
                                                label: Text(
                                                  unread > 0
                                                      ? 'Message ($unread)'
                                                      : 'Message',
                                                  style: const TextStyle(
                                                    fontSize: 12,
                                                    fontWeight: FontWeight.w700,
                                                  ),
                                                ),
                                                style: OutlinedButton.styleFrom(
                                                  foregroundColor: accent,
                                                  side: BorderSide(
                                                    color: accent,
                                                    width: 1.2,
                                                  ),
                                                  shape: RoundedRectangleBorder(
                                                    borderRadius:
                                                        BorderRadius.circular(
                                                          10,
                                                        ),
                                                  ),
                                                  padding:
                                                      const EdgeInsets.symmetric(
                                                        horizontal: 10,
                                                        vertical: 8,
                                                      ),
                                                  minimumSize: const Size(
                                                    48,
                                                    48,
                                                  ),
                                                ),
                                                onPressed: () =>
                                                    BookingChatSheet.show(
                                                      context,
                                                      booking,
                                                    ),
                                              );
                                            },
                                          ),
                                        if (booking.status == 'confirmed' ||
                                            booking.status == 'pending' ||
                                            booking.status == 'checked_in' ||
                                            booking.status == 'in_service')
                                          OutlinedButton.icon(
                                            icon: const Icon(
                                              Icons.qr_code_rounded,
                                              size: 14,
                                            ),
                                            label: const Text(
                                              'View QR Pass',
                                              style: TextStyle(
                                                fontSize: 12,
                                                fontWeight: FontWeight.w700,
                                              ),
                                            ),
                                            style: OutlinedButton.styleFrom(
                                              foregroundColor: accent,
                                              side: BorderSide(
                                                color: accent,
                                                width: 1.2,
                                              ),
                                              shape: RoundedRectangleBorder(
                                                borderRadius:
                                                    BorderRadius.circular(10),
                                              ),
                                              padding:
                                                  const EdgeInsets.symmetric(
                                                    horizontal: 10,
                                                    vertical: 8,
                                                  ),
                                              minimumSize: const Size(48, 48),
                                            ),
                                            onPressed: () =>
                                                BookingQrPassModal.show(
                                                  context,
                                                  booking,
                                                ),
                                          ),
                                        if (booking.status == 'confirmed' ||
                                            booking.status == 'pending') ...[
                                          // Gene - Nov, 05, 2026: 1-Tap Calendar Sync dropdown (Google Calendar & RFC 5545 .ics invite)
                                          PopupMenuButton<String>(
                                            tooltip: 'Add to Calendar',
                                            constraints: const BoxConstraints(
                                              minWidth: 48,
                                              minHeight: 48,
                                            ),
                                            icon: Icon(
                                              Icons.calendar_month_rounded,
                                              size: 18,
                                              color: accent,
                                            ),
                                            padding: const EdgeInsets.all(10),
                                            shape: RoundedRectangleBorder(
                                              borderRadius:
                                                  BorderRadius.circular(12),
                                            ),
                                            onSelected: (val) async {
                                              if (val == 'google') {
                                                await CalendarSyncService.openGoogleCalendar(
                                                  booking: booking,
                                                );
                                              } else if (val == 'ics') {
                                                final success =
                                                    await CalendarSyncService.downloadIcsFile(
                                                      booking: booking,
                                                    );
                                                if (context.mounted) {
                                                  ScaffoldMessenger.of(
                                                    context,
                                                  ).showSnackBar(
                                                    SnackBar(
                                                      content: Text(
                                                        success
                                                            ? 'Calendar invite (.ics) downloaded!'
                                                            : 'Generated calendar invite.',
                                                      ),
                                                      backgroundColor: accent,
                                                    ),
                                                  );
                                                }
                                              }
                                            },
                                            itemBuilder: (ctx) => [
                                              const PopupMenuItem(
                                                value: 'google',
                                                child: Row(
                                                  children: [
                                                    Icon(
                                                      Icons.open_in_new,
                                                      size: 16,
                                                    ),
                                                    SizedBox(width: 8),
                                                    Text(
                                                      'Google Calendar',
                                                      style: TextStyle(
                                                        fontSize: 13,
                                                      ),
                                                    ),
                                                  ],
                                                ),
                                              ),
                                              const PopupMenuItem(
                                                value: 'ics',
                                                child: Row(
                                                  children: [
                                                    Icon(
                                                      Icons.download_rounded,
                                                      size: 16,
                                                    ),
                                                    SizedBox(width: 8),
                                                    Text(
                                                      'Download .ICS File',
                                                      style: TextStyle(
                                                        fontSize: 13,
                                                      ),
                                                    ),
                                                  ],
                                                ),
                                              ),
                                            ],
                                          ),
                                          OutlinedButton.icon(
                                            icon: const Icon(
                                              Icons.edit_calendar_rounded,
                                              size: 14,
                                            ),
                                            label: const Text(
                                              'Reschedule',
                                              style: TextStyle(fontSize: 12),
                                            ),
                                            style: OutlinedButton.styleFrom(
                                              foregroundColor: accent,
                                              side: BorderSide(
                                                color: accent.withValues(
                                                  alpha: 0.4,
                                                ),
                                              ),
                                              shape: RoundedRectangleBorder(
                                                borderRadius:
                                                    BorderRadius.circular(10),
                                              ),
                                              padding:
                                                  const EdgeInsets.symmetric(
                                                    horizontal: 10,
                                                    vertical: 8,
                                                  ),
                                              minimumSize: const Size(48, 48),
                                            ),
                                            onPressed: () =>
                                                RescheduleBookingDialog.show(
                                                  context,
                                                  booking,
                                                ),
                                          ),
                                          TextButton(
                                            style: TextButton.styleFrom(
                                              minimumSize: const Size(48, 48),
                                            ),
                                            onPressed: () => _showCancelDialog(
                                              context,
                                              booking,
                                            ),
                                            child: Text(
                                              'Cancel',
                                              style: TextStyle(
                                                color:
                                                    NeumorphicColors.errorFor(
                                                      isDark,
                                                    ),
                                                fontSize: 13,
                                                fontWeight: FontWeight.w600,
                                              ),
                                            ),
                                          ),
                                        ],
                                        // Gene - Dec, 25, 2026: 1-tap Book Again button on completed or cancelled past bookings
                                        // Gene - Dec, 30, 2026: extend single Book Again button to all past statuses and localize label
                                        if (booking.status == 'completed' ||
                                            booking.status == 'cancelled' ||
                                            booking.status == 'rejected' ||
                                            booking.status == 'no_show')
                                          ElevatedButton.icon(
                                            style: ElevatedButton.styleFrom(
                                              backgroundColor:
                                                  NeumorphicColors.tealPrimary,
                                              foregroundColor: Colors.white,
                                              minimumSize: const Size(48, 48),
                                              padding:
                                                  const EdgeInsets.symmetric(
                                                    horizontal: 12,
                                                    vertical: 8,
                                                  ),
                                              shape: RoundedRectangleBorder(
                                                borderRadius:
                                                    BorderRadius.circular(10),
                                              ),
                                            ),
                                            icon: const Icon(
                                              Icons.replay_rounded,
                                              size: 15,
                                            ),
                                            label: Text(
                                              // 'Book Again',
                                              l10n?.bookAgain ?? 'Book Again',
                                              style: const TextStyle(
                                                fontSize: 12,
                                                fontWeight: FontWeight.w700,
                                              ),
                                            ),
                                            onPressed: () => context.push(
                                              '/book/${booking.businessId}?rebook=${Uri.encodeQueryComponent(booking.id)}',
                                            ),
                                          ),
                                        // Gene - Nov 07, 2026: Duplicate-review guard showing a 'Reviewed ★' badge once a review is submitted
                                        if (booking.status == 'completed') ...[
                                          Builder(
                                            builder: (context) {
                                              final businessReviews =
                                                  ref
                                                      .watch(
                                                        businessReviewsProvider(
                                                          booking.businessId,
                                                        ),
                                                      )
                                                      .valueOrNull ??
                                                  [];
                                              final existingReview =
                                                  businessReviews
                                                      .where(
                                                        (r) =>
                                                            r.bookingId ==
                                                            booking.id,
                                                      )
                                                      .firstOrNull ??
                                                  SupabaseService.mockReviews
                                                      .where(
                                                        (r) =>
                                                            r.bookingId ==
                                                            booking.id,
                                                      )
                                                      .firstOrNull;

                                              if (existingReview != null) {
                                                return Container(
                                                  padding:
                                                      const EdgeInsets.symmetric(
                                                        horizontal: 10,
                                                        vertical: 6,
                                                      ),
                                                  decoration: BoxDecoration(
                                                    color: Colors.amber
                                                        .withValues(
                                                          alpha: 0.14,
                                                        ),
                                                    borderRadius:
                                                        BorderRadius.circular(
                                                          10,
                                                        ),
                                                    border: Border.all(
                                                      color: Colors.amber
                                                          .withValues(
                                                            alpha: 0.45,
                                                          ),
                                                    ),
                                                  ),
                                                  child: Row(
                                                    mainAxisSize:
                                                        MainAxisSize.min,
                                                    children: [
                                                      const Icon(
                                                        Icons.star_rounded,
                                                        size: 14,
                                                        color: Colors.amber,
                                                      ),
                                                      const SizedBox(width: 4),
                                                      // Gene - Nov, 14, 2026: Use WCAG AA warning token for Reviewed label contrast in light and dark mode
                                                      Text(
                                                        'Reviewed (${existingReview.rating}★)',
                                                        style: TextStyle(
                                                          fontSize: 12,
                                                          fontWeight:
                                                              FontWeight.w700,
                                                          // color: isDark ? Colors.amberAccent : Colors.amber.shade900,
                                                          color:
                                                              NeumorphicColors.warningFor(
                                                                isDark,
                                                              ),
                                                        ),
                                                      ),
                                                    ],
                                                  ),
                                                );
                                              }

                                              return ElevatedButton.icon(
                                                icon: const Icon(
                                                  Icons.star_rate_rounded,
                                                  size: 15,
                                                  color: Colors.amber,
                                                ),
                                                label: const Text(
                                                  'Leave a Review',
                                                  style: TextStyle(
                                                    fontSize: 12,
                                                    fontWeight: FontWeight.w600,
                                                  ),
                                                ),
                                                style: ElevatedButton.styleFrom(
                                                  backgroundColor: isDark
                                                      ? NeumorphicColors
                                                            .darkHighlight
                                                      : Colors.white,
                                                  foregroundColor: textPrimary,
                                                  elevation: 2,
                                                  shape: RoundedRectangleBorder(
                                                    borderRadius:
                                                        BorderRadius.circular(
                                                          12,
                                                        ),
                                                  ),
                                                  padding:
                                                      const EdgeInsets.symmetric(
                                                        horizontal: 12,
                                                        vertical: 8,
                                                      ),
                                                  minimumSize: const Size(
                                                    48,
                                                    48,
                                                  ),
                                                ),
                                                onPressed: () async {
                                                  await ReviewSubmissionDialog.show(
                                                    context,
                                                    booking,
                                                  );
                                                  if (mounted) setState(() {});
                                                },
                                              );
                                            },
                                          ),
                                        ],
                                        /*
                                        // Gene - Nov, 7, 2026: Added 1-Tap Book Again action on past/completed/cancelled appointments
                                        // if (booking.status == 'completed' || booking.status == 'cancelled' || booking.status == 'rejected')
                                        // Gene - December, 2, 2026: Include 'no_show' in Book Again CTA (#28)
                                        if (booking.status == 'completed' ||
                                            booking.status == 'cancelled' ||
                                            booking.status == 'rejected' ||
                                            booking.status == 'no_show')
                                          OutlinedButton.icon(
                                            icon: const Icon(
                                              Icons.replay_rounded,
                                              size: 14,
                                            ),
                                            label: const Text(
                                              'Book Again',
                                              style: TextStyle(
                                                fontSize: 12,
                                                fontWeight: FontWeight.w700,
                                              ),
                                            ),
                                            style: OutlinedButton.styleFrom(
                                              foregroundColor: accent,
                                              side: BorderSide(
                                                color: accent.withValues(
                                                  alpha: 0.45,
                                                ),
                                              ),
                                              shape: RoundedRectangleBorder(
                                                borderRadius:
                                                    BorderRadius.circular(10),
                                              ),
                                              padding:
                                                  const EdgeInsets.symmetric(
                                                    horizontal: 10,
                                                    vertical: 8,
                                                  ),
                                              minimumSize: const Size(48, 48),
                                            ),
                                            onPressed: () => context.push(
                                              '/book/${booking.businessId}',
                                            ),
                                          ),
                                        */
                                        // Gene - Dec, 30, 2026: comment out legacy second Book Again button to avoid duplicate CTAs on past cards
                                      ],
                                    ),
                                  ),
                                ],
                              ),
                            ),
                          );
                        },
                      ),
                    ),
            ),
          ],
        ),
      ),
    );
  }
}

// Gene - December, 2, 2026: StatefulWidget dialog for Safety SOS ensuring TextEditingController disposal & live error reporting (#36)
class _SafetySosDialog extends ConsumerStatefulWidget {
  final Booking booking;

  const _SafetySosDialog({required this.booking});

  @override
  ConsumerState<_SafetySosDialog> createState() => _SafetySosDialogState();
}

class _SafetySosDialogState extends ConsumerState<_SafetySosDialog> {
  final TextEditingController _notesCtrl = TextEditingController();
  bool _isSubmitting = false;

  @override
  void dispose() {
    _notesCtrl.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final errColor = NeumorphicColors.errorFor(isDark);
    final booking = widget.booking;
    return AlertDialog(
      title: Row(
        children: [
          Icon(Icons.emergency_share_rounded, color: errColor),
          const SizedBox(width: 8),
          const Expanded(
            child: Text(
              'Safety SOS Alert',
              style: TextStyle(fontWeight: FontWeight.w800),
            ),
          ),
        ],
      ),
      content: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            'Triggering Safety SOS immediately alerts ${booking.businessName ?? 'dispatch'} and logs an urgent incident for booking #${booking.formattedId}. For life-threatening emergencies in the Philippines, call 911.',
            style: const TextStyle(fontSize: 13),
          ),
          const SizedBox(height: 12),
          TextField(
            controller: _notesCtrl,
            maxLines: 2,
            decoration: const InputDecoration(
              labelText: 'Incident / Concern Details (Optional)',
              hintText: 'Describe what happened...',
              border: OutlineInputBorder(),
            ),
          ),
        ],
      ),
      actions: [
        TextButton(
          onPressed: _isSubmitting ? null : () => Navigator.pop(context),
          child: const Text('Cancel'),
        ),
        ElevatedButton.icon(
          style: ElevatedButton.styleFrom(
            /*
            backgroundColor: errColor,
            */
            // Gene - Dec, 25, 2026: keep white SOS label on deep error red (6.47:1) in dark mode
            backgroundColor: NeumorphicColors.error,
            foregroundColor: Colors.white,
            minimumSize: const Size(48, 48),
          ),
          icon: const Icon(Icons.warning_amber_rounded, size: 16),
          label: const Text('Send SOS Alert'),
          onPressed: _isSubmitting
              ? null
              : () async {
                  setState(() => _isSubmitting = true);
                  final messenger = ScaffoldMessenger.maybeOf(context);
                  try {
                    await ref
                        .read(bookingsProvider.notifier)
                        .triggerSafetySos(
                          bookingId: booking.id,
                          reporterRole: 'client',
                          notes: _notesCtrl.text.trim(),
                        );
                    // if (mounted) Navigator.pop(context);
                    // Gene - Dec, 3, 2026: guard dialog context with context.mounted after async SOS call
                    if (context.mounted) {
                      Navigator.pop(context);
                    }
                    messenger?.showSnackBar(
                      SnackBar(
                        content: const Text(
                          'Safety SOS alert sent to dispatch. Call 911 if immediate police/medical help is needed.',
                        ),
                        backgroundColor: errColor,
                      ),
                    );
                  } catch (e) {
                    if (mounted) setState(() => _isSubmitting = false);
                    messenger?.showSnackBar(
                      SnackBar(
                        content: Text(
                          AppErrorFormatter.format(
                            e,
                            context: AppErrorContext.booking,
                          ),
                        ),
                        backgroundColor: errColor,
                      ),
                    );
                  }
                },
        ),
      ],
    );
  }
}

// Gene - December, 2, 2026: StatefulWidget dialog for Cancel Booking ensuring TextEditingController disposal & live error reporting (#36)
class _CancelBookingDialog extends ConsumerStatefulWidget {
  final Booking booking;

  const _CancelBookingDialog({required this.booking});

  @override
  ConsumerState<_CancelBookingDialog> createState() =>
      _CancelBookingDialogState();
}

class _CancelBookingDialogState extends ConsumerState<_CancelBookingDialog> {
  final TextEditingController _reasonCtrl = TextEditingController();
  bool _isSubmitting = false;

  @override
  void dispose() {
    _reasonCtrl.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final booking = widget.booking;
    return AlertDialog(
      title: const Text('Cancel Booking'),
      content: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            'Are you sure you want to cancel your booking with ${booking.businessName}?',
          ),
          const SizedBox(height: 14),
          TextField(
            controller: _reasonCtrl,
            decoration: const InputDecoration(
              labelText: 'Reason for cancellation',
              hintText: 'e.g., Scheduling conflict, personal plans...',
              border: OutlineInputBorder(),
            ),
          ),
        ],
      ),
      actions: [
        TextButton(
          onPressed: _isSubmitting ? null : () => Navigator.pop(context),
          child: const Text('Keep Booking'),
        ),
        ElevatedButton(
          style: ElevatedButton.styleFrom(
            backgroundColor: NeumorphicColors.error,
          ),
          onPressed: _isSubmitting
              ? null
              : () async {
                  setState(() => _isSubmitting = true);
                  final messenger = ScaffoldMessenger.maybeOf(context);
                  try {
                    await ref
                        .read(bookingsProvider.notifier)
                        .cancelBooking(
                          booking.id,
                          _reasonCtrl.text.trim().isNotEmpty
                              ? _reasonCtrl.text.trim()
                              : 'Client requested cancellation',
                        );
                    // if (mounted) Navigator.pop(context);
                    // Gene - Dec, 3, 2026: guard dialog context with context.mounted after async SOS call
                    if (context.mounted) {
                      Navigator.pop(context);
                    }
                  } catch (e) {
                    if (mounted) setState(() => _isSubmitting = false);
                    messenger?.showSnackBar(
                      SnackBar(
                        content: Text(
                          AppErrorFormatter.format(
                            e,
                            context: AppErrorContext.booking,
                          ),
                        ),
                        backgroundColor: NeumorphicColors.error,
                      ),
                    );
                  }
                },
          child: const Text(
            'Confirm Cancellation',
            style: TextStyle(color: Colors.white),
          ),
        ),
      ],
    );
  }
}
