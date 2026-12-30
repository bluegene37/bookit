// Gene - Nov, 05, 2026: Live Reception Queue & Waiting Room Tracker Tab with real-time wait duration SLA badges and 1-tap workflow transitions
import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../core/theme/neumorphic_colors.dart';
import '../../../../core/utils/app_error_formatter.dart';
import '../../../../models/booking.dart';
import '../../../../models/business.dart';
import '../../../../services/booking_service.dart';
import '../widgets/reception_qr_scanner_modal.dart';
// Gene - Nov 07, 2026: Added AdminWalkInBookingDialog and SupabaseService imports for 1-tap Walk-In patient check-in
import '../../../../services/supabase_service.dart';
import '../widgets/admin_walk_in_booking_dialog.dart';
// Gene - Dec, 25, 2026: import smart waitlist service and admin queue panel
import '../../../../services/waitlist_service.dart';
import '../widgets/admin_waitlist_panel.dart';
// Gene - Dec, 25, 2026: import booking chat and live en-route GPS broadcast controls
import '../../../../core/constants/supabase_config.dart';
import '../../../../services/auth_service.dart';
import '../../../../services/chat_service.dart';
import '../../../../services/dispatch_tracking_service.dart';
import '../../../booking_engine/presentation/widgets/booking_chat_sheet.dart';
// Gene - Dec, 25, 2026: import OfflineSyncBanner for queued offline reception updates
import '../widgets/offline_sync_banner.dart';

class LiveReceptionQueueTab extends ConsumerStatefulWidget {
  final String businessId;
  final Business? business;

  const LiveReceptionQueueTab({
    super.key,
    required this.businessId,
    this.business,
  });

  @override
  ConsumerState<LiveReceptionQueueTab> createState() =>
      _LiveReceptionQueueTabState();
}

class _LiveReceptionQueueTabState extends ConsumerState<LiveReceptionQueueTab> {
  Timer? _ticker;

  @override
  void initState() {
    super.initState();
    // Gene - Nov, 05, 2026: 30-second periodic ticker refreshing real-time patient wait durations
    _ticker = Timer.periodic(const Duration(seconds: 30), (_) {
      if (mounted) setState(() {});
    });
  }

  @override
  void dispose() {
    _ticker?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final accent = isDark
        ? NeumorphicColors.tealLight
        : NeumorphicColors.tealPrimary;

    final allBookings = ref.watch(bookingsProvider);
    final bookings = widget.businessId.isEmpty
        ? allBookings
        : allBookings.where((b) => b.businessId == widget.businessId).toList();

    // 4 reactive swimlane partitions
    /*
    final expectedBookings = bookings.where((b) {
      return b.status == 'confirmed' || b.status == 'pending' || b.status == 'awaiting_payment';
    }).toList();

    final waitingBookings = bookings.where((b) => b.status == 'checked_in').toList();
    */
    // Gene - Dec, 01, 2026: Include home-service 'en_route' and 'arrived' dispatches in active dispatch swimlane
    final isHomeDispatch = widget.business?.supportsHomeService ?? false;
    final expectedBookings = bookings.where((b) {
      return b.status == 'confirmed' ||
          b.status == 'pending' ||
          b.status == 'awaiting_payment';
    }).toList();

    final waitingBookings = bookings
        .where(
          (b) =>
              b.status == 'checked_in' ||
              b.status == 'en_route' ||
              b.status == 'arrived',
        )
        .toList();
    final inServiceBookings = bookings
        .where((b) => b.status == 'in_service')
        .toList();
    final completedBookings = bookings
        .where((b) => b.status == 'completed')
        .toList();

    return Padding(
      padding: const EdgeInsets.all(20.0),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          // 1. Queue Dashboard Header
          _buildQueueHeader(
            context,
            isDark,
            accent,
            expectedCount: expectedBookings.length,
            waitingCount: waitingBookings.length,
            inServiceCount: inServiceBookings.length,
            completedCount: completedBookings.length,
            waitingBookings: waitingBookings,
          ),

          const SizedBox(height: 18),

          // Gene - Dec, 25, 2026: surface queued offline reception mutations with 1-tap Sync Now replay
          OfflineSyncBanner(
            businessId: widget.businessId,
            onExecuteMutation: (m) =>
                ref.read(bookingsProvider.notifier).executeOfflineMutation(m),
          ),

          // 2. 4-Column Reactive Swimlane Board
          Expanded(
            child: LayoutBuilder(
              builder: (context, constraints) {
                final isWide = constraints.maxWidth >= 950;

                final columns = [
                  _buildSwimlaneColumn(
                    context: context,
                    title: isHomeDispatch
                        ? 'Scheduled / Verify'
                        : 'Expected (Upcoming)',
                    icon: Icons.event_available_rounded,
                    accentColor: isDark
                        ? NeumorphicColors.tealLight
                        : NeumorphicColors.tealPrimary,
                    columnBookings: expectedBookings,
                    isDark: isDark,
                    accent: accent,
                    emptyMessage: isHomeDispatch
                        ? 'No scheduled home dispatches'
                        : 'No upcoming expected appointments',
                  ),
                  _buildSwimlaneColumn(
                    context: context,
                    title: isHomeDispatch
                        ? 'En Route / Arrived'
                        : 'In Waiting Room (Checked-In)',
                    icon: isHomeDispatch
                        ? Icons.local_shipping_outlined
                        : Icons.hourglass_top_rounded,
                    accentColor: NeumorphicColors.warning,
                    columnBookings: waitingBookings,
                    isDark: isDark,
                    accent: accent,
                    emptyMessage: isHomeDispatch
                        ? 'No providers en route or arrived'
                        : 'Waiting room is currently clear',
                  ),
                  _buildSwimlaneColumn(
                    context: context,
                    title: isHomeDispatch
                        ? 'In Service (Safe Check-In)'
                        : 'In-Service (With Provider)',
                    icon: isHomeDispatch
                        ? Icons.verified_user_outlined
                        : Icons.medical_services_rounded,
                    accentColor: Colors.purpleAccent,
                    columnBookings: inServiceBookings,
                    isDark: isDark,
                    accent: accent,
                    emptyMessage: isHomeDispatch
                        ? 'No active home sessions'
                        : 'No treatments currently in progress',
                  ),
                  _buildSwimlaneColumn(
                    context: context,
                    title: isHomeDispatch
                        ? 'Completed (Safe Check-Out)'
                        : 'Completed (Discharged)',
                    icon: Icons.check_circle_outline_rounded,
                    accentColor: NeumorphicColors.success,
                    columnBookings: completedBookings,
                    isDark: isDark,
                    accent: accent,
                    emptyMessage: 'No completed appointments today',
                  ),
                ];

                if (isWide) {
                  return Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      for (int i = 0; i < columns.length; i++) ...[
                        if (i > 0) const SizedBox(width: 14),
                        Expanded(child: columns[i]),
                      ],
                    ],
                  );
                } else {
                  return SingleChildScrollView(
                    scrollDirection: Axis.horizontal,
                    child: Row(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        for (int i = 0; i < columns.length; i++) ...[
                          if (i > 0) const SizedBox(width: 14),
                          SizedBox(width: 240, child: columns[i]),
                        ],
                      ],
                    ),
                  );
                }
              },
            ),
          ),
        ],
      ),
    );
  }

  // --- Top Header with Metrics and Fast Scan Check-In Button ---
  Widget _buildQueueHeader(
    BuildContext context,
    bool isDark,
    Color accent, {
    required int expectedCount,
    required int waitingCount,
    required int inServiceCount,
    required int completedCount,
    required List<Booking> waitingBookings,
  }) {
    // Calculate average wait time in minutes
    int avgWaitMins = 0;
    if (waitingBookings.isNotEmpty) {
      final totalWaitSecs = waitingBookings.fold<int>(
        0,
        (sum, b) => sum + (b.currentWaitDuration?.inSeconds ?? 0),
      );
      avgWaitMins = (totalWaitSecs / (waitingBookings.length * 60)).round();
    }

    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
      decoration: BoxDecoration(
        color: isDark
            ? NeumorphicColors.darkSurface
            : NeumorphicColors.lightSurface,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(
          color: isDark
              ? Colors.white.withValues(alpha: 0.08)
              : Colors.black.withValues(alpha: 0.08),
        ),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          /*
          Row(
            children: [
              Container(
                padding: const EdgeInsets.all(8),
                decoration: BoxDecoration(
                  color: accent.withValues(alpha: 0.12),
                  shape: BoxShape.circle,
                ),
                child: Icon(Icons.people_alt_outlined, color: accent, size: 20),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      'Live Reception Queue',
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        fontSize: 18,
                        fontWeight: FontWeight.w800,
                        color: isDark
                            ? NeumorphicColors.darkTextPrimary
                            : NeumorphicColors.lightTextPrimary,
                      ),
                    ),
                    Text(
                      'Real-time ${(widget.business?.clientLabel ?? 'client').toLowerCase()} check-in queue & SLA tracking',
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
              // + Walk-In, Scan Check-In, and Waitlist ($wlCount) buttons in single Row clipped on mobile
            ],
          ),
          */
          // Gene - Dec, 30, 2026: stack queue action buttons below the title on narrow screens so mobile doesn't clip Waitlist
          LayoutBuilder(
            builder: (context, headerConstraints) {
              final wlCount = ref
                  .watch(businessWaitlistProvider(widget.businessId))
                  .length;
              final titleBlock = Row(
                children: [
                  Container(
                    padding: const EdgeInsets.all(8),
                    decoration: BoxDecoration(
                      color: accent.withValues(alpha: 0.12),
                      shape: BoxShape.circle,
                    ),
                    child: Icon(
                      Icons.people_alt_outlined,
                      color: accent,
                      size: 20,
                    ),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          'Live Reception Queue',
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(
                            fontSize: 18,
                            fontWeight: FontWeight.w800,
                            color: isDark
                                ? NeumorphicColors.darkTextPrimary
                                : NeumorphicColors.lightTextPrimary,
                          ),
                        ),
                        Text(
                          'Real-time ${(widget.business?.clientLabel ?? 'client').toLowerCase()} check-in queue & SLA tracking',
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
                ],
              );

              final actionButtons = <Widget>[
                Material(
                  color: Colors.transparent,
                  child: InkWell(
                    onTap: () {
                      final resolvedBusiness =
                          widget.business ??
                          SupabaseService.mockBusinesses
                              .where((b) => b.id == widget.businessId)
                              .firstOrNull ??
                          Business.fallback(id: widget.businessId);
                      AdminWalkInBookingDialog.show(
                        context,
                        business: resolvedBusiness,
                        initialWalkInMode: true,
                      );
                    },
                    borderRadius: BorderRadius.circular(10),
                    child: Ink(
                      decoration: BoxDecoration(
                        color: accent,
                        borderRadius: BorderRadius.circular(10),
                      ),
                      padding: const EdgeInsets.symmetric(
                        horizontal: 12,
                        vertical: 8,
                      ),
                      child: const Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Icon(
                            Icons.person_add_alt_1_rounded,
                            size: 15,
                            color: Colors.white,
                          ),
                          SizedBox(width: 6),
                          Text(
                            '+ Walk-In',
                            style: TextStyle(
                              fontSize: 13,
                              fontWeight: FontWeight.w700,
                              color: Colors.white,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                ),
                Material(
                  color: Colors.transparent,
                  child: InkWell(
                    onTap: () => ReceptionQrScannerModal.show(
                      context,
                      businessId: widget.businessId,
                    ),
                    borderRadius: BorderRadius.circular(10),
                    child: Ink(
                      decoration: BoxDecoration(
                        color: accent.withValues(alpha: 0.15),
                        borderRadius: BorderRadius.circular(10),
                        border: Border.all(
                          color: accent.withValues(alpha: 0.4),
                        ),
                      ),
                      padding: const EdgeInsets.symmetric(
                        horizontal: 12,
                        vertical: 8,
                      ),
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Icon(
                            Icons.qr_code_scanner_rounded,
                            size: 16,
                            color: accent,
                          ),
                          const SizedBox(width: 6),
                          Text(
                            'Scan Check-In',
                            style: TextStyle(
                              fontSize: 13,
                              fontWeight: FontWeight.w700,
                              color: accent,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                ),
                Material(
                  color: Colors.transparent,
                  child: InkWell(
                    onTap: () => AdminWaitlistPanel.showSheet(
                      context,
                      widget.businessId,
                    ),
                    borderRadius: BorderRadius.circular(10),
                    child: Ink(
                      decoration: BoxDecoration(
                        color: NeumorphicColors.warningFor(isDark)
                            .withValues(alpha: 0.14),
                        borderRadius: BorderRadius.circular(10),
                        border: Border.all(
                          color: NeumorphicColors.warningFor(isDark)
                              .withValues(alpha: 0.45),
                        ),
                      ),
                      padding: const EdgeInsets.symmetric(
                        horizontal: 12,
                        vertical: 8,
                      ),
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Icon(
                            Icons.hourglass_top_rounded,
                            size: 15,
                            color: NeumorphicColors.warningFor(isDark),
                          ),
                          const SizedBox(width: 6),
                          Text(
                            'Waitlist ($wlCount)',
                            style: TextStyle(
                              fontSize: 13,
                              fontWeight: FontWeight.w700,
                              color: NeumorphicColors.warningFor(isDark),
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                ),
              ];

              // if (headerConstraints.maxWidth < 720) {
              // Gene - Dec, 30, 2026: wrap action buttons below 620px so phone viewports stack and 800px+ stays on one row
              if (headerConstraints.maxWidth < 620) {
                return Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    titleBlock,
                    const SizedBox(height: 12),
                    Wrap(spacing: 8, runSpacing: 8, children: actionButtons),
                  ],
                );
              }

              return Row(
                children: [
                  Expanded(child: titleBlock),
                  const SizedBox(width: 12),
                  Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      actionButtons[0],
                      const SizedBox(width: 8),
                      actionButtons[1],
                      const SizedBox(width: 8),
                      actionButtons[2],
                    ],
                  ),
                ],
              );
            },
          ),
          const SizedBox(height: 12),
          Wrap(
            spacing: 8,
            runSpacing: 8,
            crossAxisAlignment: WrapCrossAlignment.center,
            children: [
              _buildMetricChip(
                'Expected: $expectedCount',
                Icons.calendar_today_rounded,
                isDark,
              ),
              /*
              _buildMetricChip(
                'In Waiting: $waitingCount',
                Icons.hourglass_top_rounded,
                isDark,
                color: NeumorphicColors.warning,
              ),
              _buildMetricChip(
                'In-Service: $inServiceCount',
                Icons.medical_services_rounded,
                isDark,
                color: Colors.purpleAccent,
              ),
              _buildMetricChip(
                'Discharged: $completedCount',
                Icons.check_circle_rounded,
                isDark,
                color: NeumorphicColors.success,
              ),
              Container(
                padding: const EdgeInsets.symmetric(
                  horizontal: 10,
                  vertical: 4,
                ),
                decoration: BoxDecoration(
                  color: (avgWaitMins > 15 ? NeumorphicColors.error : accent)
                      .withValues(alpha: 0.1),
                  borderRadius: BorderRadius.circular(12),
                  border: Border.all(
                    color: (avgWaitMins > 15 ? NeumorphicColors.error : accent)
                        .withValues(alpha: 0.3),
                  ),
                ),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Icon(
                      avgWaitMins > 15
                          ? Icons.warning_amber_rounded
                          : Icons.timer_outlined,
                      size: 14,
                      color: avgWaitMins > 15 ? NeumorphicColors.error : accent,
                    ),
                    const SizedBox(width: 6),
                    Text(
                      'Avg Wait: ${avgWaitMins}m',
                      style: TextStyle(
                        fontSize: 12,
                        fontWeight: FontWeight.w700,
                        color: avgWaitMins > 15
                            ? NeumorphicColors.error
                            : accent,
                      ),
                    ),
                  ],
                ),
              ),
              */
              // Gene - Dec, 25, 2026: use dark/light contrast-safe status colors on queue metric chips
              _buildMetricChip(
                'In Waiting: $waitingCount',
                Icons.hourglass_top_rounded,
                isDark,
                color: NeumorphicColors.warningFor(isDark),
              ),
              _buildMetricChip(
                'In-Service: $inServiceCount',
                Icons.medical_services_rounded,
                isDark,
                color: isDark
                    ? const Color(0xFFD8B4FE)
                    : const Color(0xFF7E22CE),
              ),
              _buildMetricChip(
                'Discharged: $completedCount',
                Icons.check_circle_rounded,
                isDark,
                color: NeumorphicColors.successFor(isDark),
              ),
              Builder(
                builder: (context) {
                  final waitColor = avgWaitMins > 15
                      ? NeumorphicColors.errorFor(isDark)
                      : accent;
                  return Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 10,
                      vertical: 4,
                    ),
                    decoration: BoxDecoration(
                      color: waitColor.withValues(alpha: 0.1),
                      borderRadius: BorderRadius.circular(12),
                      border: Border.all(
                        color: waitColor.withValues(alpha: 0.3),
                      ),
                    ),
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Icon(
                          avgWaitMins > 15
                              ? Icons.warning_amber_rounded
                              : Icons.timer_outlined,
                          size: 14,
                          color: waitColor,
                        ),
                        const SizedBox(width: 6),
                        Text(
                          'Avg Wait: ${avgWaitMins}m',
                          style: TextStyle(
                            fontSize: 12,
                            fontWeight: FontWeight.w700,
                            color: waitColor,
                          ),
                        ),
                      ],
                    ),
                  );
                },
              ),
            ],
          ),
        ],
      ),
    );
  }

  Widget _buildMetricChip(
    String text,
    IconData icon,
    bool isDark, {
    Color? color,
  }) {
    final chipColor = color ?? (isDark ? Colors.white70 : Colors.black87);
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
      decoration: BoxDecoration(
        color: isDark
            ? Colors.white.withValues(alpha: 0.05)
            : Colors.black.withValues(alpha: 0.04),
        borderRadius: BorderRadius.circular(8),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(icon, size: 13, color: chipColor),
          const SizedBox(width: 5),
          Text(
            text,
            style: TextStyle(
              fontSize: 11,
              fontWeight: FontWeight.w600,
              color: chipColor,
            ),
          ),
        ],
      ),
    );
  }

  // --- Swimlane Column ---
  Widget _buildSwimlaneColumn({
    required BuildContext context,
    required String title,
    required IconData icon,
    required Color accentColor,
    required List<Booking> columnBookings,
    required bool isDark,
    required Color accent,
    required String emptyMessage,
  }) {
    return Container(
      decoration: BoxDecoration(
        color: isDark
            ? NeumorphicColors.darkSurface
            : NeumorphicColors.lightSurface,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(
          color: isDark
              ? Colors.white.withValues(alpha: 0.08)
              : Colors.black.withValues(alpha: 0.08),
        ),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          // Swimlane Header
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
            decoration: BoxDecoration(
              color: accentColor.withValues(alpha: 0.08),
              borderRadius: const BorderRadius.vertical(
                top: Radius.circular(15),
              ),
              border: Border(
                bottom: BorderSide(color: accentColor.withValues(alpha: 0.2)),
              ),
            ),
            child: Row(
              children: [
                Icon(icon, size: 16, color: accentColor),
                const SizedBox(width: 8),
                Expanded(
                  child: Text(
                    title,
                    style: TextStyle(
                      fontSize: 13,
                      fontWeight: FontWeight.w700,
                      color: isDark
                          ? NeumorphicColors.darkTextPrimary
                          : NeumorphicColors.lightTextPrimary,
                    ),
                    overflow: TextOverflow.ellipsis,
                  ),
                ),
                Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 7,
                    vertical: 2,
                  ),
                  decoration: BoxDecoration(
                    color: accentColor.withValues(alpha: 0.2),
                    borderRadius: BorderRadius.circular(10),
                  ),
                  child: Text(
                    '${columnBookings.length}',
                    style: TextStyle(
                      fontSize: 11,
                      fontWeight: FontWeight.w800,
                      color: accentColor,
                    ),
                  ),
                ),
              ],
            ),
          ),

          // Cards List
          Expanded(
            child: columnBookings.isEmpty
                ? Center(
                    child: Padding(
                      padding: const EdgeInsets.all(16.0),
                      child: Column(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Icon(
                            icon,
                            size: 32,
                            color: isDark ? Colors.white24 : Colors.black26,
                          ),
                          const SizedBox(height: 8),
                          Text(
                            emptyMessage,
                            style: TextStyle(
                              fontSize: 12,
                              color: isDark
                                  ? NeumorphicColors.darkTextSecondary
                                  : NeumorphicColors.lightTextSecondary,
                            ),
                            textAlign: TextAlign.center,
                          ),
                        ],
                      ),
                    ),
                  )
                : SingleChildScrollView(
                    padding: const EdgeInsets.all(10),
                    child: Column(
                      children: [
                        for (final booking in columnBookings)
                          _buildBookingCard(booking, isDark, accent),
                      ],
                    ),
                  ),
          ),
        ],
      ),
    );
  }

  // --- Booking Card ---
  Widget _buildBookingCard(Booking booking, bool isDark, Color accent) {
    return Container(
      margin: const EdgeInsets.only(bottom: 10),
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: isDark ? NeumorphicColors.darkHighlight : Colors.white,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(
          color: isDark
              ? Colors.white.withValues(alpha: 0.08)
              : Colors.black.withValues(alpha: 0.06),
        ),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withValues(alpha: isDark ? 0.2 : 0.04),
            blurRadius: 6,
            offset: const Offset(0, 2),
          ),
        ],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          // Header: Client Name & Monospace Reference ID
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Expanded(
                child: Text(
                  booking.clientName ?? 'Unknown Client',
                  style: TextStyle(
                    fontSize: 14,
                    fontWeight: FontWeight.w700,
                    color: isDark
                        ? NeumorphicColors.darkTextPrimary
                        : NeumorphicColors.lightTextPrimary,
                  ),
                  overflow: TextOverflow.ellipsis,
                ),
              ),
              const SizedBox(width: 6),
              // Gene - Dec, 25, 2026: compact inline chat launcher with unread dot in card header
              _buildInlineChatIcon(booking, isDark, accent),
              const SizedBox(width: 4),
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                decoration: BoxDecoration(
                  color: isDark
                      ? Colors.white10
                      : Colors.black.withValues(alpha: 0.05),
                  borderRadius: BorderRadius.circular(6),
                ),
                /*
                child: Text(
                  '#${booking.formattedId}',
                  style: TextStyle(
                    fontSize: 10,
                    fontFamily: 'monospace',
                    fontWeight: FontWeight.w700,
                    color: isDark ? Colors.white60 : Colors.black54,
                  ),
                ),
                */
                // Gene - Dec, 25, 2026: use AA secondary text colors on queue card metadata
                child: Text(
                  '#${booking.formattedId}',
                  style: TextStyle(
                    fontSize: 10,
                    fontFamily: 'monospace',
                    fontWeight: FontWeight.w700,
                    color: isDark
                        ? NeumorphicColors.darkTextSecondary
                        : NeumorphicColors.lightTextSecondary,
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 4),

          // Service Name
          Text(
            booking.serviceName ?? 'General Appointment',
            style: TextStyle(
              fontSize: 12,
              fontWeight: FontWeight.w600,
              color: accent,
            ),
            overflow: TextOverflow.ellipsis,
          ),

          // Staff Assignment
          if (booking.staffName != null && booking.staffName!.isNotEmpty) ...[
            const SizedBox(height: 2),
            Row(
              children: [
                Icon(
                  Icons.person_outline,
                  size: 12,
                  color: isDark
                      ? NeumorphicColors.darkTextSecondary
                      : NeumorphicColors.lightTextSecondary,
                ),
                const SizedBox(width: 4),
                Expanded(
                  child: Text(
                    'With ${booking.staffName}',
                    style: TextStyle(
                      fontSize: 11,
                      color: isDark
                          ? NeumorphicColors.darkTextSecondary
                          : NeumorphicColors.lightTextSecondary,
                    ),
                    overflow: TextOverflow.ellipsis,
                  ),
                ),
              ],
            ),
          ],

          // Schedule time
          const SizedBox(height: 4),
          Row(
            children: [
              Icon(
                Icons.schedule,
                size: 12,
                color: isDark
                    ? NeumorphicColors.darkTextSecondary
                    : NeumorphicColors.lightTextSecondary,
              ),
              const SizedBox(width: 4),
              Expanded(
                child: Text(
                  booking.formattedSchedule,
                  style: TextStyle(
                    fontSize: 11,
                    color: isDark
                        ? NeumorphicColors.darkTextSecondary
                        : NeumorphicColors.lightTextSecondary,
                  ),
                  overflow: TextOverflow.ellipsis,
                ),
              ),
            ],
          ),

          // Color-coded SLA Wait Duration Badge
          if (booking.status == 'checked_in' ||
              booking.status == 'in_service') ...[
            const SizedBox(height: 8),
            _buildWaitBadge(booking, isDark),
          ],

          // Gene - Dec, 01, 2026: Show Home Service address, payment ref, and safety check-in/SOS banner on dispatch cards
          if (booking.isHomeService) ...[
            if (booking.parsedServiceAddress.singleLineSummary.isNotEmpty) ...[
              const SizedBox(height: 4),
              Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  // Icon(Icons.home_pin_outlined, size: 12, color: accent),
                  Icon(Icons.location_on_outlined, size: 12, color: accent),
                  const SizedBox(width: 4),
                  Expanded(
                    child: Text(
                      booking.parsedServiceAddress.singleLineSummary,
                      style: TextStyle(
                        fontSize: 11,
                        color: isDark
                            ? NeumorphicColors.darkTextSecondary
                            : NeumorphicColors.lightTextSecondary,
                      ),
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                    ),
                  ),
                ],
              ),
            ],
            if (booking.isPendingPaymentVerification &&
                booking.paymentReference != null &&
                booking.paymentReference!.isNotEmpty) ...[
              const SizedBox(height: 6),
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                decoration: BoxDecoration(
                  color: NeumorphicColors.warningFor(isDark)
                      .withValues(alpha: 0.14),
                  borderRadius: BorderRadius.circular(8),
                ),
                child: Text(
                  'Verify ${booking.paymentMethodLabel} Ref: ${booking.paymentReference}',
                  style: TextStyle(
                    fontSize: 10.5,
                    fontWeight: FontWeight.w700,
                    color: NeumorphicColors.warningFor(isDark),
                  ),
                ),
              ),
            ],
            if (booking.safetyStatus == 'sos_triggered') ...[
              const SizedBox(height: 6),
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                decoration: BoxDecoration(
                  color: NeumorphicColors.errorFor(isDark)
                      .withValues(alpha: 0.16),
                  borderRadius: BorderRadius.circular(8),
                ),
                child: Text(
                  'URGENT: SAFETY SOS TRIGGERED',
                  style: TextStyle(
                    fontSize: 10.5,
                    fontWeight: FontWeight.w800,
                    color: NeumorphicColors.errorFor(isDark),
                  ),
                ),
              ),
            ] else if (booking.safetyStatus == 'checked_in_safe' ||
                booking.safetyStatus == 'checked_out_safe') ...[
              const SizedBox(height: 6),
              Text(
                booking.safetyStatus == 'checked_out_safe'
                    ? '✓ Safe Check-Out Logged'
                    : '✓ Safe Check-In Active',
                style: TextStyle(
                  fontSize: 10.5,
                  fontWeight: FontWeight.w700,
                  color: NeumorphicColors.successFor(isDark),
                ),
              ),
            ],
          ],

          // 1-Tap Workflow Action Button
          const SizedBox(height: 10),
          _buildCardAction(booking, isDark, accent),
          /*
          // Gene - Dec, 25, 2026: add two-way booking chat and en-route GPS controls on reception cards
          const SizedBox(height: 6),
          _buildCommsAndGpsRow(booking, isDark, accent),
          */
          // Gene - Dec, 25, 2026: show GPS broadcast controls only on active en-route home-service cards
          if (booking.isHomeService && booking.status == 'en_route') ...[
            const SizedBox(height: 6),
            _buildEnRouteGpsRow(booking, isDark, accent),
          ],
        ],
      ),
    );
  }

  Widget _buildInlineChatIcon(Booking booking, bool isDark, Color accent) {
    final viewerId = ref.watch(authProvider).user?.id ?? 'admin-viewer';
    ref.watch(chatProvider);
    final unread = ref
        .read(chatProvider.notifier)
        .unreadCountForBooking(booking.id, viewerId: viewerId);

    return Tooltip(
      message: unread > 0
          ? 'Open booking chat ($unread unread)'
          : 'Open booking chat',
      child: InkWell(
        onTap: () => BookingChatSheet.show(context, booking),
        borderRadius: BorderRadius.circular(8),
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 5, vertical: 3),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(Icons.chat_bubble_outline_rounded, size: 14, color: accent),
              if (unread > 0) ...[
                const SizedBox(width: 2),
                Text(
                  '$unread',
                  style: TextStyle(
                    fontSize: 10.5,
                    fontWeight: FontWeight.w800,
                    color: accent,
                  ),
                ),
              ],
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildEnRouteGpsRow(Booking booking, bool isDark, Color accent) {
    final dispatchNotifier = ref.read(dispatchTrackingProvider.notifier);
    final isBroadcasting =
        dispatchNotifier.activeBroadcastingBookingId == booking.id;
    final liveLoc = ref.watch(bookingDispatchLocationProvider(booking.id));

    return Wrap(
      spacing: 6,
      runSpacing: 6,
      children: [
        OutlinedButton.icon(
          style: OutlinedButton.styleFrom(
            foregroundColor: isBroadcasting
                ? NeumorphicColors.errorFor(isDark)
                : accent,
            side: BorderSide(
              color:
                  (isBroadcasting ? NeumorphicColors.errorFor(isDark) : accent)
                      .withValues(alpha: 0.45),
            ),
            padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 6),
            minimumSize: const Size(44, 36),
          ),
          onPressed: () async {
            final messenger = ScaffoldMessenger.maybeOf(context);
            if (isBroadcasting) {
              await dispatchNotifier.stopTraceletBroadcast();
              if (mounted) setState(() {});
              messenger?.showSnackBar(
                const SnackBar(content: Text('Stopped live GPS broadcast.')),
              );
            } else {
              final ok = await dispatchNotifier.startTraceletBroadcast(booking);
              if (mounted) setState(() {});
              messenger?.showSnackBar(
                SnackBar(
                  content: Text(
                    ok
                        ? 'Live GPS broadcast active for this en-route visit.'
                        : 'Could not start GPS sensor on this device.',
                  ),
                ),
              );
            }
          },
          icon: Icon(
            isBroadcasting ? Icons.gps_off_rounded : Icons.gps_fixed_rounded,
            size: 13,
          ),
          label: Text(
            isBroadcasting ? 'Stop GPS' : 'Broadcast GPS',
            style: const TextStyle(fontSize: 11, fontWeight: FontWeight.w700),
          ),
        ),
        if (SupabaseConfig.isDemoModeEnabled)
          OutlinedButton.icon(
            style: OutlinedButton.styleFrom(
              foregroundColor: accent,
              side: BorderSide(color: accent.withValues(alpha: 0.35)),
              padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 6),
              minimumSize: const Size(44, 36),
            ),
            onPressed: () async {
              final loc = await dispatchNotifier.stepDemoLocation(booking);
              if (!mounted || loc == null) return;
              ScaffoldMessenger.maybeOf(context)?.showSnackBar(
                SnackBar(
                  content: Text(
                    'Updated Demo ETA: ${loc.formattedEta} (${loc.formattedDistance})',
                  ),
                ),
              );
            },
            icon: const Icon(Icons.my_location_rounded, size: 13),
            label: Text(
              liveLoc != null
                  ? 'Step ETA (${liveLoc.etaMinutes}m)'
                  : 'Demo ETA',
              style: const TextStyle(fontSize: 11, fontWeight: FontWeight.w700),
            ),
          ),
      ],
    );
  }

  // --- Real-time Wait Duration SLA Badge ---
  Widget _buildWaitBadge(Booking booking, bool isDark) {
    final waitDuration = booking.currentWaitDuration;
    if (waitDuration == null) return const SizedBox.shrink();

    final mins = waitDuration.inMinutes;
    final minsStr = mins.toString().padLeft(2, '0');

    final Color badgeColor;
    final Color bgColor;
    final String label;
    final IconData icon;

    if (mins < 10) {
      badgeColor = isDark
          ? NeumorphicColors.tealLight
          : NeumorphicColors.tealPrimary;
      bgColor = badgeColor.withValues(alpha: 0.12);
      label = 'Wait: ${minsStr}m';
      icon = Icons.timer_outlined;
    } else if (mins <= 15) {
      badgeColor = NeumorphicColors.warning;
      bgColor = badgeColor.withValues(alpha: 0.12);
      label = 'Wait: ${minsStr}m';
      icon = Icons.hourglass_bottom_rounded;
    } else {
      badgeColor = NeumorphicColors.error;
      bgColor = badgeColor.withValues(alpha: 0.15);
      label = 'Wait: ${minsStr}m — SLA Target Exceeded';
      icon = Icons.warning_amber_rounded;
    }

    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
      decoration: BoxDecoration(
        color: bgColor,
        borderRadius: BorderRadius.circular(20),
        border: Border.all(color: badgeColor.withValues(alpha: 0.3)),
      ),
      child: FittedBox(
        fit: BoxFit.scaleDown,
        alignment: Alignment.centerLeft,
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(icon, size: 13, color: badgeColor),
            const SizedBox(width: 4),
            Text(
              label,
              style: TextStyle(
                fontSize: 11,
                fontWeight: FontWeight.w700,
                color: badgeColor,
              ),
            ),
          ],
        ),
      ),
    );
  }

  // --- 1-Tap Workflow Action Button ---
  // Gene - Dec, 01, 2026: Added home-service payment verification, En Route -> Arrived -> PIN & Pre-Inspection Start -> Safe Check-Out dialog & actions
  // Gene - December, 2, 2026: Delegated Arrival PIN dialog to dedicated StatefulWidget so controllers are properly disposed (#36)
  void _showVerifyPinAndStartDialog(BuildContext context, Booking booking) {
    showDialog(
      context: context,
      builder: (_) => _VerifyPinAndStartDialog(booking: booking),
    );
  }

  // Gene - December, 2, 2026: Confirm manual payment verification/rejection and surface live errors cleanly (#24)
  Future<void> _confirmVerifyManualPayment(
    BuildContext context,
    Booking booking, {
    required bool approve,
  }) async {
    final messenger = ScaffoldMessenger.of(context);
    final refNum =
        (booking.paymentReference != null &&
            booking.paymentReference!.isNotEmpty)
        ? booking.paymentReference!
        : 'submitted reference';
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (dialogCtx) => AlertDialog(
        title: Text(
          approve ? 'Verify Payment Received?' : 'Reject Payment Reference?',
        ),
        content: Text(
          approve
              ? 'Confirm that you have verified ${booking.paymentMethodLabel} Ref #$refNum for ${booking.clientName ?? 'this client'}?'
              : 'Reject ${booking.paymentMethodLabel} Ref #$refNum and ask ${booking.clientName ?? 'the client'} to resubmit valid proof?',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(dialogCtx, false),
            child: const Text('Cancel'),
          ),
          ElevatedButton(
            onPressed: () => Navigator.pop(dialogCtx, true),
            child: Text(approve ? 'Verify Paid' : 'Reject Ref'),
          ),
        ],
      ),
    );
    if (confirmed != true) return;
    try {
      await ref
          .read(bookingsProvider.notifier)
          .verifyManualPayment(bookingId: booking.id, approve: approve);
      messenger.showSnackBar(
        SnackBar(
          content: Text(
            approve ? 'Payment verified and booking confirmed!' : 'Payment reference rejected; booking returned to awaiting payment.',
          ),
          backgroundColor: approve
              ? NeumorphicColors.success
              : NeumorphicColors.warning,
        ),
      );
    } catch (e) {
      messenger.showSnackBar(
        SnackBar(
          content: Text(
            AppErrorFormatter.format(e, context: AppErrorContext.payment),
          ),
          backgroundColor: NeumorphicColors.error,
        ),
      );
    }
  }

  Future<void> _handleCheckInTap(BuildContext context, Booking booking) async {
    if (booking.status == 'awaiting_payment') {
      final proceed = await showDialog<bool>(
        context: context,
        builder: (dialogCtx) => AlertDialog(
          title: const Text('Unpaid Booking Warning'),
          content: Text(
            '${booking.clientName ?? 'This client'} has not completed online payment yet. Check them in anyway (collect at venue)?',
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(dialogCtx, false),
              child: const Text('Cancel'),
            ),
            ElevatedButton(
              onPressed: () => Navigator.pop(dialogCtx, true),
              child: const Text('Check In Anyway'),
            ),
          ],
        ),
      );
      if (proceed != true) return;
      // Gene - Dec, 3, 2026: check context.mounted after dialog await before reading ScaffoldMessenger
      if (!context.mounted) return;
    }
    final messenger = ScaffoldMessenger.maybeOf(context);
    try {
      await ref.read(bookingsProvider.notifier).checkInBooking(booking.id);
    } catch (e) {
      messenger?.showSnackBar(
        SnackBar(
          content: Text(
            AppErrorFormatter.format(e, context: AppErrorContext.booking),
          ),
          backgroundColor: NeumorphicColors.error,
        ),
      );
    }
  }

  Widget _buildCardAction(Booking booking, bool isDark, Color accent) {
    if (booking.isPendingPaymentVerification) {
      return Row(
        children: [
          Expanded(
            child: OutlinedButton(
              style: OutlinedButton.styleFrom(
                foregroundColor: NeumorphicColors.errorFor(isDark),
                side: BorderSide(color: NeumorphicColors.errorFor(isDark)),
                padding: const EdgeInsets.symmetric(vertical: 8),
              ),
              onPressed: () =>
                  _confirmVerifyManualPayment(context, booking, approve: false),
              child: const Text(
                'Reject Ref',
                style: TextStyle(fontSize: 11.5, fontWeight: FontWeight.w700),
              ),
            ),
          ),
          const SizedBox(width: 8),
          Expanded(
            child: ElevatedButton(
              style: ElevatedButton.styleFrom(
                backgroundColor: NeumorphicColors.successFor(isDark),
                foregroundColor: Colors.white,
                padding: const EdgeInsets.symmetric(vertical: 8),
              ),
              onPressed: () =>
                  _confirmVerifyManualPayment(context, booking, approve: true),
              child: const Text(
                'Verify Paid',
                style: TextStyle(fontSize: 11.5, fontWeight: FontWeight.w700),
              ),
            ),
          ),
        ],
      );
    }

    if (booking.isHomeService &&
        (booking.status == 'confirmed' || booking.status == 'pending')) {
      return Material(
        color: Colors.transparent,
        child: InkWell(
          onTap: () =>
              ref.read(bookingsProvider.notifier).markEnRoute(booking.id),
          borderRadius: BorderRadius.circular(8),
          child: Ink(
            decoration: BoxDecoration(
              color: accent.withValues(alpha: 0.15),
              borderRadius: BorderRadius.circular(8),
              border: Border.all(color: accent.withValues(alpha: 0.35)),
            ),
            padding: const EdgeInsets.symmetric(vertical: 8, horizontal: 8),
            child: Center(
              child: FittedBox(
                fit: BoxFit.scaleDown,
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Icon(Icons.directions_car_rounded, size: 15, color: accent),
                    const SizedBox(width: 6),
                    Text(
                      'Mark En Route',
                      style: TextStyle(
                        fontSize: 12,
                        fontWeight: FontWeight.w700,
                        color: accent,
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

    if (booking.isHomeService && booking.status == 'en_route') {
      return Material(
        color: Colors.transparent,
        child: InkWell(
          onTap: () =>
              ref.read(bookingsProvider.notifier).markArrived(booking.id),
          borderRadius: BorderRadius.circular(8),
          child: Ink(
            decoration: BoxDecoration(
              color: NeumorphicColors.warningFor(isDark)
                  .withValues(alpha: 0.15),
              borderRadius: BorderRadius.circular(8),
              border: Border.all(
                color: NeumorphicColors.warningFor(isDark)
                    .withValues(alpha: 0.35),
              ),
            ),
            padding: const EdgeInsets.symmetric(vertical: 8, horizontal: 8),
            child: Center(
              child: FittedBox(
                fit: BoxFit.scaleDown,
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Icon(
                      Icons.location_on_rounded,
                      size: 15,
                      color: NeumorphicColors.warningFor(isDark),
                    ),
                    const SizedBox(width: 6),
                    Text(
                      'Mark Arrived',
                      style: TextStyle(
                        fontSize: 12,
                        fontWeight: FontWeight.w700,
                        color: NeumorphicColors.warningFor(isDark),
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

    if (booking.isHomeService && booking.status == 'arrived') {
      return Material(
        color: Colors.transparent,
        child: InkWell(
          onTap: () => _showVerifyPinAndStartDialog(context, booking),
          borderRadius: BorderRadius.circular(8),
          child: Ink(
            decoration: BoxDecoration(
              color: accent.withValues(alpha: 0.15),
              borderRadius: BorderRadius.circular(8),
              border: Border.all(color: accent.withValues(alpha: 0.35)),
            ),
            padding: const EdgeInsets.symmetric(vertical: 8, horizontal: 8),
            child: Center(
              child: FittedBox(
                fit: BoxFit.scaleDown,
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Icon(Icons.pin_outlined, size: 15, color: accent),
                    const SizedBox(width: 6),
                    Text(
                      'Verify PIN & Start',
                      style: TextStyle(
                        fontSize: 12,
                        fontWeight: FontWeight.w700,
                        color: accent,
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

    if (booking.status == 'confirmed' ||
        booking.status == 'pending' ||
        booking.status == 'awaiting_payment') {
      return Material(
        color: Colors.transparent,
        child: InkWell(
          onTap: () => _handleCheckInTap(context, booking),
          borderRadius: BorderRadius.circular(8),
          child: Ink(
            decoration: BoxDecoration(
              color: accent.withValues(alpha: 0.15),
              borderRadius: BorderRadius.circular(8),
              border: Border.all(color: accent.withValues(alpha: 0.35)),
            ),
            padding: const EdgeInsets.symmetric(vertical: 8, horizontal: 8),
            child: Center(
              child: FittedBox(
                fit: BoxFit.scaleDown,
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    Icon(Icons.how_to_reg_rounded, size: 15, color: accent),
                    const SizedBox(width: 6),
                    Text(
                      'Check-In',
                      style: TextStyle(
                        fontSize: 12,
                        fontWeight: FontWeight.w700,
                        color: accent,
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

    if (booking.status == 'checked_in') {
      return Material(
        color: Colors.transparent,
        child: InkWell(
          onTap: () {
            ref.read(bookingsProvider.notifier).startServiceBooking(booking.id);
          },
          borderRadius: BorderRadius.circular(8),
          child: Ink(
            decoration: BoxDecoration(
              color: NeumorphicColors.warning.withValues(alpha: 0.15),
              borderRadius: BorderRadius.circular(8),
              border: Border.all(
                color: NeumorphicColors.warning.withValues(alpha: 0.35),
              ),
            ),
            padding: const EdgeInsets.symmetric(vertical: 8, horizontal: 8),
            child: Center(
              child: FittedBox(
                fit: BoxFit.scaleDown,
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: const [
                    Icon(
                      Icons.play_arrow_rounded,
                      size: 15,
                      color: NeumorphicColors.warning,
                    ),
                    SizedBox(width: 6),
                    Text(
                      'Call In / Start',
                      style: TextStyle(
                        fontSize: 12,
                        fontWeight: FontWeight.w700,
                        color: NeumorphicColors.warning,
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

    if (booking.status == 'in_service') {
      return Material(
        color: Colors.transparent,
        child: InkWell(
          onTap: () {
            /*
            ref.read(bookingsProvider.notifier).updateBookingStatus(booking.id, 'completed');
            */
            // Gene - Dec, 01, 2026: Complete home-service bookings with safe check-out logging
            if (booking.isHomeService) {
              ref
                  .read(bookingsProvider.notifier)
                  .completeHomeService(bookingId: booking.id);
            } else {
              ref
                  .read(bookingsProvider.notifier)
                  .updateBookingStatus(booking.id, 'completed');
            }
          },
          borderRadius: BorderRadius.circular(8),
          child: Ink(
            decoration: BoxDecoration(
              color: NeumorphicColors.success.withValues(alpha: 0.15),
              borderRadius: BorderRadius.circular(8),
              border: Border.all(
                color: NeumorphicColors.success.withValues(alpha: 0.35),
              ),
            ),
            padding: const EdgeInsets.symmetric(vertical: 8, horizontal: 8),
            child: Center(
              child: FittedBox(
                fit: BoxFit.scaleDown,
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: const [
                    Icon(
                      Icons.check_circle_rounded,
                      size: 15,
                      color: NeumorphicColors.success,
                    ),
                    SizedBox(width: 6),
                    Text(
                      'Complete & Invoice',
                      style: TextStyle(
                        fontSize: 12,
                        fontWeight: FontWeight.w700,
                        color: NeumorphicColors.success,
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

    return Container(
      padding: const EdgeInsets.symmetric(vertical: 6, horizontal: 8),
      decoration: BoxDecoration(
        color: NeumorphicColors.success.withValues(alpha: 0.08),
        borderRadius: BorderRadius.circular(8),
      ),
      child: Center(
        child: FittedBox(
          fit: BoxFit.scaleDown,
          child: Row(
            mainAxisSize: MainAxisSize.min,
            mainAxisAlignment: MainAxisAlignment.center,
            children: const [
              Icon(
                Icons.task_alt_rounded,
                size: 14,
                color: NeumorphicColors.success,
              ),
              SizedBox(width: 6),
              Text(
                'Discharged',
                style: TextStyle(
                  fontSize: 11,
                  fontWeight: FontWeight.w600,
                  color: NeumorphicColors.success,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

// Gene - December, 2, 2026: Dedicated StatefulWidget for Arrival PIN verification dialog ensuring proper TextEditingController disposal (#36)
class _VerifyPinAndStartDialog extends ConsumerStatefulWidget {
  final Booking booking;

  const _VerifyPinAndStartDialog({required this.booking});

  @override
  ConsumerState<_VerifyPinAndStartDialog> createState() =>
      _VerifyPinAndStartDialogState();
}

class _VerifyPinAndStartDialogState
    extends ConsumerState<_VerifyPinAndStartDialog> {
  final TextEditingController _pinCtrl = TextEditingController();
  final TextEditingController _inspectionCtrl = TextEditingController();
  bool _safeCheckIn = true;
  bool _isSubmitting = false;
  String? _errorMsg;

  @override
  void dispose() {
    _pinCtrl.dispose();
    _inspectionCtrl.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final booking = widget.booking;
    return AlertDialog(
      title: const Text('Verify Arrival PIN & Start'),
      content: SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              'Ask ${booking.clientName ?? 'the client'} for their 4-digit Arrival PIN before starting ${booking.serviceName ?? 'the service'}.',
              style: const TextStyle(fontSize: 13),
            ),
            const SizedBox(height: 12),
            TextField(
              controller: _pinCtrl,
              keyboardType: TextInputType.number,
              maxLength: 6,
              decoration: InputDecoration(
                labelText: '4-Digit Arrival PIN',
                errorText: _errorMsg,
                border: const OutlineInputBorder(),
              ),
            ),
            const SizedBox(height: 8),
            TextField(
              controller: _inspectionCtrl,
              maxLines: 2,
              decoration: const InputDecoration(
                labelText: 'Pre-Service Photo / Condition Note (Optional)',
                hintText:
                    'e.g. 360° photos captured; light scratch on rear bumper',
                border: OutlineInputBorder(),
              ),
            ),
            const SizedBox(height: 8),
            CheckboxListTile(
              contentPadding: EdgeInsets.zero,
              value: _safeCheckIn,
              title: const Text(
                'Confirm Provider Safety Check-In',
                style: TextStyle(fontSize: 13, fontWeight: FontWeight.w600),
              ),
              onChanged: (v) => setState(() => _safeCheckIn = v ?? true),
            ),
          ],
        ),
      ),
      actions: [
        TextButton(
          onPressed: _isSubmitting ? null : () => Navigator.pop(context),
          child: const Text('Cancel'),
        ),
        ElevatedButton(
          onPressed: _isSubmitting
              ? null
              : () async {
                  setState(() {
                    _isSubmitting = true;
                    _errorMsg = null;
                  });
                  try {
                    final ok = await ref
                        .read(bookingsProvider.notifier)
                        .verifyPinAndStartHomeService(
                          bookingId: booking.id,
                          enteredPin: _pinCtrl.text.trim(),
                          markSafeCheckIn: _safeCheckIn,
                          beforePhotos: _inspectionCtrl.text.trim().isNotEmpty
                              ? {'before_note': _inspectionCtrl.text.trim()}
                              : null,
                        );
                    if (!mounted) return;
                    if (!ok) {
                      setState(() {
                        _errorMsg = 'PIN does not match booking Arrival PIN.';
                        _isSubmitting = false;
                      });
                      return;
                    }
                    // Navigator.pop(context);
                    // Gene - Dec, 3, 2026: check context.mounted before popping dialog context
                    if (context.mounted) {
                      Navigator.pop(context);
                    }
                  } catch (e) {
                    if (mounted) {
                      setState(() {
                        _errorMsg = AppErrorFormatter.format(
                          e,
                          context: AppErrorContext.booking,
                        );
                        _isSubmitting = false;
                      });
                    }
                  }
                },
          child: const Text('Start Service'),
        ),
      ],
    );
  }
}
