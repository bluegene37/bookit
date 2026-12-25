// Gene - Dec, 25, 2026: accessible animated favorite heart button backed by FavoritesNotifier
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../core/theme/neumorphic_colors.dart';
import '../../../../core/utils/app_error_formatter.dart';
import '../../../../services/favorites_service.dart';

class FavoriteHeartButton extends ConsumerStatefulWidget {
  final String businessId;
  final bool overlayOnPhoto;

  const FavoriteHeartButton({
    super.key,
    required this.businessId,
    this.overlayOnPhoto = false,
  });

  @override
  ConsumerState<FavoriteHeartButton> createState() =>
      _FavoriteHeartButtonState();
}

class _FavoriteHeartButtonState extends ConsumerState<FavoriteHeartButton> {
  double _scale = 1.0;

  Future<void> _handleTap() async {
    setState(() => _scale = 1.18);
    Future<void>.delayed(const Duration(milliseconds: 140), () {
      if (mounted) setState(() => _scale = 1.0);
    });

    try {
      final saved = await ref
          .read(favoritesProvider.notifier)
          .toggleFavorite(widget.businessId);
      if (!mounted) return;
      ScaffoldMessenger.maybeOf(context)
        ?..hideCurrentSnackBar()
        ..showSnackBar(
          SnackBar(
            duration: const Duration(seconds: 2),
            content: Text(
              saved ? 'Saved to favorites' : 'Removed from favorites',
            ),
          ),
        );
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.maybeOf(context)?.showSnackBar(
        SnackBar(
          content: Text(
            AppErrorFormatter.format(e, context: AppErrorContext.general),
          ),
          backgroundColor: NeumorphicColors.error,
        ),
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    final isFav = ref.watch(isBusinessFavoriteProvider(widget.businessId));
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final heartColor = isFav
        ? NeumorphicColors.errorFor(isDark)
        : (isDark
              ? NeumorphicColors.darkTextPrimary
              : NeumorphicColors.lightTextPrimary);

    final bgColor = widget.overlayOnPhoto
        ? (isDark
              ? const Color(0xFF1E2330).withValues(alpha: 0.90)
              : Colors.white.withValues(alpha: 0.92))
        : Colors.transparent;

    return AnimatedScale(
      scale: _scale,
      duration: const Duration(milliseconds: 140),
      curve: Curves.easeOutBack,
      child: Material(
        color: bgColor,
        shape: const CircleBorder(),
        elevation: widget.overlayOnPhoto ? 2 : 0,
        child: IconButton(
          tooltip: isFav ? 'Remove from saved' : 'Save business',
          constraints: const BoxConstraints(minWidth: 48, minHeight: 48),
          icon: Icon(
            isFav ? Icons.favorite_rounded : Icons.favorite_border_rounded,
            size: 21,
            color: heartColor,
          ),
          onPressed: _handleTap,
        ),
      ),
    );
  }
}
