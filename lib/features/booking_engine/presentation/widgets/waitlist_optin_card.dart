// Gene - Dec, 25, 2026: smart waitlist opt-in card shown when preferred slots are full
import 'package:flutter/material.dart';
import 'package:intl/intl.dart';

import '../../../../core/theme/neumorphic_colors.dart';
import '../../../../core/widgets/neumorphic_chip.dart';
import '../../../../core/widgets/neumorphic_container.dart';

class WaitlistOptInCard extends StatefulWidget {
  final DateTime preferredDate;
  final String serviceName;
  final Future<void> Function(String preferredWindow, String note) onJoin;

  const WaitlistOptInCard({
    super.key,
    required this.preferredDate,
    required this.serviceName,
    required this.onJoin,
  });

  @override
  State<WaitlistOptInCard> createState() => _WaitlistOptInCardState();
}

class _WaitlistOptInCardState extends State<WaitlistOptInCard> {
  String _selectedWindow = 'any';
  final TextEditingController _noteCtrl = TextEditingController();
  bool _isSubmitting = false;
  bool _joined = false;
  String? _error;

  @override
  void dispose() {
    _noteCtrl.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    if (_isSubmitting || _joined) return;
    setState(() {
      _isSubmitting = true;
      _error = null;
    });
    try {
      await widget.onJoin(_selectedWindow, _noteCtrl.text.trim());
      if (!mounted) return;
      setState(() {
        _isSubmitting = false;
        _joined = true;
      });
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _isSubmitting = false;
        _error = 'Could not join the waitlist right now.';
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
    final successColor = NeumorphicColors.successFor(isDark);
    final dateStr = DateFormat('EEE, MMM d').format(widget.preferredDate);

    if (_joined) {
      return NeumorphicContainer(
        borderRadius: 16.0,
        padding: const EdgeInsets.all(16),
        border: Border.all(color: successColor.withValues(alpha: 0.45)),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Icon(Icons.notifications_active_rounded, color: successColor),
            const SizedBox(width: 10),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    "You're on the waitlist for $dateStr",
                    style: TextStyle(
                      fontSize: 14,
                      fontWeight: FontWeight.w700,
                      color: textPrimary,
                    ),
                  ),
                  const SizedBox(height: 4),
                  Text(
                    'If a slot opens up, you get a 30-minute priority claim alert in My Appointments.',
                    style: TextStyle(fontSize: 12, color: textSecondary),
                  ),
                ],
              ),
            ),
          ],
        ),
      );
    }

    const windows = [
      ('any', 'Any Time'),
      ('morning', 'Morning'),
      ('afternoon', 'Afternoon'),
      ('evening', 'Evening'),
    ];

    return NeumorphicContainer(
      borderRadius: 16.0,
      padding: const EdgeInsets.all(16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Icon(Icons.hourglass_top_rounded, size: 18, color: accent),
              const SizedBox(width: 8),
              Expanded(
                child: Text(
                  'Join Priority Waitlist ($dateStr)',
                  style: TextStyle(
                    fontSize: 14,
                    fontWeight: FontWeight.w700,
                    color: textPrimary,
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 6),
          Text(
            'Get a 30-minute priority offer for ${widget.serviceName} the moment another client cancels.',
            style: TextStyle(fontSize: 12, color: textSecondary),
          ),
          const SizedBox(height: 12),
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: windows.map((w) {
              return NeumorphicChip(
                label: w.$2,
                isSelected: _selectedWindow == w.$1,
                onTap: () => setState(() => _selectedWindow = w.$1),
              );
            }).toList(),
          ),
          const SizedBox(height: 12),
          TextField(
            controller: _noteCtrl,
            decoration: InputDecoration(
              hintText: 'Optional note (e.g. flexible after 2 PM)',
              hintStyle: TextStyle(fontSize: 12.5, color: textSecondary),
              isDense: true,
              border: OutlineInputBorder(
                borderRadius: BorderRadius.circular(12),
              ),
              contentPadding: const EdgeInsets.symmetric(
                horizontal: 12,
                vertical: 10,
              ),
            ),
          ),
          if (_error != null) ...[
            const SizedBox(height: 8),
            Text(
              _error!,
              style: TextStyle(
                fontSize: 12,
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
              icon: const Icon(Icons.notifications_active_outlined, size: 18),
              label: Text(
                _isSubmitting ? 'Joining...' : 'Join Waitlist',
                style: const TextStyle(fontWeight: FontWeight.w700),
              ),
              onPressed: _isSubmitting ? null : _submit,
            ),
          ),
        ],
      ),
    );
  }
}
