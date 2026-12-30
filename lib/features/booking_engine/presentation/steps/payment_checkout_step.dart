// Gene - Nov, 04, 2026: Tactile Neumorphic Payment Checkout step with deposit breakdown and Stripe integration
import 'package:flutter/material.dart';
// Gene - Nov 07, 2026: Added Clipboard and QrImageView imports for hybrid GCash, Maya, and Bank Transfer checkout
import 'package:flutter/services.dart';
import 'package:qr_flutter/qr_flutter.dart';

import '../../../../core/theme/neumorphic_colors.dart';
import '../../../../core/widgets/neumorphic_container.dart';
import '../../../../core/widgets/neumorphic_button.dart';
import '../../../../core/widgets/neumorphic_text_field.dart';
// Gene - Nov, 22, 2026: Added SupabaseConfig and PlatformConfig for release-safe manual checkout validation and multi-currency formatting
import '../../../../core/constants/supabase_config.dart';
import '../../../../models/platform_config.dart';
import '../../../../models/business.dart';
import '../../../../models/service_item.dart';
// Gene - Dec, 25, 2026: import PromoValidationResult and PromoCodeInputCard for checkout vouchers and multi-service summaries
import '../../../../models/promo_code.dart';
import '../widgets/promo_code_input_card.dart';

/*
class PaymentCheckoutStep extends StatelessWidget {
  final ServiceItem? service;
  final double totalPrice;
  final double dueToday;
  final double dueAtVenue;
  final String? practitionerName;
  final VoidCallback onProceed;
  final bool isLoading;

  const PaymentCheckoutStep({
    super.key,
    this.service,
    required this.totalPrice,
    required this.dueToday,
    required this.dueAtVenue,
    this.practitionerName,
    required this.onProceed,
    this.isLoading = false,
  });
*/

// Gene - Nov, 22, 2026: Added optional PlatformConfig for DB-driven payment channel labels & multi-currency formatting + release-mode validation
class PaymentCheckoutStep extends StatefulWidget {
  final ServiceItem? service;
  final Business? business;
  final PlatformConfig? platformConfig;
  final double totalPrice;
  final double dueToday;
  final double dueAtVenue;
  final String? practitionerName;
  final VoidCallback onProceed;
  final bool isLoading;
  final String selectedPaymentMethod;
  final ValueChanged<String>? onPaymentMethodChanged;
  final String initialReferenceNumber;
  final ValueChanged<String>? onReferenceNumberChanged;
  final String initialSenderAccount;
  final ValueChanged<String>? onSenderAccountChanged;
  // Gene - Dec, 01, 2026: Added optional home-service mobilization fee & address summary display fields
  final bool isHomeService;
  final double travelFee;
  final String? serviceAddressSummary;
  // Gene - Dec, 25, 2026: optional multi-service list, promo code wiring, and recurring visit count
  final List<ServiceItem> selectedServices;
  final double subtotalAmount;
  final double discountAmount;
  final PromoValidationResult? appliedPromo;
  final Future<PromoValidationResult> Function(String code)? onApplyPromo;
  final VoidCallback? onRemovePromo;
  final int recurringVisitCount;
  final String? recurringFrequencyLabel;

  const PaymentCheckoutStep({
    super.key,
    this.service,
    this.business,
    this.platformConfig,
    required this.totalPrice,
    required this.dueToday,
    required this.dueAtVenue,
    this.practitionerName,
    required this.onProceed,
    this.isLoading = false,
    this.selectedPaymentMethod = 'stripe_card',
    this.onPaymentMethodChanged,
    this.initialReferenceNumber = '',
    this.onReferenceNumberChanged,
    this.initialSenderAccount = '',
    this.onSenderAccountChanged,
    this.isHomeService = false,
    this.travelFee = 0.0,
    this.serviceAddressSummary,
    this.selectedServices = const [],
    this.subtotalAmount = 0.0,
    this.discountAmount = 0.0,
    this.appliedPromo,
    this.onApplyPromo,
    this.onRemovePromo,
    this.recurringVisitCount = 1,
    this.recurringFrequencyLabel,
  });

  @override
  State<PaymentCheckoutStep> createState() => _PaymentCheckoutStepState();
}

class _PaymentCheckoutStepState extends State<PaymentCheckoutStep> {
  late String _activeMethod;
  late TextEditingController _referenceController;
  late TextEditingController _senderController;
  String? _validationError;

  @override
  void initState() {
    super.initState();
    _activeMethod = _resolveInitialMethod(widget.selectedPaymentMethod);
    _referenceController = TextEditingController(
      text: widget.initialReferenceNumber,
    );
    _senderController = TextEditingController(
      text: widget.initialSenderAccount,
    );
    // Gene - December, 2, 2026: Sync auto-resolved payment method back to wizard provider when requested method is disabled (#24)
    if (_activeMethod != widget.selectedPaymentMethod) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) widget.onPaymentMethodChanged?.call(_activeMethod);
      });
    }
  }

  String _resolveInitialMethod(String requested) {
    final cfg = widget.business?.paymentMethodsConfig;
    if (cfg == null) return requested;
    bool isEnabled(String method) {
      switch (method) {
        case 'gcash':
          return cfg['gcash_enabled'] == true;
        case 'maya':
          return cfg['maya_enabled'] == true;
        case 'bank_transfer':
          return cfg['bank_enabled'] == true;
        case 'stripe_card':
        default:
          return cfg['stripe_enabled'] != false;
      }
    }

    if (isEnabled(requested)) return requested;
    for (final candidate in const [
      'stripe_card',
      'gcash',
      'maya',
      'bank_transfer',
    ]) {
      if (isEnabled(candidate)) return candidate;
    }
    return requested;
  }

  @override
  void didUpdateWidget(covariant PaymentCheckoutStep oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.selectedPaymentMethod != widget.selectedPaymentMethod) {
      _activeMethod = widget.selectedPaymentMethod;
    }
  }

  @override
  void dispose() {
    _referenceController.dispose();
    _senderController.dispose();
    super.dispose();
  }

  void _selectMethod(String method) {
    setState(() {
      _activeMethod = method;
      _validationError = null;
    });
    widget.onPaymentMethodChanged?.call(method);
  }

  void _autoFillDemoDetails() {
    final String demoRef;
    final String demoSender;
    if (_activeMethod == 'gcash') {
      demoRef = '9018472615243';
      demoSender = 'Juan Dela Cruz (0917-882-1045)';
    } else if (_activeMethod == 'maya') {
      demoRef = 'MYA-8849201742';
      demoSender = 'Juan Dela Cruz (0918-334-9921)';
    } else {
      demoRef = 'INSTAPAY-77482910';
      demoSender = 'BPI Savings •••• 4821';
    }
    setState(() {
      _referenceController.text = demoRef;
      _senderController.text = demoSender;
    });
    widget.onReferenceNumberChanged?.call(demoRef);
    widget.onSenderAccountChanged?.call(demoSender);
  }

  String _submitButtonLabel(bool isPayOnArrival) {
    // Gene - Dec, 25, 2026: show complimentary voucher confirmation when 100% promo reduces total to zero
    if (widget.totalPrice <= 0 && widget.discountAmount > 0) {
      return 'Confirm Complimentary Booking';
    }
    if (isPayOnArrival) {
      return 'Confirm Booking (Pay on Arrival)';
    }
    switch (_activeMethod) {
      case 'gcash':
        return 'Submit GCash Payment';
      case 'maya':
        return 'Submit Maya Payment';
      case 'bank_transfer':
        return 'Submit Bank Transfer';
      case 'stripe_card':
      default:
        return 'Pay via Stripe';
    }
  }

  IconData _submitButtonIcon(bool isPayOnArrival) {
    if (isPayOnArrival) return Icons.check_circle_outline;
    switch (_activeMethod) {
      case 'gcash':
      case 'maya':
        return Icons.qr_code_2_rounded;
      case 'bank_transfer':
        return Icons.account_balance_rounded;
      case 'stripe_card':
      default:
        return Icons.payment;
    }
  }

  @override
  Widget build(BuildContext context) {
    final service = widget.service;
    final totalPrice = widget.totalPrice;
    final dueToday = widget.dueToday;
    final dueAtVenue = widget.dueAtVenue;
    final practitionerName = widget.practitionerName;
    final isLoading = widget.isLoading;
    final onProceed = widget.onProceed;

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

    final isPayOnArrival =
        dueToday <= 0 ||
        service?.paymentPolicy == 'pay_at_venue' ||
        service?.paymentPolicy == 'free_consultation';
    final currencyCode =
        widget.business?.currency ?? service?.currency ?? 'USD';
    final config = widget.platformConfig ?? PlatformConfig.defaults();
    final venueLabel = widget.business?.venueLabel ?? 'Venue';
    final bookingLabelLower =
        widget.business?.bookingLabel.toLowerCase() ?? 'booking';

    final allowDemoDefaults =
        SupabaseConfig.isDemoModeEnabled && !SupabaseConfig.isConfigured;
    final paymentConfig =
        widget.business?.paymentMethodsConfig ??
        (allowDemoDefaults
            ? const {
                'stripe_enabled': true,
                'gcash_enabled': true,
                'gcash_account_name': 'BookIt Partner Account',
                'gcash_number': '0917-555-0199',
                'maya_enabled': true,
                'maya_account_name': 'BookIt Partner Account',
                'maya_number': '0918-555-0244',
                'bank_enabled': true,
                'bank_name': 'BDO Unibank / BPI',
                'bank_account_name': 'BookIt Partner Account',
                'bank_account_number': '0042-8819-3021',
              }
            : const {'stripe_enabled': true});

    return SingleChildScrollView(
      padding: const EdgeInsets.symmetric(vertical: 8),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          // Header / Instruction
          Text(
            'Review & Payment',
            style: TextStyle(
              fontSize: 20,
              fontWeight: FontWeight.w800,
              color: textPrimary,
            ),
          ),
          const SizedBox(height: 6),
          Text(
            'Confirm $bookingLabelLower details and complete checkout securely.',
            style: TextStyle(fontSize: 13, color: textSecondary),
          ),
          const SizedBox(height: 20),

          // 1. Raised Neumorphic Container: Service & Practitioner Details
          NeumorphicContainer(
            borderRadius: 20.0,
            padding: const EdgeInsets.all(20),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    Text(
                      'SELECTED SERVICE',
                      style: TextStyle(
                        fontSize: 11,
                        fontWeight: FontWeight.w800,
                        letterSpacing: 1.2,
                        color: accent,
                      ),
                    ),
                    Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 10,
                        vertical: 4,
                      ),
                      decoration: BoxDecoration(
                        color: accent.withValues(alpha: 0.12),
                        borderRadius: BorderRadius.circular(12),
                      ),
                      child: Text(
                        // Gene - Nov, 22, 2026: Support free_consultation and deposit_required payment policy badges
                        (service?.paymentPolicy == 'deposit' ||
                                service?.paymentPolicy == 'deposit_required')
                            ? 'Deposit Policy'
                            : (service?.paymentPolicy == 'free_consultation'
                                  ? 'Free Session'
                                  : (service?.paymentPolicy == 'pay_at_venue'
                                        ? 'Pay at $venueLabel'
                                        : 'Full Payment')),
                        style: TextStyle(
                          fontSize: 11,
                          fontWeight: FontWeight.w700,
                          color: accent,
                        ),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 12),
                Text(
                  widget.selectedServices.length > 1
                      ? '${widget.selectedServices.first.name} + ${widget.selectedServices.length - 1} add-${widget.selectedServices.length == 2 ? 'on' : 'ons'}'
                      : (service?.name ?? 'Standard Appointment'),
                  style: TextStyle(
                    fontSize: 18,
                    fontWeight: FontWeight.w700,
                    color: textPrimary,
                  ),
                ),
                if (widget.selectedServices.length > 1) ...[
                  const SizedBox(height: 8),
                  ...widget.selectedServices.map(
                    (srv) => Padding(
                      padding: const EdgeInsets.only(bottom: 3),
                      child: Row(
                        children: [
                          Icon(Icons.check_rounded, size: 14, color: accent),
                          const SizedBox(width: 6),
                          Expanded(
                            child: Text(
                              '${srv.name} (${srv.formattedDuration})',
                              style: TextStyle(
                                fontSize: 12.5,
                                color: textSecondary,
                              ),
                            ),
                          ),
                          Text(
                            PlatformConfig.formatCurrency(
                              srv.price,
                              currencyCode: currencyCode,
                              currencies: config.supportedCurrencies,
                            ),
                            style: TextStyle(
                              fontSize: 12.5,
                              fontWeight: FontWeight.w600,
                              color: textPrimary,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                ],
                if (widget.recurringVisitCount > 1 &&
                    widget.recurringFrequencyLabel != null) ...[
                  const SizedBox(height: 8),
                  Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 10,
                      vertical: 5,
                    ),
                    decoration: BoxDecoration(
                      color: accent.withValues(alpha: 0.12),
                      borderRadius: BorderRadius.circular(10),
                    ),
                    child: Text(
                      'Recurring Series: ${widget.recurringVisitCount} visits (${widget.recurringFrequencyLabel}) · Visit 1 paid today',
                      style: TextStyle(
                        fontSize: 11.5,
                        fontWeight: FontWeight.w700,
                        color: accent,
                      ),
                    ),
                  ),
                ],
                const SizedBox(height: 10),
                Row(
                  children: [
                    Icon(Icons.schedule, size: 16, color: accent),
                    const SizedBox(width: 6),
                    Text(
                      // service?.formattedDuration ?? '30 min',
                      // Gene - Dec, 30, 2026: sum bundled cart duration on Step 4 instead of showing first service only
                      widget.selectedServices.length > 1
                          ? '${widget.selectedServices.fold<int>(0, (sum, s) => sum + s.durationMinutes)} min'
                          : (service?.formattedDuration ?? '30 min'),
                      style: TextStyle(
                        fontSize: 13,
                        fontWeight: FontWeight.w600,
                        color: textSecondary,
                      ),
                    ),
                    if (practitionerName != null &&
                        practitionerName.isNotEmpty) ...[
                      const SizedBox(width: 16),
                      Icon(Icons.person_outline, size: 16, color: accent),
                      const SizedBox(width: 6),
                      Expanded(
                        child: Text(
                          practitionerName,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(
                            fontSize: 13,
                            fontWeight: FontWeight.w600,
                            color: textSecondary,
                          ),
                        ),
                      ),
                    ],
                  ],
                ),
                // Gene - Dec, 01, 2026: Show Home Service address snippet inside checkout summary when applicable
                if (widget.isHomeService &&
                    widget.serviceAddressSummary != null &&
                    widget.serviceAddressSummary!.trim().isNotEmpty) ...[
                  const SizedBox(height: 10),
                  Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      // Icon(Icons.home_pin_outlined, size: 16, color: accent),
                      Icon(Icons.location_on_outlined, size: 16, color: accent),
                      const SizedBox(width: 6),
                      Expanded(
                        child: Text(
                          widget.serviceAddressSummary!,
                          style: TextStyle(
                            fontSize: 12.5,
                            fontWeight: FontWeight.w600,
                            color: textSecondary,
                          ),
                        ),
                      ),
                    ],
                  ),
                ],
              ],
            ),
          ),
          const SizedBox(height: 20),

          // Gene - Dec, 25, 2026: inline promo / voucher code input card
          if (widget.onApplyPromo != null && widget.onRemovePromo != null) ...[
            PromoCodeInputCard(
              currencyCode: currencyCode,
              appliedPromo: widget.appliedPromo,
              onApply: widget.onApplyPromo!,
              onRemove: widget.onRemovePromo!,
            ),
            const SizedBox(height: 16),
          ],

          // 2. Inset Neumorphic Container: Financial Breakdown
          NeumorphicContainer(
            borderRadius: 20.0,
            isInset: true,
            padding: const EdgeInsets.all(20),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Icon(Icons.receipt_long_outlined, size: 18, color: accent),
                    const SizedBox(width: 8),
                    Text(
                      'Payment Summary',
                      style: TextStyle(
                        fontSize: 14,
                        fontWeight: FontWeight.w700,
                        color: textPrimary,
                      ),
                    ),
                  ],
                ),
                const Divider(height: 24),

                // Gene - Dec, 01, 2026: Break out service price and mobilization fee for home-service bookings
                if (widget.isHomeService) ...[
                  _buildFeeRow(
                    context,
                    label: 'Service Package',
                    amount: PlatformConfig.formatCurrency(
                      (totalPrice - widget.travelFee).clamp(
                        0.0,
                        double.infinity,
                      ),
                      currencyCode: currencyCode,
                      currencies: config.supportedCurrencies,
                    ),
                    isBold: false,
                    textColor: textSecondary,
                  ),
                  const SizedBox(height: 8),
                  _buildFeeRow(
                    context,
                    label: 'Mobilization / Travel Fee',
                    amount: widget.travelFee <= 0
                        ? 'FREE'
                        : PlatformConfig.formatCurrency(
                            widget.travelFee,
                            currencyCode: currencyCode,
                            currencies: config.supportedCurrencies,
                          ),
                    isBold: false,
                    textColor: textSecondary,
                  ),
                  const SizedBox(height: 10),
                ],

                // Gene - Dec, 25, 2026: show subtotal and promo savings row when a voucher is applied
                if (widget.discountAmount > 0) ...[
                  _buildFeeRow(
                    context,
                    label: 'Subtotal',
                    amount: PlatformConfig.formatCurrency(
                      widget.subtotalAmount > 0
                          ? widget.subtotalAmount
                          : totalPrice + widget.discountAmount,
                      currencyCode: currencyCode,
                      currencies: config.supportedCurrencies,
                    ),
                    isBold: false,
                    textColor: textSecondary,
                  ),
                  const SizedBox(height: 8),
                  _buildFeeRow(
                    context,
                    label: 'Promo (${widget.appliedPromo?.code ?? 'DISCOUNT'})',
                    amount:
                        '-${PlatformConfig.formatCurrency(widget.discountAmount, currencyCode: currencyCode, currencies: config.supportedCurrencies)}',
                    isBold: true,
                    textColor: NeumorphicColors.successFor(isDark),
                  ),
                  const SizedBox(height: 10),
                ],

                // Total Fee
                _buildFeeRow(
                  context,
                  label: 'Total Fee',
                  amount: PlatformConfig.formatCurrency(
                    totalPrice,
                    currencyCode: currencyCode,
                    currencies: config.supportedCurrencies,
                  ),
                  isBold: true,
                  textColor: textPrimary,
                ),
                const SizedBox(height: 12),

                // Due Today / Deposit
                _buildFeeRow(
                  context,
                  label:
                      (service?.paymentPolicy == 'deposit' ||
                          service?.paymentPolicy == 'deposit_required' ||
                          dueAtVenue > 0)
                      ? 'Due Today (Deposit)'
                      : 'Due Today',
                  amount: PlatformConfig.formatCurrency(
                    dueToday,
                    currencyCode: currencyCode,
                    currencies: config.supportedCurrencies,
                  ),
                  isBold: true,
                  textColor: accent,
                ),

                // Remaining Balance Due at Venue
                if (dueAtVenue > 0) ...[
                  const SizedBox(height: 12),
                  _buildFeeRow(
                    context,
                    label: widget.isHomeService
                        ? 'Remaining Balance (On Arrival / Completion)'
                        : 'Remaining Balance (Due at $venueLabel)',
                    amount: PlatformConfig.formatCurrency(
                      dueAtVenue,
                      currencyCode: currencyCode,
                      currencies: config.supportedCurrencies,
                    ),
                    isBold: false,
                    textColor: textSecondary,
                  ),
                ],
                if (widget.business?.requiresManualPaymentVerification ==
                        true &&
                    !isPayOnArrival &&
                    _activeMethod != 'stripe_card') ...[
                  const SizedBox(height: 12),
                  Container(
                    padding: const EdgeInsets.all(10),
                    decoration: BoxDecoration(
                      color: NeumorphicColors.infoFor(isDark)
                          .withValues(alpha: 0.12),
                      borderRadius: BorderRadius.circular(10),
                    ),
                    child: Text(
                      'Dispatch Safety Hold: Transfers are checked by the provider before dispatching to your home.',
                      style: TextStyle(fontSize: 11.5, color: textPrimary),
                    ),
                  ),
                ],
              ],
            ),
          ),
          const SizedBox(height: 16),

          /*
          // Security Trust Info
          Row(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              Icon(Icons.lock_outline, size: 14, color: textSecondary),
              const SizedBox(width: 6),
              Text(
                'Guaranteed secure checkout via Stripe',
                style: TextStyle(
                  fontSize: 12,
                  color: textSecondary,
                ),
              ),
            ],
          ),
          const SizedBox(height: 24),

          // 3. Neumorphic Action Button
          NeumorphicButton(
            isPrimary: true,
            isLoading: isLoading,
            onPressed: isLoading ? null : onProceed,
            icon: isPayOnArrival ? Icons.check_circle_outline : Icons.payment,
            child: Text(
              isPayOnArrival
                  ? 'Confirm Booking (Pay on Arrival)'
                  : 'Pay via Stripe',
              style: const TextStyle(
                fontWeight: FontWeight.w700,
                fontSize: 15,
              ),
            ),
          ),
          */

          // Gene - Nov 07, 2026: Hybrid Payment Method Selector (Card via Stripe, GCash, Maya, Bank Transfer) & Transfer Proof Inputs
          if (!isPayOnArrival) ...[
            Text(
              'Select Payment Method',
              style: TextStyle(
                fontSize: 13,
                fontWeight: FontWeight.w700,
                color: textPrimary,
              ),
            ),
            const SizedBox(height: 10),
            SingleChildScrollView(
              scrollDirection: Axis.horizontal,
              child: Builder(
                builder: (context) {
                  // Gene - Dec, 30, 2026: list GCash, Maya, and Bank Transfer before Card when PHP is active
                  final isPhpDisplay =
                      PlatformConfig.resolveCurrencyCode(currencyCode) == 'PHP';
                  final cardChip = paymentConfig['stripe_enabled'] != false
                      ? Padding(
                          padding: const EdgeInsets.only(right: 10),
                          child: _buildMethodChip(
                            id: 'stripe_card',
                            label: 'Card (Stripe)',
                            icon: Icons.credit_card_rounded,
                            accent: accent,
                            isDark: isDark,
                          ),
                        )
                      : null;
                  final gcashChip = paymentConfig['gcash_enabled'] == true
                      ? Padding(
                          padding: const EdgeInsets.only(right: 10),
                          child: _buildMethodChip(
                            id: 'gcash',
                            label: 'GCash',
                            icon: Icons.account_balance_wallet_rounded,
                            // Gene - Dec, 25, 2026: darken GCash/Maya brand accents for >= 4.5:1 AA contrast
                            accent: isDark
                                ? const Color(0xFF60A5FA)
                                : const Color(0xFF0056B3),
                            isDark: isDark,
                          ),
                        )
                      : null;
                  final mayaChip = paymentConfig['maya_enabled'] == true
                      ? Padding(
                          padding: const EdgeInsets.only(right: 10),
                          child: _buildMethodChip(
                            id: 'maya',
                            label: 'Maya',
                            icon: Icons.qr_code_scanner_rounded,
                            accent: isDark
                                ? const Color(0xFF34D399)
                                : const Color(0xFF006837),
                            isDark: isDark,
                          ),
                        )
                      : null;
                  final bankChip = paymentConfig['bank_enabled'] == true
                      ? Padding(
                          padding: const EdgeInsets.only(right: 10),
                          child: _buildMethodChip(
                            id: 'bank_transfer',
                            label: isPhpDisplay
                                ? 'Bank / InstaPay'
                                : 'Bank Transfer',
                            icon: Icons.account_balance_rounded,
                            accent: accent,
                            isDark: isDark,
                          ),
                        )
                      : null;
                  final ordered = isPhpDisplay
                      ? [gcashChip, mayaChip, bankChip, cardChip]
                      : [cardChip, gcashChip, mayaChip, bankChip];
                  return Row(children: ordered.whereType<Widget>().toList());
                },
              ),
            ),
            const SizedBox(height: 14),
            if (_activeMethod != 'stripe_card') ...[
              _buildDirectTransferSection(
                context: context,
                paymentConfig: paymentConfig,
                dueToday: dueToday,
                accent: accent,
                textPrimary: textPrimary,
                textSecondary: textSecondary,
                isDark: isDark,
              ),
              const SizedBox(height: 16),
            ],
          ],

          // Security Trust Info
          Row(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              Icon(Icons.lock_outline, size: 14, color: textSecondary),
              const SizedBox(width: 6),
              Flexible(
                child: Text(
                  _activeMethod == 'stripe_card'
                      ? 'Guaranteed secure checkout via Stripe'
                      : 'Verified direct transfer with instant reference tracking',
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(fontSize: 12, color: textSecondary),
                ),
              ),
            ],
          ),
          const SizedBox(height: 20),

          // 3. Inline validation error & Neumorphic Action Button
          if (_validationError != null) ...[
            Semantics(
              container: true,
              liveRegion: true,
              child: Padding(
                padding: const EdgeInsets.only(bottom: 12),
                child: Text(
                  _validationError!,
                  textAlign: TextAlign.center,
                  style: TextStyle(
                    fontSize: 12,
                    fontWeight: FontWeight.w600,
                    /*
                    color: NeumorphicColors.error,
                    */
                    // Gene - Dec, 25, 2026: use dark-safe error color for inline validation
                    color: NeumorphicColors.errorFor(isDark),
                  ),
                ),
              ),
            ),
          ],
          NeumorphicButton(
            isPrimary: true,
            isLoading: isLoading,
            onPressed: isLoading
                ? null
                : () {
                    if (!isPayOnArrival &&
                        _activeMethod != 'stripe_card' &&
                        _referenceController.text.trim().isEmpty) {
                      if (SupabaseConfig.isDemoModeEnabled) {
                        _autoFillDemoDetails();
                      } else {
                        setState(() {
                          _validationError = 'Please enter your transaction reference number to proceed.';
                        });
                        return;
                      }
                    }
                    setState(() => _validationError = null);
                    onProceed();
                  },
            icon: _submitButtonIcon(isPayOnArrival),
            child: Text(
              _submitButtonLabel(isPayOnArrival),
              style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 15),
            ),
          ),
        ],
      ),
    );
  }

  // Gene - Nov 07, 2026: Helper widgets for hybrid payment method chip and GCash/Maya/Bank transfer panel
  Widget _buildMethodChip({
    required String id,
    required String label,
    required IconData icon,
    required Color accent,
    required bool isDark,
  }) {
    final isSelected = _activeMethod == id;
    /*
    return GestureDetector(
      onTap: () => _selectMethod(id),
      child: NeumorphicContainer(
        borderRadius: 14.0,
        isInset: isSelected,
        border: isSelected ? Border.all(color: accent, width: 1.8) : null,
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(
              icon,
              size: 16,
              color: isSelected
                  ? accent
                  : (isDark ? Colors.white70 : Colors.black54),
            ),
            const SizedBox(width: 6),
            Text(
              label,
              style: TextStyle(
                fontSize: 12,
                fontWeight: isSelected ? FontWeight.w800 : FontWeight.w600,
                color: isSelected
                    ? accent
                    : (isDark ? Colors.white : Colors.black87),
              ),
            ),
          ],
        ),
      ),
    );
    */
    // Gene - Dec, 23, 2026: make payment method chips keyboard-navigable with 48dp height and semantics
    return Semantics(
      button: true,
      selected: isSelected,
      label: label,
      child: FocusableActionDetector(
        mouseCursor: SystemMouseCursors.click,
        actions: <Type, Action<Intent>>{
          ActivateIntent: CallbackAction<ActivateIntent>(
            onInvoke: (_) {
              _selectMethod(id);
              return null;
            },
          ),
        },
        child: GestureDetector(
          behavior: HitTestBehavior.opaque,
          onTap: () => _selectMethod(id),
          child: ConstrainedBox(
            constraints: const BoxConstraints(minHeight: 48),
            child: Center(
              child: NeumorphicContainer(
                borderRadius: 14.0,
                isInset: isSelected,
                border: isSelected
                    ? Border.all(color: accent, width: 1.8)
                    : null,
                padding: const EdgeInsets.symmetric(
                  horizontal: 14,
                  vertical: 12,
                ),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Icon(
                      icon,
                      size: 16,
                      color: isSelected
                          ? accent
                          : (isDark ? Colors.white70 : Colors.black54),
                    ),
                    const SizedBox(width: 6),
                    Text(
                      label,
                      style: TextStyle(
                        fontSize: 12,
                        fontWeight: isSelected
                            ? FontWeight.w800
                            : FontWeight.w600,
                        color: isSelected
                            ? accent
                            : (isDark ? Colors.white : Colors.black87),
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildDirectTransferSection({
    required BuildContext context,
    required Map<String, dynamic> paymentConfig,
    required double dueToday,
    required Color accent,
    required Color textPrimary,
    required Color textSecondary,
    required bool isDark,
  }) {
    final bool isGcash = _activeMethod == 'gcash';
    final bool isMaya = _activeMethod == 'maya';
    final config = widget.platformConfig ?? PlatformConfig.defaults();
    final currencyCode =
        widget.business?.currency ?? widget.service?.currency ?? 'USD';
    final venueFallback = widget.business?.name ?? 'Merchant Account';
    final channelMeta = config.paymentChannels
        .cast<PaymentChannelOption?>()
        .firstWhere((c) => c?.id == _activeMethod, orElse: () => null);
    final String channelTitle =
        channelMeta?.channelTitle ??
        (isGcash
            ? 'GCash Express / QR Ph'
            : (isMaya ? 'Maya Digital Wallet' : 'Bank Transfer'));
    final String accountName = isGcash
        ? (paymentConfig['gcash_account_name'] as String? ?? venueFallback)
        : (isMaya
              ? (paymentConfig['maya_account_name'] as String? ?? venueFallback)
              : (paymentConfig['bank_account_name'] as String? ??
                    venueFallback));
    final String accountNumber = isGcash
        ? (paymentConfig['gcash_number'] as String? ?? '')
        : (isMaya
              ? (paymentConfig['maya_number'] as String? ?? '')
              : (paymentConfig['bank_account_number'] as String? ?? ''));
    final String? bankName = _activeMethod == 'bank_transfer'
        ? (paymentConfig['bank_name'] as String? ?? '')
        : null;
    final Color brandColor = isGcash
        ? const Color(0xFF007DFE)
        : (isMaya ? const Color(0xFF00B14F) : accent);

    // Gene - December, 2, 2026: Render official merchant QR Ph image/EMVCo payload when configured instead of unscannable bookit://pay URI (#24)
    final String? merchantQrUrl = isGcash
        ? (paymentConfig['gcash_qr_url'] as String?)
        : (isMaya
              ? (paymentConfig['maya_qr_url'] as String?)
              : (paymentConfig['bank_qr_url'] as String?));
    final String? emvQrPayload = isGcash
        ? (paymentConfig['gcash_qr_payload'] as String?)
        : (isMaya ? (paymentConfig['maya_qr_payload'] as String?) : null);

    return NeumorphicContainer(
      borderRadius: 18.0,
      isInset: true,
      padding: const EdgeInsets.all(16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Row(
                children: [
                  Icon(
                    isGcash || isMaya
                        ? Icons.qr_code_2_rounded
                        : Icons.account_balance_rounded,
                    color: brandColor,
                    size: 18,
                  ),
                  const SizedBox(width: 6),
                  Text(
                    channelTitle,
                    style: TextStyle(
                      fontSize: 13,
                      fontWeight: FontWeight.w800,
                      color: brandColor,
                    ),
                  ),
                ],
              ),
              if (SupabaseConfig.isDemoModeEnabled)
                TextButton.icon(
                  onPressed: _autoFillDemoDetails,
                  icon: Icon(Icons.bolt_rounded, size: 14, color: brandColor),
                  label: Text(
                    'Auto-Fill Demo Ref #',
                    style: TextStyle(
                      fontSize: 11,
                      fontWeight: FontWeight.w700,
                      color: brandColor,
                    ),
                  ),
                  /*
                  style: TextButton.styleFrom(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 8,
                      vertical: 4,
                    ),
                    minimumSize: Size.zero,
                    tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                  ),
                  */
                  // Gene - Dec, 25, 2026: keep >= 48dp touch target on demo helper button
                  style: TextButton.styleFrom(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 10,
                      vertical: 8,
                    ),
                    minimumSize: const Size(48, 48),
                  ),
                ),
            ],
          ),
          const SizedBox(height: 12),
          Row(
            crossAxisAlignment: CrossAxisAlignment.center,
            children: [
              Container(
                padding: const EdgeInsets.all(6),
                decoration: BoxDecoration(
                  color: Colors.white,
                  borderRadius: BorderRadius.circular(12),
                  border: Border.all(color: Colors.black12),
                ),
                child:
                    (merchantQrUrl != null && merchantQrUrl.trim().isNotEmpty)
                    ? Image.network(
                        merchantQrUrl.trim(),
                        width: 72,
                        height: 72,
                        fit: BoxFit.contain,
                        errorBuilder: (_, _, _) => Icon(
                          Icons.account_balance_wallet_rounded,
                          size: 42,
                          color: brandColor,
                        ),
                      )
                    : (emvQrPayload != null && emvQrPayload.trim().isNotEmpty)
                    ? QrImageView(
                        data: emvQrPayload.trim(),
                        version: QrVersions.auto,
                        size: 72,
                        padding: EdgeInsets.zero,
                      )
                    // Gene - December, 2, 2026: Scale Direct Transfer badge safely inside 72x72 box across all textScaleFactors
                    : SizedBox(
                        width: 72,
                        height: 72,
                        child: FittedBox(
                          fit: BoxFit.scaleDown,
                          child: Column(
                            mainAxisSize: MainAxisSize.min,
                            mainAxisAlignment: MainAxisAlignment.center,
                            children: [
                              Icon(
                                isGcash || isMaya
                                    ? Icons.send_to_mobile_rounded
                                    : Icons.account_balance_rounded,
                                size: 26,
                                color: brandColor,
                              ),
                              const SizedBox(height: 2),
                              Text(
                                'Direct\nTransfer',
                                textAlign: TextAlign.center,
                                style: TextStyle(
                                  fontSize: 9,
                                  height: 1.1,
                                  fontWeight: FontWeight.w800,
                                  color: brandColor,
                                ),
                              ),
                            ],
                          ),
                        ),
                      ),
              ),
              const SizedBox(width: 14),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    if (bankName != null && bankName.isNotEmpty) ...[
                      Text(
                        'Bank: $bankName',
                        style: TextStyle(
                          fontSize: 12,
                          fontWeight: FontWeight.w700,
                          color: textPrimary,
                        ),
                      ),
                      const SizedBox(height: 2),
                    ],
                    Text(
                      'Account Name: $accountName',
                      style: TextStyle(
                        fontSize: 12,
                        fontWeight: FontWeight.w600,
                        color: textSecondary,
                      ),
                    ),
                    const SizedBox(height: 4),
                    Row(
                      children: [
                        Expanded(
                          child: Text(
                            accountNumber.isNotEmpty
                                ? accountNumber
                                : 'Receiving details provided at venue',
                            style: TextStyle(
                              fontSize: accountNumber.isNotEmpty ? 14 : 12,
                              fontWeight: FontWeight.w800,
                              fontFamily: accountNumber.isNotEmpty
                                  ? 'monospace'
                                  : null,
                              color: textPrimary,
                            ),
                          ),
                        ),
                        if (accountNumber.isNotEmpty)
                          IconButton(
                            icon: Icon(
                              Icons.copy_rounded,
                              size: 16,
                              color: brandColor,
                            ),
                            tooltip: 'Copy Account / Mobile Number',
                            /*
                            padding: EdgeInsets.zero,
                            constraints: const BoxConstraints(),
                            */
                            // Gene - Dec, 25, 2026: enforce 48x48dp touch target on copy icon button
                            constraints: const BoxConstraints(
                              minWidth: 48,
                              minHeight: 48,
                            ),
                            onPressed: () {
                              Clipboard.setData(
                                ClipboardData(text: accountNumber),
                              );
                              ScaffoldMessenger.of(context).showSnackBar(
                                SnackBar(
                                  content: Text(
                                    'Copied $accountNumber to clipboard',
                                  ),
                                  backgroundColor: brandColor,
                                  duration: const Duration(seconds: 2),
                                ),
                              );
                            },
                          ),
                      ],
                    ),
                    const SizedBox(height: 4),
                    Text(
                      'Send ${PlatformConfig.formatCurrency(dueToday, currencyCode: currencyCode, currencies: config.supportedCurrencies)} and enter your Reference # below.',
                      style: TextStyle(fontSize: 11, color: textSecondary),
                    ),
                  ],
                ),
              ),
            ],
          ),
          const SizedBox(height: 14),
          NeumorphicTextField(
            controller: _senderController,
            labelText:
                channelMeta?.senderLabel ??
                (isGcash
                    ? 'Your GCash Name / Mobile No.'
                    : (isMaya
                          ? 'Your Maya Name / Mobile No.'
                          : 'Your Sending Bank & Account Name')),
            hintText:
                channelMeta?.senderHint ??
                (isGcash
                    ? 'e.g. Alex Reyes (0917-XXX-XXXX)'
                    : (isMaya
                          ? 'e.g. Alex Reyes (0918-XXX-XXXX)'
                          : 'e.g. Savings Account / Alex Reyes')),
            onChanged: (val) => widget.onSenderAccountChanged?.call(val),
          ),
          const SizedBox(height: 10),
          NeumorphicTextField(
            controller: _referenceController,
            labelText:
                channelMeta?.referenceLabel ??
                (isGcash
                    ? '13-Digit GCash Reference No.'
                    : (isMaya
                          ? 'Maya Reference ID'
                          : 'Bank Transfer Reference No.')),
            hintText:
                channelMeta?.referenceHint ??
                'Enter transaction reference number',
            onChanged: (val) {
              // Gene - Dec, 3, 2026: wrap single-statement if in braces
              if (_validationError != null) {
                setState(() => _validationError = null);
              }
              widget.onReferenceNumberChanged?.call(val);
            },
          ),
        ],
      ),
    );
  }

  Widget _buildFeeRow(
    BuildContext context, {
    required String label,
    required String amount,
    required bool isBold,
    required Color textColor,
  }) {
    return Row(
      mainAxisAlignment: MainAxisAlignment.spaceBetween,
      children: [
        Text(
          label,
          style: TextStyle(
            fontSize: 14,
            fontWeight: isBold ? FontWeight.w700 : FontWeight.w500,
            color: textColor,
          ),
        ),
        Text(
          amount,
          style: TextStyle(
            fontSize: isBold ? 16 : 14,
            fontWeight: isBold ? FontWeight.w800 : FontWeight.w600,
            color: textColor,
          ),
        ),
      ],
    );
  }
}
