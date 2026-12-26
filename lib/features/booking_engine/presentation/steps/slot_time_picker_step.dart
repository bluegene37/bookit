// Gene - Nov, 03, 2026: Step 2A - Time Slot and Doctor picker for appointment-based clinics
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';

import '../../../../core/theme/neumorphic_colors.dart';
import '../../../../core/widgets/neumorphic_container.dart';
import '../../../../core/widgets/neumorphic_chip.dart';
import '../../../../models/business.dart';
import '../../../../models/business_staff.dart';
import '../../../../models/booking.dart';
import '../../../../services/booking_service.dart';
import '../../../../services/supabase_service.dart';
import '../../domain/slot_calculator.dart';
// Gene - Dec, 25, 2026: import blockout, waitlist, and recurring widgets/models for Step 2
import '../../../../models/recurring_series.dart';
import '../../../../models/staff_blockout.dart';
import '../../domain/recurring_schedule_helper.dart';
import '../widgets/recurring_series_picker.dart';
import '../widgets/waitlist_optin_card.dart';
// Gene - Dec, 25, 2026: import explicit clinic-vs-viewer timezone helper and l10n fallback
import '../../../../core/l10n/locale_provider.dart';
import '../../../../core/utils/timezone_display_helper.dart';

/*
class SlotTimePickerStep extends StatelessWidget {
...
}
*/

// Gene - Nov, 22, 2026: Converted to StatefulWidget with live RPC slot fetching, dynamic advanceBookingDays & minNoticeHours bounds, and universal venue messaging
class SlotTimePickerStep extends StatefulWidget {
  final Business business;
  final List<BusinessStaff> staffList;
  final List<Booking> existingBookings;
  final DateTime selectedDate;
  final TimeSlot? selectedSlot;
  final BusinessStaff? selectedStaff;
  final ValueChanged<DateTime> onDateSelected;
  final ValueChanged<TimeSlot> onSlotSelected;
  final ValueChanged<BusinessStaff?> onStaffSelected;
  final int? serviceDurationMinutes;
  // Gene - Dec, 01, 2026: Added optional therapist/provider gender preference filter for home-service wellness
  final String? genderFilter;
  final ValueChanged<String?>? onGenderFilterChanged;
  // Gene - Dec, 25, 2026: optional blockouts, waitlist opt-in callback, and recurring series picker wiring
  final List<StaffBlockout> blockouts;
  final String? primaryServiceName;
  final Future<void> Function(String preferredWindow, String note)?
  onJoinWaitlist;
  final RecurringFrequency recurringFrequency;
  final int recurringCount;
  final ValueChanged<RecurringFrequency>? onRecurringFrequencyChanged;
  final ValueChanged<int>? onRecurringCountChanged;

  // Gene - Dec, 01, 2026: Extended constructor with genderFilter and onGenderFilterChanged
  // Gene - Dec, 25, 2026: extended constructor with blockouts, waitlist, and recurring callbacks
  const SlotTimePickerStep({
    super.key,
    required this.business,
    required this.staffList,
    required this.existingBookings,
    required this.selectedDate,
    required this.selectedSlot,
    required this.selectedStaff,
    required this.onDateSelected,
    required this.onSlotSelected,
    required this.onStaffSelected,
    this.serviceDurationMinutes,
    this.genderFilter,
    this.onGenderFilterChanged,
    this.blockouts = const [],
    this.primaryServiceName,
    this.onJoinWaitlist,
    this.recurringFrequency = RecurringFrequency.none,
    this.recurringCount = 4,
    this.onRecurringFrequencyChanged,
    this.onRecurringCountChanged,
  });

  @override
  State<SlotTimePickerStep> createState() => _SlotTimePickerStepState();
}

class _SlotTimePickerStepState extends State<SlotTimePickerStep> {
  List<TimeSlot>? _liveSlots;
  bool _loadingLiveSlots = false;
  // Gene - December, 2, 2026: Monotonic request counter to discard stale out-of-order RPC responses on rapid date clicks (#16)
  int _fetchSeq = 0;
  // Gene - Dec, 25, 2026: allow expanding waitlist opt-in even when some slots remain open
  bool _showWaitlistForm = false;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) => _maybeLoadLiveSlots());
  }

  @override
  void didUpdateWidget(covariant SlotTimePickerStep oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.business.id != widget.business.id ||
        !DateUtils.isSameDay(oldWidget.selectedDate, widget.selectedDate) ||
        oldWidget.selectedStaff?.id != widget.selectedStaff?.id ||
        oldWidget.serviceDurationMinutes != widget.serviceDurationMinutes) {
      _maybeLoadLiveSlots();
    }
  }

  Future<void> _maybeLoadLiveSlots() async {
    if (SupabaseService.client == null) return;
    final seq = ++_fetchSeq;
    setState(() {
      _loadingLiveSlots = true;
      _liveSlots = null;
    });
    try {
      final container = ProviderScope.containerOf(context, listen: false);
      final slots = await container
          .read(bookingsProvider.notifier)
          .fetchAvailableSlots(
            business: widget.business,
            date: widget.selectedDate,
            customDurationMinutes: widget.serviceDurationMinutes,
            filterStaffId: widget.selectedStaff?.id,
            staffMember: widget.selectedStaff,
          );
      if (mounted && seq == _fetchSeq) {
        setState(() {
          _liveSlots = slots;
          _loadingLiveSlots = false;
        });
      }
    } catch (_) {
      if (mounted && seq == _fetchSeq) {
        setState(() {
          _liveSlots = null;
          _loadingLiveSlots = false;
        });
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final accent = isDark
        ? NeumorphicColors.tealLight
        : NeumorphicColors.tealPrimary;
    final business = widget.business;
    // Gene - Dec, 01, 2026: Apply optional provider gender filter when enabled on business ui_config
    final staffList =
        (widget.genderFilter != null && widget.genderFilter!.isNotEmpty)
        ? widget.staffList
              .where(
                (st) =>
                    (st.gender?.toLowerCase() ?? '') ==
                    widget.genderFilter!.toLowerCase(),
              )
              .toList()
        : widget.staffList;
    final selectedDate = widget.selectedDate;
    final selectedSlot = widget.selectedSlot;
    final selectedStaff = widget.selectedStaff;

    final minNoticeCutoff = DateTime.now().add(
      Duration(hours: business.minNoticeHours),
    );
    final firstSelectableDay = DateTime(
      minNoticeCutoff.year,
      minNoticeCutoff.month,
      minNoticeCutoff.day,
    );
    final advanceDays = business.advanceBookingDays;

    final rawSlots =
        _liveSlots ??
        SlotCalculator.calculateAvailableSlots(
          business: business,
          date: selectedDate,
          existingBookings: widget.existingBookings,
          customDurationMinutes: widget.serviceDurationMinutes,
          filterStaffId: selectedStaff?.id,
          staffMember: selectedStaff,
          // Gene - Dec, 25, 2026: enforce staff PTO and clinic-wide blockouts in local slot calculation
          blockouts: widget.blockouts,
          activeStaffCount: staffList.isNotEmpty ? staffList.length : 1,
        );

    final availableSlots = rawSlots
        .where((s) => !s.startTime.isBefore(minNoticeCutoff))
        .toList();
    final openSlotsCount = availableSlots.where((s) => s.isAvailable).length;
    final dayBlockouts = widget.blockouts
        .where(
          (b) =>
              b.businessId == business.id &&
              b.overlapsDate(selectedDate) &&
              b.appliesTo(staffId: selectedStaff?.id),
        )
        .toList();
    final recurringPreviews =
        (selectedSlot != null &&
            widget.recurringFrequency != RecurringFrequency.none)
        ? RecurringScheduleHelper.previewOccurrences(
            business: business,
            firstStart: selectedSlot.startTime,
            durationMinutes:
                widget.serviceDurationMinutes ?? business.slotIntervalMinutes,
            frequency: widget.recurringFrequency,
            occurrenceCount: widget.recurringCount,
            existingBookings: widget.existingBookings,
            filterStaffId: selectedStaff?.id,
            staffMember: selectedStaff,
            blockouts: widget.blockouts,
            activeStaffCount: staffList.isNotEmpty ? staffList.length : 1,
          )
        : const <RecurringOccurrencePreview>[];

    return SingleChildScrollView(
      padding: const EdgeInsets.symmetric(vertical: 8),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          /*
          // Gene - Nov, 03, 2026: Hardcoded staff selector
          if (staffList.isNotEmpty) ...[
            Text(
              'Select Specialist or Doctor',
              style: TextStyle(
                fontSize: 15,
                fontWeight: FontWeight.w700,
                color: isDark ? NeumorphicColors.darkTextPrimary : NeumorphicColors.lightTextPrimary,
              ),
            ),
            const SizedBox(height: 12),
            SizedBox(
              height: 48,
              child: ListView(
                scrollDirection: Axis.horizontal,
                children: [
                  NeumorphicChip(
                    label: 'Any Specialist',
                    isSelected: selectedStaff == null,
                    onTap: () => onStaffSelected(null),
                  ),
                  const SizedBox(width: 10),
                  ...staffList.map((st) {
                    final isSelected = selectedStaff?.id == st.id;
                    return Padding(
                      padding: const EdgeInsets.only(right: 10),
                      child: NeumorphicChip(
                        label: st.name,
                        subtitle: st.specialty,
                        isSelected: isSelected,
                        onTap: () => onStaffSelected(st),
                      ),
                    );
                  }),
                ],
              ),
            ),
            const SizedBox(height: 24),
          ],
          */
          // Gene - Nov, 04, 2026: Dynamic resource selector driven by business template ui_config
          // Gene - Dec, 01, 2026: Added therapist gender filter chips and verified badge/condo-safe staff subtitles
          if (business.showGenderFilter &&
              widget.onGenderFilterChanged != null) ...[
            Text(
              'Therapist Gender Preference',
              style: TextStyle(
                fontSize: 13,
                fontWeight: FontWeight.w700,
                color: isDark
                    ? NeumorphicColors.darkTextPrimary
                    : NeumorphicColors.lightTextPrimary,
              ),
            ),
            const SizedBox(height: 8),
            Wrap(
              spacing: 10,
              runSpacing: 8,
              children: [
                NeumorphicChip(
                  label: 'All Verified',
                  isSelected: widget.genderFilter == null,
                  onTap: () => widget.onGenderFilterChanged!(null),
                ),
                NeumorphicChip(
                  label: 'Female',
                  isSelected: widget.genderFilter == 'female',
                  onTap: () => widget.onGenderFilterChanged!('female'),
                ),
                NeumorphicChip(
                  label: 'Male',
                  isSelected: widget.genderFilter == 'male',
                  onTap: () => widget.onGenderFilterChanged!('male'),
                ),
              ],
            ),
            const SizedBox(height: 18),
          ],
          if (business.showStaffSelection && widget.staffList.isNotEmpty) ...[
            Text(
              'Select ${business.resourceLabel}',
              style: TextStyle(
                fontSize: 15,
                fontWeight: FontWeight.w700,
                color: isDark
                    ? NeumorphicColors.darkTextPrimary
                    : NeumorphicColors.lightTextPrimary,
              ),
            ),
            const SizedBox(height: 12),
            if (staffList.isEmpty)
              Padding(
                padding: const EdgeInsets.only(bottom: 12),
                child: Text(
                  'No ${business.resourceLabel.toLowerCase()} matches this gender filter. Select "All Verified" to view all.',
                  style: TextStyle(
                    fontSize: 12.5,
                    color: isDark
                        ? NeumorphicColors.darkTextSecondary
                        : NeumorphicColors.lightTextSecondary,
                  ),
                ),
              )
            else
              /*
              SizedBox(
                height: 70,
              */
              // Gene - Dec, 25, 2026: scale staff chip strip height with system text scale to prevent clipping at 1.5x-2.0x
              SizedBox(
                height: (76.0 * MediaQuery.textScalerOf(context).scale(1.0))
                    .clamp(76.0, 140.0),
                child: ListView(
                  scrollDirection: Axis.horizontal,
                  children: [
                    NeumorphicChip(
                      label: 'Any ${business.resourceLabel}',
                      isSelected: selectedStaff == null,
                      onTap: () => widget.onStaffSelected(null),
                    ),
                    const SizedBox(width: 10),
                    ...staffList.map((st) {
                      final isSelected = selectedStaff?.id == st.id;
                      final badgeNote = st.isVerified
                          ? (st.isCondoSafe
                                ? 'Verified • Condo-Safe'
                                : (st.verifiedBadges.isNotEmpty
                                      ? 'Verified • ${st.verifiedBadges.first}'
                                      : 'Verified'))
                          : st.specialty;
                      final subtitle =
                          (badgeNote != null &&
                              st.specialty != null &&
                              st.isVerified &&
                              !badgeNote.contains(st.specialty!))
                          ? '$badgeNote • ${st.specialty}'
                          : (badgeNote ?? st.specialty);
                      return Padding(
                        padding: const EdgeInsets.only(right: 10),
                        child: NeumorphicChip(
                          label: st.name,
                          subtitle: subtitle,
                          isSelected: isSelected,
                          onTap: () => widget.onStaffSelected(st),
                        ),
                      );
                    }),
                  ],
                ),
              ),
            const SizedBox(height: 24),
          ],

          // 2. Horizontal Date Selector Strip (advanceBookingDays Window)
          Text(
            'Select Date',
            style: TextStyle(
              fontSize: 15,
              fontWeight: FontWeight.w700,
              color: isDark
                  ? NeumorphicColors.darkTextPrimary
                  : NeumorphicColors.lightTextPrimary,
            ),
          ),
          const SizedBox(height: 12),
          /*
          SizedBox(
            height: 80,
            child: ListView.builder(
              scrollDirection: Axis.horizontal,
              itemCount: advanceDays,
              itemBuilder: (context, index) {
                final date = firstSelectableDay.add(Duration(days: index));
                final isSelected = DateUtils.isSameDay(date, selectedDate);
                final dayOfWeek = DateFormat('EEE').format(date);
                final dayNum = DateFormat('d').format(date);

                return Padding(
                  padding: const EdgeInsets.only(right: 10, bottom: 4),
                  child: GestureDetector(
                    onTap: () => widget.onDateSelected(date),
                    child: NeumorphicContainer(
                      width: 60,
                      borderRadius: 16.0,
                      isInset: isSelected,
                      border: isSelected
                          ? Border.all(color: accent, width: 2)
                          : null,
                      padding: const EdgeInsets.symmetric(vertical: 8),
                      child: Column(
                        mainAxisAlignment: MainAxisAlignment.center,
                        children: [
                          Text(
                            dayOfWeek,
                            style: TextStyle(
                              fontSize: 12,
                              fontWeight: FontWeight.w600,
                              color: isSelected
                                  ? accent
                                  : (isDark ? Colors.white60 : Colors.black54),
                            ),
                          ),
                          const SizedBox(height: 4),
                          Text(
                            dayNum,
                            style: TextStyle(
                              fontSize: 18,
                              fontWeight: FontWeight.w800,
                              color: isSelected
                                  ? accent
                                  : (isDark ? Colors.white : Colors.black87),
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                );
              },
            ),
          ),
          */
          // Gene - Dec, 25, 2026: make date pills keyboard-accessible, scale-safe at 1.5x-2.0x, and AA contrast compliant
          SizedBox(
            height: (84.0 * MediaQuery.textScalerOf(context).scale(1.0)).clamp(
              84.0,
              150.0,
            ),
            child: ListView.builder(
              scrollDirection: Axis.horizontal,
              itemCount: advanceDays,
              itemBuilder: (context, index) {
                final date = firstSelectableDay.add(Duration(days: index));
                final isSelected = DateUtils.isSameDay(date, selectedDate);
                final dayOfWeek = DateFormat('EEE').format(date);
                final dayNum = DateFormat('d').format(date);
                final fullDateLabel = DateFormat('EEEE, MMM d').format(date);

                return Padding(
                  padding: const EdgeInsets.only(right: 10, bottom: 4),
                  child: Semantics(
                    button: true,
                    selected: isSelected,
                    label: fullDateLabel,
                    child: NeumorphicContainer(
                      constraints: const BoxConstraints(
                        minWidth: 60,
                        minHeight: 48,
                      ),
                      borderRadius: 16.0,
                      isInset: isSelected,
                      onTap: () => widget.onDateSelected(date),
                      border: isSelected
                          ? Border.all(color: accent, width: 2)
                          : null,
                      padding: const EdgeInsets.symmetric(
                        horizontal: 12,
                        vertical: 8,
                      ),
                      child: Column(
                        mainAxisAlignment: MainAxisAlignment.center,
                        children: [
                          Text(
                            dayOfWeek,
                            style: TextStyle(
                              fontSize: 12,
                              fontWeight: FontWeight.w600,
                              color: isSelected
                                  ? accent
                                  : (isDark
                                        ? NeumorphicColors.darkTextSecondary
                                        : NeumorphicColors.lightTextSecondary),
                            ),
                          ),
                          const SizedBox(height: 4),
                          Text(
                            dayNum,
                            style: TextStyle(
                              fontSize: 18,
                              fontWeight: FontWeight.w800,
                              color: isSelected
                                  ? accent
                                  : (isDark
                                        ? NeumorphicColors.darkTextPrimary
                                        : NeumorphicColors.lightTextPrimary),
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                );
              },
            ),
          ),
          const SizedBox(height: 24),

          // 3. Time Slots Grid
          /*
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Text(
                'Available Time Slots',
                style: TextStyle(
                  fontSize: 15,
                  fontWeight: FontWeight.w700,
                  color: isDark ? NeumorphicColors.darkTextPrimary : NeumorphicColors.lightTextPrimary,
                ),
              ),
              Text(
                '${availableSlots.where((s) => s.isAvailable).length} slots open',
                style: TextStyle(fontSize: 12, color: accent, fontWeight: FontWeight.w600),
              ),
            ],
          ),
          */
          // Gene - Dec, 01, 2026: Use full-width Wrap for slot header so narrow mobile & 1.5x text scale never overflow
          SizedBox(
            width: double.infinity,
            child: Wrap(
              alignment: WrapAlignment.spaceBetween,
              crossAxisAlignment: WrapCrossAlignment.center,
              spacing: 8,
              runSpacing: 4,
              children: [
                Text(
                  'Available Time Slots',
                  style: TextStyle(
                    fontSize: 15,
                    fontWeight: FontWeight.w700,
                    color: isDark
                        ? NeumorphicColors.darkTextPrimary
                        : NeumorphicColors.lightTextPrimary,
                  ),
                ),
                Text(
                  '$openSlotsCount slots open',
                  style: TextStyle(
                    fontSize: 12,
                    color: accent,
                    fontWeight: FontWeight.w600,
                  ),
                ),
              ],
            ),
          ),
          // Gene - Dec, 25, 2026: show staff PTO or clinic holiday blockout notice when active on selected date
          if (dayBlockouts.isNotEmpty) ...[
            const SizedBox(height: 10),
            Container(
              width: double.infinity,
              padding: const EdgeInsets.all(12),
              decoration: BoxDecoration(
                color: NeumorphicColors.warningFor(isDark)
                    .withValues(alpha: 0.12),
                borderRadius: BorderRadius.circular(12),
                border: Border.all(
                  color: NeumorphicColors.warningFor(isDark)
                      .withValues(alpha: 0.4),
                ),
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    '${dayBlockouts.first.typeLabel}: ${dayBlockouts.first.title} (${dayBlockouts.first.formattedWindow})',
                    style: TextStyle(
                      fontSize: 12.5,
                      fontWeight: FontWeight.w700,
                      color: NeumorphicColors.warningFor(isDark),
                    ),
                  ),
                  if (selectedStaff != null &&
                      !dayBlockouts.first.isClinicWide) ...[
                    const SizedBox(height: 6),
                    TextButton(
                      style: TextButton.styleFrom(
                        padding: EdgeInsets.zero,
                        minimumSize: const Size(48, 36),
                        foregroundColor: accent,
                      ),
                      onPressed: () => widget.onStaffSelected(null),
                      child: const Text('Switch to Any Available Staff'),
                    ),
                  ],
                ],
              ),
            ),
          ],
          const SizedBox(height: 12),

          // Gene - Dec, 25, 2026: show explicit clinic timezone and viewer conversion when offsets differ
          Builder(
            builder: (context) {
              final clinicTz = TimezoneDisplayHelper.resolveForBusiness(
                business,
              );
              final tzNote =
                  context.l10nOrNull?.clinicTimezoneNote(
                    clinicTz.displayWithOffset,
                  ) ??
                  'All times shown in ${clinicTz.displayWithOffset}';
              final selectedConverted = selectedSlot != null
                  ? TimezoneDisplayHelper.formatSlotWithTimezone(
                      selectedSlot.startTime,
                      business: business,
                    )
                  : null;
              return Padding(
                padding: const EdgeInsets.only(bottom: 10),
                child: Row(
                  children: [
                    Icon(Icons.public_rounded, size: 14, color: accent),
                    const SizedBox(width: 6),
                    Expanded(
                      child: Text(
                        selectedConverted != null
                            ? '$tzNote · Selected: $selectedConverted'
                            : tzNote,
                        style: TextStyle(
                          fontSize: 12,
                          fontWeight: FontWeight.w600,
                          color: isDark
                              ? NeumorphicColors.darkTextSecondary
                              : NeumorphicColors.lightTextSecondary,
                        ),
                      ),
                    ),
                  ],
                ),
              );
            },
          ),

          if (_loadingLiveSlots) ...[
            const Padding(
              padding: EdgeInsets.symmetric(vertical: 28),
              child: Center(child: CircularProgressIndicator()),
            ),
          ] else if (availableSlots.isEmpty) ...[
            Padding(
              padding: const EdgeInsets.symmetric(vertical: 24),
              child: Center(
                child: Text(
                  'No available slots on ${DateFormat('EEEE, MMM d').format(selectedDate)}. This ${business.venueLabel.toLowerCase()} may be closed or outside its advance notice window.',
                  textAlign: TextAlign.center,
                  style: TextStyle(
                    color: isDark ? Colors.white54 : Colors.black54,
                  ),
                ),
              ),
            ),
          ] else ...[
            Wrap(
              spacing: 12,
              runSpacing: 12,
              children: availableSlots.map((slot) {
                final isSelected = selectedSlot?.startTime == slot.startTime;

                if (!slot.isAvailable) {
                  return Opacity(
                    opacity: 0.35,
                    child: NeumorphicContainer(
                      borderRadius: 14.0,
                      isInset: true,
                      padding: const EdgeInsets.symmetric(
                        horizontal: 16,
                        vertical: 10,
                      ),
                      child: Text(
                        slot.formattedTime,
                        style: const TextStyle(
                          decoration: TextDecoration.lineThrough,
                          fontSize: 13,
                        ),
                      ),
                    ),
                  );
                }

                /*
                return GestureDetector(
                  onTap: () => widget.onSlotSelected(slot),
                  child: NeumorphicContainer(
                    borderRadius: 14.0,
                    isInset: isSelected,
                    border: isSelected
                        ? Border.all(color: accent, width: 2)
                        : null,
                    padding: const EdgeInsets.symmetric(
                      horizontal: 18,
                      vertical: 12,
                    ),
                    child: Text(
                      slot.formattedTime,
                      style: TextStyle(
                        fontSize: 13,
                        fontWeight: isSelected
                            ? FontWeight.w700
                            : FontWeight.w600,
                        color: isSelected
                            ? accent
                            : (isDark ? Colors.white : Colors.black87),
                      ),
                    ),
                  ),
                );
                */
                // Gene - Dec, 25, 2026: make time slot pills keyboard-focusable with >= 48dp touch height and Semantics
                return Semantics(
                  button: true,
                  selected: isSelected,
                  label: 'Time slot ${slot.formattedTime}',
                  child: NeumorphicContainer(
                    constraints: const BoxConstraints(
                      minWidth: 48,
                      minHeight: 48,
                    ),
                    borderRadius: 14.0,
                    isInset: isSelected,
                    onTap: () => widget.onSlotSelected(slot),
                    border: isSelected
                        ? Border.all(color: accent, width: 2)
                        : null,
                    padding: const EdgeInsets.symmetric(
                      horizontal: 18,
                      vertical: 13,
                    ),
                    child: Text(
                      slot.formattedTime,
                      style: TextStyle(
                        fontSize: 13,
                        fontWeight: isSelected
                            ? FontWeight.w700
                            : FontWeight.w600,
                        color: isSelected
                            ? accent
                            : (isDark
                                  ? NeumorphicColors.darkTextPrimary
                                  : NeumorphicColors.lightTextPrimary),
                      ),
                    ),
                  ),
                );
              }).toList(),
            ),
          ],
          // Gene - Dec, 25, 2026: smart waitlist opt-in when full (or toggleable) and recurring series picker
          if (widget.onJoinWaitlist != null && !_loadingLiveSlots) ...[
            const SizedBox(height: 16),
            if (openSlotsCount == 0 || _showWaitlistForm)
              WaitlistOptInCard(
                preferredDate: selectedDate,
                serviceName: widget.primaryServiceName ?? 'this service',
                onJoin: widget.onJoinWaitlist!,
              )
            else
              Align(
                alignment: Alignment.centerLeft,
                child: TextButton.icon(
                  style: TextButton.styleFrom(
                    foregroundColor: accent,
                    minimumSize: const Size(48, 48),
                  ),
                  icon: const Icon(Icons.hourglass_top_rounded, size: 17),
                  label: const Text('Preferred time full? Join Waitlist'),
                  onPressed: () => setState(() => _showWaitlistForm = true),
                ),
              ),
          ],
          if (widget.onRecurringFrequencyChanged != null &&
              widget.onRecurringCountChanged != null) ...[
            const SizedBox(height: 16),
            RecurringSeriesPicker(
              frequency: widget.recurringFrequency,
              occurrenceCount: widget.recurringCount,
              previews: recurringPreviews,
              onFrequencyChanged: widget.onRecurringFrequencyChanged!,
              onCountChanged: widget.onRecurringCountChanged!,
            ),
          ],
        ],
      ),
    );
  }
}
