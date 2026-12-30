// Gene - Nov, 04, 2026: Admin Payments & Invoices Tab with KPI summary cards, Stripe Express banner, and Neumorphic transaction ledger
// Gene - Nov, 08, 2026: Imported foundation.dart for kIsWeb origin-aware Stripe Connect return URLs
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
// Gene - Dec, 3, 2026: add services import for CSV ledger export
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';
import 'package:url_launcher/url_launcher.dart';

import '../../../../core/constants/supabase_config.dart';
import '../../../../core/theme/neumorphic_colors.dart';
// Gene - Nov, 22, 2026: Added AppErrorFormatter import for user-friendly payments load error display
import '../../../../core/utils/app_error_formatter.dart';
// Gene - Dec, 19, 2026: use blob download on web for CSV ledger export
import '../../../../core/utils/web_file_download.dart';
import '../../../../core/widgets/neumorphic_container.dart';
import '../../../../core/widgets/neumorphic_button.dart';
import '../../../../core/widgets/neumorphic_chip.dart';
import '../../../../core/widgets/neumorphic_text_field.dart';
import '../../../../core/widgets/status_badge.dart';
import '../../../../models/business.dart';
// Gene - Nov, 22, 2026: Added Booking, PlatformConfig, and BookingService imports for real balance-due sums & dynamic currency formatting
import '../../../../models/booking.dart';
import '../../../../models/platform_config.dart';
import '../../../../models/payment.dart';
import '../../../../services/booking_service.dart';
import '../../../../services/payment_service.dart';
import '../widgets/kpi_metric_card.dart';
import '../widgets/refund_dialog.dart';
// Gene - Dec, 25, 2026: import owner/admin promo code manager panel
import '../widgets/admin_promo_codes_panel.dart';

class PaymentsInvoicesTab extends ConsumerWidget {
  final Business business;

  const PaymentsInvoicesTab({super.key, required this.business});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final paymentsAsync = ref.watch(businessPaymentsProvider(business.id));
    final bookings = ref.watch(adminBookingsProvider(business.id));
    final stripeConnected =
        (business.stripeAccountId != null &&
            business.stripeAccountId!.isNotEmpty) ||
        business.stripeChargesEnabled;

    return paymentsAsync.when(
      loading: () => const Center(child: CircularProgressIndicator()),
      /*
      // Gene - Nov, 04, 2026: Raw error string leaked DB/network exception details in PaymentsInvoicesTab
      error: (e, _) => Center(child: Text('Error loading payments: $e')),
      */
      // Gene - Nov, 22, 2026: Display user-friendly error message when payments fail to load
      error: (e, _) => Center(
        child: Padding(
          padding: const EdgeInsets.all(24),
          child: Text(
            AppErrorFormatter.format(
              e,
              fallback: 'Unable to load payments right now. Please try again.',
            ),
            textAlign: TextAlign.center,
          ),
        ),
      ),
      data: (payments) {
        return PaymentsInvoicesView(
          payments: payments,
          businessId: business.id,
          stripeConnected: stripeConnected,
          bookings: bookings,
          currencyCode: business.currency,
          venueLabel: business.venueLabel,
          footerWidget: AdminPromoCodesPanel(
            businessId: business.id,
            currencyCode: business.currency,
          ),
        );
      },
    );
  }
}

class PaymentsInvoicesView extends StatefulWidget {
  final List<Payment> payments;
  final String businessId;
  final bool stripeConnected;
  final VoidCallback? onOpenStripeDashboard;
  final VoidCallback? onConnectStripe;
  final List<Booking>? bookings;
  final String currencyCode;
  final String venueLabel;
  // Gene - Dec, 25, 2026: optional Riverpod-backed footer widget (e.g. AdminPromoCodesPanel) so PaymentsInvoicesView remains ProviderScope-independent
  final Widget? footerWidget;

  const PaymentsInvoicesView({
    super.key,
    required this.payments,
    required this.businessId,
    this.stripeConnected = false,
    this.onOpenStripeDashboard,
    this.onConnectStripe,
    this.bookings,
    this.currencyCode = 'USD',
    this.venueLabel = 'Venue',
    this.footerWidget,
  });

  @override
  State<PaymentsInvoicesView> createState() => _PaymentsInvoicesViewState();
}

class _PaymentsInvoicesViewState extends State<PaymentsInvoicesView> {
  // Gene - Dec, 3, 2026: add search query, status filter, and CSV export helper for ledger auditing
  final TextEditingController _searchController = TextEditingController();
  String _searchQuery = '';
  String _statusFilter = 'all';

  @override
  void dispose() {
    _searchController.dispose();
    super.dispose();
  }

  List<Payment> get _filteredPayments {
    final q = _searchQuery.trim().toLowerCase();
    return widget.payments.where((p) {
      if (_statusFilter != 'all') {
        if (_statusFilter == 'refunded') {
          if (p.paymentStatus != 'refunded' &&
              p.paymentStatus != 'partially_refunded') {
            return false;
          }
        } else if (p.paymentStatus != _statusFilter) {
          return false;
        }
      }
      if (q.isEmpty) return true;
      final linkedBooking = widget.bookings
          ?.where((b) => b.id == p.bookingId)
          .firstOrNull;
      final clientName = (linkedBooking?.clientName ?? '').toLowerCase();
      final serviceName = (linkedBooking?.serviceName ?? '').toLowerCase();
      final refNum = (p.referenceNumber ?? '').toLowerCase();
      final method = p.paymentMethodLabel.toLowerCase();
      return clientName.contains(q) ||
          serviceName.contains(q) ||
          refNum.contains(q) ||
          method.contains(q) ||
          p.bookingId.toLowerCase().contains(q) ||
          p.id.toLowerCase().contains(q);
    }).toList();
  }

  String _escapeCsv(String value) {
    final sanitized = value.replaceAll('"', '""');
    // Prefix spreadsheet formula triggers to avoid CSV injection in Excel/Sheets
    final safe = RegExp(r'^[=+\-@]').hasMatch(sanitized)
        ? "'$sanitized"
        : sanitized;
    return '"$safe"';
  }

  Future<void> _exportCsv() async {
    final rows = _filteredPayments;
    final buffer = StringBuffer();
    buffer.writeln(
      'Date,Booking ID,Client,Service,Method,Reference,Gross,Net,Currency,Status',
    );
    final fmt = DateFormat('yyyy-MM-dd HH:mm');
    for (final p in rows) {
      final linked = widget.bookings
          ?.where((b) => b.id == p.bookingId)
          .firstOrNull;
      final client = linked?.clientName ?? p.clientId;
      final service = linked?.serviceName ?? p.bookingId;
      buffer.writeln(
        [
          _escapeCsv(fmt.format(p.createdAt)),
          _escapeCsv(p.bookingId),
          _escapeCsv(client),
          _escapeCsv(service),
          _escapeCsv(p.paymentMethodLabel),
          _escapeCsv(p.referenceNumber ?? ''),
          p.grossAmount.toStringAsFixed(2),
          p.netAmount.toStringAsFixed(2),
          // _escapeCsv(p.currency.toUpperCase()),
          // Gene - Dec, 30, 2026: export active PHP/USD display currency in CSV ledger
          _escapeCsv(PlatformConfig.resolveCurrencyCode(p.currency)),
          _escapeCsv(p.paymentStatus),
        ].join(','),
      );
    }
    final csvText = buffer.toString();
    await Clipboard.setData(ClipboardData(text: csvText));
    if (kIsWeb) {
      /*
      final dataUri = Uri.parse(
        'data:text/csv;charset=utf-8,${Uri.encodeComponent(csvText)}',
      );
      try {
        await launchUrl(dataUri, mode: LaunchMode.platformDefault);
      } catch (_) {}
      */
      // Gene - Dec, 19, 2026: trigger blob download instead of data: URI navigation
      await triggerWebFileDownload(
        content: csvText,
        filename: 'bookit-payments-ledger.csv',
        mimeType: 'text/csv;charset=utf-8',
      );
    }
    if (!mounted) return;
    ScaffoldMessenger.maybeOf(context)?.showSnackBar(
      SnackBar(
        content: Text(
          'Exported ${rows.length} ledger row${rows.length == 1 ? '' : 's'} (CSV copied to clipboard).',
        ),
        backgroundColor: NeumorphicColors.success,
        behavior: SnackBarBehavior.floating,
      ),
    );
  }

  /*
  // Financial calculation helpers
  double get _grossVolume {
    return widget.payments
        .where((p) => p.paymentStatus != 'refunded')
        .fold(0.0, (sum, p) => sum + p.grossAmount);
  }

  double get _netPayouts {
    return widget.payments
        .where((p) => p.paymentStatus != 'refunded')
        .fold(0.0, (sum, p) => sum + p.netAmount);
  }
  */
  // Gene - Dec, 23, 2026: count only settled payments (succeeded / partially_refunded) in Gross Volume and Net Payouts
  bool _isSettledPayment(Payment p) =>
      p.paymentStatus == 'succeeded' || p.paymentStatus == 'partially_refunded';

  int get _settledCount => widget.payments.where(_isSettledPayment).length;

  int get _pendingCount =>
      widget.payments.where((p) => p.paymentStatus == 'pending').length;

  double get _grossVolume {
    return widget.payments
        .where(_isSettledPayment)
        .fold(0.0, (sum, p) => sum + p.grossAmount);
  }

  double get _netPayouts {
    final bookingById = {
      for (final b in (widget.bookings ?? const <Booking>[])) b.id: b,
    };
    return widget.payments.where(_isSettledPayment).fold(0.0, (sum, p) {
      if (p.paymentStatus == 'partially_refunded') {
        final bk = bookingById[p.bookingId];
        if (bk != null && bk.amountPaid >= 0 && bk.amountPaid < p.grossAmount) {
          final refunded = p.grossAmount - bk.amountPaid;
          return sum + (p.netAmount - refunded).clamp(0.0, p.netAmount);
        }
      }
      return sum + p.netAmount;
    });
  }

  // Gene - Nov, 22, 2026: Compute true balancesDue from booking.amountDue across active bookings rather than estimating 50% of deposit payments
  double get _balancesDue {
    if (widget.bookings != null) {
      return widget.bookings!
          .where(
            (b) =>
                b.status != 'cancelled' &&
                b.status != 'rejected' &&
                b.status != 'no_show' &&
                b.amountDue > 0,
          )
          .fold(0.0, (sum, b) => sum + b.amountDue);
    }
    return widget.payments
        .where((p) => p.paymentStatus == 'deposit_paid')
        .fold(0.0, (sum, p) => sum + (p.grossAmount * 0.5));
  }

  /*
  double get _refundsTotal {
    return widget.payments
        .where((p) => p.paymentStatus == 'refunded' || p.paymentStatus == 'partially_refunded')
        .fold(0.0, (sum, p) => sum + p.grossAmount);
  }
  */
  // Gene - December, 2, 2026: Compute partial refund totals accurately using remaining booking amountPaid when available
  double get _refundsTotal {
    final bookingById = {
      for (final b in (widget.bookings ?? const <Booking>[])) b.id: b,
    };
    return widget.payments
        .where(
          (p) =>
              p.paymentStatus == 'refunded' ||
              p.paymentStatus == 'partially_refunded',
        )
        .fold(0.0, (sum, p) {
          if (p.paymentStatus == 'partially_refunded') {
            final bk = bookingById[p.bookingId];
            if (bk != null &&
                bk.amountPaid >= 0 &&
                bk.amountPaid < p.grossAmount) {
              return sum + (p.grossAmount - bk.amountPaid);
            }
          }
          return sum + p.grossAmount;
        });
  }

  void _openRefundDialog(Payment payment) {
    showDialog(
      context: context,
      builder: (ctx) => RefundDialog(payment: payment),
    );
  }

  String _resolveAdminReturnUrl() {
    if (kIsWeb && Uri.base.origin.startsWith('http')) {
      return '${Uri.base.origin}/admin';
    }
    return '${SupabaseConfig.normalizedAppBaseUrl}/admin';
  }

  // Gene - December, 2, 2026: Send canonical action 'login_link' (#26), use configured app base URL, and surface errors to users instead of silent catch
  Future<void> _handleStripeDashboard() async {
    if (widget.onOpenStripeDashboard != null) {
      widget.onOpenStripeDashboard!();
      return;
    }

    ProviderContainer? container;
    try {
      container = ProviderScope.containerOf(context, listen: false);
    } catch (_) {
      return;
    }

    try {
      await container
          .read(paymentServiceProvider)
          .launchConnectOnboarding(
            businessId: widget.businessId,
            returnUrl: _resolveAdminReturnUrl(),
            action: 'login_link',
          );
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.maybeOf(context)?.showSnackBar(
          SnackBar(
            content: Text(
              AppErrorFormatter.format(
                e,
                fallback: 'Unable to open Stripe Express dashboard right now. Please try again.',
              ),
            ),
            backgroundColor: NeumorphicColors.error,
          ),
        );
      }
    }
  }

  Future<void> _handleStripeConnect() async {
    if (widget.onConnectStripe != null) {
      widget.onConnectStripe!();
      return;
    }

    ProviderContainer? container;
    try {
      container = ProviderScope.containerOf(context, listen: false);
    } catch (_) {
      return;
    }

    try {
      await container
          .read(paymentServiceProvider)
          .launchConnectOnboarding(
            businessId: widget.businessId,
            returnUrl: _resolveAdminReturnUrl(),
            action: 'onboard',
          );
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.maybeOf(context)?.showSnackBar(
          SnackBar(
            content: Text(
              AppErrorFormatter.format(
                e,
                fallback: 'Unable to start Stripe Connect onboarding right now. Please try again.',
              ),
            ),
            backgroundColor: NeumorphicColors.error,
          ),
        );
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final accent = isDark
        ? NeumorphicColors.tealLight
        : NeumorphicColors.tealPrimary;

    return SingleChildScrollView(
      padding: const EdgeInsets.all(24),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          // Header
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      'Payments & Financial Invoices',
                      style: TextStyle(
                        fontSize: 22,
                        fontWeight: FontWeight.w800,
                        color: isDark
                            ? NeumorphicColors.darkTextPrimary
                            : NeumorphicColors.lightTextPrimary,
                      ),
                    ),
                    const SizedBox(height: 4),
                    Text(
                      'Track deposits, client card transactions, and automated clinic payouts',
                      // Gene - Dec, 3, 2026: use WCAG AA secondary text color instead of low-contrast black54 on #E6ECF5 canvas
                      style: TextStyle(
                        fontSize: 13,
                        color: isDark
                            ? NeumorphicColors.darkTextSecondary
                            : NeumorphicColors.lightTextSecondary,
                      ),
                    ),
                  ],
                ),
              ),
              if (widget.stripeConnected) ...[
                const SizedBox(width: 12),
                /*
                Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 12,
                    vertical: 6,
                  ),
                  decoration: BoxDecoration(
                    color: NeumorphicColors.success.withValues(alpha: 0.15),
                    borderRadius: BorderRadius.circular(16),
                    border: Border.all(
                      color: NeumorphicColors.success.withValues(alpha: 0.3),
                    ),
                  ),
                  child: const Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Icon(
                        Icons.check_circle_rounded,
                        color: NeumorphicColors.success,
                        size: 16,
                      ),
                      SizedBox(width: 6),
                      Text(
                        'Stripe Express Active',
                        style: TextStyle(
                          color: NeumorphicColors.success,
                          fontWeight: FontWeight.w700,
                          fontSize: 12,
                        ),
                      ),
                    ],
                  ),
                ),
                */
                // Gene - Dec, 30, 2026: use theme-aware successFor shade so badge passes light-mode contrast
                Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 12,
                    vertical: 6,
                  ),
                  decoration: BoxDecoration(
                    color: NeumorphicColors.successFor(isDark)
                        .withValues(alpha: 0.15),
                    borderRadius: BorderRadius.circular(16),
                    border: Border.all(
                      color: NeumorphicColors.successFor(isDark)
                          .withValues(alpha: 0.35),
                    ),
                  ),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Icon(
                        Icons.check_circle_rounded,
                        color: NeumorphicColors.successFor(isDark),
                        size: 16,
                      ),
                      const SizedBox(width: 6),
                      Text(
                        'Stripe Express Active',
                        style: TextStyle(
                          color: NeumorphicColors.successFor(isDark),
                          fontWeight: FontWeight.w700,
                          fontSize: 12,
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            ],
          ),
          const SizedBox(height: 24),

          // 1. Top KPI Row: Gross Volume, Net Payouts, Balances Due at Clinic, Refunds
          LayoutBuilder(
            builder: (context, constraints) {
              final isWide = constraints.maxWidth > 900;
              final cardWidth = isWide
                  ? (constraints.maxWidth - (3 * 16)) / 4
                  : (constraints.maxWidth - 16) / 2;

              return Wrap(
                spacing: 16,
                runSpacing: 16,
                children: [
                  SizedBox(
                    width: cardWidth,
                    height: 130,
                    child: KpiMetricCard(
                      label: 'Gross Volume',
                      value: PlatformConfig.formatCurrency(
                        _grossVolume,
                        currencyCode: widget.currencyCode,
                      ),
                      icon: Icons.monetization_on_rounded,
                      accentColor: accent,
                      /*
                      subtitle:
                          '${widget.payments.length} transactions processed',
                      */
                      subtitle: _pendingCount > 0
                          ? '$_settledCount settled, $_pendingCount pending'
                          : '$_settledCount settled transactions',
                    ),
                  ),
                  SizedBox(
                    width: cardWidth,
                    height: 130,
                    child: KpiMetricCard(
                      label: 'Net Payouts',
                      value: PlatformConfig.formatCurrency(
                        _netPayouts,
                        currencyCode: widget.currencyCode,
                      ),
                      icon: Icons.account_balance_wallet_rounded,
                      accentColor: NeumorphicColors.success,
                      subtitle: 'Transferred via Stripe Express',
                    ),
                  ),
                  SizedBox(
                    width: cardWidth,
                    height: 130,
                    child: KpiMetricCard(
                      label: 'Balances Due at ${widget.venueLabel}',
                      value: PlatformConfig.formatCurrency(
                        _balancesDue,
                        currencyCode: widget.currencyCode,
                      ),
                      icon: Icons.pending_actions_rounded,
                      accentColor: NeumorphicColors.warning,
                      subtitle: 'Payable at reception',
                    ),
                  ),
                  SizedBox(
                    width: cardWidth,
                    height: 130,
                    child: KpiMetricCard(
                      label: 'Refunds',
                      value: PlatformConfig.formatCurrency(
                        _refundsTotal,
                        currencyCode: widget.currencyCode,
                      ),
                      icon: Icons.replay_rounded,
                      accentColor: NeumorphicColors.error,
                      subtitle: 'Reversed transactions',
                    ),
                  ),
                ],
              );
            },
          ),
          const SizedBox(height: 28),

          // 2. Stripe Express Banner
          _buildStripeBanner(isDark, accent),
          const SizedBox(height: 32),

          // 3. Neumorphic DataTable Transaction Ledger
          Wrap(
            alignment: WrapAlignment.spaceBetween,
            crossAxisAlignment: WrapCrossAlignment.center,
            spacing: 12,
            runSpacing: 10,
            children: [
              Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Text(
                    'Transaction Ledger',
                    style: TextStyle(
                      fontSize: 18,
                      fontWeight: FontWeight.w800,
                      color: isDark
                          ? NeumorphicColors.darkTextPrimary
                          : NeumorphicColors.lightTextPrimary,
                    ),
                  ),
                  const SizedBox(width: 10),
                  Text(
                    // 'Showing ${widget.payments.length} records',
                    'Showing ${_filteredPayments.length} of ${widget.payments.length}',
                    style: TextStyle(
                      fontSize: 12,
                      color: isDark
                          ? NeumorphicColors.darkTextSecondary
                          : NeumorphicColors.lightTextSecondary,
                    ),
                  ),
                ],
              ),
              if (widget.payments.isNotEmpty)
                NeumorphicButton(
                  height: 48,
                  padding: const EdgeInsets.symmetric(horizontal: 14),
                  onPressed: _exportCsv,
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Icon(Icons.download_rounded, size: 16, color: accent),
                      const SizedBox(width: 6),
                      Text(
                        'Export CSV',
                        style: TextStyle(
                          fontSize: 12,
                          fontWeight: FontWeight.w700,
                          color: accent,
                        ),
                      ),
                    ],
                  ),
                ),
            ],
          ),
          if (widget.payments.isNotEmpty) ...[
            const SizedBox(height: 12),
            NeumorphicTextField(
              controller: _searchController,
              hintText: 'Search client, service, reference #, or method...',
              prefixIcon: Icon(Icons.search_rounded, size: 18, color: accent),
              suffixIcon: _searchQuery.isNotEmpty
                  ? IconButton(
                      tooltip: 'Clear search',
                      icon: const Icon(Icons.clear_rounded, size: 18),
                      onPressed: () {
                        _searchController.clear();
                        setState(() => _searchQuery = '');
                      },
                    )
                  : null,
              onChanged: (val) => setState(() => _searchQuery = val),
            ),
            const SizedBox(height: 10),
            Wrap(
              spacing: 8,
              runSpacing: 8,
              children: [
                NeumorphicChip(
                  label: 'All',
                  isSelected: _statusFilter == 'all',
                  onTap: () => setState(() => _statusFilter = 'all'),
                ),
                NeumorphicChip(
                  label: 'Succeeded',
                  isSelected: _statusFilter == 'succeeded',
                  onTap: () => setState(() => _statusFilter = 'succeeded'),
                ),
                NeumorphicChip(
                  label: 'Pending',
                  isSelected: _statusFilter == 'pending',
                  onTap: () => setState(() => _statusFilter = 'pending'),
                ),
                NeumorphicChip(
                  label: 'Refunded',
                  isSelected: _statusFilter == 'refunded',
                  onTap: () => setState(() => _statusFilter = 'refunded'),
                ),
              ],
            ),
          ],
          const SizedBox(height: 14),

          _buildLedgerTable(isDark, accent),
          // Gene - Dec, 25, 2026: render owner/admin promo code manager when supplied by PaymentsInvoicesTab
          if (widget.footerWidget != null) ...[
            const SizedBox(height: 24),
            widget.footerWidget!,
          ],
        ],
      ),
    );
  }

  Widget _buildStripeBanner(bool isDark, Color accent) {
    return LayoutBuilder(
      builder: (context, constraints) {
        final isNarrow = constraints.maxWidth < 680;

        if (widget.stripeConnected) {
          return NeumorphicContainer(
            borderRadius: 20.0,
            padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 18),
            child: isNarrow
                ? Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        children: [
                          NeumorphicContainer(
                            isCircle: true,
                            width: 44,
                            height: 44,
                            child: const Icon(
                              Icons.shield_outlined,
                              color: NeumorphicColors.tealPrimary,
                              size: 22,
                            ),
                          ),
                          const SizedBox(width: 14),
                          Expanded(
                            child: Text(
                              'Stripe Express Account Active',
                              style: TextStyle(
                                fontSize: 15,
                                fontWeight: FontWeight.w700,
                                color: isDark
                                    ? NeumorphicColors.darkTextPrimary
                                    : NeumorphicColors.lightTextPrimary,
                              ),
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 8),
                      Text(
                        'Your business is authorized to collect card charges and deposits directly to your bank account.',
                        style: TextStyle(
                          fontSize: 12,
                          color: isDark
                              ? NeumorphicColors.darkTextSecondary
                              : NeumorphicColors.lightTextSecondary,
                        ),
                      ),
                      const SizedBox(height: 14),
                      NeumorphicButton(
                        isPrimary: true,
                        height: 44,
                        onPressed: _handleStripeDashboard,
                        child: const Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Icon(Icons.open_in_new_rounded, size: 16),
                            SizedBox(width: 8),
                            Text(
                              'Open Stripe Express Dashboard',
                              style: TextStyle(
                                fontWeight: FontWeight.w700,
                                fontSize: 13,
                              ),
                            ),
                          ],
                        ),
                      ),
                    ],
                  )
                : Row(
                    children: [
                      NeumorphicContainer(
                        isCircle: true,
                        width: 48,
                        height: 48,
                        child: const Icon(
                          Icons.shield_outlined,
                          color: NeumorphicColors.tealPrimary,
                          size: 24,
                        ),
                      ),
                      const SizedBox(width: 18),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              'Stripe Express Account Active',
                              style: TextStyle(
                                fontSize: 15,
                                fontWeight: FontWeight.w700,
                                color: isDark
                                    ? NeumorphicColors.darkTextPrimary
                                    : NeumorphicColors.lightTextPrimary,
                              ),
                            ),
                            const SizedBox(height: 2),
                            Text(
                              'Your business is authorized to collect card charges and deposits directly to your bank account.',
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
                      const SizedBox(width: 16),
                      NeumorphicButton(
                        isPrimary: true,
                        height: 44,
                        onPressed: _handleStripeDashboard,
                        child: const Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Icon(Icons.open_in_new_rounded, size: 16),
                            SizedBox(width: 8),
                            Text(
                              'Open Stripe Express Dashboard',
                              style: TextStyle(
                                fontWeight: FontWeight.w700,
                                fontSize: 13,
                              ),
                            ),
                          ],
                        ),
                      ),
                    ],
                  ),
          );
        } else {
          return NeumorphicContainer(
            borderRadius: 20.0,
            padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 20),
            child: isNarrow
                ? Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        children: [
                          NeumorphicContainer(
                            isCircle: true,
                            width: 44,
                            height: 44,
                            child: const Icon(
                              Icons.account_balance_rounded,
                              color: NeumorphicColors.warning,
                              size: 22,
                            ),
                          ),
                          const SizedBox(width: 14),
                          Expanded(
                            child: Text(
                              'Connect Stripe Express to Accept Online Payments',
                              style: TextStyle(
                                fontSize: 15,
                                fontWeight: FontWeight.w700,
                                color: isDark
                                    ? NeumorphicColors.darkTextPrimary
                                    : NeumorphicColors.lightTextPrimary,
                              ),
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 8),
                      Text(
                        'Set up your Stripe Connect account to enable credit card deposits and automatic client invoicing.',
                        style: TextStyle(
                          fontSize: 12,
                          color: isDark
                              ? NeumorphicColors.darkTextSecondary
                              : NeumorphicColors.lightTextSecondary,
                        ),
                      ),
                      const SizedBox(height: 14),
                      NeumorphicButton(
                        isPrimary: true,
                        height: 44,
                        onPressed: _handleStripeConnect,
                        child: const Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Icon(Icons.link_rounded, size: 18),
                            SizedBox(width: 8),
                            Text(
                              'Connect Stripe Express',
                              style: TextStyle(
                                fontWeight: FontWeight.w700,
                                fontSize: 13,
                              ),
                            ),
                          ],
                        ),
                      ),
                    ],
                  )
                : Row(
                    children: [
                      NeumorphicContainer(
                        isCircle: true,
                        width: 48,
                        height: 48,
                        child: const Icon(
                          Icons.account_balance_rounded,
                          color: NeumorphicColors.warning,
                          size: 24,
                        ),
                      ),
                      const SizedBox(width: 18),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              'Connect Stripe Express to Accept Online Payments',
                              style: TextStyle(
                                fontSize: 15,
                                fontWeight: FontWeight.w700,
                                color: isDark
                                    ? NeumorphicColors.darkTextPrimary
                                    : NeumorphicColors.lightTextPrimary,
                              ),
                            ),
                            const SizedBox(height: 2),
                            Text(
                              'Set up your Stripe Connect account to enable credit card deposits and automatic client invoicing.',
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
                      const SizedBox(width: 16),
                      NeumorphicButton(
                        isPrimary: true,
                        height: 44,
                        onPressed: _handleStripeConnect,
                        child: const Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Icon(Icons.link_rounded, size: 18),
                            SizedBox(width: 8),
                            Text(
                              'Connect Stripe Express',
                              style: TextStyle(
                                fontWeight: FontWeight.w700,
                                fontSize: 13,
                              ),
                            ),
                          ],
                        ),
                      ),
                    ],
                  ),
          );
        }
      },
    );
  }

  Widget _buildLedgerTable(bool isDark, Color accent) {
    if (widget.payments.isEmpty) {
      return NeumorphicContainer(
        borderRadius: 20.0,
        padding: const EdgeInsets.all(40),
        child: Center(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(
                Icons.receipt_long_rounded,
                size: 48,
                color: isDark ? Colors.white24 : Colors.black26,
              ),
              const SizedBox(height: 12),
              Text(
                'No transactions recorded yet',
                style: TextStyle(
                  fontSize: 16,
                  fontWeight: FontWeight.w700,
                  color: isDark
                      ? NeumorphicColors.darkTextPrimary
                      : NeumorphicColors.lightTextPrimary,
                ),
              ),
              const SizedBox(height: 4),
              Text(
                'Client payments and booking deposits will appear here in real-time.',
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
      );
    }

    final dateFormat = DateFormat('MMM dd, yyyy HH:mm');

    return NeumorphicContainer(
      borderRadius: 20.0,
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
      child: LayoutBuilder(
        builder: (context, constraints) {
          return SingleChildScrollView(
            scrollDirection: Axis.horizontal,
            child: ConstrainedBox(
              constraints: BoxConstraints(minWidth: constraints.maxWidth),
              child: DataTable(
                // columnSpacing: 24,
                // Gene - Dec, 30, 2026: tighten ledger spacing so Peso totals and status badges fit on 1440px screens
                columnSpacing: 16,
                horizontalMargin: 12,
                headingRowHeight: 48,
                dataRowMinHeight: 52,
                dataRowMaxHeight: 64,
                /*
                columns: const [
                  DataColumn(label: Text('Date', style: TextStyle(fontWeight: FontWeight.w800))),
                  DataColumn(label: Text('Client', style: TextStyle(fontWeight: FontWeight.w800))),
                  DataColumn(label: Text('Service / Booking', style: TextStyle(fontWeight: FontWeight.w800))),
                  DataColumn(label: Text('Total', style: TextStyle(fontWeight: FontWeight.w800))),
                  DataColumn(label: Text('Paid', style: TextStyle(fontWeight: FontWeight.w800))),
                  DataColumn(label: Text('Due', style: TextStyle(fontWeight: FontWeight.w800))),
                  DataColumn(label: Text('Status', style: TextStyle(fontWeight: FontWeight.w800))),
                  DataColumn(label: Text('Actions', style: TextStyle(fontWeight: FontWeight.w800))),
                ],
                */
                // Gene - Nov 07, 2026: Added Method / Ref # column to Transaction Ledger for GCash, Maya, Bank Transfer, and Stripe auditing
                columns: const [
                  DataColumn(
                    label: Text(
                      'Date',
                      style: TextStyle(fontWeight: FontWeight.w800),
                    ),
                  ),
                  DataColumn(
                    label: Text(
                      'Client',
                      style: TextStyle(fontWeight: FontWeight.w800),
                    ),
                  ),
                  DataColumn(
                    label: Text(
                      'Service / Booking',
                      style: TextStyle(fontWeight: FontWeight.w800),
                    ),
                  ),
                  DataColumn(
                    label: Text(
                      'Method / Ref #',
                      style: TextStyle(fontWeight: FontWeight.w800),
                    ),
                  ),
                  DataColumn(
                    label: Text(
                      'Total',
                      style: TextStyle(fontWeight: FontWeight.w800),
                    ),
                  ),
                  DataColumn(
                    label: Text(
                      'Paid',
                      style: TextStyle(fontWeight: FontWeight.w800),
                    ),
                  ),
                  DataColumn(
                    label: Text(
                      'Due',
                      style: TextStyle(fontWeight: FontWeight.w800),
                    ),
                  ),
                  DataColumn(
                    label: Text(
                      'Status',
                      style: TextStyle(fontWeight: FontWeight.w800),
                    ),
                  ),
                  DataColumn(
                    label: Text(
                      'Actions',
                      style: TextStyle(fontWeight: FontWeight.w800),
                    ),
                  ),
                ],
                // rows: widget.payments.map((p) {
                rows: _filteredPayments.map((p) {
                  final linkedBooking = widget.bookings
                      ?.where((b) => b.id == p.bookingId)
                      .firstOrNull;
                  final clientDisplay =
                      linkedBooking?.clientName ??
                      (p.clientId.length > 8
                          ? 'Client #${p.clientId.substring(0, 8)}'
                          : 'Client #${p.clientId}');
                  final bookingDisplay =
                      linkedBooking?.serviceName ??
                      (p.bookingId.length > 8
                          ? 'Booking #${p.bookingId.substring(0, 8)}'
                          : 'Booking #${p.bookingId}');
                  final isRefunded = p.paymentStatus == 'refunded';
                  final dueForRow = isRefunded
                      ? 0.0
                      : (linkedBooking?.amountDue ?? 0.0);
                  final methodDisplay =
                      p.referenceNumber != null && p.referenceNumber!.isNotEmpty
                      ? '${p.paymentMethodLabel} (${p.referenceNumber})'
                      : p.paymentMethodLabel;

                  return DataRow(
                    cells: [
                      DataCell(
                        Text(
                          dateFormat.format(p.createdAt),
                          // Gene - Dec, 30, 2026: keep ledger dates and amounts on a single line
                          maxLines: 1,
                          softWrap: false,
                          style: const TextStyle(
                            fontSize: 12,
                            fontWeight: FontWeight.w500,
                          ),
                        ),
                      ),
                      DataCell(
                        ConstrainedBox(
                          constraints: const BoxConstraints(maxWidth: 150),
                          child: Text(
                            clientDisplay,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: const TextStyle(
                              fontSize: 12,
                              fontWeight: FontWeight.w600,
                            ),
                          ),
                        ),
                      ),
                      DataCell(
                        ConstrainedBox(
                          constraints: const BoxConstraints(maxWidth: 185),
                          child: Text(
                            bookingDisplay,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: TextStyle(
                              fontSize: 12,
                              color: isDark ? Colors.white70 : Colors.black87,
                            ),
                          ),
                        ),
                      ),
                      DataCell(
                        ConstrainedBox(
                          constraints: const BoxConstraints(maxWidth: 185),
                          child: Text(
                            methodDisplay,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: TextStyle(
                              fontSize: 12,
                              fontWeight: FontWeight.w700,
                              // color: p.paymentMethod == 'gcash'
                              //     ? const Color(0xFF007DFE)
                              //     : (p.paymentMethod == 'maya'
                              //           ? const Color(0xFF00B14F)
                              //           : accent),
                              // Gene - Dec, 3, 2026: use WCAG AA accessible GCash/Maya brand shades across light and dark modes
                              color: p.paymentMethod == 'gcash'
                                  ? (isDark
                                        ? const Color(0xFF60A5FA)
                                        : const Color(0xFF0052CC))
                                  : (p.paymentMethod == 'maya'
                                        ? (isDark
                                              ? const Color(0xFF34D399)
                                              : const Color(0xFF066A34))
                                        : accent),
                            ),
                          ),
                        ),
                      ),
                      DataCell(
                        Text(
                          PlatformConfig.formatCurrency(
                            p.grossAmount,
                            currencyCode: p.currency.toUpperCase(),
                          ),
                          maxLines: 1,
                          softWrap: false,
                          style: const TextStyle(
                            fontSize: 13,
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                      ),
                      DataCell(
                        Text(
                          isRefunded
                              ? PlatformConfig.formatCurrency(
                                  0.0,
                                  currencyCode: p.currency.toUpperCase(),
                                )
                              : PlatformConfig.formatCurrency(
                                  p.grossAmount,
                                  currencyCode: p.currency.toUpperCase(),
                                ),
                          maxLines: 1,
                          softWrap: false,
                          style: TextStyle(
                            fontSize: 13,
                            fontWeight: FontWeight.w700,
                            /*
                            color: isRefunded ? NeumorphicColors.error : accent,
                            */
                            // Gene - Dec, 25, 2026: use errorFor(isDark) for dark-mode refund row contrast
                            color: isRefunded
                                ? NeumorphicColors.errorFor(isDark)
                                : accent,
                          ),
                        ),
                      ),
                      // Gene - December, 2, 2026: Render actual linked booking balance due rather than hardcoded 0.0
                      DataCell(
                        Text(
                          PlatformConfig.formatCurrency(
                            dueForRow,
                            currencyCode: p.currency.toUpperCase(),
                          ),
                          maxLines: 1,
                          softWrap: false,
                          style: TextStyle(
                            fontSize: 12,
                            fontWeight: dueForRow > 0
                                ? FontWeight.w700
                                : FontWeight.normal,
                            color: dueForRow > 0
                                ? NeumorphicColors.warningFor(isDark)
                                : (isDark
                                      ? NeumorphicColors.darkTextSecondary
                                      : NeumorphicColors.lightTextSecondary),
                          ),
                        ),
                      ),
                      DataCell(StatusBadge(status: p.paymentStatus)),
                      DataCell(
                        Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            // if (!isRefunded)
                            // Gene - Dec, 3, 2026: only offer refunds on settled or partially refunded payments
                            if (p.paymentStatus == 'succeeded' ||
                                p.paymentStatus == 'partially_refunded')
                              IconButton(
                                icon: const Icon(
                                  Icons.replay_rounded,
                                  size: 18,
                                ),
                                tooltip: 'Issue Refund',
                                /*
                                color: NeumorphicColors.error,
                                */
                                // Gene - Dec, 25, 2026: use errorFor(isDark) for refund icon button contrast
                                color: NeumorphicColors.errorFor(isDark),
                                onPressed: () => _openRefundDialog(p),
                              ),
                            if (p.receiptUrl != null)
                              IconButton(
                                icon: const Icon(
                                  Icons.receipt_long_rounded,
                                  size: 18,
                                ),
                                tooltip: 'View Stripe Receipt',
                                color: accent,
                                onPressed: () async {
                                  final uri = Uri.parse(p.receiptUrl!);
                                  if (await canLaunchUrl(uri)) {
                                    await launchUrl(
                                      uri,
                                      mode: LaunchMode.externalApplication,
                                    );
                                  }
                                },
                              ),
                          ],
                        ),
                      ),
                    ],
                  );
                }).toList(),
              ),
            ),
          );
        },
      ),
    );
  }
}
