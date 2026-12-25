// Gene - Nov 06, 2026: Implemented ClientDossierModal displaying complete patient clinical history, spend LTV, medical flags, and staff notes
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';

import '../../../../core/theme/neumorphic_colors.dart';
import '../../../../core/utils/app_error_formatter.dart';
import '../../../../core/widgets/neumorphic_container.dart';
import '../../../../core/widgets/neumorphic_button.dart';
import '../../../../core/widgets/status_badge.dart';
import '../../../../models/client_crm_profile.dart';
// Gene - Nov, 22, 2026: Added BusinessService, PlatformConfig, and PlatformConfigService for DB-driven CRM flags & multi-currency spend
import '../../../../models/platform_config.dart';
import '../../../../services/business_service.dart';
import '../../../../services/platform_config_service.dart';
import '../../../../services/crm_service.dart';

class ClientDossierModal extends ConsumerStatefulWidget {
  final ClientCrmProfile client;
  final String businessId;

  const ClientDossierModal({
    super.key,
    required this.client,
    required this.businessId,
  });

  @override
  ConsumerState<ClientDossierModal> createState() => _ClientDossierModalState();
}

class _ClientDossierModalState extends ConsumerState<ClientDossierModal> {
  late ClientCrmProfile _profile;

  @override
  void initState() {
    super.initState();
    _profile = widget.client;
  }

  // Gene - December, 2, 2026: Delegate Add Flag & Add Note dialogs to dedicated StatefulWidgets with controller disposal & awaited try/catch error reporting (#18, #36)
  void _showAddFlagDialog() {
    final business = ref
        .read(businessDetailProvider(widget.businessId))
        .valueOrNull;
    final platformConfig = ref.read(activePlatformConfigProvider);
    final flagLabel = business?.crmFlagLabel ?? 'Client Alerts & Flags';
    final presets = (business != null && business.crmFlagPresets.isNotEmpty)
        ? business.crmFlagPresets
        : platformConfig.crmFlagPresetsForCategory(business?.category);

    showDialog(
      context: context,
      builder: (_) => _AddCrmFlagDialog(
        flagLabel: flagLabel,
        presets: presets,
        onSubmit: (rawFlag) async {
          final text = rawFlag.trim();
          if (text.isEmpty) return true;
          if (_profile.medicalFlags.any(
            (f) => f.toLowerCase() == text.toLowerCase(),
          )) {
            return true;
          }
          final messenger = ScaffoldMessenger.of(context);
          try {
            await ref
                .read(crmServiceProvider)
                .addMedicalFlag(
                  _profile.id,
                  text,
                  businessId: widget.businessId,
                );
            if (mounted) {
              setState(() {
                _profile = _profile.copyWith(
                  medicalFlags: [..._profile.medicalFlags, text],
                );
              });
            }
            ref.invalidate(businessClientsProvider(widget.businessId));
            messenger.showSnackBar(
              SnackBar(
                content: Text(
                  'Flag "$text" added to ${business?.clientLabel.toLowerCase() ?? 'client'} record.',
                ),
                backgroundColor: NeumorphicColors.error,
              ),
            );
            return true;
          } catch (e) {
            messenger.showSnackBar(
              SnackBar(
                content: Text(
                  AppErrorFormatter.format(
                    e,
                    fallback: 'Could not save client alert flag.',
                  ),
                ),
                backgroundColor: NeumorphicColors.error,
              ),
            );
            return false;
          }
        },
      ),
    );
  }

  Future<void> _removeFlag(String flag) async {
    final messenger = ScaffoldMessenger.of(context);
    final previousFlags = _profile.medicalFlags;
    setState(() {
      _profile = _profile.copyWith(
        medicalFlags: _profile.medicalFlags.where((f) => f != flag).toList(),
      );
    });
    try {
      await ref
          .read(crmServiceProvider)
          .removeMedicalFlag(_profile.id, flag, businessId: widget.businessId);
      ref.invalidate(businessClientsProvider(widget.businessId));
    } catch (e) {
      if (mounted) {
        setState(() {
          _profile = _profile.copyWith(medicalFlags: previousFlags);
        });
      }
      messenger.showSnackBar(
        SnackBar(
          content: Text(
            AppErrorFormatter.format(
              e,
              fallback: 'Could not remove client alert flag.',
            ),
          ),
          backgroundColor: NeumorphicColors.error,
        ),
      );
    }
  }

  void _showAddNoteDialog() {
    showDialog(
      context: context,
      builder: (_) => _AddCrmNoteDialog(
        onSubmit: (rawNote) async {
          final text = rawNote.trim();
          if (text.isEmpty) return false;
          final messenger = ScaffoldMessenger.of(context);
          try {
            await ref
                .read(crmServiceProvider)
                .addInternalNote(
                  _profile.id,
                  text,
                  businessId: widget.businessId,
                );
            if (mounted) {
              setState(() {
                final timestamp = DateFormat('yyyy-MM-dd')
                    .format(DateTime.now());
                _profile = _profile.copyWith(
                  internalStaffNotes: [
                    '[$timestamp] $text',
                    ..._profile.internalStaffNotes,
                  ],
                );
              });
            }
            ref.invalidate(businessClientsProvider(widget.businessId));
            final msgLabel =
                (ref
                            .read(businessDetailProvider(widget.businessId))
                            .valueOrNull
                            ?.clientLabel ??
                        'client')
                    .toLowerCase();
            messenger.showSnackBar(
              SnackBar(content: Text('Staff note added to $msgLabel record!')),
            );
            return true;
          } catch (e) {
            messenger.showSnackBar(
              SnackBar(
                content: Text(
                  AppErrorFormatter.format(
                    e,
                    fallback: 'Could not save staff note.',
                  ),
                ),
                backgroundColor: NeumorphicColors.error,
              ),
            );
            return false;
          }
        },
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final accent = isDark
        ? NeumorphicColors.tealLight
        : NeumorphicColors.tealPrimary;
    // Gene - Nov, 22, 2026: Resolve dynamic business labels and currency from businessDetailProvider
    final business = ref
        .watch(businessDetailProvider(widget.businessId))
        .valueOrNull;
    final currencyCode = business?.currency ?? 'USD';
    final flagLabel = business?.crmFlagLabel ?? 'Client Alerts & Flags';
    final clientLabel = business?.clientLabel ?? 'Client';

    return Dialog(
      backgroundColor: Colors.transparent,
      insetPadding: const EdgeInsets.symmetric(horizontal: 20, vertical: 24),
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 720, maxHeight: 780),
        child: NeumorphicContainer(
          borderRadius: 24,
          padding: const EdgeInsets.all(24),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              // Header: Avatar, Name, Status Tag, Close
              Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  CircleAvatar(
                    radius: 28,
                    backgroundColor: accent.withValues(alpha: 0.15),
                    child: Text(
                      // _profile.name.isNotEmpty ? _profile.name[0].toUpperCase() : 'P',
                      // Gene - Nov, 22, 2026: Industry-neutral fallback initial
                      _profile.name.isNotEmpty
                          ? _profile.name[0].toUpperCase()
                          : 'C',
                      style: TextStyle(
                        fontSize: 22,
                        fontWeight: FontWeight.w800,
                        color: accent,
                      ),
                    ),
                  ),
                  const SizedBox(width: 16),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Row(
                          children: [
                            Flexible(
                              child: Text(
                                _profile.name,
                                style: TextStyle(
                                  fontSize: 20,
                                  fontWeight: FontWeight.w800,
                                  color: isDark
                                      ? NeumorphicColors.darkTextPrimary
                                      : NeumorphicColors.lightTextPrimary,
                                ),
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                              ),
                            ),
                            const SizedBox(width: 8),
                            _StatusTagPill(tag: _profile.statusTag),
                          ],
                        ),
                        const SizedBox(height: 4),
                        Text(
                          '${_profile.email ?? 'No email on file'} • ${_profile.phone ?? 'No phone on file'}',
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
                  IconButton(
                    icon: const Icon(Icons.close),
                    onPressed: () => Navigator.pop(context),
                  ),
                ],
              ),
              const SizedBox(height: 20),

              // KPI Summary Metrics Bar
              Row(
                children: [
                  Expanded(
                    child: _KpiMiniTile(
                      title: 'Lifetime Spend',
                      value: PlatformConfig.formatCurrency(
                        _profile.totalSpend,
                        currencyCode: currencyCode,
                      ),
                      color: accent,
                    ),
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: _KpiMiniTile(
                      title: 'Total Visits',
                      value: '${_profile.totalVisits}',
                      color: Colors.blueAccent,
                    ),
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: _KpiMiniTile(
                      title: 'No-Show Rate',
                      value: '${_profile.noShowRate.toStringAsFixed(0)}%',
                      color: _profile.noShowRate > 20
                          ? NeumorphicColors.error
                          : Colors.green,
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 20),

              // Scrollable Clinical Content
              Expanded(
                child: ListView(
                  children: [
                    /*
                    // Clinical & Medical Flags Section
                    if (_profile.medicalFlags.isNotEmpty) ...[
                      Text(
                        'Medical & Clinical Flags',
                        style: TextStyle(
                          fontSize: 14,
                          fontWeight: FontWeight.w700,
                          color: isDark ? NeumorphicColors.darkTextPrimary : NeumorphicColors.lightTextPrimary,
                        ),
                      ),
                      const SizedBox(height: 8),
                      Wrap(
                        spacing: 8,
                        runSpacing: 6,
                        children: _profile.medicalFlags.map((flag) {
                          return Container(
                            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
                            decoration: BoxDecoration(
                              color: NeumorphicColors.error.withValues(alpha: 0.12),
                              borderRadius: BorderRadius.circular(10),
                              border: Border.all(color: NeumorphicColors.error.withValues(alpha: 0.4)),
                            ),
                            child: Row(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                const Icon(Icons.warning_amber_rounded, size: 14, color: NeumorphicColors.error),
                                const SizedBox(width: 5),
                                Text(
                                  flag,
                                  style: const TextStyle(
                                    fontSize: 11,
                                    fontWeight: FontWeight.w700,
                                    color: NeumorphicColors.error,
                                  ),
                                ),
                              ],
                            ),
                          );
                        }).toList(),
                      ),
                      const SizedBox(height: 18),
                    ],
                    */
                    // Gene - Nov, 22, 2026: Dynamic DB-driven crmFlagLabel & neutral empty copy
                    Row(
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      children: [
                        Text(
                          flagLabel,
                          style: TextStyle(
                            fontSize: 14,
                            fontWeight: FontWeight.w700,
                            color: isDark
                                ? NeumorphicColors.darkTextPrimary
                                : NeumorphicColors.lightTextPrimary,
                          ),
                        ),
                        /*
                        TextButton.icon(
                          onPressed: _showAddFlagDialog,
                          icon: const Icon(
                            Icons.add_moderator_outlined,
                            size: 15,
                            color: NeumorphicColors.error,
                          ),
                          label: const Text(
                            'Add Flag',
                            style: TextStyle(
                              fontSize: 12,
                              fontWeight: FontWeight.w700,
                              color: NeumorphicColors.error,
                            ),
                          ),
                        ),
                        */
                        // Gene - Dec, 25, 2026: use theme-aware error color on Add Flag button
                        TextButton.icon(
                          onPressed: _showAddFlagDialog,
                          icon: Icon(
                            Icons.add_moderator_outlined,
                            size: 15,
                            color: NeumorphicColors.errorFor(isDark),
                          ),
                          label: Text(
                            'Add Flag',
                            style: TextStyle(
                              fontSize: 12,
                              fontWeight: FontWeight.w700,
                              color: NeumorphicColors.errorFor(isDark),
                            ),
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 6),
                    if (_profile.medicalFlags.isEmpty)
                      /*
                      Text(
                        'No $flagLabel recorded on file.',
                        style: TextStyle(
                          fontSize: 12,
                          color: isDark ? Colors.white38 : Colors.black38,
                        ),
                      )
                      */
                      // Gene - Dec, 25, 2026: raise empty flag state text contrast to AA
                      Text(
                        'No $flagLabel recorded on file.',
                        style: TextStyle(
                          fontSize: 12,
                          color: isDark
                              ? NeumorphicColors.darkTextSecondary
                              : NeumorphicColors.lightTextSecondary,
                        ),
                      )
                    else
                      Wrap(
                        spacing: 8,
                        runSpacing: 6,
                        children: _profile.medicalFlags.map((flag) {
                          final flagErrorColor = NeumorphicColors.errorFor(
                            isDark,
                          );
                          /*
                          return Container(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 10,
                              vertical: 5,
                            ),
                            decoration: BoxDecoration(
                              color: NeumorphicColors.error.withValues(
                                alpha: 0.12,
                              ),
                              borderRadius: BorderRadius.circular(10),
                              border: Border.all(
                                color: NeumorphicColors.error.withValues(
                                  alpha: 0.4,
                                ),
                              ),
                            ),
                            child: Row(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                const Icon(
                                  Icons.warning_amber_rounded,
                                  size: 14,
                                  color: NeumorphicColors.error,
                                ),
                                const SizedBox(width: 5),
                                Text(
                                  flag,
                                  style: const TextStyle(
                                    fontSize: 11,
                                    fontWeight: FontWeight.w700,
                                    color: NeumorphicColors.error,
                                  ),
                                ),
                                const SizedBox(width: 6),
                                GestureDetector(
                                  onTap: () => _removeFlag(flag),
                                  child: const Icon(
                                    Icons.close,
                                    size: 13,
                                    color: NeumorphicColors.error,
                                  ),
                                ),
                              ],
                            ),
                          );
                          */
                          // Gene - Dec, 25, 2026: use dark-safe error color and focusable 48dp IconButton to remove flags
                          return Container(
                            padding: const EdgeInsets.only(left: 10),
                            decoration: BoxDecoration(
                              color: flagErrorColor.withValues(alpha: 0.12),
                              borderRadius: BorderRadius.circular(10),
                              border: Border.all(
                                color: flagErrorColor.withValues(alpha: 0.4),
                              ),
                            ),
                            child: Row(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                Icon(
                                  Icons.warning_amber_rounded,
                                  size: 14,
                                  color: flagErrorColor,
                                ),
                                const SizedBox(width: 5),
                                Text(
                                  flag,
                                  style: TextStyle(
                                    fontSize: 11,
                                    fontWeight: FontWeight.w700,
                                    color: flagErrorColor,
                                  ),
                                ),
                                IconButton(
                                  onPressed: () => _removeFlag(flag),
                                  tooltip: 'Remove flag $flag',
                                  padding: EdgeInsets.zero,
                                  constraints: const BoxConstraints(
                                    minWidth: 48,
                                    minHeight: 48,
                                  ),
                                  icon: Icon(
                                    Icons.close,
                                    size: 16,
                                    color: flagErrorColor,
                                  ),
                                ),
                              ],
                            ),
                          );
                        }).toList(),
                      ),
                    const SizedBox(height: 18),

                    // Internal Clinical Notes Section
                    Row(
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      children: [
                        Text(
                          'Staff Notes',
                          style: TextStyle(
                            fontSize: 14,
                            fontWeight: FontWeight.w700,
                            color: isDark
                                ? NeumorphicColors.darkTextPrimary
                                : NeumorphicColors.lightTextPrimary,
                          ),
                        ),
                        TextButton.icon(
                          onPressed: _showAddNoteDialog,
                          icon: const Icon(
                            Icons.add_comment_outlined,
                            size: 15,
                          ),
                          label: const Text(
                            'Add Note',
                            style: TextStyle(
                              fontSize: 12,
                              fontWeight: FontWeight.w700,
                            ),
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 6),
                    if (_profile.internalStaffNotes.isEmpty)
                      Text(
                        'No internal notes recorded for this ${clientLabel.toLowerCase()}.',
                        style: TextStyle(
                          fontSize: 12,
                          color: isDark ? Colors.white38 : Colors.black38,
                        ),
                      )
                    else
                      ..._profile.internalStaffNotes.map((note) {
                        return Container(
                          margin: const EdgeInsets.only(bottom: 8),
                          padding: const EdgeInsets.all(12),
                          decoration: BoxDecoration(
                            color: isDark
                                ? const Color(0xFF1E2330)
                                : const Color(0xFFF8FAFC),
                            borderRadius: BorderRadius.circular(12),
                            border: Border.all(
                              color: accent.withValues(alpha: 0.15),
                            ),
                          ),
                          child: Text(
                            note,
                            style: TextStyle(
                              fontSize: 12,
                              height: 1.4,
                              color: isDark ? Colors.white70 : Colors.black87,
                            ),
                          ),
                        );
                      }),
                    const SizedBox(height: 18),

                    // Chronological Visit History
                    Text(
                      'Appointment & Visit History (${_profile.appointmentHistory.length})',
                      style: TextStyle(
                        fontSize: 14,
                        fontWeight: FontWeight.w700,
                        color: isDark
                            ? NeumorphicColors.darkTextPrimary
                            : NeumorphicColors.lightTextPrimary,
                      ),
                    ),
                    const SizedBox(height: 10),
                    if (_profile.appointmentHistory.isEmpty)
                      Text(
                        'No appointments recorded.',
                        style: TextStyle(
                          fontSize: 12,
                          color: isDark ? Colors.white38 : Colors.black38,
                        ),
                      )
                    else
                      ..._profile.appointmentHistory.map((appt) {
                        return Container(
                          margin: const EdgeInsets.only(bottom: 10),
                          padding: const EdgeInsets.all(14),
                          decoration: BoxDecoration(
                            color: isDark
                                ? const Color(0xFF1E2330)
                                : Colors.white,
                            borderRadius: BorderRadius.circular(14),
                            border: Border.all(
                              color: isDark
                                  ? const Color(0xFF2D3748)
                                  : const Color(0xFFE2E8F0),
                            ),
                          ),
                          child: Row(
                            children: [
                              Container(
                                padding: const EdgeInsets.all(8),
                                decoration: BoxDecoration(
                                  color: accent.withValues(alpha: 0.1),
                                  borderRadius: BorderRadius.circular(10),
                                ),
                                child: Icon(
                                  Icons.calendar_today_rounded,
                                  size: 16,
                                  color: accent,
                                ),
                              ),
                              const SizedBox(width: 12),
                              Expanded(
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    Text(
                                      appt.serviceName ?? 'General Appointment',
                                      style: TextStyle(
                                        fontSize: 13,
                                        fontWeight: FontWeight.w700,
                                        color: isDark
                                            ? NeumorphicColors.darkTextPrimary
                                            : NeumorphicColors.lightTextPrimary,
                                      ),
                                    ),
                                    const SizedBox(height: 2),
                                    Text(
                                      '${appt.formattedSchedule} • Specialist: ${appt.staffName ?? 'Staff'}',
                                      style: TextStyle(
                                        fontSize: 11,
                                        color: isDark
                                            ? NeumorphicColors.darkTextSecondary
                                            : NeumorphicColors
                                                  .lightTextSecondary,
                                      ),
                                    ),
                                    if (appt.clientNotes != null) ...[
                                      const SizedBox(height: 4),
                                      Text(
                                        'Note: ${appt.clientNotes}',
                                        style: TextStyle(
                                          fontSize: 11,
                                          fontStyle: FontStyle.italic,
                                          color: isDark
                                              ? Colors.white38
                                              : Colors.black45,
                                        ),
                                      ),
                                    ],
                                  ],
                                ),
                              ),
                              const SizedBox(width: 8),
                              Column(
                                crossAxisAlignment: CrossAxisAlignment.end,
                                children: [
                                  Text(
                                    PlatformConfig.formatCurrency(
                                      appt.totalPrice,
                                      currencyCode: appt.currency,
                                    ),
                                    style: TextStyle(
                                      fontSize: 13,
                                      fontWeight: FontWeight.w800,
                                      color: accent,
                                    ),
                                  ),
                                  const SizedBox(height: 4),
                                  StatusBadge(status: appt.status),
                                ],
                              ),
                            ],
                          ),
                        );
                      }),
                  ],
                ),
              ),
              const SizedBox(height: 16),

              // Bottom Actions
              Row(
                mainAxisAlignment: MainAxisAlignment.end,
                children: [
                  NeumorphicButton(
                    onPressed: () => Navigator.pop(context),
                    padding: const EdgeInsets.symmetric(
                      horizontal: 20,
                      vertical: 10,
                    ),
                    child: const Text('Close Dossier'),
                  ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _StatusTagPill extends StatelessWidget {
  final String tag;
  const _StatusTagPill({required this.tag});

  @override
  Widget build(BuildContext context) {
    Color bg;
    Color fg;

    switch (tag) {
      case 'VIP':
        bg = Colors.amber.withValues(alpha: 0.15);
        fg = Colors.amber.shade800;
        break;
      case 'Regular':
        bg = Colors.blue.withValues(alpha: 0.15);
        fg = Colors.blue.shade700;
        break;
      case 'Lapsed':
        bg = Colors.grey.withValues(alpha: 0.2);
        fg = Colors.grey.shade600;
        break;
      case 'New':
      default:
        bg = Colors.green.withValues(alpha: 0.15);
        fg = Colors.green.shade700;
        break;
    }

    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
      decoration: BoxDecoration(
        color: bg,
        borderRadius: BorderRadius.circular(8),
      ),
      child: Text(
        tag,
        style: TextStyle(fontSize: 10, fontWeight: FontWeight.w700, color: fg),
      ),
    );
  }
}

class _KpiMiniTile extends StatelessWidget {
  final String title;
  final String value;
  final Color color;

  const _KpiMiniTile({
    required this.title,
    required this.value,
    required this.color,
  });

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;

    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
      decoration: BoxDecoration(
        color: isDark ? const Color(0xFF1E2330) : const Color(0xFFF8FAFC),
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: color.withValues(alpha: 0.2)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            title,
            style: TextStyle(
              fontSize: 11,
              fontWeight: FontWeight.w500,
              color: isDark
                  ? NeumorphicColors.darkTextSecondary
                  : NeumorphicColors.lightTextSecondary,
            ),
          ),
          const SizedBox(height: 4),
          Text(
            value,
            style: TextStyle(
              fontSize: 17,
              fontWeight: FontWeight.w800,
              color: color,
            ),
          ),
        ],
      ),
    );
  }
}

// Gene - December, 2, 2026: StatefulWidget dialog for CRM Alert Flag creation ensuring controller disposal (#36)
class _AddCrmFlagDialog extends StatefulWidget {
  final String flagLabel;
  final List<String> presets;
  final Future<bool> Function(String rawFlag) onSubmit;

  const _AddCrmFlagDialog({
    required this.flagLabel,
    required this.presets,
    required this.onSubmit,
  });

  @override
  State<_AddCrmFlagDialog> createState() => _AddCrmFlagDialogState();
}

class _AddCrmFlagDialogState extends State<_AddCrmFlagDialog> {
  final TextEditingController _flagController = TextEditingController();
  bool _isSaving = false;

  @override
  void dispose() {
    _flagController.dispose();
    super.dispose();
  }

  Future<void> _submit(String value) async {
    if (_isSaving) return;
    setState(() => _isSaving = true);
    final ok = await widget.onSubmit(value);
    if (!mounted) return;
    if (ok) {
      Navigator.pop(context);
    } else {
      setState(() => _isSaving = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      title: Text('Add ${widget.flagLabel}'),
      content: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 420),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const Text(
              'Quick Presets:',
              style: TextStyle(fontSize: 12, fontWeight: FontWeight.w700),
            ),
            const SizedBox(height: 8),
            Wrap(
              spacing: 6,
              runSpacing: 6,
              children: widget.presets.map((preset) {
                return ActionChip(
                  avatar: const Icon(
                    Icons.warning_amber_rounded,
                    size: 14,
                    color: NeumorphicColors.error,
                  ),
                  label: Text(preset, style: const TextStyle(fontSize: 11)),
                  onPressed: _isSaving ? null : () => _submit(preset),
                );
              }).toList(),
            ),
            const SizedBox(height: 16),
            TextField(
              controller: _flagController,
              decoration: const InputDecoration(
                labelText: 'Custom Clinical Alert / Contraindication',
                hintText: 'e.g. Pacemaker, Sulfa Allergy, Glaucoma...',
                border: OutlineInputBorder(),
              ),
            ),
          ],
        ),
      ),
      actions: [
        TextButton(
          onPressed: _isSaving ? null : () => Navigator.pop(context),
          child: const Text('Cancel'),
        ),
        ElevatedButton(
          style: ElevatedButton.styleFrom(
            backgroundColor: NeumorphicColors.error,
          ),
          onPressed: _isSaving ? null : () => _submit(_flagController.text),
          child: const Text(
            'Add Alert Flag',
            style: TextStyle(color: Colors.white),
          ),
        ),
      ],
    );
  }
}

// Gene - December, 2, 2026: StatefulWidget dialog for CRM Staff Note creation ensuring controller disposal (#36)
class _AddCrmNoteDialog extends StatefulWidget {
  final Future<bool> Function(String rawNote) onSubmit;

  const _AddCrmNoteDialog({required this.onSubmit});

  @override
  State<_AddCrmNoteDialog> createState() => _AddCrmNoteDialogState();
}

class _AddCrmNoteDialogState extends State<_AddCrmNoteDialog> {
  final TextEditingController _noteController = TextEditingController();
  bool _isSaving = false;

  @override
  void dispose() {
    _noteController.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    if (_isSaving || _noteController.text.trim().isEmpty) return;
    setState(() => _isSaving = true);
    final ok = await widget.onSubmit(_noteController.text);
    if (!mounted) return;
    if (ok) {
      Navigator.pop(context);
    } else {
      setState(() => _isSaving = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      title: const Text('Add Staff / Internal Note'),
      content: TextField(
        controller: _noteController,
        maxLines: 3,
        decoration: const InputDecoration(
          hintText: 'e.g. Prefers morning bookings, VIP requests, special accommodation notes...',
          border: OutlineInputBorder(),
        ),
      ),
      actions: [
        TextButton(
          onPressed: _isSaving ? null : () => Navigator.pop(context),
          child: const Text('Cancel'),
        ),
        ElevatedButton(
          onPressed: _isSaving ? null : _submit,
          child: const Text('Save Note'),
        ),
      ],
    );
  }
}
