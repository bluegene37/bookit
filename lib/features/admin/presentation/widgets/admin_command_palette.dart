// Gene - Dec, 25, 2026: Cmd+K / Ctrl+K keyboard command palette for quick admin navigation, actions, and booking jump
import 'package:flutter/material.dart';

import '../../../../core/theme/neumorphic_colors.dart';
import '../../../../models/booking.dart';
import '../../../../models/business.dart';

class AdminCommandItem {
  final String id;
  final String title;
  final String subtitle;
  final String category;
  final IconData icon;
  final bool ownerOnly;
  final VoidCallback onSelect;

  const AdminCommandItem({
    required this.id,
    required this.title,
    required this.subtitle,
    required this.category,
    required this.icon,
    this.ownerOnly = false,
    required this.onSelect,
  });
}

class AdminCommandPalette extends StatefulWidget {
  final Business business;
  final bool isStaffRole;
  final List<Booking> bookings;
  final ValueChanged<int> onSelectTab;
  final VoidCallback? onNewWalkIn;
  final VoidCallback? onScanQr;
  final VoidCallback? onAddBlockout;
  final ValueChanged<Booking>? onSelectBooking;

  const AdminCommandPalette({
    super.key,
    required this.business,
    required this.isStaffRole,
    required this.bookings,
    required this.onSelectTab,
    this.onNewWalkIn,
    this.onScanQr,
    this.onAddBlockout,
    this.onSelectBooking,
  });

  static Future<void> show(
    BuildContext context, {
    required Business business,
    required bool isStaffRole,
    required List<Booking> bookings,
    required ValueChanged<int> onSelectTab,
    VoidCallback? onNewWalkIn,
    VoidCallback? onScanQr,
    VoidCallback? onAddBlockout,
    ValueChanged<Booking>? onSelectBooking,
  }) {
    return showDialog<void>(
      context: context,
      builder: (ctx) => Dialog(
        insetPadding: const EdgeInsets.all(16),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 540, maxHeight: 520),
          child: AdminCommandPalette(
            business: business,
            isStaffRole: isStaffRole,
            bookings: bookings,
            onSelectTab: onSelectTab,
            onNewWalkIn: onNewWalkIn,
            onScanQr: onScanQr,
            onAddBlockout: onAddBlockout,
            onSelectBooking: onSelectBooking,
          ),
        ),
      ),
    );
  }

  @override
  State<AdminCommandPalette> createState() => _AdminCommandPaletteState();
}

class _AdminCommandPaletteState extends State<AdminCommandPalette> {
  final _searchCtrl = TextEditingController();
  String _query = '';

  @override
  void dispose() {
    _searchCtrl.dispose();
    super.dispose();
  }

  List<AdminCommandItem> _buildAllItems() {
    final items = <AdminCommandItem>[
      AdminCommandItem(
        id: 'tab-overview',
        title: 'Overview & My Day',
        subtitle: 'KPIs, practitioner My Day, and live analytics',
        category: 'Navigate',
        icon: Icons.dashboard_rounded,
        onSelect: () => widget.onSelectTab(0),
      ),
      AdminCommandItem(
        id: 'tab-queue',
        title: 'Live Reception Queue',
        subtitle: 'Check-ins, waiting room SLA, and home dispatch',
        category: 'Navigate',
        icon: Icons.people_alt_outlined,
        onSelect: () => widget.onSelectTab(1),
      ),
      AdminCommandItem(
        id: 'tab-calendar',
        title: 'Calendar & Timeline',
        subtitle: 'Agenda calendar and multi-staff resource timeline',
        category: 'Navigate',
        icon: Icons.calendar_month_rounded,
        onSelect: () => widget.onSelectTab(2),
      ),
      AdminCommandItem(
        id: 'tab-clients',
        title: 'Clients CRM',
        subtitle: 'Directory, visit history, and intake notes',
        category: 'Navigate',
        icon: Icons.assignment_ind_rounded,
        onSelect: () => widget.onSelectTab(3),
      ),
      AdminCommandItem(
        id: 'tab-services',
        title: 'Services Catalog',
        subtitle: 'Pricing, durations, and booking rules',
        category: 'Navigate',
        icon: Icons.medical_services_rounded,
        onSelect: () => widget.onSelectTab(4),
      ),
      AdminCommandItem(
        id: 'tab-staff',
        title: 'Staff & Commissions',
        subtitle: 'Team shifts, PTO blockouts, and commission rates',
        category: 'Navigate',
        icon: Icons.people_alt_rounded,
        onSelect: () => widget.onSelectTab(5),
      ),
      AdminCommandItem(
        id: 'tab-payments',
        title: 'Payments & Invoices',
        subtitle: 'Ledger, refunds, and promo codes',
        category: 'Navigate',
        icon: Icons.receipt_long_rounded,
        ownerOnly: true,
        onSelect: () => widget.onSelectTab(6),
      ),
      AdminCommandItem(
        id: 'tab-settings',
        title: 'Business Settings',
        subtitle: 'Clinic profile, blockouts, QR standee, and audit log',
        category: 'Navigate',
        icon: Icons.tune_rounded,
        ownerOnly: true,
        onSelect: () => widget.onSelectTab(7),
      ),
    ];

    if (widget.onNewWalkIn != null) {
      items.add(
        AdminCommandItem(
          id: 'act-walkin',
          title: 'New Walk-In / Appointment',
          subtitle: 'Book a client immediately on ${widget.business.name}',
          category: 'Action',
          icon: Icons.person_add_alt_1_rounded,
          onSelect: widget.onNewWalkIn!,
        ),
      );
    }
    if (widget.onScanQr != null) {
      items.add(
        AdminCommandItem(
          id: 'act-qr',
          title: 'Scan Reception QR Check-In',
          subtitle: 'Verify a client boarding pass',
          category: 'Action',
          icon: Icons.qr_code_scanner_rounded,
          onSelect: widget.onScanQr!,
        ),
      );
    }
    if (widget.onAddBlockout != null) {
      items.add(
        AdminCommandItem(
          id: 'act-blockout',
          title: 'Add Clinic Holiday / Blockout',
          subtitle: 'Pause booking slots for maintenance or time off',
          category: 'Action',
          icon: Icons.event_busy_rounded,
          ownerOnly: true,
          onSelect: widget.onAddBlockout!,
        ),
      );
    }

    for (final b in widget.bookings.take(12)) {
      items.add(
        AdminCommandItem(
          id: 'bk-${b.id}',
          title: '${b.clientName ?? 'Client'} • #${b.formattedId}',
          subtitle: '${b.displayServiceSummary} (${b.status})',
          category: 'Booking',
          icon: Icons.event_note_rounded,
          onSelect: () {
            if (widget.onSelectBooking != null) {
              widget.onSelectBooking!(b);
            } else {
              widget.onSelectTab(1);
            }
          },
        ),
      );
    }

    return items
        .where((item) => !widget.isStaffRole || !item.ownerOnly)
        .toList();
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
    final borderColor = isDark
        ? Colors.white.withValues(alpha: 0.1)
        : Colors.black.withValues(alpha: 0.08);

    final q = _query.trim().toLowerCase();
    final filtered = _buildAllItems().where((item) {
      if (q.isEmpty) return true;
      return item.title.toLowerCase().contains(q) ||
          item.subtitle.toLowerCase().contains(q) ||
          item.category.toLowerCase().contains(q);
    }).toList();

    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 14, 12, 10),
          child: Row(
            children: [
              Icon(Icons.search_rounded, size: 20, color: accent),
              const SizedBox(width: 10),
              Expanded(
                child: TextField(
                  key: const Key('cmd_palette_input'),
                  controller: _searchCtrl,
                  autofocus: true,
                  onChanged: (v) => setState(() => _query = v),
                  decoration: InputDecoration(
                    hintText: 'Jump to tab, action, or booking...',
                    hintStyle: TextStyle(fontSize: 13.5, color: textSecondary),
                    border: InputBorder.none,
                    isDense: true,
                  ),
                  style: TextStyle(fontSize: 14, color: textPrimary),
                ),
              ),
              IconButton(
                tooltip: 'Close command palette',
                icon: const Icon(Icons.close_rounded, size: 20),
                onPressed: () {
                  if (Navigator.of(context).canPop()) {
                    Navigator.of(context).pop();
                  }
                },
              ),
            ],
          ),
        ),
        Divider(height: 1, color: borderColor),
        Expanded(
          child: filtered.isEmpty
              ? Center(
                  child: Padding(
                    padding: const EdgeInsets.all(24),
                    child: Text(
                      'No matching commands or bookings.',
                      style: TextStyle(fontSize: 13, color: textSecondary),
                    ),
                  ),
                )
              : ListView.separated(
                  padding: const EdgeInsets.symmetric(vertical: 8),
                  itemCount: filtered.length,
                  separatorBuilder: (_, _) =>
                      Divider(height: 1, color: borderColor),
                  itemBuilder: (context, index) {
                    final item = filtered[index];
                    return ListTile(
                      leading: Icon(item.icon, size: 20, color: accent),
                      title: Text(
                        item.title,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                          fontSize: 13.5,
                          fontWeight: FontWeight.w700,
                          color: textPrimary,
                        ),
                      ),
                      subtitle: Text(
                        item.subtitle,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(fontSize: 12, color: textSecondary),
                      ),
                      trailing: Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 8,
                          vertical: 3,
                        ),
                        decoration: BoxDecoration(
                          color: accent.withValues(alpha: 0.12),
                          borderRadius: BorderRadius.circular(8),
                        ),
                        child: Text(
                          item.category,
                          style: TextStyle(
                            fontSize: 10.5,
                            fontWeight: FontWeight.w700,
                            color: accent,
                          ),
                        ),
                      ),
                      onTap: () {
                        if (Navigator.of(context).canPop()) {
                          Navigator.of(context).pop();
                        }
                        item.onSelect();
                      },
                    );
                  },
                ),
        ),
      ],
    );
  }
}
