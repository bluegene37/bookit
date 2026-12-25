// Gene - Dec, 25, 2026: owner/admin promo and voucher code manager panel inside Payments tab
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';

import '../../../../core/theme/neumorphic_colors.dart';
import '../../../../core/widgets/neumorphic_chip.dart';
import '../../../../core/widgets/neumorphic_container.dart';
import '../../../../models/platform_config.dart';
import '../../../../models/promo_code.dart';
import '../../../../services/auth_service.dart';
import '../../../../services/promo_service.dart';

class AdminPromoCodesPanel extends ConsumerStatefulWidget {
  final String businessId;
  final String currencyCode;

  const AdminPromoCodesPanel({
    super.key,
    required this.businessId,
    required this.currencyCode,
  });

  @override
  ConsumerState<AdminPromoCodesPanel> createState() =>
      _AdminPromoCodesPanelState();
}

class _AdminPromoCodesPanelState extends ConsumerState<AdminPromoCodesPanel> {
  bool _showCreateForm = false;
  final TextEditingController _codeCtrl = TextEditingController();
  final TextEditingController _valueCtrl = TextEditingController();
  final TextEditingController _minSpendCtrl = TextEditingController(text: '0');
  final TextEditingController _descCtrl = TextEditingController();
  String _discountType = 'percentage';
  bool _isCreating = false;
  String? _formError;

  @override
  void dispose() {
    _codeCtrl.dispose();
    _valueCtrl.dispose();
    _minSpendCtrl.dispose();
    _descCtrl.dispose();
    super.dispose();
  }

  Future<void> _createPromo() async {
    final code = _codeCtrl.text.trim().toUpperCase();
    final value = double.tryParse(_valueCtrl.text.trim()) ?? 0;
    final minSpend = double.tryParse(_minSpendCtrl.text.trim()) ?? 0;

    if (code.length < 3) {
      setState(() => _formError = 'Code must be at least 3 characters.');
      return;
    }
    if (value <= 0 || (_discountType == 'percentage' && value > 100)) {
      setState(
        () => _formError = _discountType == 'percentage'
            ? 'Percentage must be between 1 and 100.'
            : 'Discount amount must be greater than 0.',
      );
      return;
    }

    setState(() {
      _isCreating = true;
      _formError = null;
    });

    try {
      await ref
          .read(promoCodesProvider.notifier)
          .createPromoCode(
            PromoCode(
              id: '',
              businessId: widget.businessId,
              code: code,
              description: _descCtrl.text.trim().isNotEmpty
                  ? _descCtrl.text.trim()
                  : null,
              discountType: _discountType,
              discountValue: value,
              minSpend: minSpend < 0 ? 0 : minSpend,
              maxUsesPerClient: 1,
              expiresAt: DateTime.now().add(const Duration(days: 60)),
              isActive: true,
            ),
          );
      if (!mounted) return;
      _codeCtrl.clear();
      _valueCtrl.clear();
      _descCtrl.clear();
      _minSpendCtrl.text = '0';
      setState(() {
        _isCreating = false;
        _showCreateForm = false;
      });
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _isCreating = false;
        _formError = e.toString().replaceFirst('Bad state: ', '');
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final currentUser = ref.watch(authProvider).user;
    if (currentUser?.isStaff == true) {
      return const SizedBox.shrink();
    }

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
    final errorColor = NeumorphicColors.errorFor(isDark);

    final promos = ref.watch(businessPromoCodesProvider(widget.businessId));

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
                  Icon(Icons.local_offer_outlined, size: 19, color: accent),
                  const SizedBox(width: 8),
                  Flexible(
                    child: Text(
                      'Promo & Voucher Codes',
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
                  minimumSize: const Size(110, 44),
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(12),
                  ),
                ),
                icon: Icon(
                  _showCreateForm ? Icons.close_rounded : Icons.add_rounded,
                  size: 16,
                ),
                label: Text(_showCreateForm ? 'Cancel' : '+ New Code'),
                onPressed: () =>
                    setState(() => _showCreateForm = !_showCreateForm),
              ),
            ],
          ),
          const SizedBox(height: 12),
          if (_showCreateForm) ...[
            NeumorphicContainer(
              borderRadius: 14.0,
              isInset: true,
              padding: const EdgeInsets.all(14),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Wrap(
                    spacing: 8,
                    runSpacing: 8,
                    children: [
                      NeumorphicChip(
                        label: 'Percentage (%)',
                        isSelected: _discountType == 'percentage',
                        onTap: () =>
                            setState(() => _discountType = 'percentage'),
                      ),
                      NeumorphicChip(
                        label: 'Fixed Amount',
                        isSelected: _discountType == 'fixed',
                        onTap: () => setState(() => _discountType = 'fixed'),
                      ),
                    ],
                  ),
                  const SizedBox(height: 10),
                  TextField(
                    key: const Key('promo_code_field'),
                    controller: _codeCtrl,
                    textCapitalization: TextCapitalization.characters,
                    decoration: InputDecoration(
                      labelText: 'Voucher Code',
                      hintText: 'e.g. HOLIDAY20',
                      isDense: true,
                      border: OutlineInputBorder(
                        borderRadius: BorderRadius.circular(10),
                      ),
                    ),
                  ),
                  const SizedBox(height: 10),
                  Row(
                    children: [
                      Expanded(
                        child: TextField(
                          key: const Key('promo_value_field'),
                          controller: _valueCtrl,
                          keyboardType: TextInputType.number,
                          decoration: InputDecoration(
                            labelText: _discountType == 'percentage'
                                ? 'Discount %'
                                : 'Discount (${widget.currencyCode})',
                            isDense: true,
                            border: OutlineInputBorder(
                              borderRadius: BorderRadius.circular(10),
                            ),
                          ),
                        ),
                      ),
                      const SizedBox(width: 10),
                      Expanded(
                        child: TextField(
                          controller: _minSpendCtrl,
                          keyboardType: TextInputType.number,
                          decoration: InputDecoration(
                            labelText: 'Min Spend',
                            isDense: true,
                            border: OutlineInputBorder(
                              borderRadius: BorderRadius.circular(10),
                            ),
                          ),
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 10),
                  TextField(
                    controller: _descCtrl,
                    decoration: InputDecoration(
                      labelText: 'Short note (optional)',
                      isDense: true,
                      border: OutlineInputBorder(
                        borderRadius: BorderRadius.circular(10),
                      ),
                    ),
                  ),
                  if (_formError != null) ...[
                    const SizedBox(height: 8),
                    Text(
                      _formError!,
                      style: TextStyle(
                        fontSize: 12,
                        fontWeight: FontWeight.w600,
                        color: errorColor,
                      ),
                    ),
                  ],
                  const SizedBox(height: 12),
                  SizedBox(
                    width: double.infinity,
                    child: ElevatedButton(
                      style: ElevatedButton.styleFrom(
                        backgroundColor: NeumorphicColors.tealPrimary,
                        foregroundColor: Colors.white,
                        minimumSize: const Size(double.infinity, 48),
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(12),
                        ),
                      ),
                      onPressed: _isCreating ? null : _createPromo,
                      child: Text(
                        _isCreating ? 'Creating...' : 'Create Code',
                        style: const TextStyle(fontWeight: FontWeight.w700),
                      ),
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 14),
          ],
          if (promos.isEmpty)
            Text(
              'No promo codes yet. Create a voucher code for clients to apply at checkout.',
              style: TextStyle(fontSize: 12.5, color: textSecondary),
            )
          else
            ...promos.map((promo) {
              final activeBadgeColor = promo.isExpired
                  ? errorColor
                  : (promo.isActive ? successColor : textSecondary);
              final statusLabel = promo.isExpired
                  ? 'EXPIRED'
                  : (promo.isActive ? 'ACTIVE' : 'PAUSED');
              return Padding(
                padding: const EdgeInsets.only(bottom: 10),
                child: NeumorphicContainer(
                  borderRadius: 14.0,
                  padding: const EdgeInsets.all(14),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Wrap(
                        alignment: WrapAlignment.spaceBetween,
                        crossAxisAlignment: WrapCrossAlignment.center,
                        spacing: 8,
                        runSpacing: 6,
                        children: [
                          Wrap(
                            crossAxisAlignment: WrapCrossAlignment.center,
                            spacing: 8,
                            runSpacing: 4,
                            children: [
                              Text(
                                promo.normalizedCode,
                                style: TextStyle(
                                  fontSize: 14.5,
                                  fontWeight: FontWeight.w800,
                                  letterSpacing: 0.6,
                                  color: textPrimary,
                                ),
                              ),
                              Container(
                                padding: const EdgeInsets.symmetric(
                                  horizontal: 8,
                                  vertical: 3,
                                ),
                                decoration: BoxDecoration(
                                  color: accent.withValues(alpha: 0.14),
                                  borderRadius: BorderRadius.circular(8),
                                ),
                                child: Text(
                                  promo.discountType == 'fixed'
                                      ? '${PlatformConfig.formatCurrency(promo.discountValue, currencyCode: widget.currencyCode, decimals: 0)} OFF'
                                      : promo.discountLabel,
                                  style: TextStyle(
                                    fontSize: 11,
                                    fontWeight: FontWeight.w700,
                                    color: accent,
                                  ),
                                ),
                              ),
                            ],
                          ),
                          Wrap(
                            crossAxisAlignment: WrapCrossAlignment.center,
                            spacing: 4,
                            children: [
                              Text(
                                statusLabel,
                                style: TextStyle(
                                  fontSize: 11,
                                  fontWeight: FontWeight.w700,
                                  color: activeBadgeColor,
                                ),
                              ),
                              Switch(
                                value: promo.isActive,
                                activeThumbColor: accent,
                                onChanged: (val) => ref
                                    .read(promoCodesProvider.notifier)
                                    .togglePromoActive(promo.id, val),
                              ),
                              IconButton(
                                tooltip: 'Delete promo code',
                                icon: Icon(
                                  Icons.delete_outline_rounded,
                                  size: 18,
                                  color: errorColor,
                                ),
                                onPressed: () => ref
                                    .read(promoCodesProvider.notifier)
                                    .deletePromoCode(promo.id),
                              ),
                            ],
                          ),
                        ],
                      ),
                      if (promo.description != null &&
                          promo.description!.isNotEmpty) ...[
                        const SizedBox(height: 2),
                        Text(
                          promo.description!,
                          style: TextStyle(fontSize: 12, color: textSecondary),
                        ),
                      ],
                      const SizedBox(height: 4),
                      Text(
                        'Used ${promo.currentUses}${promo.maxUses != null ? ' / ${promo.maxUses}' : ''} times'
                        '${promo.minSpend > 0 ? ' · Min ${PlatformConfig.formatCurrency(promo.minSpend, currencyCode: widget.currencyCode, decimals: 0)}' : ''}'
                        '${promo.expiresAt != null ? ' · Ends ${DateFormat('MMM d, y').format(promo.expiresAt!)}' : ''}',
                        style: TextStyle(fontSize: 11.5, color: textSecondary),
                      ),
                    ],
                  ),
                ),
              );
            }),
        ],
      ),
    );
  }
}
