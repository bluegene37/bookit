// Gene - Nov, 03, 2026: Admin Overview Tab with real-time KPI metrics and appointment queue
// Gene - Nov 06, 2026: Built rich interactive Web Dashboard with Revenue Velocity, Service Donut, Peak Hours Heatmap, and Staff Utilization charts
import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';

import '../../../../core/theme/neumorphic_colors.dart';
import '../../../../core/widgets/neumorphic_container.dart';
import '../../../../core/widgets/neumorphic_button.dart';
import '../../../../core/widgets/status_badge.dart';
import '../../../../models/business.dart';
// Gene - Nov, 22, 2026: Added PlatformConfig for DB-driven multi-currency formatting
import '../../../../models/platform_config.dart';
import '../../../../models/booking.dart';
import '../../../../models/service_item.dart';
import '../../../../models/business_staff.dart';
import '../../../../services/booking_service.dart';
import '../../../../services/business_service.dart';
import '../../../../services/payment_service.dart';
import 'widgets/kpi_metric_card.dart';
import 'widgets/charts/revenue_trend_chart.dart';
import 'widgets/charts/service_donut_chart.dart';
import 'widgets/charts/peak_hours_bar_chart.dart';
import 'widgets/charts/staff_utilization_chart.dart';
// Gene - Dec, 25, 2026: import practitioner My Day panel, blockouts, auth, and booking chat
import '../../../core/widgets/neumorphic_chip.dart';
import '../../../services/auth_service.dart';
import '../../../services/blockout_service.dart';
import '../../booking_engine/presentation/widgets/booking_chat_sheet.dart';
import 'widgets/staff_my_day_panel.dart';

/*
// Gene - Nov, 03, 2026: Previous DashboardOverviewTab without interactive charts
class DashboardOverviewTab extends ConsumerWidget {
  final Business business;

  const DashboardOverviewTab({super.key, required this.business});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final bookings = ref.watch(adminBookingsProvider(business.id));
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final accent = isDark ? NeumorphicColors.tealLight : NeumorphicColors.tealPrimary;

    final pendingBookings = bookings.where((b) => b.status == 'pending').toList();
    final confirmedBookings = bookings.where((b) => b.status == 'confirmed').toList();

    // Gene - Nov, 14, 2026: Adjust outer padding for compact mobile viewports (<360px)
    final viewportWidth = MediaQuery.sizeOf(context).width;
    return SingleChildScrollView(
      padding: EdgeInsets.all(viewportWidth < 360 ? 16 : 24),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            '${business.name} Overview',
            style: TextStyle(
              fontSize: 24,
              fontWeight: FontWeight.w800,
              color: isDark ? NeumorphicColors.darkTextPrimary : NeumorphicColors.lightTextPrimary,
            ),
          ),
          Text(
            'Active Template: ${business.bookingModel.displayName}',
            style: TextStyle(
              fontSize: 13,
              fontWeight: FontWeight.w600,
              color: accent,
            ),
          ),
          const SizedBox(height: 24),

          LayoutBuilder(
            builder: (context, constraints) {
              final isWide = constraints.maxWidth > 700;
              return GridView.count(
                crossAxisCount: isWide ? 4 : 2,
                crossAxisSpacing: isWide ? 16 : 12,
                mainAxisSpacing: isWide ? 16 : 12,
                shrinkWrap: true,
                physics: const NeverScrollableScrollPhysics(),
                childAspectRatio: isWide ? 1.4 : 1.12,
                children: [
                  KpiMetricCard(
                    label: "Today's Agenda",
                    value: '${confirmedBookings.length}',
                    icon: Icons.calendar_today,
                    subtitle: 'Confirmed visits',
                  ),
                  KpiMetricCard(
                    label: 'Pending Approval',
                    value: '${pendingBookings.length}',
                    icon: Icons.pending_actions,
                    accentColor: NeumorphicColors.warning,
                    subtitle: 'Needs action',
                  ),
                  KpiMetricCard(
                    label: 'Total Patients',
                    value: '${bookings.length + 42}',
                    icon: Icons.people_outline,
                    accentColor: NeumorphicColors.cyanLight,
                    subtitle: 'Active profiles',
                  ),
                  KpiMetricCard(
                    label: 'Clinic Rating',
                    value: '${business.ratingAvg.toStringAsFixed(1)} ★',
                    icon: Icons.star_outline,
                    accentColor: Colors.amber,
                    subtitle: '${business.ratingCount} reviews',
                  ),
                ],
              );
            },
          ),
          const SizedBox(height: 32),

          // Pending Requests Queue
          if (pendingBookings.isNotEmpty) ...[
            Text(
              'Pending Booking Approvals',
              style: TextStyle(
                fontSize: 18,
                fontWeight: FontWeight.w700,
                color: isDark ? NeumorphicColors.darkTextPrimary : NeumorphicColors.lightTextPrimary,
              ),
            ),
            const SizedBox(height: 12),
            ...pendingBookings.map((b) {
              return Padding(
                padding: const EdgeInsets.only(bottom: 12),
                child: NeumorphicContainer(
                  borderRadius: 18.0,
                  padding: const EdgeInsets.all(16),
                  child: Row(
                    children: [
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              // b.clientName ?? 'Patient / Guest',
                              // Gene - Nov, 22, 2026: Dynamic client terminology from Business ui_config
                              b.clientName ?? clientLabel,
                              style: const TextStyle(fontSize: 15, fontWeight: FontWeight.w700),
                            ),
                            const SizedBox(height: 4),
                            Text(
                              // '${b.serviceName ?? 'Service'} • ${b.formattedSchedule}',
                              '${b.serviceName ?? widget.business.serviceLabel} • ${b.formattedSchedule}',
                              maxLines: 2,
                              overflow: TextOverflow.ellipsis,
                              style: TextStyle(fontSize: 13, color: isDark ? Colors.white70 : Colors.black87),
                            ),
                            if (b.clientNotes != null) ...[
                              const SizedBox(height: 4),
                              Text(
                                'Note: "${b.clientNotes}"',
                                style: TextStyle(fontSize: 12, fontStyle: FontStyle.italic, color: accent),
                              ),
                            ],
                          ],
                        ),
                      ),
                      const SizedBox(width: 12),
                      // Gene - Nov, 14, 2026: Use WCAG AA errorFor token and >= 48dp button height on pending booking actions
                      Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          IconButton(
                            icon: Icon(Icons.cancel_outlined, color: NeumorphicColors.errorFor(isDark)),
                            tooltip: 'Reject',
                            onPressed: () {
                              ref.read(bookingsProvider.notifier).updateBookingStatus(b.id, 'rejected');
                            },
                          ),
                          const SizedBox(width: 6),
                          NeumorphicButton(
                            height: 48,
                            isPrimary: true,
                            padding: const EdgeInsets.symmetric(horizontal: 14),
                            onPressed: () {
                              ref.read(bookingsProvider.notifier).updateBookingStatus(b.id, 'confirmed');
                            },
                            child: const Text('Confirm', style: TextStyle(fontSize: 13)),
                          ),
                        ],
                      ),
                    ],
                  ),
                ),
              );
            }),
            const SizedBox(height: 28),
          ],

          // Confirmed Schedule
          Text(
            "Upcoming Appointments & Bookings",
            style: TextStyle(
              fontSize: 18,
              fontWeight: FontWeight.w700,
              color: isDark ? NeumorphicColors.darkTextPrimary : NeumorphicColors.lightTextPrimary,
            ),
          ),
          const SizedBox(height: 12),
          if (confirmedBookings.isEmpty) ...[
            Padding(
              padding: const EdgeInsets.symmetric(vertical: 24),
              child: Center(
                child: Text('No active upcoming appointments scheduled.', style: TextStyle(color: isDark ? Colors.white54 : Colors.black54)),
              ),
            ),
          ] else ...[
            ...confirmedBookings.map((b) {
              return Padding(
                padding: const EdgeInsets.only(bottom: 12),
                child: NeumorphicContainer(
                  borderRadius: 18.0,
                  padding: const EdgeInsets.all(16),
                  child: Row(
                    children: [
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Wrap(
                              crossAxisAlignment: WrapCrossAlignment.center,
                              spacing: 8,
                              runSpacing: 4,
                              children: [
                                Text(
                                  b.clientName ?? 'Patient',
                                  style: const TextStyle(fontSize: 15, fontWeight: FontWeight.w700),
                                ),
                                StatusBadge(status: b.status),
                              ],
                            ),
                            const SizedBox(height: 4),
                            Text(
                              '${b.serviceName ?? 'Service'} • ${b.formattedSchedule}',
                              maxLines: 2,
                              overflow: TextOverflow.ellipsis,
                              style: TextStyle(fontSize: 13, color: isDark ? Colors.white70 : Colors.black87),
                            ),
                            if (b.staffName != null) ...[
                              const SizedBox(height: 2),
                              Text('With: ${b.staffName}', style: TextStyle(fontSize: 12, color: accent)),
                            ],
                          ],
                        ),
                      ),
                      Text(
                        '\$${b.totalPrice.toStringAsFixed(2)}',
                        style: TextStyle(fontSize: 15, fontWeight: FontWeight.w800, color: accent),
                      ),
                      const SizedBox(width: 8),
                      PopupMenuButton<String>(
                        icon: const Icon(Icons.more_vert, size: 20),
                        onSelected: (val) {
                          if (val == 'complete') {
                            ref.read(bookingsProvider.notifier).updateBookingStatus(b.id, 'completed');
                          } else if (val == 'cancel') {
                            ref.read(bookingsProvider.notifier).updateBookingStatus(b.id, 'cancelled');
                          }
                        },
                        itemBuilder: (context) => [
                          const PopupMenuItem(value: 'complete', child: Text('Mark as Completed')),
                          const PopupMenuItem(value: 'cancel', child: Text('Cancel Appointment')),
                        ],
                      ),
                    ],
                  ),
                ),
              );
            }),
          ],
        ],
      ),
    );
  }
}
*/

// Gene - Nov 06, 2026: Upgraded DashboardOverviewTab into full-featured interactive executive dashboard with Web charts
class DashboardOverviewTab extends ConsumerStatefulWidget {
  final Business business;

  const DashboardOverviewTab({super.key, required this.business});

  @override
  ConsumerState<DashboardOverviewTab> createState() =>
      _DashboardOverviewTabState();
}

class _DashboardOverviewTabState extends ConsumerState<DashboardOverviewTab> {
  String _timeRange = '7D'; // '7D', '30D', '90D'
  // Gene - Dec, 25, 2026: optional practitioner My Day view toggle for owner-practitioners
  bool _showMyDay = false;

  @override
  Widget build(BuildContext context) {
    final bookings = ref.watch(adminBookingsProvider(widget.business.id));
    final paymentsAsync = ref.watch(
      businessPaymentsProvider(widget.business.id),
    );
    final servicesAsync = ref.watch(
      businessServicesProvider(widget.business.id),
    );
    final staffAsync = ref.watch(businessStaffProvider(widget.business.id));

    final isDark = Theme.of(context).brightness == Brightness.dark;
    final accent = isDark
        ? NeumorphicColors.tealLight
        : NeumorphicColors.tealPrimary;
    final textPrimary = isDark
        ? NeumorphicColors.darkTextPrimary
        : NeumorphicColors.lightTextPrimary;
    final textSecondary = isDark
        ? NeumorphicColors.darkTextSecondary
        : NeumorphicColors.lightTextSecondary;

    final pendingBookings = bookings
        .where((b) => b.status == 'pending')
        .toList();
    /*
    final confirmedBookings = bookings.where((b) => b.status == 'confirmed' || b.status == 'arrived' || b.status == 'in_service').toList();
    */
    // Gene - Nov 07, 2026: Included 'checked_in' and 'in_session' alongside 'confirmed', 'arrived', and 'in_service'
    final confirmedBookings = bookings
        .where(
          (b) =>
              b.status == 'confirmed' ||
              b.status == 'checked_in' ||
              b.status == 'arrived' ||
              b.status == 'in_service' ||
              b.status == 'in_session',
        )
        .toList();

    /*
    // Legacy synthetic demo baseline KPIs (replaced with live real aggregations below)
    if (grossRevenue <= 0) {
      grossRevenue = 3850.0;
    }
    final totalAppointmentsCount = math.max(bookings.length, 24);
    final avgTicket = totalAppointmentsCount > 0 ? (grossRevenue / totalAppointmentsCount) : 110.0;
    const occupancyRate = 78.5;
    */
    // Gene - December, 2, 2026: Compute truthful real KPIs (revenue, booking count, period-over-period delta, occupancy, peak hour) without fabricated baselines (#15)
    final payments = paymentsAsync.valueOrNull ?? [];
    final activeBookings = bookings
        .where(
          (b) =>
              b.status != 'cancelled' &&
              b.status != 'rejected' &&
              b.status != 'no_show',
        )
        .toList();

    final rangeDays = _timeRange == '7D' ? 7 : (_timeRange == '30D' ? 30 : 90);
    final now = DateTime.now();
    final periodStart = now.subtract(Duration(days: rangeDays));
    final priorStart = periodStart.subtract(Duration(days: rangeDays));

    DateTime bookingDateOf(Booking b) =>
        b.startTime ?? b.dateFrom ?? b.createdAt;

    double grossRevenue = payments
        .where((p) => p.paymentStatus != 'refunded')
        .fold<double>(0.0, (sum, p) => sum + p.grossAmount);

    if (grossRevenue <= 0) {
      grossRevenue = activeBookings.fold<double>(
        0.0,
        (sum, b) => sum + b.totalPrice,
      );
    }

    final currentPeriodRev = activeBookings
        .where((b) => !bookingDateOf(b).isBefore(periodStart))
        .fold<double>(0.0, (sum, b) => sum + b.totalPrice);
    final priorPeriodRev = activeBookings
        .where(
          (b) =>
              !bookingDateOf(b).isBefore(priorStart) &&
              bookingDateOf(b).isBefore(periodStart),
        )
        .fold<double>(0.0, (sum, b) => sum + b.totalPrice);

    final String growthSubtitle;
    if (priorPeriodRev > 0) {
      final deltaPct =
          ((currentPeriodRev - priorPeriodRev) / priorPeriodRev) * 100.0;
      final sign = deltaPct >= 0 ? '+' : '';
      growthSubtitle =
          '$sign${deltaPct.toStringAsFixed(1)}% vs prior $_timeRange';
    } else if (currentPeriodRev > 0) {
      growthSubtitle = 'Active in $_timeRange (vs prior $_timeRange)';
    } else {
      growthSubtitle = '0.0% vs prior $_timeRange';
    }

    final totalAppointmentsCount = activeBookings.length;
    final avgTicket = totalAppointmentsCount > 0
        ? (grossRevenue / totalAppointmentsCount)
        : 0.0;

    // final servicesList = servicesAsync.value ?? <ServiceItem>[];
    // final staffList = staffAsync.value ?? <BusinessStaff>[];
    // Gene - Nov, 7, 2026: Use valueOrNull instead of value to safely handle error states
    final servicesList = servicesAsync.valueOrNull ?? <ServiceItem>[];
    final staffList = staffAsync.valueOrNull ?? <BusinessStaff>[];
    // Gene - Nov, 22, 2026: Resolve DB-driven currency and industry terminology from Business ui_config
    final currencyCode = widget.business.currency;
    final clientLabel = widget.business.clientLabel;
    final bookingLabel = widget.business.bookingLabel;
    final resourceLabel = widget.business.resourceLabel;

    // Gene - December, 2, 2026: Compute real chart datasets & derive occupancy + peak hour from actual bookings (#15)
    final staffCapacityPerDay = math.max(staffList.length, 1) * 8;
    final totalCapacitySlots = staffCapacityPerDay * rangeDays;
    final periodBookingCount = activeBookings
        .where((b) => !bookingDateOf(b).isBefore(periodStart))
        .length;
    final occupancyRate = totalCapacitySlots > 0
        ? ((periodBookingCount / totalCapacitySlots) * 100.0).clamp(0.0, 100.0)
        : 0.0;

    final trendData = _buildTrendData(activeBookings);
    final serviceDonutData = _buildServiceDonutData(
      servicesList,
      activeBookings,
      accent,
    );
    final hourlyData = _buildHourlyData(activeBookings);
    final peakHourEntry = hourlyData
        .where((h) => h.count > 0)
        .fold<HourlyLoadItem?>(
          null,
          (best, item) =>
              (best == null || item.count > best.count) ? item : best,
        );
    final peakRushSubtitle = peakHourEntry != null
        ? 'Peak rush: ${peakHourEntry.hourLabel}'
        : 'No rush hour yet';
    final staffUtilizationData = _buildStaffUtilization(
      staffList,
      activeBookings,
      resourceLabel: resourceLabel,
    );

    // Gene - Nov, 14, 2026: Adjust outer padding for compact mobile viewports (<360px)
    final viewportWidth = MediaQuery.sizeOf(context).width;
    return SingleChildScrollView(
      padding: EdgeInsets.all(viewportWidth < 360 ? 16 : 24),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          // 1. Executive Web Header with Date Range Filter Controls
          LayoutBuilder(
            builder: (context, constraints) {
              final isNarrow = constraints.maxWidth < 650;
              final headerContent = Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    '${widget.business.name} Executive Dashboard',
                    style: TextStyle(
                      fontSize: 24,
                      fontWeight: FontWeight.w800,
                      color: textPrimary,
                    ),
                  ),
                  const SizedBox(height: 4),
                  Wrap(
                    crossAxisAlignment: WrapCrossAlignment.center,
                    spacing: 8,
                    runSpacing: 4,
                    children: [
                      Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 8,
                          vertical: 3,
                        ),
                        decoration: BoxDecoration(
                          color: accent.withValues(alpha: 0.12),
                          borderRadius: BorderRadius.circular(6),
                        ),
                        child: Text(
                          'Model: ${widget.business.bookingModel.displayName}',
                          style: TextStyle(
                            fontSize: 12,
                            fontWeight: FontWeight.w700,
                            color: accent,
                          ),
                        ),
                      ),
                      Text(
                        'Web Analytics • Live Performance',
                        style: TextStyle(fontSize: 12, color: textSecondary),
                      ),
                    ],
                  ),
                ],
              );

              final timeSelector = Container(
                padding: const EdgeInsets.all(4),
                decoration: BoxDecoration(
                  color: isDark
                      ? Colors.white.withValues(alpha: 0.06)
                      : Colors.black.withValues(alpha: 0.05),
                  borderRadius: BorderRadius.circular(12),
                ),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    _buildTimeFilterPill('7D', 'Last 7 Days', accent, isDark),
                    _buildTimeFilterPill('30D', 'Last 30 Days', accent, isDark),
                    _buildTimeFilterPill('90D', 'This Quarter', accent, isDark),
                  ],
                ),
              );

              if (isNarrow) {
                return Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    headerContent,
                    const SizedBox(height: 12),
                    timeSelector,
                  ],
                );
              }

              return Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Expanded(child: headerContent),
                  const SizedBox(width: 12),
                  timeSelector,
                ],
              );
            },
          ),
          // Gene - Dec, 25, 2026: auto-surface My Day workspace for staff and provide a toggle chip for owner-practitioners
          Builder(
            builder: (context) {
              final currentUser = ref.watch(authProvider).user;
              final isStaffRole = currentUser?.isStaff ?? false;
              final matchedStaff =
                  staffList
                      .where(
                        (s) =>
                            (currentUser != null &&
                                s.userId == currentUser.id) ||
                            (currentUser != null &&
                                s.name.toLowerCase() ==
                                    currentUser.fullName.toLowerCase()),
                      )
                      .firstOrNull ??
                  staffList.firstOrNull;
              if (matchedStaff == null) return const SizedBox.shrink();
              final blockouts = ref.watch(
                businessBlockoutsProvider(widget.business.id),
              );
              return Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  if (!isStaffRole) ...[
                    const SizedBox(height: 14),
                    Wrap(
                      spacing: 10,
                      runSpacing: 8,
                      children: [
                        NeumorphicChip(
                          label: 'Executive View',
                          isSelected: !_showMyDay,
                          onTap: () => setState(() => _showMyDay = false),
                        ),
                        NeumorphicChip(
                          label: 'My Day',
                          isSelected: _showMyDay,
                          onTap: () => setState(() => _showMyDay = true),
                        ),
                      ],
                    ),
                  ],
                  if (isStaffRole || _showMyDay) ...[
                    const SizedBox(height: 16),
                    StaffMyDayPanel(
                      business: widget.business,
                      staff: matchedStaff,
                      bookings: bookings,
                      blockouts: blockouts,
                      onOpenChat: (b) => BookingChatSheet.show(context, b),
                    ),
                  ],
                ],
              );
            },
          ),
          const SizedBox(height: 24),

          // 2. High-Level KPI Summary Cards
          // Gene - Nov, 14, 2026: Scale KPI grid geometry with textScaler (1/2/4 cols) and use WCAG AA accent tokens
          LayoutBuilder(
            builder: (context, constraints) {
              final isWide = constraints.maxWidth > 700;
              final textScale = MediaQuery.textScalerOf(context)
                  .scale(1.0)
                  .clamp(1.0, 2.0);
              final useSingleColumn =
                  !isWide && constraints.maxWidth < 310 && textScale >= 1.3;
              final crossAxisCount = isWide ? 4 : (useSingleColumn ? 1 : 2);
              final childAspectRatio = isWide
                  ? (1.4 / textScale)
                  : (useSingleColumn
                        ? (2.3 / textScale)
                        : (1.10 / math.pow(textScale, 1.15)));
              return GridView.count(
                crossAxisCount: crossAxisCount,
                crossAxisSpacing: isWide ? 16 : 12,
                mainAxisSpacing: isWide ? 16 : 12,
                shrinkWrap: true,
                physics: const NeverScrollableScrollPhysics(),
                childAspectRatio: childAspectRatio,
                children: [
                  KpiMetricCard(
                    label: 'Gross Revenue',
                    // value: '\$${NumberFormat('#,##0').format(grossRevenue)}',
                    // Gene - Nov, 22, 2026: Format KPI currency dynamically from Business currency
                    value:
                        '${PlatformConfig.symbolFor(currencyCode)}${NumberFormat('#,##0').format(grossRevenue)}',
                    icon: Icons.attach_money_rounded,
                    accentColor: accent,
                    // subtitle: '+14.2% vs prior $_timeRange',
                    // Gene - December, 2, 2026: Use computed period-over-period growth subtitle (#15)
                    subtitle: growthSubtitle,
                  ),
                  KpiMetricCard(
                    // label: 'Total Appointments',
                    // Gene - Nov, 22, 2026: Derive KPI label dynamically from Business bookingLabel
                    label: 'Total ${bookingLabel}s',
                    value: '$totalAppointmentsCount',
                    icon: Icons.calendar_today_rounded,
                    accentColor: isDark
                        ? NeumorphicColors.cyanLight
                        : NeumorphicColors.cyanAccent,
                    subtitle: '${confirmedBookings.length} upcoming scheduled',
                  ),
                  KpiMetricCard(
                    // label: 'Bay / Chair Occupancy',
                    // Gene - Nov, 22, 2026: Industry-neutral resource utilization KPI title
                    label: 'Resource Utilization',
                    value: '${occupancyRate.toStringAsFixed(1)}%',
                    icon: Icons.speed_rounded,
                    accentColor: NeumorphicColors.warningFor(isDark),
                    // subtitle: 'Peak rush: 2:00 PM',
                    // Gene - December, 2, 2026: Derive peak rush hour dynamically from real hourly load (#15)
                    subtitle: peakRushSubtitle,
                  ),
                  KpiMetricCard(
                    label: 'Average Ticket Value',
                    // value: '\$${avgTicket.toStringAsFixed(0)}',
                    // Gene - Nov, 22, 2026: Format average ticket value with Business currency
                    value: PlatformConfig.formatCurrency(
                      avgTicket,
                      currencyCode: currencyCode,
                      decimals: 0,
                    ),
                    icon: Icons.receipt_long_rounded,
                    accentColor: NeumorphicColors.warningFor(isDark),
                    subtitle:
                        '${widget.business.ratingAvg.toStringAsFixed(1)} ★ (${widget.business.ratingCount} reviews)',
                  ),
                ],
              );
            },
          ),
          const SizedBox(height: 28),

          // 3. Web Charts Grid (Responsive 2-Column on Desktop / Single-Column on Mobile)
          LayoutBuilder(
            builder: (context, constraints) {
              final isDesktop = constraints.maxWidth >= 950;
              // Gene - Dec, 3, 2026: pass dynamic business currency symbol into overview charts
              final chartCurrencySymbol = PlatformConfig.symbolFor(
                currencyCode,
              );

              if (isDesktop) {
                return Column(
                  children: [
                    // Row 1: Revenue Velocity (60%) + Service Donut Breakdown (40%)
                    Row(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Expanded(
                          flex: 3,
                          child: RevenueTrendChart(
                            dataPoints: trendData,
                            timeRangeLabel: _timeRange,
                            currencySymbol: chartCurrencySymbol,
                            onTimeRangeChanged: (r) =>
                                setState(() => _timeRange = r),
                          ),
                        ),
                        const SizedBox(width: 20),
                        Expanded(
                          flex: 2,
                          child: ServiceDonutChart(
                            items: serviceDonutData,
                            title: 'Service Revenue Share',
                            currencySymbol: chartCurrencySymbol,
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 20),

                    // Row 2: Peak Hours Distribution (50%) + Staff/Resource Utilization (50%)
                    Row(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Expanded(
                          flex: 1,
                          child: PeakHoursBarChart(hourlyData: hourlyData),
                        ),
                        const SizedBox(width: 20),
                        Expanded(
                          flex: 1,
                          child: StaffUtilizationChart(
                            staffList: staffUtilizationData,
                            currencySymbol: chartCurrencySymbol,
                          ),
                        ),
                      ],
                    ),
                  ],
                );
              }

              // Narrow / Mobile Web Layout: Vertical Stack
              return Column(
                children: [
                  RevenueTrendChart(
                    dataPoints: trendData,
                    timeRangeLabel: _timeRange,
                    currencySymbol: chartCurrencySymbol,
                    onTimeRangeChanged: (r) => setState(() => _timeRange = r),
                  ),
                  const SizedBox(height: 16),
                  ServiceDonutChart(
                    items: serviceDonutData,
                    title: 'Service Revenue Share',
                    currencySymbol: chartCurrencySymbol,
                  ),
                  const SizedBox(height: 16),
                  PeakHoursBarChart(hourlyData: hourlyData),
                  const SizedBox(height: 16),
                  StaffUtilizationChart(
                    staffList: staffUtilizationData,
                    currencySymbol: chartCurrencySymbol,
                  ),
                ],
              );
            },
          ),
          const SizedBox(height: 32),

          // 4. Pending Requests Queue
          if (pendingBookings.isNotEmpty) ...[
            Text(
              'Pending Booking Approvals',
              style: TextStyle(
                fontSize: 18,
                fontWeight: FontWeight.w700,
                color: textPrimary,
              ),
            ),
            const SizedBox(height: 12),
            ...pendingBookings.map((b) {
              return Padding(
                padding: const EdgeInsets.only(bottom: 12),
                child: NeumorphicContainer(
                  borderRadius: 18.0,
                  padding: const EdgeInsets.all(16),
                  child: Row(
                    children: [
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              // b.clientName ?? 'Patient / Guest',
                              // Gene - Nov, 22, 2026: Dynamic client terminology from Business ui_config
                              b.clientName ?? clientLabel,
                              style: const TextStyle(
                                fontSize: 15,
                                fontWeight: FontWeight.w700,
                              ),
                            ),
                            const SizedBox(height: 4),
                            Text(
                              // '${b.serviceName ?? 'Service'} • ${b.formattedSchedule}',
                              '${b.serviceName ?? widget.business.serviceLabel} • ${b.formattedSchedule}',
                              maxLines: 2,
                              overflow: TextOverflow.ellipsis,
                              style: TextStyle(
                                fontSize: 13,
                                color: isDark ? Colors.white70 : Colors.black87,
                              ),
                            ),
                            if (b.clientNotes != null) ...[
                              const SizedBox(height: 4),
                              Text(
                                'Note: "${b.clientNotes}"',
                                style: TextStyle(
                                  fontSize: 12,
                                  fontStyle: FontStyle.italic,
                                  color: accent,
                                ),
                              ),
                            ],
                          ],
                        ),
                      ),
                      const SizedBox(width: 12),
                      // Gene - Nov, 14, 2026: Use WCAG AA errorFor token and >= 48dp button height on pending booking actions
                      Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          IconButton(
                            icon: Icon(
                              Icons.cancel_outlined,
                              color: NeumorphicColors.errorFor(isDark),
                            ),
                            tooltip: 'Reject',
                            onPressed: () {
                              ref
                                  .read(bookingsProvider.notifier)
                                  .updateBookingStatus(b.id, 'rejected');
                            },
                          ),
                          const SizedBox(width: 6),
                          NeumorphicButton(
                            height: 48,
                            isPrimary: true,
                            padding: const EdgeInsets.symmetric(horizontal: 14),
                            onPressed: () {
                              ref
                                  .read(bookingsProvider.notifier)
                                  .updateBookingStatus(b.id, 'confirmed');
                            },
                            child: const Text(
                              'Confirm',
                              style: TextStyle(fontSize: 13),
                            ),
                          ),
                        ],
                      ),
                    ],
                  ),
                ),
              );
            }),
            const SizedBox(height: 28),
          ],

          // 5. Confirmed & Upcoming Appointments
          Text(
            "Upcoming Appointments & Bookings",
            style: TextStyle(
              fontSize: 18,
              fontWeight: FontWeight.w700,
              color: textPrimary,
            ),
          ),
          const SizedBox(height: 12),
          if (confirmedBookings.isEmpty) ...[
            Padding(
              padding: const EdgeInsets.symmetric(vertical: 24),
              child: Center(
                // Gene - Nov, 14, 2026: Upgrade empty state text to WCAG AA muted token
                child: Text(
                  'No active upcoming appointments scheduled.',
                  style: TextStyle(
                    color: isDark
                        ? NeumorphicColors.darkTextMuted
                        : NeumorphicColors.lightTextMuted,
                  ),
                ),
              ),
            ),
          ] else ...[
            ...confirmedBookings.map((b) {
              return Padding(
                padding: const EdgeInsets.only(bottom: 12),
                child: NeumorphicContainer(
                  borderRadius: 18.0,
                  padding: const EdgeInsets.all(16),
                  /*
                  // Gene - Nov 06, 2026: Horizontal Row compressed StatusBadge below 20px at 320px @ 1.5x
                  child: Row(
                    children: [
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Wrap(
                              crossAxisAlignment: WrapCrossAlignment.center,
                              spacing: 8,
                              runSpacing: 4,
                              children: [
                                Text(
                                  b.clientName ?? 'Patient',
                                  style: const TextStyle(fontSize: 15, fontWeight: FontWeight.w700),
                                ),
                                StatusBadge(status: b.status),
                              ],
                            ),
                            const SizedBox(height: 4),
                            Text(
                              '${b.serviceName ?? 'Service'} • ${b.formattedSchedule}',
                              maxLines: 2,
                              overflow: TextOverflow.ellipsis,
                              style: TextStyle(fontSize: 13, color: isDark ? Colors.white70 : Colors.black87),
                            ),
                            if (b.staffName != null) ...[
                              const SizedBox(height: 2),
                              Text('With: ${b.staffName}', style: TextStyle(fontSize: 12, color: accent)),
                            ],
                          ],
                        ),
                      ),
                      Text(
                        '\$${b.totalPrice.toStringAsFixed(2)}',
                        style: TextStyle(fontSize: 15, fontWeight: FontWeight.w800, color: accent),
                      ),
                      const SizedBox(width: 8),
                      PopupMenuButton<String>(
                        icon: const Icon(Icons.more_vert, size: 20),
                        onSelected: (val) {
                          if (val == 'complete') {
                            ref.read(bookingsProvider.notifier).updateBookingStatus(b.id, 'completed');
                          } else if (val == 'cancel') {
                            ref.read(bookingsProvider.notifier).updateBookingStatus(b.id, 'cancelled');
                          }
                        },
                        itemBuilder: (context) => [
                          const PopupMenuItem(value: 'complete', child: Text('Mark as Completed')),
                          const PopupMenuItem(value: 'cancel', child: Text('Cancel Appointment')),
                        ],
                      ),
                    ],
                  ),
                  */
                  // Gene - Nov, 14, 2026: Stack appointment card footer on narrow scaled widths and add accessible tooltip to PopupMenuButton
                  child: LayoutBuilder(
                    builder: (context, constraints) {
                      final textScale = MediaQuery.textScalerOf(context)
                          .scale(1.0);
                      final stackFooter =
                          constraints.maxWidth < 320 * textScale;
                      final infoColumn = Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Wrap(
                            crossAxisAlignment: WrapCrossAlignment.center,
                            spacing: 8,
                            runSpacing: 4,
                            children: [
                              Text(
                                // b.clientName ?? 'Patient',
                                // Gene - Nov, 22, 2026: Dynamic client terminology from Business ui_config
                                b.clientName ?? clientLabel,
                                style: const TextStyle(
                                  fontSize: 15,
                                  fontWeight: FontWeight.w700,
                                ),
                              ),
                              StatusBadge(status: b.status),
                            ],
                          ),
                          const SizedBox(height: 4),
                          Text(
                            // '${b.serviceName ?? 'Service'} • ${b.formattedSchedule}',
                            '${b.serviceName ?? widget.business.serviceLabel} • ${b.formattedSchedule}',
                            maxLines: 2,
                            overflow: TextOverflow.ellipsis,
                            style: TextStyle(
                              fontSize: 13,
                              color: isDark
                                  ? NeumorphicColors.darkTextSecondary
                                  : NeumorphicColors.lightTextSecondary,
                            ),
                          ),
                          if (b.staffName != null) ...[
                            const SizedBox(height: 2),
                            Text(
                              'With: ${b.staffName}',
                              style: TextStyle(fontSize: 12, color: accent),
                            ),
                          ],
                        ],
                      );
                      final priceText = Text(
                        // '\$${b.totalPrice.toStringAsFixed(2)}',
                        // PlatformConfig.formatCurrency(b.totalPrice, currencyCode: b.currency ?? currencyCode),
                        // Gene - Nov, 22, 2026: Format booking total dynamically with non-null currency fallback
                        PlatformConfig.formatCurrency(
                          b.totalPrice,
                          currencyCode: b.currency.isNotEmpty
                              ? b.currency
                              : currencyCode,
                        ),
                        style: TextStyle(
                          fontSize: 15,
                          fontWeight: FontWeight.w800,
                          color: accent,
                        ),
                      );
                      final optionsMenu = PopupMenuButton<String>(
                        tooltip: 'Appointment options',
                        icon: const Icon(Icons.more_vert, size: 20),
                        onSelected: (val) {
                          if (val == 'complete') {
                            ref
                                .read(bookingsProvider.notifier)
                                .updateBookingStatus(b.id, 'completed');
                          } else if (val == 'cancel') {
                            ref
                                .read(bookingsProvider.notifier)
                                .updateBookingStatus(b.id, 'cancelled');
                          }
                        },
                        itemBuilder: (context) => [
                          const PopupMenuItem(
                            value: 'complete',
                            child: Text('Mark as Completed'),
                          ),
                          // const PopupMenuItem(value: 'cancel', child: Text('Cancel Appointment')),
                          // Gene - Nov, 22, 2026: Dynamic bookingLabel in cancellation action
                          PopupMenuItem(
                            value: 'cancel',
                            child: Text('Cancel $bookingLabel'),
                          ),
                        ],
                      );

                      if (stackFooter) {
                        return Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            infoColumn,
                            const SizedBox(height: 8),
                            Row(
                              mainAxisAlignment: MainAxisAlignment.spaceBetween,
                              children: [priceText, optionsMenu],
                            ),
                          ],
                        );
                      }

                      return Row(
                        children: [
                          Expanded(child: infoColumn),
                          priceText,
                          const SizedBox(width: 8),
                          optionsMenu,
                        ],
                      );
                    },
                  ),
                ),
              );
            }),
          ],
        ],
      ),
    );
  }

  Widget _buildTimeFilterPill(
    String code,
    String tooltip,
    Color accent,
    bool isDark,
  ) {
    final isSelected = _timeRange == code;
    final textPrimary = isDark
        ? NeumorphicColors.darkTextPrimary
        : NeumorphicColors.lightTextPrimary;
    // Gene - Nov, 14, 2026: Enforce >= 48dp target, button Semantics, and WCAG AA contrast (#FFFFFF on tealPrimary) on active pills
    return Semantics(
      button: true,
      selected: isSelected,
      label: tooltip,
      child: Tooltip(
        message: tooltip,
        child: GestureDetector(
          onTap: () => setState(() => _timeRange = code),
          child: Container(
            constraints: const BoxConstraints(minWidth: 48, minHeight: 48),
            alignment: Alignment.center,
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
            decoration: BoxDecoration(
              // color: isSelected ? accent : Colors.transparent,
              color: isSelected
                  ? NeumorphicColors.tealPrimary
                  : Colors.transparent,
              borderRadius: BorderRadius.circular(10),
              border: isSelected && isDark
                  ? Border.all(
                      color: NeumorphicColors.tealLight.withValues(alpha: 0.7),
                    )
                  : null,
            ),
            child: Text(
              code,
              style: TextStyle(
                fontSize: 12,
                fontWeight: FontWeight.w700,
                color: isSelected ? Colors.white : textPrimary,
              ),
            ),
          ),
        ),
      ),
    );
  }

  // Gene - December, 2, 2026: Real chart aggregations from live bookings/payments with exact year/month/day matching (no fabricated multipliers or hardcoded arrays — #15)
  List<TrendDataPoint> _buildTrendData(List<Booking> bookings) {
    final now = DateTime.now();
    final today = DateTime(now.year, now.month, now.day);

    DateTime effectiveDate(Booking b) {
      final dt = b.startTime ?? b.dateFrom ?? b.createdAt;
      return DateTime(dt.year, dt.month, dt.day);
    }

    if (_timeRange == '7D') {
      final days = List.generate(
        7,
        (i) => today.subtract(Duration(days: 6 - i)),
      );
      return days.map((d) {
        final dayBookings = bookings.where((b) {
          final bd = effectiveDate(b);
          return bd.year == d.year && bd.month == d.month && bd.day == d.day;
        }).toList();
        final actualRev = dayBookings.fold<double>(
          0.0,
          (sum, b) => sum + b.totalPrice,
        );
        return TrendDataPoint(
          date: d,
          label: DateFormat('E').format(d),
          revenue: actualRev,
          bookingCount: dayBookings.length,
        );
      }).toList();
    } else if (_timeRange == '30D') {
      return List.generate(6, (idx) {
        final bucketEnd = today.subtract(Duration(days: (5 - idx) * 5));
        final bucketStart = bucketEnd.subtract(const Duration(days: 4));
        final bucketBookings = bookings.where((b) {
          final bd = effectiveDate(b);
          return !bd.isBefore(bucketStart) && !bd.isAfter(bucketEnd);
        }).toList();
        final rev = bucketBookings.fold<double>(
          0.0,
          (sum, b) => sum + b.totalPrice,
        );
        return TrendDataPoint(
          date: bucketEnd,
          label: 'W${idx + 1}',
          revenue: rev,
          bookingCount: bucketBookings.length,
        );
      });
    } else {
      const labels = ['M-2', 'M-1', 'Current'];
      return List.generate(3, (idx) {
        final bucketEnd = today.subtract(Duration(days: (2 - idx) * 30));
        final bucketStart = bucketEnd.subtract(const Duration(days: 29));
        final bucketBookings = bookings.where((b) {
          final bd = effectiveDate(b);
          return !bd.isBefore(bucketStart) && !bd.isAfter(bucketEnd);
        }).toList();
        final rev = bucketBookings.fold<double>(
          0.0,
          (sum, b) => sum + b.totalPrice,
        );
        return TrendDataPoint(
          date: bucketEnd,
          label: labels[idx],
          revenue: rev,
          bookingCount: bucketBookings.length,
        );
      });
    }
  }

  List<ServiceShareItem> _buildServiceDonutData(
    List<ServiceItem> services,
    List<Booking> bookings,
    Color accent,
  ) {
    final colors = [
      accent,
      NeumorphicColors.cyanAccent,
      NeumorphicColors.warning,
      NeumorphicColors.info,
      NeumorphicColors.success,
    ];

    final serviceNamesById = {for (final s in services) s.id: s.name};
    final revenueByName = <String, double>{};
    final countByName = <String, int>{};

    for (final b in bookings) {
      final name = (b.serviceName != null && b.serviceName!.trim().isNotEmpty)
          ? b.serviceName!.trim()
          : (serviceNamesById[b.serviceId] ?? widget.business.serviceLabel);
      revenueByName[name] = (revenueByName[name] ?? 0.0) + b.totalPrice;
      countByName[name] = (countByName[name] ?? 0) + 1;
    }

    if (revenueByName.isNotEmpty) {
      final sorted = revenueByName.entries.toList()
        ..sort((a, b) => b.value.compareTo(a.value));
      return sorted.take(5).toList().asMap().entries.map((entry) {
        final idx = entry.key;
        final name = entry.value.key;
        return ServiceShareItem(
          name: name,
          amount: entry.value.value,
          count: countByName[name] ?? 0,
          color: colors[idx % colors.length],
        );
      }).toList();
    }

    if (services.isNotEmpty) {
      return services.take(4).toList().asMap().entries.map((entry) {
        return ServiceShareItem(
          name: entry.value.name,
          amount: 0.0,
          count: 0,
          color: colors[entry.key % colors.length],
        );
      }).toList();
    }

    return [
      ServiceShareItem(
        name: 'No ${widget.business.serviceLabel.toLowerCase()} bookings yet',
        amount: 0.0,
        count: 0,
        color: colors[0],
      ),
    ];
  }

  List<HourlyLoadItem> _buildHourlyData(List<Booking> bookings) {
    const buckets = [
      (label: '8 AM', minH: 0, maxH: 9),
      (label: '10 AM', minH: 10, maxH: 11),
      (label: '12 PM', minH: 12, maxH: 13),
      (label: '2 PM', minH: 14, maxH: 15),
      (label: '4 PM', minH: 16, maxH: 17),
      (label: '6 PM', minH: 18, maxH: 23),
    ];

    final counts = <int>[];
    for (final bucket in buckets) {
      final c = bookings.where((b) {
        final dt = b.startTime;
        if (dt == null) return false;
        return dt.hour >= bucket.minH && dt.hour <= bucket.maxH;
      }).length;
      counts.add(c);
    }

    final maxCount = counts.fold<int>(0, (m, c) => c > m ? c : m);
    return List.generate(buckets.length, (i) {
      final count = counts[i];
      final rate = maxCount > 0 ? (count / maxCount).clamp(0.0, 1.0) : 0.0;
      return HourlyLoadItem(
        hourLabel: buckets[i].label,
        count: count,
        capacityRate: rate,
      );
    });
  }

  List<StaffUtilizationData> _buildStaffUtilization(
    List<BusinessStaff> staffList,
    List<Booking> bookings, {
    String resourceLabel = 'Specialist',
  }) {
    if (staffList.isNotEmpty) {
      final rows = staffList.map((staff) {
        final matched = bookings.where((b) {
          if (b.staffId != null && b.staffId == staff.id) return true;
          if (b.staffName != null &&
              b.staffName!.trim().toLowerCase() ==
                  staff.name.trim().toLowerCase()) {
            return true;
          }
          return false;
        }).toList();
        final rev = matched.fold<double>(0.0, (sum, b) => sum + b.totalPrice);
        return (staff: staff, count: matched.length, revenue: rev);
      }).toList()..sort((a, b) => b.revenue.compareTo(a.revenue));

      final maxCount = rows.fold<int>(0, (m, r) => r.count > m ? r.count : m);
      return rows.take(5).map((r) {
        final rate = maxCount > 0 ? (r.count / maxCount).clamp(0.0, 1.0) : 0.0;
        return StaffUtilizationData(
          id: r.staff.id,
          name: r.staff.name,
          role: (r.staff.specialty != null && r.staff.specialty!.isNotEmpty)
              ? r.staff.specialty!
              : resourceLabel,
          completedBookings: r.count,
          revenueGenerated: r.revenue,
          utilizationRate: rate,
        );
      }).toList();
    }

    if (bookings.isNotEmpty) {
      final byStaffName = <String, List<Booking>>{};
      for (final b in bookings) {
        final key = (b.staffName != null && b.staffName!.trim().isNotEmpty)
            ? b.staffName!.trim()
            : 'Unassigned $resourceLabel';
        byStaffName.putIfAbsent(key, () => []).add(b);
      }
      final maxCount = byStaffName.values.fold<int>(
        0,
        (m, list) => list.length > m ? list.length : m,
      );
      return byStaffName.entries.take(5).map((entry) {
        final rev = entry.value.fold<double>(
          0.0,
          (sum, b) => sum + b.totalPrice,
        );
        return StaffUtilizationData(
          id: 'staff-${entry.key.hashCode}',
          name: entry.key,
          role: resourceLabel,
          completedBookings: entry.value.length,
          revenueGenerated: rev,
          utilizationRate: maxCount > 0
              ? (entry.value.length / maxCount).clamp(0.0, 1.0)
              : 0.0,
        );
      }).toList();
    }

    return [
      StaffUtilizationData(
        id: 'staff-none',
        name: 'No $resourceLabel activity yet',
        role: resourceLabel,
        completedBookings: 0,
        revenueGenerated: 0.0,
        utilizationRate: 0.0,
      ),
    ];
  }
}
