// Gene - Dec, 25, 2026: extracted Verified Provider Gate Pass dialog from ClientBookingsScreen
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../../../core/theme/neumorphic_colors.dart';
import '../../../../models/booking.dart';
import '../../../../models/business_staff.dart';

class HomeServiceSafetyDialogs {
  HomeServiceSafetyDialogs._();

  static Future<void> showGatePassDialog(
    BuildContext context, {
    required Booking booking,
    BusinessStaff? staff,
  }) {
    final providerName =
        staff?.name ?? booking.staffName ?? 'Assigned Verified Provider';
    final badges = staff?.verifiedBadges ?? const ['ID Verified'];
    final plate = staff?.vehiclePlate;
    final vehicle = staff?.vehicleType;
    final addr = booking.parsedServiceAddress;
    final guardText = StringBuffer()
      ..writeln('BOOKIT VERIFIED PROVIDER GATE PASS')
      ..writeln(
        'Service: ${booking.serviceName ?? 'Home Service'} (${booking.businessName ?? ''})',
      )
      ..writeln('Provider: $providerName')
      ..writeln('Verification: ${badges.join(', ')}')
      ..writeln(
        plate != null && plate.isNotEmpty
            ? 'Vehicle / Plate: ${vehicle ?? 'Vehicle'} ($plate)'
            : 'Arrival Mode: ${vehicle ?? 'Foot / Commute'}',
      )
      ..writeln('Destination: ${addr.singleLineSummary}')
      ..writeln('Schedule: ${booking.formattedSchedule}');

    return showDialog<void>(
      context: context,
      builder: (dialogCtx) {
        final dialogDark = Theme.of(dialogCtx).brightness == Brightness.dark;
        final dialogAccent = dialogDark
            ? NeumorphicColors.tealLight
            : NeumorphicColors.tealPrimary;
        return AlertDialog(
          title: Row(
            children: [
              Icon(Icons.badge_outlined, color: dialogAccent),
              const SizedBox(width: 8),
              const Expanded(
                child: Text(
                  'Verified Provider Gate Pass',
                  style: TextStyle(fontSize: 17, fontWeight: FontWeight.w800),
                ),
              ),
            ],
          ),
          content: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  providerName,
                  style: const TextStyle(
                    fontSize: 16,
                    fontWeight: FontWeight.w800,
                  ),
                ),
                if (staff?.specialty != null) ...[
                  const SizedBox(height: 2),
                  Text(
                    staff!.specialty!,
                    style: TextStyle(
                      fontSize: 12.5,
                      color: dialogAccent,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                ],
                const SizedBox(height: 10),
                Wrap(
                  spacing: 6,
                  runSpacing: 6,
                  children: badges
                      .map(
                        (b) => Chip(
                          avatar: Icon(
                            Icons.verified_rounded,
                            size: 14,
                            color: NeumorphicColors.successFor(dialogDark),
                          ),
                          label: Text(
                            b,
                            style: const TextStyle(
                              fontSize: 11,
                              fontWeight: FontWeight.w600,
                            ),
                          ),
                          visualDensity: VisualDensity.compact,
                        ),
                      )
                      .toList(),
                ),
                const SizedBox(height: 10),
                if (plate != null && plate.isNotEmpty)
                  Text(
                    'Vehicle / Plate #: ${vehicle ?? ''} • $plate',
                    style: const TextStyle(
                      fontSize: 13,
                      fontWeight: FontWeight.w600,
                    ),
                  )
                else if (vehicle != null && vehicle.isNotEmpty)
                  Text(
                    'Transport: $vehicle',
                    style: const TextStyle(fontSize: 13),
                  ),
                if (addr.singleLineSummary.isNotEmpty) ...[
                  const SizedBox(height: 6),
                  Text(
                    'Address: ${addr.singleLineSummary}',
                    style: const TextStyle(fontSize: 12.5),
                  ),
                ],
                if (booking.arrivalPin != null &&
                    booking.arrivalPin!.isNotEmpty) ...[
                  const SizedBox(height: 10),
                  Text(
                    'Your Doorstep Arrival PIN: ${booking.arrivalPin} (Do not include in guard pass, share only in person).',
                    style: TextStyle(
                      fontSize: 12,
                      fontWeight: FontWeight.w700,
                      color: dialogAccent,
                    ),
                  ),
                ],
              ],
            ),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(dialogCtx),
              child: const Text('Close'),
            ),
            ElevatedButton.icon(
              style: ElevatedButton.styleFrom(
                backgroundColor: NeumorphicColors.tealPrimary,
                foregroundColor: Colors.white,
              ),
              icon: const Icon(Icons.copy_rounded, size: 16),
              label: const Text('Copy for Condo Guard'),
              onPressed: () {
                Clipboard.setData(ClipboardData(text: guardText.toString()));
                Navigator.pop(dialogCtx);
                ScaffoldMessenger.maybeOf(context)?.showSnackBar(
                  const SnackBar(
                    content: Text(
                      'Gate Pass details copied for condo admin / guard!',
                    ),
                    backgroundColor: NeumorphicColors.tealPrimary,
                  ),
                );
              },
            ),
          ],
        );
      },
    );
  }
}
