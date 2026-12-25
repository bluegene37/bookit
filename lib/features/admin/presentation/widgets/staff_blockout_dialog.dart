// Gene - Dec, 25, 2026: staff PTO / partial-day blockout dialog and clinic holiday blockouts card
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';

import '../../../../core/theme/neumorphic_colors.dart';
import '../../../../core/widgets/neumorphic_chip.dart';
import '../../../../core/widgets/neumorphic_container.dart';
import '../../../../models/business_staff.dart';
import '../../../../models/staff_blockout.dart';
import '../../../../services/auth_service.dart';
import '../../../../services/blockout_service.dart';

class StaffBlockoutDialog extends ConsumerStatefulWidget {
  final String businessId;
  final BusinessStaff? staff; // null = clinic-wide holiday/blockout

  const StaffBlockoutDialog({super.key, required this.businessId, this.staff});

  static Future<void> show(
    BuildContext context, {
    required String businessId,
    BusinessStaff? staff,
  }) {
    return showDialog(
      context: context,
      builder: (_) => Dialog(
        backgroundColor: Colors.transparent,
        insetPadding: const EdgeInsets.all(16),
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 520, maxHeight: 680),
          child: StaffBlockoutDialog(businessId: businessId, staff: staff),
        ),
      ),
    );
  }

  @override
  ConsumerState<StaffBlockoutDialog> createState() =>
      _StaffBlockoutDialogState();
}

class _StaffBlockoutDialogState extends ConsumerState<StaffBlockoutDialog> {
  final TextEditingController _titleCtrl = TextEditingController();
  late String _blockoutType;
  DateTime _selectedDate = DateTime.now().add(const Duration(days: 1));
  TimeOfDay _startTime = const TimeOfDay(hour: 13, minute: 0);
  TimeOfDay _endTime = const TimeOfDay(hour: 17, minute: 0);
  bool _isAllDay = false;
  bool _isSaving = false;
  String? _error;

  @override
  void initState() {
    super.initState();
    _blockoutType = widget.staff == null ? 'holiday' : 'pto';
    _isAllDay = widget.staff == null;
  }

  @override
  void dispose() {
    _titleCtrl.dispose();
    super.dispose();
  }

  Future<void> _pickDate() async {
    final picked = await showDatePicker(
      context: context,
      initialDate: _selectedDate,
      firstDate: DateTime.now().subtract(const Duration(days: 1)),
      lastDate: DateTime.now().add(const Duration(days: 365)),
    );
    if (picked != null && mounted) {
      setState(() => _selectedDate = picked);
    }
  }

  Future<void> _pickTime({required bool isStart}) async {
    final picked = await showTimePicker(
      context: context,
      initialTime: isStart ? _startTime : _endTime,
    );
    if (picked != null && mounted) {
      setState(() {
        if (isStart) {
          _startTime = picked;
        } else {
          _endTime = picked;
        }
      });
    }
  }

  Future<void> _addBlockout() async {
    final title = _titleCtrl.text.trim();
    if (title.isEmpty) {
      setState(() => _error = 'Enter a short label for this blockout.');
      return;
    }

    final start = _isAllDay
        ? DateTime(_selectedDate.year, _selectedDate.month, _selectedDate.day)
        : DateTime(
            _selectedDate.year,
            _selectedDate.month,
            _selectedDate.day,
            _startTime.hour,
            _startTime.minute,
          );
    final end = _isAllDay
        ? start.add(const Duration(days: 1))
        : DateTime(
            _selectedDate.year,
            _selectedDate.month,
            _selectedDate.day,
            _endTime.hour,
            _endTime.minute,
          );

    if (!end.isAfter(start)) {
      setState(() => _error = 'End time must be after start time.');
      return;
    }

    setState(() {
      _isSaving = true;
      _error = null;
    });

    try {
      final user = ref.read(authProvider).user;
      await ref
          .read(blockoutsProvider.notifier)
          .addBlockout(
            StaffBlockout(
              id: '',
              businessId: widget.businessId,
              staffId: widget.staff?.id,
              staffName: widget.staff?.name,
              title: title,
              blockoutType: _blockoutType,
              startTime: start,
              endTime: end,
              isAllDay: _isAllDay,
              createdBy: user?.id,
            ),
          );
      if (!mounted) return;
      _titleCtrl.clear();
      setState(() => _isSaving = false);
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _isSaving = false;
        _error = e.toString();
      });
    }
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
    final bg = isDark
        ? NeumorphicColors.darkCanvas
        : NeumorphicColors.lightCanvas;

    final allBusinessBlockouts = ref.watch(
      businessBlockoutsProvider(widget.businessId),
    );
    final scoped = widget.staff == null
        ? allBusinessBlockouts.where((b) => b.isClinicWide).toList()
        : allBusinessBlockouts
              .where((b) => b.staffId == widget.staff!.id)
              .toList();

    final heading = widget.staff == null
        ? 'Clinic Holidays & Blockouts'
        : 'Time Off: ${widget.staff!.name}';

    const types = [
      ('pto', 'PTO / Leave'),
      ('break', 'Break'),
      ('maintenance', 'Maintenance'),
      ('holiday', 'Holiday'),
    ];

    return Material(
      color: bg,
      borderRadius: BorderRadius.circular(22),
      child: Padding(
        padding: const EdgeInsets.all(20),
        child: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  Icon(Icons.event_busy_rounded, color: accent),
                  const SizedBox(width: 10),
                  Expanded(
                    child: Text(
                      heading,
                      style: TextStyle(
                        fontSize: 17,
                        fontWeight: FontWeight.w800,
                        color: textPrimary,
                      ),
                    ),
                  ),
                  IconButton(
                    tooltip: 'Close',
                    icon: const Icon(Icons.close_rounded),
                    onPressed: () => Navigator.maybePop(context),
                  ),
                ],
              ),
              const SizedBox(height: 12),
              TextField(
                key: const Key('blockout_title_field'),
                controller: _titleCtrl,
                decoration: InputDecoration(
                  labelText: 'Blockout reason or label',
                  hintText: widget.staff == null
                      ? 'e.g. Public Holiday or Deep Cleaning'
                      : 'e.g. Afternoon PTO or Training',
                  border: OutlineInputBorder(
                    borderRadius: BorderRadius.circular(12),
                  ),
                  isDense: true,
                ),
              ),
              const SizedBox(height: 12),
              Wrap(
                spacing: 8,
                runSpacing: 8,
                children: types.map((t) {
                  return NeumorphicChip(
                    label: t.$2,
                    isSelected: _blockoutType == t.$1,
                    onTap: () => setState(() => _blockoutType = t.$1),
                  );
                }).toList(),
              ),
              const SizedBox(height: 12),
              Wrap(
                spacing: 10,
                runSpacing: 8,
                crossAxisAlignment: WrapCrossAlignment.center,
                children: [
                  OutlinedButton.icon(
                    icon: const Icon(Icons.calendar_today_rounded, size: 15),
                    label: Text(
                      DateFormat('EEE, MMM d, y').format(_selectedDate),
                    ),
                    onPressed: _pickDate,
                  ),
                  Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Checkbox(
                        value: _isAllDay,
                        activeColor: NeumorphicColors.tealPrimary,
                        onChanged: (v) =>
                            setState(() => _isAllDay = v ?? false),
                      ),
                      Text(
                        'All day',
                        style: TextStyle(
                          fontSize: 13,
                          fontWeight: FontWeight.w600,
                          color: textPrimary,
                        ),
                      ),
                    ],
                  ),
                ],
              ),
              if (!_isAllDay) ...[
                const SizedBox(height: 8),
                Wrap(
                  spacing: 10,
                  runSpacing: 8,
                  children: [
                    OutlinedButton.icon(
                      icon: const Icon(Icons.schedule_rounded, size: 15),
                      label: Text('Start: ${_startTime.format(context)}'),
                      onPressed: () => _pickTime(isStart: true),
                    ),
                    OutlinedButton.icon(
                      icon: const Icon(Icons.schedule_rounded, size: 15),
                      label: Text('End: ${_endTime.format(context)}'),
                      onPressed: () => _pickTime(isStart: false),
                    ),
                  ],
                ),
              ],
              if (_error != null) ...[
                const SizedBox(height: 8),
                Text(
                  _error!,
                  style: TextStyle(
                    fontSize: 12,
                    fontWeight: FontWeight.w600,
                    color: NeumorphicColors.errorFor(isDark),
                  ),
                ),
              ],
              const SizedBox(height: 12),
              SizedBox(
                width: double.infinity,
                child: ElevatedButton.icon(
                  style: ElevatedButton.styleFrom(
                    backgroundColor: NeumorphicColors.tealPrimary,
                    foregroundColor: Colors.white,
                    minimumSize: const Size(double.infinity, 48),
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(12),
                    ),
                  ),
                  icon: const Icon(Icons.add_rounded, size: 18),
                  label: Text(
                    _isSaving ? 'Saving...' : 'Add Blockout',
                    style: const TextStyle(fontWeight: FontWeight.w700),
                  ),
                  onPressed: _isSaving ? null : _addBlockout,
                ),
              ),
              const SizedBox(height: 18),
              Text(
                'Scheduled Blockouts (${scoped.length})',
                style: TextStyle(
                  fontSize: 13.5,
                  fontWeight: FontWeight.w700,
                  color: textPrimary,
                ),
              ),
              const SizedBox(height: 8),
              if (scoped.isEmpty)
                Text(
                  'No upcoming blockouts scheduled.',
                  style: TextStyle(fontSize: 12.5, color: textSecondary),
                )
              else
                ...scoped.map(
                  (blk) => Padding(
                    padding: const EdgeInsets.only(bottom: 8),
                    child: NeumorphicContainer(
                      borderRadius: 12.0,
                      padding: const EdgeInsets.symmetric(
                        horizontal: 12,
                        vertical: 10,
                      ),
                      child: Row(
                        children: [
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(
                                  blk.title,
                                  style: TextStyle(
                                    fontSize: 13,
                                    fontWeight: FontWeight.w700,
                                    color: textPrimary,
                                  ),
                                ),
                                const SizedBox(height: 2),
                                Text(
                                  '${blk.typeLabel} · ${blk.formattedWindow}',
                                  style: TextStyle(
                                    fontSize: 11.5,
                                    color: textSecondary,
                                  ),
                                ),
                              ],
                            ),
                          ),
                          IconButton(
                            tooltip: 'Delete blockout',
                            icon: Icon(
                              Icons.delete_outline_rounded,
                              color: NeumorphicColors.errorFor(isDark),
                            ),
                            onPressed: () => ref
                                .read(blockoutsProvider.notifier)
                                .removeBlockout(blk.id),
                          ),
                        ],
                      ),
                    ),
                  ),
                ),
            ],
          ),
        ),
      ),
    );
  }
}

class ClinicBlockoutsCard extends ConsumerWidget {
  final String businessId;

  const ClinicBlockoutsCard({super.key, required this.businessId});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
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

    final blockouts = ref.watch(businessBlockoutsProvider(businessId));

    return NeumorphicContainer(
      borderRadius: 18.0,
      padding: const EdgeInsets.all(18),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Wrap(
            alignment: WrapAlignment.spaceBetween,
            crossAxisAlignment: WrapCrossAlignment.center,
            spacing: 10,
            runSpacing: 8,
            children: [
              Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Icon(Icons.event_busy_rounded, size: 19, color: accent),
                  const SizedBox(width: 8),
                  Flexible(
                    child: Text(
                      'Clinic Holidays & Blockouts',
                      style: TextStyle(
                        fontSize: 15,
                        fontWeight: FontWeight.w800,
                        color: textPrimary,
                      ),
                    ),
                  ),
                ],
              ),
              ElevatedButton.icon(
                style: ElevatedButton.styleFrom(
                  backgroundColor: NeumorphicColors.tealPrimary,
                  foregroundColor: Colors.white,
                  minimumSize: const Size(120, 44),
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(12),
                  ),
                ),
                icon: const Icon(Icons.add_rounded, size: 16),
                label: const Text('Add Holiday'),
                onPressed: () => StaffBlockoutDialog.show(
                  context,
                  businessId: businessId,
                  staff: null,
                ),
              ),
            ],
          ),
          const SizedBox(height: 8),
          Text(
            'Blocked dates and staff PTO windows automatically suppress overlapping booking slots.',
            style: TextStyle(fontSize: 12, color: textSecondary),
          ),
          const SizedBox(height: 12),
          if (blockouts.isEmpty)
            Text(
              'No clinic holidays or staff blockouts configured.',
              style: TextStyle(fontSize: 12.5, color: textSecondary),
            )
          else
            ...blockouts.map(
              (blk) => Padding(
                padding: const EdgeInsets.only(bottom: 8),
                child: Row(
                  children: [
                    Icon(
                      blk.isClinicWide
                          ? Icons.store_mall_directory_outlined
                          : Icons.person_off_outlined,
                      size: 16,
                      color: NeumorphicColors.warningFor(isDark),
                    ),
                    const SizedBox(width: 8),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            blk.isClinicWide
                                ? blk.title
                                : '${blk.staffName ?? 'Staff'}: ${blk.title}',
                            style: TextStyle(
                              fontSize: 13,
                              fontWeight: FontWeight.w700,
                              color: textPrimary,
                            ),
                          ),
                          Text(
                            blk.formattedWindow,
                            style: TextStyle(
                              fontSize: 11.5,
                              color: textSecondary,
                            ),
                          ),
                        ],
                      ),
                    ),
                    IconButton(
                      tooltip: 'Remove blockout',
                      icon: Icon(
                        Icons.delete_outline_rounded,
                        size: 18,
                        color: NeumorphicColors.errorFor(isDark),
                      ),
                      onPressed: () => ref
                          .read(blockoutsProvider.notifier)
                          .removeBlockout(blk.id),
                    ),
                  ],
                ),
              ),
            ),
        ],
      ),
    );
  }
}
