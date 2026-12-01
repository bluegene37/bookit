// Gene - Nov, 03, 2026: Services and Procedures Manager Tab for Admin Web
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
// Gene - Nov, 22, 2026: Added Uuid and PlatformConfig imports for UUID v4 generation & dynamic multi-currency labels
import 'package:uuid/uuid.dart';

import '../../../../core/theme/neumorphic_colors.dart';
// Gene - Nov, 22, 2026: Added AppErrorFormatter import for user-friendly service management error notifications
import '../../../core/utils/app_error_formatter.dart';
import '../../../../core/widgets/neumorphic_container.dart';
import '../../../../core/widgets/neumorphic_button.dart';
import '../../../../models/business.dart';
import '../../../../models/platform_config.dart';
import '../../../../models/service_item.dart';
import '../../../../services/auth_service.dart';
import '../../../../services/business_service.dart';

// Gene - Nov 07, 2026: Commented out unused direct supabase_service import since persistence is delegated to BusinessService
// import '../../../../services/supabase_service.dart';

class ServicesManagerTab extends ConsumerWidget {
  final Business business;

  const ServicesManagerTab({super.key, required this.business});

  /*
  // Gene - Nov, 03, 2026: Previous basic service dialog without payment policy configuration
  void _showAddServiceDialog(BuildContext context) {
    final nameCtrl = TextEditingController();
    final priceCtrl = TextEditingController();
    final durationCtrl = TextEditingController(text: '30');

    showDialog(
      context: context,
      builder: (context) {
        return AlertDialog(
          title: const Text('Add Clinical Service / Procedure'),
          content: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              TextField(controller: nameCtrl, decoration: const InputDecoration(labelText: 'Procedure Name')),
              const SizedBox(height: 10),
              TextField(controller: priceCtrl, keyboardType: TextInputType.number, decoration: const InputDecoration(labelText: 'Price (\$)')),
              const SizedBox(height: 10),
              TextField(controller: durationCtrl, keyboardType: TextInputType.number, decoration: const InputDecoration(labelText: 'Duration (Minutes)')),
            ],
          ),
          actions: [
            TextButton(onPressed: () => Navigator.pop(context), child: const Text('Cancel')),
            ElevatedButton(
              onPressed: () {
                Navigator.pop(context);
                ScaffoldMessenger.of(context).showSnackBar(
                  const SnackBar(content: Text('Service added successfully!')),
                );
              },
              child: const Text('Add Service'),
            ),
          ],
        );
      },
    );
  }
  */

  /*
  // Gene - Nov, 04, 2026: Added Payments & Invoices tab navigation and service payment policy configuration
  void _showAddServiceDialog(BuildContext context) {
    final nameCtrl = TextEditingController();
    final priceCtrl = TextEditingController();
    final durationCtrl = TextEditingController(text: '30');
    final depositCtrl = TextEditingController(text: '20');
    String paymentPolicy = 'full_upfront'; // 'full_upfront', 'deposit', 'pay_at_venue'
    String depositType = 'percentage'; // 'percentage', 'fixed'

    showDialog(
      context: context,
      builder: (context) {
        return StatefulBuilder(
          builder: (context, setDialogState) {
            return AlertDialog(
              title: const Text('Add Clinical Service / Procedure'),
              content: SingleChildScrollView(
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    TextField(
                      controller: nameCtrl,
                      decoration: const InputDecoration(labelText: 'Procedure Name'),
                    ),
                    const SizedBox(height: 10),
                    TextField(
                      controller: priceCtrl,
                      keyboardType: TextInputType.number,
                      decoration: const InputDecoration(labelText: 'Price (\$)'),
                    ),
                    const SizedBox(height: 10),
                    TextField(
                      controller: durationCtrl,
                      keyboardType: TextInputType.number,
                      decoration: const InputDecoration(labelText: 'Duration (Minutes)'),
                    ),
                    const SizedBox(height: 16),

                    // Payment Policy Dropdown
                    const Text(
                      'Payment Policy',
                      style: TextStyle(fontSize: 13, fontWeight: FontWeight.w700),
                    ),
                    const SizedBox(height: 6),
                    DropdownButtonFormField<String>(
                      initialValue: paymentPolicy,
                      decoration: const InputDecoration(
                        border: OutlineInputBorder(),
                        contentPadding: EdgeInsets.symmetric(horizontal: 12, vertical: 8),
                      ),
                      items: const [
                        DropdownMenuItem(
                          value: 'full_upfront',
                          child: Text('Full Upfront'),
                        ),
                        DropdownMenuItem(
                          value: 'deposit',
                          child: Text('Deposit'),
                        ),
                        DropdownMenuItem(
                          value: 'pay_at_venue',
                          child: Text('Pay at Venue'),
                        ),
                      ],
                      onChanged: (val) {
                        if (val != null) {
                          setDialogState(() {
                            paymentPolicy = val;
                          });
                        }
                      },
                    ),

                    // Deposit Configuration Options
                    if (paymentPolicy == 'deposit') ...[
                      const SizedBox(height: 14),
                      const Text(
                        'Deposit Type',
                        style: TextStyle(fontSize: 13, fontWeight: FontWeight.w700),
                      ),
                      Row(
                        children: [
                          Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              // ignore: deprecated_member_use
                              Radio<String>(
                                value: 'percentage',
                                // ignore: deprecated_member_use
                                groupValue: depositType,
                                // ignore: deprecated_member_use
                                onChanged: (val) {
                                  if (val != null) {
                                    setDialogState(() => depositType = val);
                                  }
                                },
                              ),
                              const Text('Percentage'),
                            ],
                          ),
                          const SizedBox(width: 12),
                          Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              // ignore: deprecated_member_use
                              Radio<String>(
                                value: 'fixed',
                                // ignore: deprecated_member_use
                                groupValue: depositType,
                                // ignore: deprecated_member_use
                                onChanged: (val) {
                                  if (val != null) {
                                    setDialogState(() => depositType = val);
                                  }
                                },
                              ),
                              const Text('Fixed Amount'),
                            ],
                          ),
                        ],
                      ),
                      const SizedBox(height: 8),
                      TextField(
                        controller: depositCtrl,
                        keyboardType: TextInputType.number,
                        decoration: InputDecoration(
                          labelText: depositType == 'percentage'
                              ? 'Deposit Percentage (%)'
                              : 'Deposit Amount (\$)',
                          border: const OutlineInputBorder(),
                          prefixText: depositType == 'fixed' ? '\$ ' : null,
                          suffixText: depositType == 'percentage' ? '%' : null,
                        ),
                      ),
                    ],
                  ],
                ),
              ),
              actions: [
                TextButton(
                  onPressed: () => Navigator.pop(context),
                  child: const Text('Cancel'),
                ),
                ElevatedButton(
                  onPressed: () {
                    final newService = ServiceItem(
                      id: 'srv-${DateTime.now().millisecondsSinceEpoch}',
                      businessId: business.id,
                      name: nameCtrl.text.trim().isEmpty ? 'Clinical Procedure' : nameCtrl.text.trim(),
                      durationMinutes: int.tryParse(durationCtrl.text.trim()) ?? 30,
                      price: double.tryParse(priceCtrl.text.trim()) ?? 50.0,
                      paymentPolicy: paymentPolicy,
                      depositType: depositType,
                      depositAmount: double.tryParse(depositCtrl.text.trim()) ?? 20.0,
                    );
                    SupabaseService.mockServices.add(newService);

                    Navigator.pop(context);
                    ScaffoldMessenger.of(context).showSnackBar(
                      const SnackBar(content: Text('Service added successfully!')),
                    );
                  },
                  child: const Text('Add Service'),
                ),
              ],
            );
          },
        );
      },
    );
  }
  */

  // Gene - December, 2, 2026: Delegate Add/Edit Service dialog to dedicated ConsumerStatefulWidget that disposes all controllers & validates pricing/duration bounds (#36, #37)
  void _showServiceFormDialog(
    BuildContext context,
    WidgetRef ref, {
    ServiceItem? existingService,
  }) {
    showDialog(
      context: context,
      builder: (_) => _ServiceFormDialog(
        business: business,
        existingService: existingService,
      ),
    );
  }

  /*
  // Gene - Nov, 04, 2026: Uncaught toggleServiceActive silently failed on live DB errors
  Future<void> _toggleServiceActive(BuildContext context, WidgetRef ref, ServiceItem service) async {
    final updated = service.copyWith(isActive: !service.isActive);
    await ref.read(businessServiceProvider).updateService(updated);
    ref.invalidate(adminBusinessServicesProvider(business.id));
    ref.invalidate(businessServicesProvider(business.id));
    if (context.mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(updated.isActive ? '${service.name} restored to active catalog.' : '${service.name} archived from client catalog.'),
        ),
      );
    }
  }
  */
  // Gene - Nov, 22, 2026: Catch live DB errors on service archive/restore toggle and display friendly SnackBar
  Future<void> _toggleServiceActive(
    BuildContext context,
    WidgetRef ref,
    ServiceItem service,
  ) async {
    final messenger = ScaffoldMessenger.of(context);
    final updated = service.copyWith(isActive: !service.isActive);
    try {
      await ref.read(businessServiceProvider).updateService(updated);
      ref.invalidate(adminBusinessServicesProvider(business.id));
      ref.invalidate(businessServicesProvider(business.id));
      messenger.showSnackBar(
        SnackBar(
          content: Text(
            updated.isActive
                ? '${service.name} restored to active catalog.'
                : '${service.name} archived from client catalog.',
          ),
        ),
      );
    } catch (e) {
      messenger.showSnackBar(
        SnackBar(
          content: Text(
            AppErrorFormatter.format(e, context: AppErrorContext.service),
          ),
          backgroundColor: NeumorphicColors.error,
          behavior: SnackBarBehavior.floating,
        ),
      );
    }
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    /*
    final servicesAsync = ref.watch(businessServicesProvider(business.id));
    */
    // Gene - Nov 07, 2026: Watch adminBusinessServicesProvider so Admin sees both active and archived procedures
    final servicesAsync = ref.watch(adminBusinessServicesProvider(business.id));
    // Gene - December, 2, 2026: Hide service catalog mutation buttons for read-only staff role (#27)
    final isStaffReadOnly = ref.watch(authProvider).user?.isStaff == true;
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final accent = isDark
        ? NeumorphicColors.tealLight
        : NeumorphicColors.tealPrimary;

    return SingleChildScrollView(
      padding: const EdgeInsets.all(24),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          /*
          // Gene - Nov, 03, 2026: Unconstrained Column in header Row causing RenderFlex overflow on smaller screens
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    'Services & Pricing Catalog',
                    style: TextStyle(
                      fontSize: 22,
                      fontWeight: FontWeight.w800,
                      color: isDark ? NeumorphicColors.darkTextPrimary : NeumorphicColors.lightTextPrimary,
                    ),
                  ),
                  const SizedBox(height: 4),
                  Text(
                    'Manage your treatment menu and prices',
                    style: TextStyle(fontSize: 13, color: isDark ? Colors.white60 : Colors.black54),
                  ),
                ],
              ),
              NeumorphicButton(
                isPrimary: true,
                height: 44,
                icon: Icons.add,
                onPressed: () => _showAddServiceDialog(context),
                child: const Text('New Procedure'),
              ),
            ],
          ),
          */
          // Gene - Nov, 04, 2026: Added Payments & Invoices tab navigation and service payment policy configuration
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      'Services & Pricing Catalog',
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
                      'Manage your ${business.serviceLabel.toLowerCase()} catalog and pricing',
                      style: TextStyle(
                        fontSize: 13,
                        color: isDark ? Colors.white60 : Colors.black54,
                      ),
                    ),
                  ],
                ),
              ),
              if (!isStaffReadOnly) ...[
                const SizedBox(width: 12),
                NeumorphicButton(
                  isPrimary: true,
                  height: 44,
                  icon: Icons.add,
                  onPressed: () => _showServiceFormDialog(context, ref),
                  child: Text('New ${business.serviceLabel}'),
                ),
              ],
            ],
          ),
          const SizedBox(height: 24),

          servicesAsync.when(
            loading: () => const Center(child: CircularProgressIndicator()),
            /*
            // Gene - Nov, 03, 2026: Raw error string leaked DB/network exception details in ServicesManagerTab
            error: (e, _) => Center(child: Text('Error: $e')),
            */
            // Gene - Nov, 22, 2026: Show user-friendly error text when services fail to load
            error: (e, _) => Center(
              child: Padding(
                padding: const EdgeInsets.all(24),
                child: Text(
                  AppErrorFormatter.format(
                    e,
                    fallback:
                        'Unable to load services right now. Please try again.',
                  ),
                  textAlign: TextAlign.center,
                ),
              ),
            ),
            data: (services) {
              if (services.isEmpty) {
                return Center(
                  child: Text(
                    'No ${business.serviceLabel.toLowerCase()}s registered.',
                  ),
                );
              }

              return ListView.builder(
                shrinkWrap: true,
                physics: const NeverScrollableScrollPhysics(),
                itemCount: services.length,
                itemBuilder: (context, index) {
                  final s = services[index];
                  return Padding(
                    padding: const EdgeInsets.only(bottom: 12),
                    child: NeumorphicContainer(
                      borderRadius: 18.0,
                      padding: const EdgeInsets.all(16),
                      child: Row(
                        children: [
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                /*
                                Text(s.name, style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w700)),
                                */
                                // Gene - Nov 07, 2026: Display Active / Archived badge alongside procedure title
                                Wrap(
                                  spacing: 8,
                                  runSpacing: 4,
                                  crossAxisAlignment: WrapCrossAlignment.center,
                                  children: [
                                    Text(
                                      s.name,
                                      style: TextStyle(
                                        fontSize: 16,
                                        fontWeight: FontWeight.w700,
                                        color: s.isActive
                                            ? null
                                            : (isDark
                                                  ? Colors.white38
                                                  : Colors.black38),
                                      ),
                                    ),
                                    Container(
                                      padding: const EdgeInsets.symmetric(
                                        horizontal: 8,
                                        vertical: 2,
                                      ),
                                      decoration: BoxDecoration(
                                        color: s.isActive
                                            ? NeumorphicColors.success
                                                  .withValues(alpha: 0.15)
                                            : Colors.grey.withValues(
                                                alpha: 0.2,
                                              ),
                                        borderRadius: BorderRadius.circular(8),
                                      ),
                                      child: Text(
                                        s.isActive ? 'Active' : 'Archived',
                                        style: TextStyle(
                                          fontSize: 10,
                                          fontWeight: FontWeight.w700,
                                          color: s.isActive
                                              ? NeumorphicColors.success
                                              : Colors.grey,
                                        ),
                                      ),
                                    ),
                                  ],
                                ),
                                if (s.description != null) ...[
                                  const SizedBox(height: 4),
                                  Text(
                                    s.description!,
                                    style: TextStyle(
                                      fontSize: 12,
                                      color: isDark
                                          ? Colors.white60
                                          : Colors.black54,
                                    ),
                                  ),
                                ],
                                const SizedBox(height: 6),
                                /*
                                // Gene - Nov, 03, 2026: Simple duration label without payment policy
                                Text(
                                  'Duration: ${s.formattedDuration}',
                                  style: TextStyle(fontSize: 11, color: isDark ? Colors.white38 : Colors.black38),
                                ),
                                */
                                // Gene - Nov, 04, 2026: Added Payments & Invoices tab navigation and service payment policy configuration
                                Row(
                                  children: [
                                    Text(
                                      'Duration: ${s.formattedDuration}',
                                      style: TextStyle(
                                        fontSize: 11,
                                        color: isDark
                                            ? Colors.white38
                                            : Colors.black38,
                                      ),
                                    ),
                                    const SizedBox(width: 8),
                                    Container(
                                      padding: const EdgeInsets.symmetric(
                                        horizontal: 6,
                                        vertical: 2,
                                      ),
                                      decoration: BoxDecoration(
                                        color: accent.withValues(alpha: 0.12),
                                        borderRadius: BorderRadius.circular(6),
                                      ),
                                      child: Text(
                                        (s.paymentPolicy == 'deposit' ||
                                                s.paymentPolicy ==
                                                    'deposit_required')
                                            ? (s.depositType == 'percentage'
                                                  ? '${s.depositAmount.toInt()}% Deposit'
                                                  : '${PlatformConfig.formatCurrency(s.depositAmount, currencyCode: s.currency, decimals: 0)} Deposit')
                                            : (s.paymentPolicy ==
                                                      'free_consultation'
                                                  ? 'Free Session'
                                                  : (s.paymentPolicy ==
                                                            'pay_at_venue'
                                                        ? 'Pay at Venue'
                                                        : 'Full Upfront')),
                                        style: TextStyle(
                                          fontSize: 10,
                                          fontWeight: FontWeight.w700,
                                          color: accent,
                                        ),
                                      ),
                                    ),
                                  ],
                                ),
                              ],
                            ),
                          ),
                          /*
                          Text(
                            s.formattedPrice,
                            style: TextStyle(fontSize: 18, fontWeight: FontWeight.w800, color: accent),
                          ),
                          */
                          // Gene - Nov 07, 2026: Added Edit Procedure and Active/Archive toggle buttons on service card
                          Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              Text(
                                s.formattedPrice,
                                style: TextStyle(
                                  fontSize: 18,
                                  fontWeight: FontWeight.w800,
                                  color: accent,
                                ),
                              ),
                              if (!isStaffReadOnly) ...[
                                const SizedBox(width: 8),
                                IconButton(
                                  tooltip: 'Edit Procedure',
                                  icon: Icon(
                                    Icons.edit_outlined,
                                    size: 18,
                                    color: accent,
                                  ),
                                  onPressed: () => _showServiceFormDialog(
                                    context,
                                    ref,
                                    existingService: s,
                                  ),
                                ),
                                IconButton(
                                  tooltip: s.isActive
                                      ? 'Archive Procedure'
                                      : 'Restore Procedure',
                                  icon: Icon(
                                    s.isActive
                                        ? Icons.archive_outlined
                                        : Icons.unarchive_outlined,
                                    size: 18,
                                    color: s.isActive
                                        ? (isDark
                                              ? Colors.white54
                                              : Colors.black45)
                                        : NeumorphicColors.success,
                                  ),
                                  onPressed: () =>
                                      _toggleServiceActive(context, ref, s),
                                ),
                              ],
                            ],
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

// Gene - December, 2, 2026: StatefulWidget dialog for Service Add/Edit ensuring controller disposal & numeric validation (#36, #37)
class _ServiceFormDialog extends ConsumerStatefulWidget {
  final Business business;
  final ServiceItem? existingService;

  const _ServiceFormDialog({required this.business, this.existingService});

  @override
  ConsumerState<_ServiceFormDialog> createState() => _ServiceFormDialogState();
}

class _ServiceFormDialogState extends ConsumerState<_ServiceFormDialog> {
  late final TextEditingController _nameCtrl;
  late final TextEditingController _descCtrl;
  late final TextEditingController _priceCtrl;
  late final TextEditingController _durationCtrl;
  late final TextEditingController _depositCtrl;
  late String _paymentPolicy;
  late String _depositType;
  late bool _isActive;
  bool _isSaving = false;
  String? _validationError;

  bool get _isEditing => widget.existingService != null;

  @override
  void initState() {
    super.initState();
    final existing = widget.existingService;
    _nameCtrl = TextEditingController(text: existing?.name ?? '');
    _descCtrl = TextEditingController(text: existing?.description ?? '');
    _priceCtrl = TextEditingController(
      text: existing != null ? existing.price.toStringAsFixed(0) : '',
    );
    _durationCtrl = TextEditingController(
      text: existing != null ? '${existing.durationMinutes}' : '30',
    );
    _depositCtrl = TextEditingController(
      text: existing != null ? existing.depositAmount.toStringAsFixed(0) : '20',
    );
    String policy = existing?.paymentPolicy == 'deposit_required'
        ? 'deposit'
        : (existing?.paymentPolicy ?? 'full_upfront');
    if (policy != 'full_upfront' &&
        policy != 'deposit' &&
        policy != 'pay_at_venue' &&
        policy != 'free_consultation') {
      policy = 'pay_at_venue';
    }
    _paymentPolicy = policy;
    _depositType = existing?.depositType ?? 'percentage';
    _isActive = existing?.isActive ?? true;
  }

  @override
  void dispose() {
    _nameCtrl.dispose();
    _descCtrl.dispose();
    _priceCtrl.dispose();
    _durationCtrl.dispose();
    _depositCtrl.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    final srvLabel = widget.business.serviceLabel;
    final parsedName = _nameCtrl.text.trim();
    if (parsedName.isEmpty) {
      setState(() => _validationError = '$srvLabel name is required.');
      return;
    }

    final parsedDuration = int.tryParse(_durationCtrl.text.trim());
    if (parsedDuration == null ||
        parsedDuration <= 0 ||
        parsedDuration > 1440) {
      setState(
        () =>
            _validationError = 'Duration must be between 1 and 1,440 minutes.',
      );
      return;
    }

    final parsedPrice = _paymentPolicy == 'free_consultation'
        ? 0.0
        : double.tryParse(_priceCtrl.text.trim());
    if (parsedPrice == null || parsedPrice < 0) {
      setState(
        () => _validationError = 'Price must be a valid non-negative number.',
      );
      return;
    }

    double parsedDeposit = double.tryParse(_depositCtrl.text.trim()) ?? 0.0;
    if (_paymentPolicy == 'deposit') {
      if (_depositType == 'percentage') {
        if (parsedDeposit <= 0 || parsedDeposit > 100) {
          setState(
            () => _validationError =
                'Deposit percentage must be between 1% and 100%.',
          );
          return;
        }
      } else {
        if (parsedDeposit <= 0 || parsedDeposit > parsedPrice) {
          setState(
            () => _validationError =
                'Fixed deposit must be greater than 0 and cannot exceed price.',
          );
          return;
        }
      }
    }

    setState(() {
      _validationError = null;
      _isSaving = true;
    });

    final messenger = ScaffoldMessenger.of(context);
    final parsedDesc = _descCtrl.text.trim().isEmpty
        ? null
        : _descCtrl.text.trim();
    try {
      if (_isEditing) {
        final updated = widget.existingService!.copyWith(
          name: parsedName,
          description: parsedDesc,
          durationMinutes: parsedDuration,
          price: parsedPrice,
          currency: widget.business.currency,
          paymentPolicy: _paymentPolicy,
          depositType: _depositType,
          depositAmount: parsedDeposit,
          isActive: _isActive,
        );
        await ref.read(businessServiceProvider).updateService(updated);
      } else {
        final newService = ServiceItem(
          id: const Uuid().v4(),
          businessId: widget.business.id,
          name: parsedName,
          description: parsedDesc,
          durationMinutes: parsedDuration,
          price: parsedPrice,
          currency: widget.business.currency,
          paymentPolicy: _paymentPolicy,
          depositType: _depositType,
          depositAmount: parsedDeposit,
          isActive: true,
        );
        await ref.read(businessServiceProvider).addService(newService);
      }

      ref.invalidate(adminBusinessServicesProvider(widget.business.id));
      ref.invalidate(businessServicesProvider(widget.business.id));

      if (mounted) {
        Navigator.pop(context);
      }
      messenger.showSnackBar(
        SnackBar(
          content: Text(
            _isEditing
                ? 'Service updated successfully!'
                : 'Service added successfully!',
          ),
        ),
      );
    } catch (e) {
      if (mounted) {
        setState(() => _isSaving = false);
      }
      messenger.showSnackBar(
        SnackBar(
          content: Text(
            AppErrorFormatter.format(e, context: AppErrorContext.service),
          ),
          backgroundColor: NeumorphicColors.error,
          behavior: SnackBarBehavior.floating,
        ),
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    final currSymbol = PlatformConfig.symbolFor(widget.business.currency);
    final srvLabel = widget.business.serviceLabel;
    final isDark = Theme.of(context).brightness == Brightness.dark;

    return AlertDialog(
      title: Text(_isEditing ? 'Edit $srvLabel' : 'Add $srvLabel'),
      content: SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            TextField(
              controller: _nameCtrl,
              decoration: InputDecoration(labelText: '$srvLabel Name'),
            ),
            const SizedBox(height: 10),
            TextField(
              controller: _descCtrl,
              maxLines: 2,
              decoration: const InputDecoration(
                labelText: 'Description (Optional)',
              ),
            ),
            const SizedBox(height: 10),
            TextField(
              controller: _priceCtrl,
              keyboardType: const TextInputType.numberWithOptions(
                decimal: true,
              ),
              decoration: InputDecoration(labelText: 'Price ($currSymbol)'),
            ),
            const SizedBox(height: 10),
            TextField(
              controller: _durationCtrl,
              keyboardType: TextInputType.number,
              decoration: const InputDecoration(
                labelText: 'Duration (Minutes)',
              ),
            ),
            const SizedBox(height: 16),
            const Text(
              'Payment Policy',
              style: TextStyle(fontSize: 13, fontWeight: FontWeight.w700),
            ),
            const SizedBox(height: 6),
            DropdownButtonFormField<String>(
              initialValue: _paymentPolicy,
              decoration: const InputDecoration(
                border: OutlineInputBorder(),
                contentPadding: EdgeInsets.symmetric(
                  horizontal: 12,
                  vertical: 8,
                ),
              ),
              items: const [
                DropdownMenuItem(
                  value: 'full_upfront',
                  child: Text('Full Upfront'),
                ),
                DropdownMenuItem(value: 'deposit', child: Text('Deposit')),
                DropdownMenuItem(
                  value: 'pay_at_venue',
                  child: Text('Pay at Venue'),
                ),
                DropdownMenuItem(
                  value: 'free_consultation',
                  child: Text('Free Session / Consultation'),
                ),
              ],
              onChanged: (val) {
                if (val != null) setState(() => _paymentPolicy = val);
              },
            ),
            if (_paymentPolicy == 'deposit') ...[
              const SizedBox(height: 14),
              const Text(
                'Deposit Type',
                style: TextStyle(fontSize: 13, fontWeight: FontWeight.w700),
              ),
              Wrap(
                spacing: 12,
                children: [
                  Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      // ignore: deprecated_member_use
                      Radio<String>(
                        value: 'percentage',
                        // ignore: deprecated_member_use
                        groupValue: _depositType,
                        // ignore: deprecated_member_use
                        onChanged: (val) {
                          if (val != null) setState(() => _depositType = val);
                        },
                      ),
                      const Text('Percentage'),
                    ],
                  ),
                  Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      // ignore: deprecated_member_use
                      Radio<String>(
                        value: 'fixed',
                        // ignore: deprecated_member_use
                        groupValue: _depositType,
                        // ignore: deprecated_member_use
                        onChanged: (val) {
                          if (val != null) setState(() => _depositType = val);
                        },
                      ),
                      const Text('Fixed Amount'),
                    ],
                  ),
                ],
              ),
              const SizedBox(height: 8),
              TextField(
                controller: _depositCtrl,
                keyboardType: const TextInputType.numberWithOptions(
                  decimal: true,
                ),
                decoration: InputDecoration(
                  labelText: _depositType == 'percentage'
                      ? 'Deposit Percentage (%)'
                      : 'Deposit Amount ($currSymbol)',
                  border: const OutlineInputBorder(),
                  prefixText: _depositType == 'fixed' ? '$currSymbol ' : null,
                  suffixText: _depositType == 'percentage' ? '%' : null,
                ),
              ),
            ],
            if (_isEditing) ...[
              const SizedBox(height: 12),
              SwitchListTile(
                contentPadding: EdgeInsets.zero,
                title: const Text(
                  'Active in Client Booking Catalog',
                  style: TextStyle(fontSize: 13, fontWeight: FontWeight.w600),
                ),
                value: _isActive,
                onChanged: (val) => setState(() => _isActive = val),
              ),
            ],
            if (_validationError != null) ...[
              const SizedBox(height: 10),
              Text(
                _validationError!,
                style: TextStyle(
                  fontSize: 12,
                  fontWeight: FontWeight.w600,
                  color: NeumorphicColors.errorFor(isDark),
                ),
              ),
            ],
          ],
        ),
      ),
      actions: [
        TextButton(
          onPressed: _isSaving ? null : () => Navigator.pop(context),
          child: const Text('Cancel'),
        ),
        ElevatedButton(
          onPressed: _isSaving ? null : _submit,
          child: Text(_isEditing ? 'Save Changes' : 'Add Service'),
        ),
      ],
    );
  }
}
