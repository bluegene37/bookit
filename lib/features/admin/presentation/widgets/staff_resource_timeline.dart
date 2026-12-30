// Gene - Dec, 25, 2026: multi-staff resource timeline grid and slot reassignment sheet for clinic dispatch
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';

import '../../../../core/theme/neumorphic_colors.dart';
import '../../../../core/utils/app_error_formatter.dart';
import '../../../../core/widgets/status_badge.dart';
import '../../../../models/booking.dart';
import '../../../../models/business.dart';
import '../../../../models/business_staff.dart';
import '../../../../models/staff_blockout.dart';
import '../../../../services/booking_service.dart';

class StaffResourceTimeline extends StatelessWidget {
  final Business business;
  final DateTime selectedDay;
  final List<BusinessStaff> staffList;
  final List<Booking> bookings;
  final List<StaffBlockout> blockouts;
  final void Function(BusinessStaff? staff, DateTime slotStart) onEmptySlotTap;
  final ValueChanged<Booking> onBookingTap;
  final int startHour;
  final int endHour;

  const StaffResourceTimeline({
    super.key,
    required this.business,
    required this.selectedDay,
    required this.staffList,
    required this.bookings,
    required this.blockouts,
    required this.onEmptySlotTap,
    required this.onBookingTap,
    this.startHour = 8,
    this.endHour = 19,
  });

  List<Booking> _activeDayBookings() {
    return bookings.where((b) {
      if (b.status == 'cancelled' || b.status == 'rejected') return false;
      if (b.startTime == null) return false;
      return DateUtils.isSameDay(b.startTime!, selectedDay);
    }).toList();
  }

  bool _bookingOverlapsHour(Booking booking, DateTime slotStart) {
    final start = booking.startTime;
    if (start == null) return false;
    final end = booking.endTime ?? start.add(const Duration(minutes: 60));
    final slotEnd = slotStart.add(const Duration(hours: 1));
    return start.isBefore(slotEnd) && end.isAfter(slotStart);
  }

  bool _blockoutOverlapsHour(StaffBlockout blockout, DateTime slotStart) {
    final slotEnd = slotStart.add(const Duration(hours: 1));
    return blockout.overlapsRange(slotStart, slotEnd);
  }

  /*
  String _initials(String name) {
    final parts = name
        .trim()
        .split(RegExp(r'\s+'))
        .where((p) => p.isNotEmpty)
        .toList();
    if (parts.isEmpty) return '?';
    if (parts.length == 1) return parts.first.substring(0, 1).toUpperCase();
    return '${parts.first[0]}${parts.last[0]}'.toUpperCase();
  }
  */
  // Gene - Dec, 30, 2026: strip titles and clinical suffixes so doctors show real initials (AV/SM) instead of DD
  String _initials(String name) {
    const ignored = {
      'dr',
      'ate',
      'kuya',
      'coach',
      'team',
      'dds',
      'dmd',
      'md',
      'rn',
      'bsn',
      'dpt',
      'rpsy',
      'rgc',
      'lmt',
      'nc',
      'ii',
      'cscs',
      'esq',
      'rdh',
    };
    final cleaned = name
        .replaceAll(',', ' ')
        .replaceAll('.', ' ')
        .trim()
        .split(RegExp(r'\s+'))
        .where((p) => p.isNotEmpty && !ignored.contains(p.toLowerCase()))
        .toList();
    final parts = cleaned.isNotEmpty
        ? cleaned
        : name.trim().split(RegExp(r'\s+')).where((p) => p.isNotEmpty).toList();
    if (parts.isEmpty) return '?';
    if (parts.length == 1) return parts.first.substring(0, 1).toUpperCase();
    return '${parts.first[0]}${parts.last[0]}'.toUpperCase();
  }

  @override
  Widget build(BuildContext context) {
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
    final borderColor = isDark
        ? Colors.white.withValues(alpha: 0.1)
        : Colors.black.withValues(alpha: 0.08);
    final surface = isDark
        ? NeumorphicColors.darkSurface
        : NeumorphicColors.lightSurface;

    final dayBookings = _activeDayBookings();
    final staffIds = staffList.map((s) => s.id).toSet();
    final unassignedBookings = dayBookings
        .where((b) => b.staffId == null || !staffIds.contains(b.staffId))
        .toList();

    final columns = <BusinessStaff?>[
      ...staffList,
      if (unassignedBookings.isNotEmpty) null,
    ];

    if (columns.isEmpty) {
      return Container(
        width: double.infinity,
        padding: const EdgeInsets.all(20),
        decoration: BoxDecoration(
          color: surface,
          borderRadius: BorderRadius.circular(18),
          border: Border.all(color: borderColor),
        ),
        child: Column(
          children: [
            Icon(Icons.groups_outlined, size: 36, color: accent),
            const SizedBox(height: 8),
            Text(
              'No active ${business.resourceLabel.toLowerCase()}s configured yet',
              textAlign: TextAlign.center,
              style: TextStyle(
                fontSize: 14,
                fontWeight: FontWeight.w700,
                color: textPrimary,
              ),
            ),
            const SizedBox(height: 4),
            Text(
              'Add team members in the Staff tab to schedule side-by-side columns.',
              textAlign: TextAlign.center,
              style: TextStyle(fontSize: 12, color: textSecondary),
            ),
          ],
        ),
      );
    }

    final textScale = MediaQuery.textScalerOf(context)
        .scale(1.0)
        .clamp(1.0, 1.6);
    const double gutterWidth = 72;
    final double columnWidth = 192 * textScale.clamp(1.0, 1.25);
    final double headerHeight = 68 * textScale;
    final double rowHeight = 98 * textScale;
    final hours = [for (int h = startHour; h < endHour; h++) h];

    final grid = SingleChildScrollView(
      scrollDirection: Axis.horizontal,
      child: SizedBox(
        width: gutterWidth + (columns.length * columnWidth),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          mainAxisSize: MainAxisSize.min,
          children: [
            // Column Headers
            Container(
              decoration: BoxDecoration(
                color: isDark ? NeumorphicColors.darkHighlight : Colors.white,
                border: Border(bottom: BorderSide(color: borderColor)),
              ),
              child: Row(
                children: [
                  SizedBox(
                    width: gutterWidth,
                    height: headerHeight,
                    child: Center(
                      child: Text(
                        'Time',
                        style: TextStyle(
                          fontSize: 12,
                          fontWeight: FontWeight.w700,
                          color: textSecondary,
                        ),
                      ),
                    ),
                  ),
                  for (final staff in columns)
                    Container(
                      width: columnWidth,
                      height: headerHeight,
                      padding: const EdgeInsets.symmetric(
                        horizontal: 10,
                        vertical: 8,
                      ),
                      decoration: BoxDecoration(
                        border: Border(left: BorderSide(color: borderColor)),
                      ),
                      child: Row(
                        children: [
                          CircleAvatar(
                            radius: 15,
                            backgroundColor: NeumorphicColors.tealPrimary,
                            child: Text(
                              staff != null ? _initials(staff.name) : '?',
                              style: const TextStyle(
                                fontSize: 11,
                                fontWeight: FontWeight.w700,
                                color: Colors.white,
                              ),
                            ),
                          ),
                          const SizedBox(width: 8),
                          Expanded(
                            child: Column(
                              mainAxisAlignment: MainAxisAlignment.center,
                              crossAxisAlignment: CrossAxisAlignment.start,
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                Text(
                                  staff?.name ?? 'Unassigned',
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: TextStyle(
                                    fontSize: 12.5,
                                    fontWeight: FontWeight.w700,
                                    color: textPrimary,
                                  ),
                                ),
                                Text(
                                  staff?.specialty ?? 'Specialist',
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: TextStyle(
                                    fontSize: 11,
                                    color: textSecondary,
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ],
                      ),
                    ),
                ],
              ),
            ),

            // Hourly Rows
            for (final hour in hours)
              Container(
                decoration: BoxDecoration(
                  border: Border(bottom: BorderSide(color: borderColor)),
                ),
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    SizedBox(
                      width: gutterWidth,
                      height: rowHeight,
                      child: Padding(
                        padding: const EdgeInsets.only(top: 10, right: 8),
                        child: Text(
                          DateFormat('h a').format(
                            DateTime(
                              selectedDay.year,
                              selectedDay.month,
                              selectedDay.day,
                              hour,
                            ),
                          ),
                          textAlign: TextAlign.right,
                          style: TextStyle(
                            fontSize: 11.5,
                            fontWeight: FontWeight.w600,
                            color: textSecondary,
                          ),
                        ),
                      ),
                    ),
                    for (final staff in columns)
                      _buildCell(
                        context: context,
                        staff: staff,
                        hour: hour,
                        columnWidth: columnWidth,
                        rowHeight: rowHeight,
                        dayBookings: dayBookings,
                        staffIds: staffIds,
                        isDark: isDark,
                        accent: accent,
                        textPrimary: textPrimary,
                        textSecondary: textSecondary,
                        borderColor: borderColor,
                      ),
                  ],
                ),
              ),
          ],
        ),
      ),
    );

    return LayoutBuilder(
      builder: (context, constraints) {
        return Container(
          decoration: BoxDecoration(
            color: surface,
            borderRadius: BorderRadius.circular(18),
            border: Border.all(color: borderColor),
          ),
          child: ClipRRect(
            borderRadius: BorderRadius.circular(18),
            child: constraints.hasBoundedHeight
                ? SingleChildScrollView(child: grid)
                : grid,
          ),
        );
      },
    );
  }

  Widget _buildCell({
    required BuildContext context,
    required BusinessStaff? staff,
    required int hour,
    required double columnWidth,
    required double rowHeight,
    required List<Booking> dayBookings,
    required Set<String> staffIds,
    required bool isDark,
    required Color accent,
    required Color textPrimary,
    required Color textSecondary,
    required Color borderColor,
  }) {
    final slotStart = DateTime(
      selectedDay.year,
      selectedDay.month,
      selectedDay.day,
      hour,
    );
    final prevSlotStart = slotStart.subtract(const Duration(hours: 1));

    final matchingBookings = dayBookings.where((b) {
      final matchesColumn = staff != null
          ? b.staffId == staff.id
          : (b.staffId == null || !staffIds.contains(b.staffId));
      return matchesColumn && _bookingOverlapsHour(b, slotStart);
    }).toList();

    if (matchingBookings.isNotEmpty) {
      final booking = matchingBookings.first;
      final isFirstSlot =
          hour == startHour || !_bookingOverlapsHour(booking, prevSlotStart);

      return Container(
        width: columnWidth,
        height: rowHeight,
        padding: const EdgeInsets.all(4),
        decoration: BoxDecoration(
          border: Border(left: BorderSide(color: borderColor)),
        ),
        child: Material(
          color: Colors.transparent,
          child: InkWell(
            onTap: () => onBookingTap(booking),
            borderRadius: BorderRadius.circular(10),
            child: Ink(
              padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 6),
              decoration: BoxDecoration(
                color: accent.withValues(alpha: isDark ? 0.22 : 0.13),
                borderRadius: BorderRadius.circular(10),
                border: Border.all(color: accent.withValues(alpha: 0.45)),
              ),
              child: isFirstSlot
                  ? Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      mainAxisAlignment: MainAxisAlignment.center,
                      children: [
                        Row(
                          children: [
                            Expanded(
                              child: Text(
                                booking.clientName ?? business.clientLabel,
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: TextStyle(
                                  fontSize: 12,
                                  fontWeight: FontWeight.w700,
                                  color: textPrimary,
                                ),
                              ),
                            ),
                            if (matchingBookings.length > 1)
                              Text(
                                '+${matchingBookings.length - 1}',
                                style: TextStyle(
                                  fontSize: 10.5,
                                  fontWeight: FontWeight.w800,
                                  color: accent,
                                ),
                              ),
                          ],
                        ),
                        const SizedBox(height: 2),
                        Text(
                          booking.displayServiceSummary,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(fontSize: 11, color: textSecondary),
                        ),
                        const SizedBox(height: 2),
                        StatusBadge(status: booking.status),
                      ],
                    )
                  : Align(
                      alignment: Alignment.centerLeft,
                      child: Text(
                        'Continued session',
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                          fontSize: 11,
                          fontWeight: FontWeight.w600,
                          color: textSecondary,
                        ),
                      ),
                    ),
            ),
          ),
        ),
      );
    }

    final matchingBlockout = staff == null
        ? null
        : blockouts
              .where(
                (blk) =>
                    blk.appliesTo(staffId: staff.id) &&
                    _blockoutOverlapsHour(blk, slotStart),
              )
              .firstOrNull;

    if (matchingBlockout != null) {
      final isFirstSlot =
          hour == startHour ||
          !_blockoutOverlapsHour(matchingBlockout, prevSlotStart);
      final warnColor = NeumorphicColors.warningFor(isDark);

      return Container(
        width: columnWidth,
        height: rowHeight,
        padding: const EdgeInsets.all(4),
        decoration: BoxDecoration(
          border: Border(left: BorderSide(color: borderColor)),
        ),
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 6),
          decoration: BoxDecoration(
            color: warnColor.withValues(alpha: isDark ? 0.18 : 0.12),
            borderRadius: BorderRadius.circular(10),
            border: Border.all(color: warnColor.withValues(alpha: 0.4)),
          ),
          child: isFirstSlot
              ? Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    Row(
                      children: [
                        Icon(
                          Icons.event_busy_rounded,
                          size: 13,
                          color: warnColor,
                        ),
                        const SizedBox(width: 4),
                        Expanded(
                          child: Text(
                            matchingBlockout.title,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: TextStyle(
                              fontSize: 12,
                              fontWeight: FontWeight.w700,
                              color: textPrimary,
                            ),
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 2),
                    Text(
                      matchingBlockout.typeLabel,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        fontSize: 11,
                        fontWeight: FontWeight.w600,
                        color: warnColor,
                      ),
                    ),
                  ],
                )
              : Align(
                  alignment: Alignment.centerLeft,
                  child: Text(
                    'Unavailable',
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(fontSize: 11, color: textSecondary),
                  ),
                ),
        ),
      );
    }

    final slotKey = Key('timeline_empty_${staff?.id ?? 'unassigned'}_$hour');
    final timeLabel = DateFormat('h:mm a').format(slotStart);
    final staffLabel = staff?.name ?? 'Unassigned';

    return Container(
      width: columnWidth,
      height: rowHeight,
      padding: const EdgeInsets.all(4),
      decoration: BoxDecoration(
        border: Border(left: BorderSide(color: borderColor)),
      ),
      child: Semantics(
        button: true,
        label: 'Book $staffLabel at $timeLabel',
        child: Material(
          color: Colors.transparent,
          child: InkWell(
            key: slotKey,
            onTap: () => onEmptySlotTap(staff, slotStart),
            borderRadius: BorderRadius.circular(10),
            child: Container(
              alignment: Alignment.center,
              decoration: BoxDecoration(
                borderRadius: BorderRadius.circular(10),
                border: Border.all(color: borderColor.withValues(alpha: 0.6)),
              ),
              child: Icon(
                Icons.add_rounded,
                size: 18,
                color: textSecondary.withValues(alpha: 0.6),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class TimelineBookingActionSheet extends ConsumerStatefulWidget {
  final Booking booking;
  final List<BusinessStaff> staffList;
  final VoidCallback onOpenChat;

  const TimelineBookingActionSheet({
    super.key,
    required this.booking,
    required this.staffList,
    required this.onOpenChat,
  });

  static Future<void> show(
    BuildContext context, {
    required Booking booking,
    required List<BusinessStaff> staffList,
    required VoidCallback onOpenChat,
  }) {
    return showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
      ),
      builder: (_) => TimelineBookingActionSheet(
        booking: booking,
        staffList: staffList,
        onOpenChat: onOpenChat,
      ),
    );
  }

  @override
  ConsumerState<TimelineBookingActionSheet> createState() =>
      _TimelineBookingActionSheetState();
}

class _TimelineBookingActionSheetState
    extends ConsumerState<TimelineBookingActionSheet> {
  String? _selectedStaffId;
  late int _selectedHour;
  bool _saving = false;
  String? _errorText;

  @override
  void initState() {
    super.initState();
    _selectedStaffId = widget.booking.staffId;
    _selectedHour = (widget.booking.startTime?.hour ?? 10).clamp(8, 18);
  }

  Future<void> _saveReassignment() async {
    final baseStart = widget.booking.startTime ?? DateTime.now();
    final newStart = DateTime(
      baseStart.year,
      baseStart.month,
      baseStart.day,
      _selectedHour,
      0,
    );
    final chosenStaff = widget.staffList
        .where((s) => s.id == _selectedStaffId)
        .firstOrNull;

    setState(() {
      _saving = true;
      _errorText = null;
    });

    final duration =
        (widget.booking.startTime != null && widget.booking.endTime != null)
        ? widget.booking.endTime!.difference(widget.booking.startTime!)
        : const Duration(minutes: 60);
    final newEnd = newStart.add(duration);

    try {
      await ref
          .read(bookingsProvider.notifier)
          .reassignBookingSlot(
            bookingId: widget.booking.id,
            newStaffId: chosenStaff?.id,
            newStaffName: chosenStaff?.name,
            newStartTime: newStart,
            newEndTime: newEnd,
          );
      if (!mounted) return;
      Navigator.of(context).pop();
      ScaffoldMessenger.maybeOf(context)?.showSnackBar(
        const SnackBar(
          content: Text('Booking reassigned on the schedule.'),
          backgroundColor: NeumorphicColors.tealPrimary,
        ),
      );
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _saving = false;
        _errorText = AppErrorFormatter.format(
          e,
          context: AppErrorContext.booking,
        );
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final textPrimary = isDark
        ? NeumorphicColors.darkTextPrimary
        : NeumorphicColors.lightTextPrimary;
    final textSecondary = isDark
        ? NeumorphicColors.darkTextSecondary
        : NeumorphicColors.lightTextSecondary;
    final accent = isDark
        ? NeumorphicColors.tealLight
        : NeumorphicColors.tealPrimary;

    return Padding(
      padding: EdgeInsets.fromLTRB(
        20,
        16,
        20,
        MediaQuery.viewInsetsOf(context).bottom + 24,
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      widget.booking.clientName ?? 'Scheduled Appointment',
                      style: TextStyle(
                        fontSize: 17,
                        fontWeight: FontWeight.w800,
                        color: textPrimary,
                      ),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      widget.booking.displayServiceSummary,
                      style: TextStyle(fontSize: 13, color: textSecondary),
                    ),
                  ],
                ),
              ),
              StatusBadge(status: widget.booking.status),
            ],
          ),
          const SizedBox(height: 16),
          if (widget.staffList.isNotEmpty) ...[
            DropdownButtonFormField<String?>(
              initialValue:
                  widget.staffList.any((s) => s.id == _selectedStaffId)
                  ? _selectedStaffId
                  : null,
              decoration: const InputDecoration(
                labelText: 'Assigned Practitioner',
                border: OutlineInputBorder(),
              ),
              items: [
                const DropdownMenuItem<String?>(
                  value: null,
                  child: Text('Unassigned'),
                ),
                for (final staff in widget.staffList)
                  DropdownMenuItem<String?>(
                    value: staff.id,
                    child: Text(staff.name),
                  ),
              ],
              onChanged: (val) => setState(() => _selectedStaffId = val),
            ),
            const SizedBox(height: 12),
          ],
          DropdownButtonFormField<int>(
            initialValue: _selectedHour,
            decoration: const InputDecoration(
              labelText: 'Time Slot',
              border: OutlineInputBorder(),
            ),
            items: [
              for (int h = 8; h <= 18; h++)
                DropdownMenuItem<int>(
                  value: h,
                  child: Text(
                    DateFormat('h:mm a').format(DateTime(2027, 1, 1, h)),
                  ),
                ),
            ],
            onChanged: (val) {
              if (val != null) setState(() => _selectedHour = val);
            },
          ),
          if (_errorText != null) ...[
            const SizedBox(height: 10),
            Text(
              _errorText!,
              style: TextStyle(
                fontSize: 12.5,
                fontWeight: FontWeight.w600,
                color: NeumorphicColors.errorFor(isDark),
              ),
            ),
          ],
          const SizedBox(height: 16),
          Wrap(
            spacing: 10,
            runSpacing: 10,
            children: [
              ElevatedButton.icon(
                style: ElevatedButton.styleFrom(
                  backgroundColor: NeumorphicColors.tealPrimary,
                  foregroundColor: Colors.white,
                  minimumSize: const Size(48, 48),
                ),
                onPressed: _saving ? null : _saveReassignment,
                icon: const Icon(Icons.swap_horiz_rounded, size: 18),
                label: Text(_saving ? 'Saving...' : 'Move Slot'),
              ),
              OutlinedButton.icon(
                style: OutlinedButton.styleFrom(
                  foregroundColor: accent,
                  side: BorderSide(color: accent),
                  minimumSize: const Size(48, 48),
                ),
                onPressed: () {
                  Navigator.of(context).pop();
                  widget.onOpenChat();
                },
                icon: const Icon(Icons.chat_bubble_outline_rounded, size: 17),
                label: const Text('Message Client'),
              ),
            ],
          ),
        ],
      ),
    );
  }
}
