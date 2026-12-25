// Gene - Dec, 25, 2026: inline promo and voucher code input card for checkout step
import 'package:flutter/material.dart';

import '../../../../core/theme/neumorphic_colors.dart';
import '../../../../core/widgets/neumorphic_container.dart';
import '../../../../models/platform_config.dart';
import '../../../../models/promo_code.dart';

class PromoCodeInputCard extends StatefulWidget {
  final String currencyCode;
  final PromoValidationResult? appliedPromo;
  final Future<PromoValidationResult> Function(String code) onApply;
  final VoidCallback onRemove;

  const PromoCodeInputCard({
    super.key,
    required this.currencyCode,
    this.appliedPromo,
    required this.onApply,
    required this.onRemove,
  });

  @override
  State<PromoCodeInputCard> createState() => _PromoCodeInputCardState();
}

class _PromoCodeInputCardState extends State<PromoCodeInputCard> {
  final TextEditingController _controller = TextEditingController();
  bool _isApplying = false;
  String? _errorMessage;

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    final code = _controller.text.trim();
    if (code.isEmpty || _isApplying) return;
    setState(() {
      _isApplying = true;
      _errorMessage = null;
    });
    try {
      final result = await widget.onApply(code);
      if (!mounted) return;
      if (result.valid) {
        _controller.clear();
        setState(() {
          _isApplying = false;
          _errorMessage = null;
        });
      } else {
        setState(() {
          _isApplying = false;
          _errorMessage =
              result.errorMessage ?? 'Promo code is invalid or expired.';
        });
      }
    } catch (_) {
      if (!mounted) return;
      setState(() {
        _isApplying = false;
        _errorMessage = 'Could not verify promo code right now.';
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
    final errorColor = NeumorphicColors.errorFor(isDark);

    final applied = widget.appliedPromo;

    return NeumorphicContainer(
      borderRadius: 18.0,
      padding: const EdgeInsets.all(16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Icon(Icons.local_offer_outlined, size: 17, color: accent),
              const SizedBox(width: 8),
              Expanded(
                child: Text(
                  'Promo or Voucher Code',
                  style: TextStyle(
                    fontSize: 14,
                    fontWeight: FontWeight.w700,
                    color: textPrimary,
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 10),
          if (applied != null && applied.valid) ...[
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
              decoration: BoxDecoration(
                color: successColor.withValues(alpha: 0.12),
                borderRadius: BorderRadius.circular(12),
                border: Border.all(color: successColor.withValues(alpha: 0.4)),
              ),
              child: Wrap(
                alignment: WrapAlignment.spaceBetween,
                crossAxisAlignment: WrapCrossAlignment.center,
                spacing: 8,
                runSpacing: 6,
                children: [
                  Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Icon(
                        Icons.check_circle_outline_rounded,
                        size: 18,
                        color: successColor,
                      ),
                      const SizedBox(width: 8),
                      Flexible(
                        child: Text(
                          '${applied.code} applied (-${PlatformConfig.formatCurrency(applied.discountAmount, currencyCode: widget.currencyCode)})',
                          style: TextStyle(
                            fontSize: 13,
                            fontWeight: FontWeight.w700,
                            color: successColor,
                          ),
                        ),
                      ),
                    ],
                  ),
                  TextButton(
                    style: TextButton.styleFrom(
                      minimumSize: const Size(48, 48),
                      foregroundColor: errorColor,
                    ),
                    onPressed: widget.onRemove,
                    child: const Text('Remove'),
                  ),
                ],
              ),
            ),
          ] else ...[
            LayoutBuilder(
              builder: (context, constraints) {
                final stacked = constraints.maxWidth < 300;
                final input = TextField(
                  controller: _controller,
                  textCapitalization: TextCapitalization.characters,
                  onSubmitted: (_) => _submit(),
                  decoration: InputDecoration(
                    hintText: 'e.g. WELCOME15',
                    hintStyle: TextStyle(color: textSecondary, fontSize: 13),
                    isDense: true,
                    border: OutlineInputBorder(
                      borderRadius: BorderRadius.circular(12),
                    ),
                    contentPadding: const EdgeInsets.symmetric(
                      horizontal: 12,
                      vertical: 12,
                    ),
                  ),
                );
                final applyBtn = ElevatedButton(
                  style: ElevatedButton.styleFrom(
                    backgroundColor: NeumorphicColors.tealPrimary,
                    foregroundColor: Colors.white,
                    minimumSize: const Size(84, 48),
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(12),
                    ),
                  ),
                  onPressed: _isApplying ? null : _submit,
                  child: _isApplying
                      ? const SizedBox(
                          width: 16,
                          height: 16,
                          child: CircularProgressIndicator(
                            strokeWidth: 2,
                            color: Colors.white,
                          ),
                        )
                      : const Text(
                          'Apply',
                          style: TextStyle(fontWeight: FontWeight.w700),
                        ),
                );
                if (stacked) {
                  return Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [input, const SizedBox(height: 8), applyBtn],
                  );
                }
                return Row(
                  children: [
                    Expanded(child: input),
                    const SizedBox(width: 10),
                    applyBtn,
                  ],
                );
              },
            ),
            if (_errorMessage != null) ...[
              const SizedBox(height: 8),
              Semantics(
                liveRegion: true,
                child: Text(
                  _errorMessage!,
                  style: TextStyle(
                    fontSize: 12,
                    fontWeight: FontWeight.w600,
                    color: errorColor,
                  ),
                ),
              ),
            ],
          ],
        ],
      ),
    );
  }
}
