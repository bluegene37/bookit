// Gene - Dec, 25, 2026: cancel dialog choosing single appointment vs remaining recurring series visits
import 'package:flutter/material.dart';

import '../../../../core/theme/neumorphic_colors.dart';
import '../../../../models/booking.dart';

class RecurringCancelDialog extends StatefulWidget {
  final Booking booking;
  final int remainingCount;
  final Future<void> Function(bool cancelRemainingSeries, String reason)
  onConfirm;

  const RecurringCancelDialog({
    super.key,
    required this.booking,
    required this.remainingCount,
    required this.onConfirm,
  });

  @override
  State<RecurringCancelDialog> createState() => _RecurringCancelDialogState();
}

class _RecurringCancelDialogState extends State<RecurringCancelDialog> {
  bool _cancelSeries = false;
  bool _isSubmitting = false;
  final TextEditingController _reasonCtrl = TextEditingController();

  @override
  void dispose() {
    _reasonCtrl.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final accent = isDark
        ? NeumorphicColors.tealLight
        : NeumorphicColors.tealPrimary;

    return AlertDialog(
      title: const Text('Cancel Recurring Booking'),
      content: SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              'Choose how to cancel ${widget.booking.displayServiceSummary} at ${widget.booking.businessName ?? 'this venue'}:',
            ),
            const SizedBox(height: 12),
            InkWell(
              borderRadius: BorderRadius.circular(10),
              onTap: () => setState(() => _cancelSeries = false),
              child: Padding(
                padding: const EdgeInsets.symmetric(vertical: 8),
                child: Row(
                  children: [
                    Icon(
                      !_cancelSeries
                          ? Icons.radio_button_checked_rounded
                          : Icons.radio_button_off_rounded,
                      color: !_cancelSeries ? accent : null,
                    ),
                    const SizedBox(width: 10),
                    const Expanded(child: Text('Cancel only this appointment')),
                  ],
                ),
              ),
            ),
            InkWell(
              borderRadius: BorderRadius.circular(10),
              onTap: () => setState(() => _cancelSeries = true),
              child: Padding(
                padding: const EdgeInsets.symmetric(vertical: 8),
                child: Row(
                  children: [
                    Icon(
                      _cancelSeries
                          ? Icons.radio_button_checked_rounded
                          : Icons.radio_button_off_rounded,
                      color: _cancelSeries ? accent : null,
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      child: Text(
                        'Cancel this & remaining ${widget.remainingCount} visits in series',
                      ),
                    ),
                  ],
                ),
              ),
            ),
            const SizedBox(height: 12),
            TextField(
              controller: _reasonCtrl,
              decoration: const InputDecoration(
                labelText: 'Reason for cancellation',
                hintText: 'e.g. Schedule changed',
                border: OutlineInputBorder(),
              ),
            ),
          ],
        ),
      ),
      actions: [
        TextButton(
          onPressed: _isSubmitting ? null : () => Navigator.maybePop(context),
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
                  final reason = _reasonCtrl.text.trim().isNotEmpty
                      ? _reasonCtrl.text.trim()
                      : 'Client requested cancellation';
                  try {
                    await widget.onConfirm(_cancelSeries, reason);
                    if (context.mounted) Navigator.maybePop(context);
                  } finally {
                    if (mounted) setState(() => _isSubmitting = false);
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
