// Gene - Nov, 03, 2026: Staff and Doctor Roster Manager Tab for Admin Web
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
// Gene - Nov, 22, 2026: Added Uuid for RFC 4122 UUID generation on new staff creation
import 'package:uuid/uuid.dart';
import '../../../../core/theme/neumorphic_colors.dart';
// Gene - Nov, 22, 2026: Added AppErrorFormatter import for user-friendly staff management error notifications
import '../../../core/utils/app_error_formatter.dart';
import '../../../../core/widgets/neumorphic_container.dart';
import '../../../../core/widgets/neumorphic_button.dart';
import '../../../../models/business.dart';
// Gene - Nov 07, 2026: Added BusinessStaff model import for full practitioner CRUD
import '../../../../models/business_staff.dart';
import '../../../../services/business_service.dart';
// Gene - Nov 06, 2026: Added StaffShiftEditorDialog import for shift matrix & break management
import 'widgets/staff_shift_editor_dialog.dart';

class StaffManagerTab extends ConsumerWidget {
  final Business business;

  const StaffManagerTab({super.key, required this.business});

  /*
  void _showAddStaffDialog(BuildContext context) {
    final nameCtrl = TextEditingController();
    final specialtyCtrl = TextEditingController();

    showDialog(
      context: context,
      builder: (context) {
        return AlertDialog(
          title: const Text('Add Practitioner / Specialist'),
          content: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              TextField(controller: nameCtrl, decoration: const InputDecoration(labelText: 'Doctor Name (e.g. Dr. Alex Vance, DDS)')),
              const SizedBox(height: 10),
              TextField(controller: specialtyCtrl, decoration: const InputDecoration(labelText: 'Specialty (e.g. Orthodontist)')),
            ],
          ),
          actions: [
            TextButton(onPressed: () => Navigator.pop(context), child: const Text('Cancel')),
            ElevatedButton(
              onPressed: () {
                Navigator.pop(context);
                ScaffoldMessenger.of(context).showSnackBar(
                  const SnackBar(content: Text('Staff member registered!')),
                );
              },
              child: const Text('Save Staff Member'),
            ),
          ],
        );
      },
    );
  }
  */

  // Gene - Nov 07, 2026: Unified Add/Edit Practitioner dialog with Bio, Specialty, Active status, BusinessService persistence, and live provider invalidation
  void _showStaffFormDialog(BuildContext context, WidgetRef ref, {BusinessStaff? existingStaff}) {
    final isEditing = existingStaff != null;
    final nameCtrl = TextEditingController(text: existingStaff?.name ?? '');
    final specialtyCtrl = TextEditingController(text: existingStaff?.specialty ?? '');
    final bioCtrl = TextEditingController(text: existingStaff?.bio ?? '');
    bool isActive = existingStaff?.isActive ?? true;
    // Gene - Dec, 01, 2026: Added home-service provider gender, client preference, KYC verification status, badges, vehicle, and equipment controls
    String selectedGender = (existingStaff?.gender != null &&
            const ['female', 'male', 'non_binary'].contains(existingStaff!.gender))
        ? existingStaff.gender!
        : '';
    String selectedAcceptedGenders = const ['all', 'female_only', 'female_and_couples']
            .contains(existingStaff?.acceptedClientGenders)
        ? existingStaff!.acceptedClientGenders
        : 'all';
    String selectedVerificationStatus = const ['unverified', 'pending_review', 'verified', 'expired']
            .contains(existingStaff?.verificationStatus)
        ? existingStaff!.verificationStatus
        : 'unverified';
    final selectedBadges = <String>{...?existingStaff?.verifiedBadges};
    final vehicleTypeCtrl = TextEditingController(text: existingStaff?.vehicleType ?? '');
    final vehiclePlateCtrl = TextEditingController(text: existingStaff?.vehiclePlate ?? '');
    final equipmentTagsCtrl = TextEditingController(
      text: existingStaff?.equipmentTags.join(', ') ?? '',
    );
    const badgePresets = [
      'Gov ID Verified',
      'NBI Cleared',
      'DOH LMT',
      'TESDA NC II',
      'Health Cleared',
      'Condo-Safe Certified',
      'OR/CR On File',
    ];

    showDialog(
      context: context,
      builder: (dialogCtx) {
        return StatefulBuilder(
          builder: (dialogCtx, setDialogState) {
            // Gene - Nov, 22, 2026: Universal DB-driven resourceLabel wording & RFC 4122 UUID v4 generation
            return AlertDialog(
              title: Text(isEditing ? 'Edit ${business.resourceLabel}' : 'Add ${business.resourceLabel}'),
              content: SingleChildScrollView(
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    TextField(
                      controller: nameCtrl,
                      decoration: InputDecoration(labelText: '${business.resourceLabel} Name (e.g. Alex Reyes)'),
                    ),
                    const SizedBox(height: 10),
                    TextField(
                      controller: specialtyCtrl,
                      decoration: const InputDecoration(labelText: 'Specialty / Role (e.g. Senior Specialist)'),
                    ),
                    const SizedBox(height: 10),
                    TextField(
                      controller: bioCtrl,
                      maxLines: 2,
                      decoration: const InputDecoration(labelText: 'Bio & Credentials (Optional)'),
                    ),
                    const SizedBox(height: 14),
                    const Text(
                      'Home Service Verification & Capabilities',
                      style: TextStyle(fontSize: 12.5, fontWeight: FontWeight.w800),
                    ),
                    const SizedBox(height: 8),
                    DropdownButtonFormField<String>(
                      initialValue: selectedGender,
                      isExpanded: true,
                      decoration: const InputDecoration(
                        labelText: 'Provider Gender',
                        border: OutlineInputBorder(),
                        contentPadding: EdgeInsets.symmetric(horizontal: 12, vertical: 10),
                      ),
                      items: const [
                        DropdownMenuItem(value: '', child: Text('Not Specified')),
                        DropdownMenuItem(value: 'female', child: Text('Female')),
                        DropdownMenuItem(value: 'male', child: Text('Male')),
                        DropdownMenuItem(value: 'non_binary', child: Text('Non-Binary')),
                      ],
                      onChanged: (v) {
                        if (v != null) setDialogState(() => selectedGender = v);
                      },
                    ),
                    const SizedBox(height: 10),
                    DropdownButtonFormField<String>(
                      initialValue: selectedAcceptedGenders,
                      isExpanded: true,
                      decoration: const InputDecoration(
                        labelText: 'Accepted Client Preference',
                        border: OutlineInputBorder(),
                        contentPadding: EdgeInsets.symmetric(horizontal: 12, vertical: 10),
                      ),
                      items: const [
                        DropdownMenuItem(value: 'all', child: Text('All Clients')),
                        DropdownMenuItem(value: 'female_only', child: Text('Female Clients Only')),
                        DropdownMenuItem(value: 'female_and_couples', child: Text('Female & Couples / Families')),
                      ],
                      onChanged: (v) {
                        if (v != null) setDialogState(() => selectedAcceptedGenders = v);
                      },
                    ),
                    const SizedBox(height: 10),
                    DropdownButtonFormField<String>(
                      initialValue: selectedVerificationStatus,
                      isExpanded: true,
                      decoration: const InputDecoration(
                        labelText: 'KYC Verification Status',
                        border: OutlineInputBorder(),
                        contentPadding: EdgeInsets.symmetric(horizontal: 12, vertical: 10),
                      ),
                      items: const [
                        DropdownMenuItem(value: 'unverified', child: Text('Unverified')),
                        DropdownMenuItem(value: 'pending_review', child: Text('Pending Review')),
                        DropdownMenuItem(value: 'verified', child: Text('Verified (ID & Clearances Checked)')),
                        DropdownMenuItem(value: 'expired', child: Text('Expired (Needs Renewal)')),
                      ],
                      onChanged: (v) {
                        if (v != null) setDialogState(() => selectedVerificationStatus = v);
                      },
                    ),
                    const SizedBox(height: 10),
                    const Text('Verified Badges', style: TextStyle(fontSize: 12, fontWeight: FontWeight.w600)),
                    const SizedBox(height: 6),
                    Wrap(
                      spacing: 6,
                      runSpacing: 6,
                      children: badgePresets.map((badge) {
                        final isSelected = selectedBadges.contains(badge);
                        return FilterChip(
                          label: Text(badge, style: const TextStyle(fontSize: 11)),
                          selected: isSelected,
                          onSelected: (val) {
                            setDialogState(() {
                              if (val) {
                                selectedBadges.add(badge);
                              } else {
                                selectedBadges.remove(badge);
                              }
                            });
                          },
                        );
                      }).toList(),
                    ),
                    const SizedBox(height: 10),
                    TextField(
                      controller: vehicleTypeCtrl,
                      decoration: const InputDecoration(
                        labelText: 'Vehicle / Transport (e.g. Motorcycle, Service Van)',
                      ),
                    ),
                    const SizedBox(height: 10),
                    TextField(
                      controller: vehiclePlateCtrl,
                      decoration: const InputDecoration(
                        labelText: 'Plate # for Condo Guard Pass (Optional)',
                      ),
                    ),
                    const SizedBox(height: 10),
                    TextField(
                      controller: equipmentTagsCtrl,
                      decoration: const InputDecoration(
                        labelText: 'Equipment Tags (comma-separated)',
                        hintText: 'e.g. Waterless / Condo-Safe, Foldable Bed, Fresh Linens',
                      ),
                    ),
                    if (isEditing) ...[
                      const SizedBox(height: 12),
                      SwitchListTile(
                        contentPadding: EdgeInsets.zero,
                        title: const Text('Active in Client Booking Roster', style: TextStyle(fontSize: 13, fontWeight: FontWeight.w600)),
                        value: isActive,
                        onChanged: (val) => setDialogState(() => isActive = val),
                      ),
                    ],
                  ],
                ),
              ),
              actions: [
                TextButton(
                  onPressed: () => Navigator.pop(dialogCtx),
                  child: const Text('Cancel'),
                ),
                ElevatedButton(
                  /*
                  // Gene - Nov 07, 2026: Uncaught addStaff/updateStaff calls silently failed on live DB errors
                  onPressed: () async {
                    final parsedName = nameCtrl.text.trim().isEmpty ? business.resourceLabel : nameCtrl.text.trim();
                    final parsedSpecialty = specialtyCtrl.text.trim().isEmpty ? 'Specialist' : specialtyCtrl.text.trim();
                    final parsedBio = bioCtrl.text.trim().isEmpty ? null : bioCtrl.text.trim();

                    if (isEditing) {
                      final updated = existingStaff.copyWith(
                        name: parsedName,
                        specialty: parsedSpecialty,
                        bio: parsedBio,
                        isActive: isActive,
                      );
                      await ref.read(businessServiceProvider).updateStaff(updated);
                    } else {
                      final newStaff = BusinessStaff(
                        id: const Uuid().v4(),
                        businessId: business.id,
                        name: parsedName,
                        specialty: parsedSpecialty,
                        bio: parsedBio,
                        scheduleOverride: BusinessStaff.defaultSchedule(),
                        isActive: true,
                      );
                      await ref.read(businessServiceProvider).addStaff(newStaff);
                    }

                    ref.invalidate(adminBusinessStaffProvider(business.id));
                    ref.invalidate(businessStaffProvider(business.id));

                    if (dialogCtx.mounted) {
                      Navigator.pop(dialogCtx);
                    }
                    if (context.mounted) {
                      ScaffoldMessenger.of(context).showSnackBar(
                        SnackBar(content: Text(isEditing ? 'Staff profile updated!' : 'Staff member registered!')),
                      );
                    }
                  },
                  */
                  // Gene - Nov, 22, 2026: Catch live DB staff mutation errors and show friendly SnackBar feedback
                  onPressed: () async {
                    final messenger = ScaffoldMessenger.of(context);
                    final parsedName = nameCtrl.text.trim().isEmpty ? business.resourceLabel : nameCtrl.text.trim();
                    final parsedSpecialty = specialtyCtrl.text.trim().isEmpty ? 'Specialist' : specialtyCtrl.text.trim();
                    final parsedBio = bioCtrl.text.trim().isEmpty ? null : bioCtrl.text.trim();

                    try {
                      // Gene - Dec, 01, 2026: Persist home-service verification, gender, equipment, and vehicle fields
                      final parsedEquipment = equipmentTagsCtrl.text
                          .split(',')
                          .map((e) => e.trim())
                          .where((e) => e.isNotEmpty)
                          .toList();
                      final parsedGender = selectedGender.isEmpty ? null : selectedGender;
                      final parsedVehicleType = vehicleTypeCtrl.text.trim().isEmpty
                          ? null
                          : vehicleTypeCtrl.text.trim();
                      final parsedVehiclePlate = vehiclePlateCtrl.text.trim().isEmpty
                          ? null
                          : vehiclePlateCtrl.text.trim();

                      if (isEditing) {
                        final updated = existingStaff.copyWith(
                          name: parsedName,
                          specialty: parsedSpecialty,
                          bio: parsedBio,
                          isActive: isActive,
                          gender: parsedGender,
                          acceptedClientGenders: selectedAcceptedGenders,
                          verificationStatus: selectedVerificationStatus,
                          verifiedBadges: selectedBadges.toList(),
                          equipmentTags: parsedEquipment,
                          vehicleType: parsedVehicleType,
                          vehiclePlate: parsedVehiclePlate,
                        );
                        await ref.read(businessServiceProvider).updateStaff(updated);
                      } else {
                        final newStaff = BusinessStaff(
                          id: const Uuid().v4(),
                          businessId: business.id,
                          name: parsedName,
                          specialty: parsedSpecialty,
                          bio: parsedBio,
                          scheduleOverride: BusinessStaff.defaultSchedule(),
                          isActive: true,
                          gender: parsedGender,
                          acceptedClientGenders: selectedAcceptedGenders,
                          verificationStatus: selectedVerificationStatus,
                          verifiedBadges: selectedBadges.toList(),
                          equipmentTags: parsedEquipment,
                          vehicleType: parsedVehicleType,
                          vehiclePlate: parsedVehiclePlate,
                        );
                        await ref.read(businessServiceProvider).addStaff(newStaff);
                      }

                      ref.invalidate(adminBusinessStaffProvider(business.id));
                      ref.invalidate(businessStaffProvider(business.id));

                      if (dialogCtx.mounted) {
                        Navigator.pop(dialogCtx);
                      }
                      messenger.showSnackBar(
                        SnackBar(content: Text(isEditing ? 'Staff profile updated!' : 'Staff member registered!')),
                      );
                    } catch (e) {
                      messenger.showSnackBar(
                        SnackBar(
                          content: Text(AppErrorFormatter.format(e, context: AppErrorContext.staff)),
                          backgroundColor: NeumorphicColors.error,
                          behavior: SnackBarBehavior.floating,
                        ),
                      );
                    }
                  },
                  child: Text(isEditing ? 'Save Changes' : 'Save Staff Member'),
                ),
              ],
            );
          },
        );
      },
    );
  }

  /*
  // Gene - Nov 07, 2026: Uncaught toggleStaffActive silently failed on live DB errors
  Future<void> _toggleStaffActive(BuildContext context, WidgetRef ref, BusinessStaff staff) async {
    final updated = staff.copyWith(isActive: !staff.isActive);
    await ref.read(businessServiceProvider).updateStaff(updated);
    ref.invalidate(adminBusinessStaffProvider(business.id));
    ref.invalidate(businessStaffProvider(business.id));
    if (context.mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(updated.isActive ? '${staff.name} marked active.' : '${staff.name} marked inactive.'),
        ),
      );
    }
  }
  */
  // Gene - Nov, 22, 2026: Catch live DB errors on staff status toggle and display friendly SnackBar
  Future<void> _toggleStaffActive(BuildContext context, WidgetRef ref, BusinessStaff staff) async {
    final messenger = ScaffoldMessenger.of(context);
    final updated = staff.copyWith(isActive: !staff.isActive);
    try {
      await ref.read(businessServiceProvider).updateStaff(updated);
      ref.invalidate(adminBusinessStaffProvider(business.id));
      ref.invalidate(businessStaffProvider(business.id));
      messenger.showSnackBar(
        SnackBar(
          content: Text(updated.isActive ? '${staff.name} marked active.' : '${staff.name} marked inactive.'),
        ),
      );
    } catch (e) {
      messenger.showSnackBar(
        SnackBar(
          content: Text(AppErrorFormatter.format(e, context: AppErrorContext.staff)),
          backgroundColor: NeumorphicColors.error,
          behavior: SnackBarBehavior.floating,
        ),
      );
    }
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    /*
    final staffAsync = ref.watch(businessStaffProvider(business.id));
    */
    // Gene - Nov 07, 2026: Watch adminBusinessStaffProvider so Admin sees both active and inactive practitioners
    final staffAsync = ref.watch(adminBusinessStaffProvider(business.id));
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final accent = isDark ? NeumorphicColors.tealLight : NeumorphicColors.tealPrimary;

    return SingleChildScrollView(
      padding: const EdgeInsets.all(24),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    // Gene - Nov, 22, 2026: Dynamic DB-driven resourceLabel roster headers
                    Text(
                      '${business.resourceLabel}s Roster',
                      style: TextStyle(
                        fontSize: 22,
                        fontWeight: FontWeight.w800,
                        color: isDark ? NeumorphicColors.darkTextPrimary : NeumorphicColors.lightTextPrimary,
                      ),
                    ),
                    const SizedBox(height: 4),
                    Text(
                      'Manage ${business.resourceLabel.toLowerCase()}s, shift schedules, and credentials',
                      style: TextStyle(fontSize: 13, color: isDark ? Colors.white60 : Colors.black54),
                    ),
                  ],
                ),
              ),
              const SizedBox(width: 12),
              NeumorphicButton(
                isPrimary: true,
                height: 44,
                icon: Icons.person_add,
                onPressed: () => _showStaffFormDialog(context, ref),
                child: Text('Add ${business.resourceLabel}'),
              ),
            ],
          ),
          const SizedBox(height: 24),

          staffAsync.when(
            loading: () => const Center(child: CircularProgressIndicator()),
            /*
            // Gene - Nov, 03, 2026: Raw error string leaked DB/network exception details in StaffManagerTab
            error: (e, _) => Center(child: Text('Error: $e')),
            */
            // Gene - Nov, 22, 2026: Show user-friendly error text when staff roster fails to load
            error: (e, _) => Center(
              child: Padding(
                padding: const EdgeInsets.all(24),
                child: Text(
                  AppErrorFormatter.format(
                    e,
                    fallback: 'Unable to load staff right now. Please try again.',
                  ),
                  textAlign: TextAlign.center,
                ),
              ),
            ),
            data: (staff) {
              if (staff.isEmpty) {
                return Center(child: Text('No ${business.resourceLabel.toLowerCase()}s registered yet.'));
              }

              /*
              // Gene - Nov, 03, 2026: Original staff card without shift schedule display and editor
              return ListView.builder(
                shrinkWrap: true,
                physics: const NeverScrollableScrollPhysics(),
                itemCount: staff.length,
                itemBuilder: (context, index) {
                  final st = staff[index];
                  return Padding(
                    padding: const EdgeInsets.only(bottom: 12),
                    child: NeumorphicContainer(
                      borderRadius: 18.0,
                      padding: const EdgeInsets.all(16),
                      child: Row(
                        children: [
                          CircleAvatar(
                            radius: 26,
                            backgroundImage: NetworkImage(st.avatarUrl ?? 'https://images.unsplash.com/photo-1622253692010-333f2da6031d?w=200'),
                          ),
                          const SizedBox(width: 16),
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(st.name, style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w700)),
                                if (st.specialty != null) ...[
                                  const SizedBox(height: 4),
                                  Text(
                                    st.specialty!,
                                    style: TextStyle(fontSize: 13, color: accent, fontWeight: FontWeight.w600),
                                  ),
                                ],
                                if (st.bio != null) ...[
                                  const SizedBox(height: 4),
                                  Text(
                                    st.bio!,
                                    style: TextStyle(fontSize: 12, color: isDark ? Colors.white60 : Colors.black54),
                                    maxLines: 2,
                                    overflow: TextOverflow.ellipsis,
                                  ),
                                ],
                              ],
                            ),
                          ),
                          const SizedBox(width: 10),
                          Container(
                            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                            decoration: BoxDecoration(
                              color: NeumorphicColors.success.withValues(alpha: 0.15),
                              borderRadius: BorderRadius.circular(10),
                            ),
                            child: const Text(
                              'Active',
                              style: TextStyle(fontSize: 11, fontWeight: FontWeight.w700, color: NeumorphicColors.success),
                            ),
                          ),
                        ],
                      ),
                    ),
                  );
                },
              );
              */

              // Gene - Nov 06, 2026: Enhanced staff card with shift summary badge and StaffShiftEditorDialog launcher
              // Gene - Nov 07, 2026: Added Edit Profile & Active/Inactive toggle buttons alongside Edit Shifts
              return ListView.builder(
                shrinkWrap: true,
                physics: const NeverScrollableScrollPhysics(),
                itemCount: staff.length,
                itemBuilder: (context, index) {
                  final st = staff[index];
                  return Padding(
                    padding: const EdgeInsets.only(bottom: 12),
                    child: NeumorphicContainer(
                      borderRadius: 18.0,
                      padding: const EdgeInsets.all(16),
                      child: Row(
                        crossAxisAlignment: CrossAxisAlignment.center,
                        children: [
                          /*
                          CircleAvatar(
                            radius: 26,
                            backgroundImage: NetworkImage(
                              st.avatarUrl ??
                                  'https://images.unsplash.com/photo-1622253692010-333f2da6031d?w=200',
                            ),
                          ),
                          */
                          // Gene - Nov, 22, 2026: Monogram avatar fallback when no custom avatarUrl is stored (remove hardcoded doctor photo)
                          CircleAvatar(
                            radius: 26,
                            backgroundColor: accent.withValues(alpha: 0.16),
                            backgroundImage: (st.avatarUrl != null && st.avatarUrl!.trim().isNotEmpty)
                                ? NetworkImage(st.avatarUrl!)
                                : null,
                            onBackgroundImageError: (st.avatarUrl != null && st.avatarUrl!.trim().isNotEmpty)
                                ? (_, _) {}
                                : null,
                            child: (st.avatarUrl == null || st.avatarUrl!.trim().isEmpty)
                                ? Text(
                                    st.name.trim().isNotEmpty ? st.name.trim()[0].toUpperCase() : '?',
                                    style: TextStyle(fontWeight: FontWeight.w800, color: accent),
                                  )
                                : null,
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
                                        st.name,
                                        style: TextStyle(
                                          fontSize: 16,
                                          fontWeight: FontWeight.w700,
                                          color: st.isActive ? null : (isDark ? Colors.white38 : Colors.black38),
                                        ),
                                        overflow: TextOverflow.ellipsis,
                                      ),
                                    ),
                                    const SizedBox(width: 8),
                                    Container(
                                      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
                                      decoration: BoxDecoration(
                                        color: st.isActive
                                            ? NeumorphicColors.success.withValues(alpha: 0.15)
                                            : Colors.grey.withValues(alpha: 0.2),
                                        borderRadius: BorderRadius.circular(8),
                                      ),
                                      child: Text(
                                        st.isActive ? 'Active' : 'Inactive',
                                        style: TextStyle(
                                          fontSize: 11,
                                          fontWeight: FontWeight.w700,
                                          color: st.isActive ? NeumorphicColors.success : Colors.grey,
                                        ),
                                      ),
                                    ),
                                  ],
                                ),
                                if (st.specialty != null) ...[
                                  const SizedBox(height: 4),
                                  Text(
                                    st.specialty!,
                                    style: TextStyle(fontSize: 13, color: accent, fontWeight: FontWeight.w600),
                                  ),
                                ],
                                if (st.bio != null && st.bio!.isNotEmpty) ...[
                                  const SizedBox(height: 4),
                                  Text(
                                    st.bio!,
                                    style: TextStyle(fontSize: 12, color: isDark ? Colors.white60 : Colors.black54),
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                  ),
                                ],
                                const SizedBox(height: 6),
                                Container(
                                  padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                                  decoration: BoxDecoration(
                                    color: isDark ? Colors.white.withValues(alpha: 0.06) : Colors.black.withValues(alpha: 0.04),
                                    borderRadius: BorderRadius.circular(8),
                                    border: Border.all(color: accent.withValues(alpha: 0.2)),
                                  ),
                                  child: Row(
                                    mainAxisSize: MainAxisSize.min,
                                    children: [
                                      Icon(Icons.schedule_rounded, size: 12, color: accent),
                                      const SizedBox(width: 4),
                                      Flexible(
                                        child: Text(
                                          st.shiftSummary,
                                          style: TextStyle(
                                            fontSize: 11,
                                            fontWeight: FontWeight.w600,
                                            color: isDark ? Colors.white70 : Colors.black87,
                                          ),
                                          overflow: TextOverflow.ellipsis,
                                        ),
                                      ),
                                    ],
                                  ),
                                ),
                                // Gene - Dec, 01, 2026: Render verified KYC & equipment badges on staff roster cards
                                if (st.isVerified || st.verifiedBadges.isNotEmpty) ...[
                                  const SizedBox(height: 6),
                                  Wrap(
                                    spacing: 6,
                                    runSpacing: 4,
                                    children: [
                                      if (st.isVerified)
                                        Container(
                                          padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 2),
                                          decoration: BoxDecoration(
                                            color: NeumorphicColors.successFor(isDark).withValues(alpha: 0.14),
                                            borderRadius: BorderRadius.circular(8),
                                          ),
                                          child: Row(
                                            mainAxisSize: MainAxisSize.min,
                                            children: [
                                              Icon(Icons.verified_user_rounded, size: 11, color: NeumorphicColors.successFor(isDark)),
                                              const SizedBox(width: 4),
                                              Text(
                                                'Verified',
                                                style: TextStyle(
                                                  fontSize: 10.5,
                                                  fontWeight: FontWeight.w700,
                                                  color: NeumorphicColors.successFor(isDark),
                                                ),
                                              ),
                                            ],
                                          ),
                                        ),
                                      ...st.verifiedBadges.take(3).map(
                                            (badge) => Container(
                                              padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 2),
                                              decoration: BoxDecoration(
                                                color: accent.withValues(alpha: 0.1),
                                                borderRadius: BorderRadius.circular(8),
                                              ),
                                              child: Text(
                                                badge,
                                                style: TextStyle(
                                                  fontSize: 10.5,
                                                  fontWeight: FontWeight.w600,
                                                  color: accent,
                                                ),
                                              ),
                                            ),
                                          ),
                                    ],
                                  ),
                                ],
                              ],
                            ),
                          ),
                          const SizedBox(width: 8),
                          IconButton(
                            tooltip: 'Edit Profile',
                            icon: Icon(Icons.edit_outlined, size: 18, color: accent),
                            onPressed: () => _showStaffFormDialog(context, ref, existingStaff: st),
                          ),
                          IconButton(
                            tooltip: st.isActive ? 'Deactivate Specialist' : 'Activate Specialist',
                            icon: Icon(
                              st.isActive ? Icons.person_off_outlined : Icons.person_add_alt_1_outlined,
                              size: 18,
                              color: st.isActive ? (isDark ? Colors.white54 : Colors.black45) : NeumorphicColors.success,
                            ),
                            onPressed: () => _toggleStaffActive(context, ref, st),
                          ),
                          const SizedBox(width: 4),
                          NeumorphicButton(
                            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
                            onPressed: () => StaffShiftEditorDialog.show(context, st, business.id),
                            child: Row(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                Icon(Icons.edit_calendar_rounded, size: 14, color: accent),
                                const SizedBox(width: 6),
                                const Text(
                                  'Edit Shifts',
                                  style: TextStyle(fontSize: 12, fontWeight: FontWeight.w700),
                                ),
                              ],
                            ),
                          ),
                        ],
                      ),
                    ),
                  );
                },
              );
            },
          ),
        ],
      ),
    );
  }
}
