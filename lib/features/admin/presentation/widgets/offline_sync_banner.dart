// Gene - Dec, 25, 2026: compact offline reception sync status banner with 1-tap Sync Now replay
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../core/l10n/locale_provider.dart';
import '../../../../core/theme/neumorphic_colors.dart';
import '../../../../services/offline_sync_queue_service.dart';

class OfflineSyncBanner extends ConsumerStatefulWidget {
  final String businessId;
  final Future<void> Function(OfflineMutation mutation) onExecuteMutation;

  const OfflineSyncBanner({
    super.key,
    required this.businessId,
    required this.onExecuteMutation,
  });

  @override
  ConsumerState<OfflineSyncBanner> createState() => _OfflineSyncBannerState();
}

class _OfflineSyncBannerState extends ConsumerState<OfflineSyncBanner> {
  bool _syncing = false;

  Future<void> _syncNow() async {
    if (_syncing) return;
    setState(() => _syncing = true);
    try {
      final result = await ref
          .read(offlineSyncQueueProvider.notifier)
          .replayPending(
            businessId: widget.businessId,
            executor: widget.onExecuteMutation,
          );
      if (!mounted) return;
      ScaffoldMessenger.maybeOf(context)?.showSnackBar(
        SnackBar(
          content: Text(
            result.failedCount == 0
                ? 'Synced ${result.syncedCount} queued reception update(s).'
                : 'Synced ${result.syncedCount}, ${result.failedCount} still waiting for connection.',
          ),
          backgroundColor: result.failedCount == 0
              ? NeumorphicColors.tealPrimary
              : NeumorphicColors.warning,
        ),
      );
    } finally {
      if (mounted) setState(() => _syncing = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final allQueued = ref.watch(offlineSyncQueueProvider);
    final bizQueue = allQueued
        .where((m) => m.businessId == widget.businessId)
        .toList();
    if (bizQueue.isEmpty) {
      return const SizedBox.shrink();
    }

    final isDark = Theme.of(context).brightness == Brightness.dark;
    final warnColor = NeumorphicColors.warningFor(isDark);
    final textPrimary = isDark
        ? NeumorphicColors.darkTextPrimary
        : NeumorphicColors.lightTextPrimary;
    final textSecondary = isDark
        ? NeumorphicColors.darkTextSecondary
        : NeumorphicColors.lightTextSecondary;
    final failedCount = bizQueue
        .where((m) => m.status == OfflineMutationStatus.failed)
        .length;

    final l10n = context.l10nOrNull;
    final headline =
        l10n?.offlineSyncQueued(bizQueue.length) ??
        (bizQueue.length == 1
            ? '1 offline update queued'
            : '${bizQueue.length} offline updates queued');

    return Container(
      width: double.infinity,
      margin: const EdgeInsets.only(bottom: 12),
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: warnColor.withValues(alpha: isDark ? 0.16 : 0.10),
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: warnColor.withValues(alpha: 0.45)),
      ),
      child: Wrap(
        spacing: 12,
        runSpacing: 8,
        alignment: WrapAlignment.spaceBetween,
        crossAxisAlignment: WrapCrossAlignment.center,
        children: [
          Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(Icons.cloud_off_rounded, size: 18, color: warnColor),
              const SizedBox(width: 8),
              Flexible(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      headline,
                      style: TextStyle(
                        fontSize: 13,
                        fontWeight: FontWeight.w800,
                        color: textPrimary,
                      ),
                    ),
                    Text(
                      failedCount > 0
                          ? '$failedCount waiting to retry once online'
                          : 'Changes will replay in order when synced',
                      style: TextStyle(fontSize: 11.5, color: textSecondary),
                    ),
                  ],
                ),
              ),
            ],
          ),
          ElevatedButton.icon(
            style: ElevatedButton.styleFrom(
              backgroundColor: NeumorphicColors.tealPrimary,
              foregroundColor: Colors.white,
              minimumSize: const Size(48, 44),
              padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(10),
              ),
            ),
            onPressed: _syncing ? null : _syncNow,
            icon: const Icon(Icons.sync_rounded, size: 16),
            label: Text(
              _syncing
                  ? (l10n?.syncing ?? 'Syncing...')
                  : (l10n?.syncNow ?? 'Sync Now'),
              style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w700),
            ),
          ),
        ],
      ),
    );
  }
}
