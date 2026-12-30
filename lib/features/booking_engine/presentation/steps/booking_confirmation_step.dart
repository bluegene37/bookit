// Gene - Nov, 03, 2026: Step 4 - Booking Confirmation Ticket & Success screen
import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:url_launcher/url_launcher.dart';

import '../../../../services/platform_config_service.dart';
import '../../../../core/theme/neumorphic_colors.dart';
import '../../../../core/widgets/neumorphic_container.dart';
import '../../../../core/widgets/neumorphic_button.dart';
import '../../../../models/booking.dart';
// Gene - Nov, 22, 2026: Added PlatformConfig import for booking currency formatting
import '../../../../models/platform_config.dart';
// Gene - Nov, 05, 2026: Imported CalendarSyncService for 1-Tap Google Calendar and .ics invite generation
import '../../../../services/calendar_sync_service.dart';

// Gene - Nov, 05, 2026: Added digital QR boarding pass modal and pass preview
import 'package:qr_flutter/qr_flutter.dart';

import '../../../client_bookings/presentation/widgets/booking_qr_pass_modal.dart';

class BookingConfirmationStep extends StatelessWidget {
  final Booking booking;
  final VoidCallback onViewBookings;
  // Gene - Nov, 7, 2026: Added optional onBookAnother callback to allow starting a fresh booking directly from the receipt screen
  final VoidCallback? onBookAnother;

  /*
  const BookingConfirmationStep({
    super.key,
    required this.booking,
    required this.onViewBookings,
  });
  */

  // Gene - Nov, 7, 2026: Updated constructor with optional onBookAnother callback
  const BookingConfirmationStep({
    super.key,
    required this.booking,
    required this.onViewBookings,
    this.onBookAnother,
  });

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final accent = isDark
        ? NeumorphicColors.tealLight
        : NeumorphicColors.tealPrimary;

    return SingleChildScrollView(
      padding: const EdgeInsets.symmetric(vertical: 16),
      child: Column(
        children: [
          // Success animated badge
          NeumorphicContainer(
            isCircle: true,
            width: 72,
            height: 72,
            child: Icon(Icons.check_circle_rounded, size: 40, color: accent),
          ),
          const SizedBox(height: 16),

          Text(
            'Booking Successful!',
            style: TextStyle(
              fontSize: 22,
              fontWeight: FontWeight.w800,
              color: isDark
                  ? NeumorphicColors.darkTextPrimary
                  : NeumorphicColors.lightTextPrimary,
            ),
          ),
          const SizedBox(height: 6),
          /*
          Text(
            booking.status == 'confirmed'
                ? 'Your appointment has been confirmed automatically.'
                : 'Your booking request is pending confirmation from the clinic.',
            textAlign: TextAlign.center,
            style: TextStyle(
              fontSize: 13,
              color: isDark ? NeumorphicColors.darkTextSecondary : NeumorphicColors.lightTextSecondary,
            ),
          ),
          */
          // Gene - Dec, 01, 2026: Surface home-service dispatch & pending payment verification guidance cleanly
          Text(
            booking.isPendingPaymentVerification
                ? 'Your transfer reference has been submitted and is awaiting dispatch verification.'
                : (booking.status == 'confirmed'
                      ? (booking.isHomeService
                            ? 'Your home-service booking is confirmed.'
                            : 'Your appointment has been confirmed automatically.')
                      : 'Your booking request is pending confirmation.'),
            textAlign: TextAlign.center,
            style: TextStyle(
              fontSize: 13,
              color: isDark
                  ? NeumorphicColors.darkTextSecondary
                  : NeumorphicColors.lightTextSecondary,
            ),
          ),
          if (booking.isHomeService &&
              booking.arrivalPin != null &&
              booking.arrivalPin!.isNotEmpty) ...[
            const SizedBox(height: 16),
            NeumorphicContainer(
              borderRadius: 18.0,
              isInset: true,
              padding: const EdgeInsets.all(16),
              border: Border.all(color: accent.withValues(alpha: 0.45)),
              child: Column(
                children: [
                  Row(
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      Icon(Icons.shield_outlined, size: 18, color: accent),
                      const SizedBox(width: 6),
                      Text(
                        'DOORSTEP ARRIVAL PIN',
                        style: TextStyle(
                          fontSize: 12,
                          fontWeight: FontWeight.w800,
                          letterSpacing: 1.1,
                          color: accent,
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 8),
                  Row(
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      Text(
                        booking.arrivalPin!,
                        style: TextStyle(
                          fontFamily: 'monospace',
                          fontSize: 28,
                          fontWeight: FontWeight.w900,
                          letterSpacing: 6,
                          color: isDark
                              ? NeumorphicColors.darkTextPrimary
                              : NeumorphicColors.lightTextPrimary,
                        ),
                      ),
                      const SizedBox(width: 8),
                      // Gene - Dec, 3, 2026: add 1-tap copy action for doorstep Arrival PIN
                      IconButton(
                        tooltip: 'Copy Arrival PIN',
                        icon: Icon(Icons.copy_rounded, size: 18, color: accent),
                        onPressed: () {
                          Clipboard.setData(
                            ClipboardData(text: booking.arrivalPin!),
                          );
                          ScaffoldMessenger.maybeOf(context)?.showSnackBar(
                            SnackBar(
                              content: const Text(
                                'Arrival PIN copied to clipboard.',
                              ),
                              backgroundColor: accent,
                              behavior: SnackBarBehavior.floating,
                            ),
                          );
                        },
                      ),
                    ],
                  ),
                  const SizedBox(height: 6),
                  Text(
                    'Share this PIN ONLY after checking your provider\'s verified ID at your gate or door.',
                    textAlign: TextAlign.center,
                    style: TextStyle(
                      fontSize: 11.5,
                      color: isDark
                          ? NeumorphicColors.darkTextSecondary
                          : NeumorphicColors.lightTextSecondary,
                    ),
                  ),
                ],
              ),
            ),
          ],
          const SizedBox(height: 20),

          /*
          const SizedBox(height: 24),

          // Digital Ticket Card
          NeumorphicContainer(
          */

          // Gene - Nov, 05, 2026: Added digital QR boarding pass modal and pass preview
          NeumorphicContainer(
            borderRadius: 18.0,
            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
            semanticLabel:
                'Open digital boarding pass QR code for booking ${booking.formattedId}',
            onTap: () => BookingQrPassModal.show(context, booking),
            child: Row(
              children: [
                Container(
                  padding: const EdgeInsets.all(6),
                  decoration: BoxDecoration(
                    color: Colors.white,
                    borderRadius: BorderRadius.circular(10),
                    border: Border.all(color: Colors.black12),
                  ),
                  child: ExcludeSemantics(
                    child: QrImageView(
                      // Gene - December, 2, 2026: Resolve check-in QR base URL dynamically from PlatformConfig (#39)
                      data:
                          '${_resolveBaseUrl(context)}/checkin/${booking.id}?token=${booking.qrToken ?? (booking.id.length >= 6 ? booking.id.substring(0, 6) : booking.id)}',
                      version: QrVersions.auto,
                      size: 58,
                      padding: EdgeInsets.zero,
                    ),
                  ),
                ),
                const SizedBox(width: 14),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      // Gene - Dec, 3, 2026: wrap boarding pass header and token text in Flexible to avoid mobile RenderFlex overflow
                      Row(
                        children: [
                          Icon(
                            Icons.confirmation_number_outlined,
                            size: 14,
                            color: accent,
                          ),
                          const SizedBox(width: 4),
                          Flexible(
                            child: Text(
                              'Digital Boarding Pass',
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: TextStyle(
                                fontSize: 14,
                                fontWeight: FontWeight.w800,
                                color: isDark
                                    ? NeumorphicColors.darkTextPrimary
                                    : NeumorphicColors.lightTextPrimary,
                              ),
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 3),
                      Text(
                        'Present upon arrival for quick check-in',
                        style: TextStyle(
                          fontSize: 11,
                          color: isDark
                              ? NeumorphicColors.darkTextSecondary
                              : NeumorphicColors.lightTextSecondary,
                        ),
                      ),
                      const SizedBox(height: 4),
                      Wrap(
                        spacing: 8,
                        runSpacing: 4,
                        alignment: WrapAlignment.spaceBetween,
                        crossAxisAlignment: WrapCrossAlignment.center,
                        children: [
                          Text(
                            booking.qrToken ?? '#${booking.formattedId}',
                            style: TextStyle(
                              fontFamily: 'monospace',
                              fontSize: 11,
                              fontWeight: FontWeight.w700,
                              color: accent,
                            ),
                          ),
                          Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              Text(
                                'Tap to enlarge',
                                style: TextStyle(
                                  fontSize: 11,
                                  fontWeight: FontWeight.w700,
                                  color: accent,
                                ),
                              ),
                              const SizedBox(width: 2),
                              Icon(
                                Icons.open_in_full_rounded,
                                size: 12,
                                color: accent,
                              ),
                            ],
                          ),
                        ],
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: 20),

          // Digital Ticket Card
          NeumorphicContainer(
            borderRadius: 22.0,
            padding: const EdgeInsets.all(20),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    Text(
                      'BOOKING PASS',
                      style: TextStyle(
                        fontSize: 12,
                        fontWeight: FontWeight.w800,
                        letterSpacing: 1.2,
                        color: accent,
                      ),
                    ),
                    /*
                    Text(
                      '#${booking.id.substring(0, 8).toUpperCase()}',
                      style: TextStyle(
                        fontFamily: 'monospace',
                        fontSize: 12,
                        fontWeight: FontWeight.w600,
                        color: isDark ? Colors.white54 : Colors.black45,
                      ),
                    ),
                    */
                    // Gene - Nov, 04, 2026: Formatted booking reference code as #BK-XXXX with prominent font
                    // Gene - Dec, 30, 2026: use booking.formattedId without duplicating BK- prefix
                    Text(
                      // '#BK-${booking.id.length >= 8 ? booking.id.substring(0, 8).toUpperCase() : booking.id.toUpperCase()}',
                      booking.formattedId.startsWith('BK-')
                          ? '#${booking.formattedId}'
                          : '#BK-${booking.formattedId}',
                      style: TextStyle(
                        fontFamily: 'monospace',
                        fontSize: 12,
                        fontWeight: FontWeight.w700,
                        color: accent,
                      ),
                    ),
                  ],
                ),
                const Divider(height: 24),

                // Gene - Nov, 22, 2026: Universal industry-neutral labels & multi-currency formatting in confirmation receipt
                Text(
                  booking.businessName ?? 'BookIt Business',
                  style: const TextStyle(
                    fontSize: 18,
                    fontWeight: FontWeight.w700,
                  ),
                ),
                const SizedBox(height: 4),
                Text(
                  // booking.serviceName ?? 'Selected Service',
                  // Gene - Dec, 30, 2026: display bundled multi-service summary on confirmation pass
                  booking.displayServiceSummary,
                  style: TextStyle(
                    fontSize: 14,
                    color: isDark
                        ? NeumorphicColors.darkTextSecondary
                        : NeumorphicColors.lightTextSecondary,
                  ),
                ),
                const SizedBox(height: 14),

                if (booking.staffName != null) ...[
                  Row(
                    children: [
                      Icon(Icons.person_pin, size: 16, color: accent),
                      const SizedBox(width: 6),
                      Expanded(
                        child: Text(
                          'Provider: ${booking.staffName}',
                          style: const TextStyle(
                            fontSize: 13,
                            fontWeight: FontWeight.w500,
                          ),
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 10),
                ],

                // Gene - Dec, 01, 2026: Display Home Service address & landmark on confirmation ticket
                if (booking.isHomeService &&
                    booking
                        .parsedServiceAddress
                        .singleLineSummary
                        .isNotEmpty) ...[
                  Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      // Icon(Icons.home_pin_outlined, size: 16, color: accent),
                      Icon(Icons.location_on_outlined, size: 16, color: accent),
                      const SizedBox(width: 6),
                      Expanded(
                        child: Text(
                          '${booking.parsedServiceAddress.singleLineSummary}${booking.parsedServiceAddress.landmark.isNotEmpty ? ' • Landmark: ${booking.parsedServiceAddress.landmark}' : ''}',
                          style: const TextStyle(
                            fontSize: 12.5,
                            fontWeight: FontWeight.w500,
                          ),
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 10),
                ],

                Row(
                  children: [
                    Icon(Icons.calendar_month, size: 16, color: accent),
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
                const SizedBox(height: 14),

                Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    const Text('Total Amount:', style: TextStyle(fontSize: 14)),
                    Text(
                      PlatformConfig.formatCurrency(
                        booking.totalPrice,
                        currencyCode: booking.currency,
                      ),
                      style: TextStyle(
                        fontSize: 20,
                        fontWeight: FontWeight.w800,
                        color: accent,
                      ),
                    ),
                  ],
                ),

                // Gene - Nov 07, 2026: Display hybrid payment channel and reference number on confirmation pass
                if (booking.paymentMethod != null &&
                    booking.paymentMethod!.isNotEmpty) ...[
                  const SizedBox(height: 10),
                  Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      Text(
                        'Payment Method:',
                        style: TextStyle(
                          fontSize: 12,
                          color: isDark
                              ? NeumorphicColors.darkTextSecondary
                              : NeumorphicColors.lightTextSecondary,
                        ),
                      ),
                      Text(
                        booking.paymentReference != null &&
                                booking.paymentReference!.isNotEmpty
                            ? '${booking.paymentMethodLabel} • Ref #${booking.paymentReference}'
                            : booking.paymentMethodLabel,
                        style: TextStyle(
                          fontSize: 12,
                          fontWeight: FontWeight.w700,
                          color: accent,
                        ),
                      ),
                    ],
                  ),
                ],

                // Gene - Nov, 04, 2026: Integrated PaymentCheckoutStep into universal booking wizard and enhanced confirmation receipt
                if (booking.paymentStatus == 'deposit_paid' ||
                    (booking.amountPaid > 0 && booking.amountDue > 0)) ...[
                  const SizedBox(height: 14),
                  const Divider(height: 1),
                  const SizedBox(height: 14),
                  Wrap(
                    spacing: 8,
                    runSpacing: 8,
                    children: [
                      // Gene - Dec, 25, 2026: use theme-aware semantic colors in payment badges for dark-mode contrast
                      Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 10,
                          vertical: 5,
                        ),
                        decoration: BoxDecoration(
                          color: accent.withValues(alpha: 0.15),
                          borderRadius: BorderRadius.circular(10),
                          border: Border.all(
                            color: accent.withValues(alpha: 0.4),
                          ),
                        ),
                        child: Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Icon(
                              Icons.check_circle_outline,
                              size: 14,
                              color: accent,
                            ),
                            const SizedBox(width: 5),
                            // Gene - Dec, 3, 2026: wrap payment summary badge labels in Flexible so long home-service captions never overflow
                            Flexible(
                              child: Text(
                                'Deposit Paid: ${PlatformConfig.formatCurrency(booking.amountPaid, currencyCode: booking.currency)}',
                                style: TextStyle(
                                  fontSize: 12,
                                  fontWeight: FontWeight.w700,
                                  color: accent,
                                ),
                              ),
                            ),
                          ],
                        ),
                      ),
                      Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 10,
                          vertical: 5,
                        ),
                        decoration: BoxDecoration(
                          color: NeumorphicColors.warningFor(isDark)
                              .withValues(alpha: 0.15),
                          borderRadius: BorderRadius.circular(10),
                          border: Border.all(
                            color: NeumorphicColors.warningFor(isDark)
                                .withValues(alpha: 0.4),
                          ),
                        ),
                        child: Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Icon(
                              Icons.schedule,
                              size: 14,
                              color: NeumorphicColors.warningFor(isDark),
                            ),
                            const SizedBox(width: 5),
                            Flexible(
                              child: Text(
                                /*
                                'Balance Due at Venue: ${PlatformConfig.formatCurrency(booking.amountDue, currencyCode: booking.currency)}',
                                */
                                // Gene - Dec, 01, 2026: Use home-service-aware balance wording
                                '${booking.isHomeService ? 'Balance Due on Completion' : 'Balance Due at Venue'}: ${PlatformConfig.formatCurrency(booking.amountDue, currencyCode: booking.currency)}',
                                style: TextStyle(
                                  fontSize: 12,
                                  fontWeight: FontWeight.w700,
                                  color: NeumorphicColors.warningFor(isDark),
                                ),
                              ),
                            ),
                          ],
                        ),
                      ),
                    ],
                  ),
                ] else if (booking.paymentStatus == 'paid_in_full' ||
                    (booking.amountPaid > 0 && booking.amountDue == 0)) ...[
                  const SizedBox(height: 14),
                  const Divider(height: 1),
                  const SizedBox(height: 14),
                  Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 10,
                      vertical: 5,
                    ),
                    decoration: BoxDecoration(
                      color: NeumorphicColors.successFor(isDark)
                          .withValues(alpha: 0.15),
                      borderRadius: BorderRadius.circular(10),
                      border: Border.all(
                        color: NeumorphicColors.successFor(isDark)
                            .withValues(alpha: 0.4),
                      ),
                    ),
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Icon(
                          Icons.verified_outlined,
                          size: 14,
                          color: NeumorphicColors.successFor(isDark),
                        ),
                        const SizedBox(width: 5),
                        Flexible(
                          child: Text(
                            'Paid in Full: ${PlatformConfig.formatCurrency(booking.amountPaid, currencyCode: booking.currency)}',
                            style: TextStyle(
                              fontSize: 12,
                              fontWeight: FontWeight.w700,
                              color: NeumorphicColors.successFor(isDark),
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                ] else if (booking.paymentStatus == 'unpaid' ||
                    booking.amountDue > 0) ...[
                  const SizedBox(height: 14),
                  const Divider(height: 1),
                  const SizedBox(height: 14),
                  Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 10,
                      vertical: 5,
                    ),
                    decoration: BoxDecoration(
                      color: NeumorphicColors.infoFor(isDark)
                          .withValues(alpha: 0.15),
                      borderRadius: BorderRadius.circular(10),
                      border: Border.all(
                        color: NeumorphicColors.infoFor(isDark)
                            .withValues(alpha: 0.4),
                      ),
                    ),
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Icon(
                          Icons.payment_outlined,
                          size: 14,
                          color: NeumorphicColors.infoFor(isDark),
                        ),
                        const SizedBox(width: 5),
                        Flexible(
                          child: Text(
                            // Gene - December, 2, 2026: Use home-service-aware wording for unpaid balance (#39)
                            '${booking.isHomeService ? 'Balance Due on Completion' : 'Balance Due at Venue'}: ${PlatformConfig.formatCurrency(booking.amountDue > 0 ? booking.amountDue : booking.totalPrice, currencyCode: booking.currency)}',
                            style: TextStyle(
                              fontSize: 12,
                              fontWeight: FontWeight.w700,
                              color: NeumorphicColors.infoFor(isDark),
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                ],
              ],
            ),
          ),
          const SizedBox(height: 24),

          // Gene - Nov, 05, 2026: Universal 1-Tap Calendar Integration (Google Calendar & RFC 5545 .ics invite)
          Row(
            children: [
              Expanded(
                child: OutlinedButton.icon(
                  icon: const Icon(Icons.calendar_today_rounded, size: 16),
                  label: const Text(
                    'Google Calendar',
                    style: TextStyle(fontSize: 12, fontWeight: FontWeight.w700),
                  ),
                  style: OutlinedButton.styleFrom(
                    foregroundColor: accent,
                    side: BorderSide(color: accent.withValues(alpha: 0.5)),
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(14),
                    ),
                    padding: const EdgeInsets.symmetric(vertical: 12),
                  ),
                  onPressed: () async {
                    await CalendarSyncService.openGoogleCalendar(
                      booking: booking,
                    );
                  },
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: OutlinedButton.icon(
                  icon: const Icon(Icons.download_rounded, size: 16),
                  label: const Text(
                    'Download .ICS',
                    style: TextStyle(fontSize: 12, fontWeight: FontWeight.w700),
                  ),
                  style: OutlinedButton.styleFrom(
                    foregroundColor: isDark ? Colors.white70 : Colors.black87,
                    side: BorderSide(
                      color: isDark ? Colors.white24 : Colors.black12,
                    ),
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(14),
                    ),
                    padding: const EdgeInsets.symmetric(vertical: 12),
                  ),
                  onPressed: () async {
                    final success = await CalendarSyncService.downloadIcsFile(
                      booking: booking,
                    );
                    if (context.mounted) {
                      ScaffoldMessenger.of(context).showSnackBar(
                        SnackBar(
                          content: Text(
                            success
                                ? 'Calendar invite (.ics) generated and downloaded!'
                                : 'Calendar invite generated for Apple / Outlook.',
                          ),
                          backgroundColor: accent,
                        ),
                      );
                    }
                  },
                ),
              ),
            ],
          ),
          const SizedBox(height: 16),

          // Gene - December, 2, 2026: Export real printable HTML receipt & copy structured invoice summary (removed fake SnackBar & leaked local workstation path — fixes #14, #34)
          NeumorphicButton(
            onPressed: () => _exportPrintableInvoice(context, accent),
            icon: Icons.receipt_long_outlined,
            child: const Text('Download PDF Invoice'),
          ),
          const SizedBox(height: 14),

          NeumorphicButton(
            isPrimary: true,
            onPressed: onViewBookings,
            child: const Text('View in My Bookings'),
          ),
          // Gene - Nov, 7, 2026: Secondary action allowing patient to start another booking at this clinic
          if (onBookAnother != null) ...[
            const SizedBox(height: 12),
            NeumorphicButton(
              onPressed: onBookAnother,
              icon: Icons.add_circle_outline_rounded,
              child: const Text('Book Another Appointment'),
            ),
          ],
        ],
      ),
    );
  }

  String _resolveBaseUrl(BuildContext context) {
    try {
      final cfg = ProviderScope.containerOf(
        context,
        listen: false,
      ).read(activePlatformConfigProvider);
      final raw = cfg.standeePresets.publicBaseUrl.trim().replaceAll(
        RegExp(r'/+$'),
        '',
      );
      if (raw.isNotEmpty) return raw;
    } catch (_) {}
    return 'https://bookit.genexis.dev';
  }

  Future<void> _exportPrintableInvoice(
    BuildContext context,
    Color accent,
  ) async {
    final invoiceId = 'INV-${booking.formattedId}';
    final totalFormatted = PlatformConfig.formatCurrency(
      booking.totalPrice,
      currencyCode: booking.currency,
    );
    final paidFormatted = PlatformConfig.formatCurrency(
      booking.amountPaid,
      currencyCode: booking.currency,
    );
    final dueFormatted = PlatformConfig.formatCurrency(
      booking.amountDue,
      currencyCode: booking.currency,
    );
    final summary = [
      'BookIt Booking Receipt ($invoiceId)',
      'Business: ${booking.businessName ?? 'BookIt Business'}',
      // 'Service: ${booking.serviceName ?? 'Selected Service'}',
      'Service: ${booking.displayServiceSummary}',
      if (booking.staffName != null) 'Provider: ${booking.staffName}',
      'Schedule: ${booking.formattedSchedule}',
      'Status: ${booking.status.toUpperCase()}',
      'Total: $totalFormatted | Paid: $paidFormatted | Balance: $dueFormatted',
      if (booking.paymentReference != null &&
          booking.paymentReference!.isNotEmpty)
        'Payment Ref: ${booking.paymentMethodLabel} #${booking.paymentReference}',
    ].join('\n');

    await Clipboard.setData(ClipboardData(text: summary));

    final htmlDoc =
        '''<!DOCTYPE html>
<html><head><meta charset="utf-8"><title>Receipt $invoiceId</title>
<style>body{font-family:system-ui,sans-serif;max-width:540px;margin:32px auto;padding:24px;border:1px solid #e2e8f0;border-radius:12px}h1{font-size:20px;margin:0 0 8px}pre{white-space:pre-wrap;background:#f8fafc;padding:14px;border-radius:8px;font-family:inherit;line-height:1.6}</style>
</head><body><h1>Booking Receipt #$invoiceId</h1><pre>${const HtmlEscape().convert(summary)}</pre></body></html>''';
    final uri = Uri.dataFromString(
      htmlDoc,
      mimeType: 'text/html',
      encoding: utf8,
      parameters: const {'charset': 'utf-8'},
    );
    try {
      await launchUrl(uri, mode: LaunchMode.externalApplication);
    } catch (_) {}

    if (context.mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text('Receipt #$invoiceId opened & copied to clipboard.'),
          backgroundColor: accent,
          duration: const Duration(seconds: 3),
        ),
      );
    }
  }
}
