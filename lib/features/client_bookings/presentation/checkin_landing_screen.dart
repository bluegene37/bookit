// Gene - Dec, 19, 2026: deep-link landing page for QR boarding pass /checkin/:id links
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../core/constants/supabase_config.dart';
import '../../../core/theme/neumorphic_colors.dart';
import '../../../core/utils/app_error_formatter.dart';
import '../../../core/widgets/neumorphic_button.dart';
import '../../../core/widgets/neumorphic_container.dart';
import '../../../core/widgets/status_badge.dart';
import '../../../models/booking.dart';
import '../../../services/auth_service.dart';
import '../../../services/booking_service.dart';
import '../../../services/supabase_service.dart';

/*
class CheckInLandingScreen extends ConsumerWidget {
  final String bookingId;
  final String? token;

  const CheckInLandingScreen({super.key, required this.bookingId, this.token});

  bool _matchesToken(Booking booking, String? rawToken) {
    final trimmed = rawToken?.trim() ?? '';
    if (trimmed.isEmpty) return true;
    final lower = trimmed.toLowerCase();
    if (booking.qrToken != null &&
        booking.qrToken!.trim().toLowerCase() == lower) {
      return true;
    }
    final prefix = booking.id.length >= 6
        ? booking.id.substring(0, 6).toLowerCase()
        : booking.id.toLowerCase();
    return lower == prefix;
  }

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

    final bookings = ref.watch(bookingsProvider);
    final user = ref.watch(authProvider).user;

    final candidate = bookings
        .where((b) => b.id.toLowerCase() == bookingId.trim().toLowerCase())
        .firstOrNull;
    final booking = (candidate != null && _matchesToken(candidate, token))
        ? candidate
        : null;
    final isLiveOrRelease =
        SupabaseService.client != null || !SupabaseConfig.isDemoModeEnabled;
    final needsSignIn = booking == null && user == null && isLiveOrRelease;
    final encodedSelf = Uri.encodeComponent(
      '/checkin/$bookingId${token != null && token!.trim().isNotEmpty ? '?token=${token!.trim()}' : ''}',
    );
*/
// Gene - Dec, 25, 2026: fetch target booking directly on cold deep links and require QR token in live/release mode
class CheckInLandingScreen extends ConsumerStatefulWidget {
  final String bookingId;
  final String? token;

  const CheckInLandingScreen({super.key, required this.bookingId, this.token});

  @override
  ConsumerState<CheckInLandingScreen> createState() =>
      _CheckInLandingScreenState();
}

class _CheckInLandingScreenState extends ConsumerState<CheckInLandingScreen> {
  Booking? _remoteBooking;
  bool _isLoadingRemote = false;

  @override
  void initState() {
    super.initState();
    _loadBookingDirectlyIfNeeded();
  }

  Future<void> _loadBookingDirectlyIfNeeded() async {
    final client = SupabaseService.client;
    if (client == null) return;
    final cached = ref
        .read(bookingsProvider)
        .where(
          (b) => b.id.toLowerCase() == widget.bookingId.trim().toLowerCase(),
        )
        .firstOrNull;
    if (cached != null) return;

    setState(() => _isLoadingRemote = true);
    try {
      final row = await client
          .from('bookings')
          .select('''
            *,
            businesses (name, settings),
            services (name),
            business_staff (name),
            profiles:client_id (full_name)
          ''')
          .eq('id', widget.bookingId.trim())
          .maybeSingle();
      if (!mounted) return;
      setState(() {
        _remoteBooking = row != null ? Booking.fromJson(row) : null;
        _isLoadingRemote = false;
      });
    } catch (_) {
      if (!mounted) return;
      setState(() => _isLoadingRemote = false);
    }
  }

  bool _matchesToken(
    Booking booking,
    String? rawToken, {
    required bool requireToken,
  }) {
    final trimmed = rawToken?.trim() ?? '';
    final hasStoredToken =
        booking.qrToken != null && booking.qrToken!.trim().isNotEmpty;
    if (trimmed.isEmpty) {
      return !(requireToken && hasStoredToken);
    }
    final lower = trimmed.toLowerCase();
    if (hasStoredToken && booking.qrToken!.trim().toLowerCase() == lower) {
      return true;
    }
    final prefix = booking.id.length >= 6
        ? booking.id.substring(0, 6).toLowerCase()
        : booking.id.toLowerCase();
    return lower == prefix;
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

    final bookings = ref.watch(bookingsProvider);
    final user = ref.watch(authProvider).user;

    final isLiveOrRelease =
        SupabaseService.client != null || !SupabaseConfig.isDemoModeEnabled;
    final candidate =
        bookings
            .where(
              (b) =>
                  b.id.toLowerCase() == widget.bookingId.trim().toLowerCase(),
            )
            .firstOrNull ??
        _remoteBooking;
    final booking =
        (candidate != null &&
            _matchesToken(
              candidate,
              widget.token,
              requireToken: isLiveOrRelease,
            ))
        ? candidate
        : null;
    final needsSignIn =
        !_isLoadingRemote && booking == null && user == null && isLiveOrRelease;
    final encodedSelf = Uri.encodeComponent(
      '/checkin/${widget.bookingId}${widget.token != null && widget.token!.trim().isNotEmpty ? '?token=${widget.token!.trim()}' : ''}',
    );

    return Scaffold(
      appBar: AppBar(
        title: const Text('Booking Check-In Pass'),
        leading: IconButton(
          icon: const Icon(Icons.arrow_back_rounded),
          tooltip: 'Back to Discovery',
          onPressed: () => context.go('/'),
        ),
      ),
      body: Center(
        child: SingleChildScrollView(
          padding: const EdgeInsets.all(24),
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 480),
            child: _isLoadingRemote
                ? NeumorphicContainer(
                    borderRadius: 24,
                    padding: const EdgeInsets.all(28),
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        CircularProgressIndicator(color: accent),
                        const SizedBox(height: 16),
                        Text(
                          'Verifying Check-In Pass...',
                          style: TextStyle(
                            fontSize: 18,
                            fontWeight: FontWeight.w700,
                            color: textPrimary,
                          ),
                          textAlign: TextAlign.center,
                        ),
                      ],
                    ),
                  )
                : booking == null
                ? NeumorphicContainer(
                    borderRadius: 24,
                    padding: const EdgeInsets.all(28),
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Icon(
                          needsSignIn
                              ? Icons.lock_outline_rounded
                              : Icons.qr_code_2_rounded,
                          size: 56,
                          color: needsSignIn
                              ? accent
                              : NeumorphicColors.warningFor(isDark),
                        ),
                        const SizedBox(height: 16),
                        Text(
                          needsSignIn
                              ? 'Sign In to Verify Pass'
                              : 'Booking Pass Not Found',
                          style: TextStyle(
                            fontSize: 20,
                            fontWeight: FontWeight.w800,
                            color: textPrimary,
                          ),
                          textAlign: TextAlign.center,
                        ),
                        const SizedBox(height: 8),
                        Text(
                          needsSignIn
                              ? 'Sign in with your guest, staff, or owner account to view and verify this check-in pass.'
                              : 'This check-in pass could not be verified or no longer exists.',
                          style: TextStyle(fontSize: 13, color: textSecondary),
                          textAlign: TextAlign.center,
                        ),
                        const SizedBox(height: 24),
                        if (needsSignIn) ...[
                          NeumorphicButton(
                            isPrimary: true,
                            onPressed: () =>
                                context.go('/login?redirect=$encodedSelf'),
                            child: const Text('Sign In to Verify Pass'),
                          ),
                          const SizedBox(height: 10),
                          TextButton(
                            onPressed: () => context.go('/'),
                            child: const Text('Back to Discovery'),
                          ),
                        ] else
                          NeumorphicButton(
                            isPrimary: true,
                            onPressed: () => context.go('/'),
                            child: const Text('Back to Discovery'),
                          ),
                      ],
                    ),
                  )
                : NeumorphicContainer(
                    borderRadius: 24,
                    padding: const EdgeInsets.all(24),
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        Row(
                          children: [
                            Container(
                              padding: const EdgeInsets.all(10),
                              decoration: BoxDecoration(
                                color: accent.withValues(alpha: 0.14),
                                shape: BoxShape.circle,
                              ),
                              child: Icon(
                                Icons.verified_rounded,
                                size: 24,
                                color: accent,
                              ),
                            ),
                            const SizedBox(width: 12),
                            Expanded(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Text(
                                    'Verified Check-In Pass',
                                    style: TextStyle(
                                      fontSize: 18,
                                      fontWeight: FontWeight.w800,
                                      color: textPrimary,
                                    ),
                                  ),
                                  Text(
                                    'Ref #${booking.formattedId}',
                                    style: TextStyle(
                                      fontSize: 12,
                                      color: textSecondary,
                                    ),
                                  ),
                                ],
                              ),
                            ),
                            StatusBadge(status: booking.status),
                          ],
                        ),
                        const SizedBox(height: 20),
                        _detailRow(
                          'Business',
                          booking.businessName ?? 'BookIt Business',
                          textPrimary,
                          textSecondary,
                        ),
                        const SizedBox(height: 10),
                        _detailRow(
                          'Service',
                          booking.serviceName ?? 'Appointment',
                          textPrimary,
                          textSecondary,
                        ),
                        const SizedBox(height: 10),
                        _detailRow(
                          'Schedule',
                          booking.formattedSchedule,
                          textPrimary,
                          textSecondary,
                        ),
                        if (booking.clientName != null &&
                            booking.clientName!.trim().isNotEmpty) ...[
                          const SizedBox(height: 10),
                          _detailRow(
                            'Guest',
                            booking.clientName!,
                            textPrimary,
                            textSecondary,
                          ),
                        ],
                        if (booking.staffName != null &&
                            booking.staffName!.trim().isNotEmpty) ...[
                          const SizedBox(height: 10),
                          _detailRow(
                            'Provider',
                            booking.staffName!,
                            textPrimary,
                            textSecondary,
                          ),
                        ],
                        if (booking.isHomeService) ...[
                          const SizedBox(height: 10),
                          _detailRow(
                            'Fulfillment',
                            'Home-Service Dispatch',
                            textPrimary,
                            textSecondary,
                          ),
                          if (booking
                              .parsedServiceAddress
                              .singleLineSummary
                              .isNotEmpty) ...[
                            const SizedBox(height: 10),
                            _detailRow(
                              'Address',
                              booking.parsedServiceAddress.singleLineSummary,
                              textPrimary,
                              textSecondary,
                            ),
                          ],
                        ],
                        const SizedBox(height: 24),
                        if (user?.canAccessAdminPortal == true) ...[
                          if (booking.status == 'confirmed') ...[
                            // Gene - Dec, 23, 2026: one-tap check-in for reception staff and owners
                            NeumorphicButton(
                              isPrimary: true,
                              onPressed: () async {
                                final messenger = ScaffoldMessenger.of(context);
                                try {
                                  await ref
                                      .read(bookingsProvider.notifier)
                                      .checkInBooking(booking.id);
                                  if (!context.mounted) return;
                                  messenger.showSnackBar(
                                    SnackBar(
                                      content: const Text(
                                        'Guest checked in successfully.',
                                      ),
                                      backgroundColor:
                                          NeumorphicColors.successFor(isDark),
                                      behavior: SnackBarBehavior.floating,
                                    ),
                                  );
                                } catch (e) {
                                  if (!context.mounted) return;
                                  messenger.showSnackBar(
                                    SnackBar(
                                      content: Text(
                                        AppErrorFormatter.format(
                                          e,
                                          context: AppErrorContext.booking,
                                        ),
                                      ),
                                      backgroundColor:
                                          NeumorphicColors.errorFor(isDark),
                                      behavior: SnackBarBehavior.floating,
                                    ),
                                  );
                                }
                              },
                              child: const Text('Check In Guest Now'),
                            ),
                            const SizedBox(height: 10),
                          ],
                          NeumorphicButton(
                            isPrimary: booking.status != 'confirmed',
                            onPressed: () => context.go('/admin'),
                            child: const Text('Open Reception Queue'),
                          ),
                          const SizedBox(height: 10),
                        ],
                        NeumorphicButton(
                          isPrimary: user?.canAccessAdminPortal != true,
                          onPressed: () => context.go('/my-bookings'),
                          child: const Text('View My Bookings'),
                        ),
                        const SizedBox(height: 10),
                        TextButton(
                          onPressed: () => context.go('/'),
                          child: const Text('Back to Discovery'),
                        ),
                      ],
                    ),
                  ),
          ),
        ),
      ),
    );
  }

  Widget _detailRow(
    String label,
    String value,
    Color textPrimary,
    Color textSecondary,
  ) {
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        SizedBox(
          width: 96,
          child: Text(
            label,
            style: TextStyle(
              fontSize: 12,
              fontWeight: FontWeight.w600,
              color: textSecondary,
            ),
          ),
        ),
        Expanded(
          child: Text(
            value,
            style: TextStyle(
              fontSize: 13,
              fontWeight: FontWeight.w700,
              color: textPrimary,
            ),
          ),
        ),
      ],
    );
  }
}
