// Gene - Dec, 01, 2026: Philippine Home Service address, map pin picker, condo/village access advisory, and live mobilization fee widget
import 'package:flutter/material.dart';

import '../../../../core/theme/neumorphic_colors.dart';
import '../../../../core/widgets/neumorphic_container.dart';
import '../../../../core/widgets/neumorphic_text_field.dart';
import '../../../../models/business.dart';
import '../../../../models/platform_config.dart';
import '../../../../models/service_address.dart';
import '../../../../models/service_item.dart';
import '../../../admin/presentation/widgets/location_pin_picker.dart';

class HomeServiceLocationSection extends StatefulWidget {
  final Business business;
  final ServiceItem? service;
  final ServiceAddress initialAddress;
  final double travelFee;
  final bool isOutOfCoverage;
  final double? distanceKm;
  final ValueChanged<ServiceAddress> onAddressChanged;
  final bool showMapPicker;

  const HomeServiceLocationSection({
    super.key,
    required this.business,
    this.service,
    required this.initialAddress,
    required this.travelFee,
    required this.isOutOfCoverage,
    this.distanceKm,
    required this.onAddressChanged,
    this.showMapPicker = true,
  });

  @override
  State<HomeServiceLocationSection> createState() =>
      _HomeServiceLocationSectionState();
}

class _HomeServiceLocationSectionState
    extends State<HomeServiceLocationSection> {
  late String _propertyType;
  late TextEditingController _unitController;
  late TextEditingController _buildingController;
  late TextEditingController _barangayController;
  late TextEditingController _cityController;
  late TextEditingController _landmarkController;
  late TextEditingController _gatePassController;
  double? _lat;
  double? _lng;
  String? _formattedMapAddress;

  @override
  void initState() {
    super.initState();
    final init = widget.initialAddress;
    _propertyType = ServiceAddress.propertyTypes.contains(init.propertyType)
        ? init.propertyType
        : ServiceAddress.propertyTypes.first;
    _unitController = TextEditingController(text: init.unitOrHouseNo);
    _buildingController = TextEditingController(
      text: init.buildingOrSubdivision,
    );
    _barangayController = TextEditingController(text: init.barangay);
    _cityController = TextEditingController(text: init.city);
    _landmarkController = TextEditingController(text: init.landmark);
    _gatePassController = TextEditingController(text: init.gatePassNotes);
    _lat = init.latitude;
    _lng = init.longitude;
    _formattedMapAddress = init.formattedMapAddress;
  }

  @override
  void dispose() {
    _unitController.dispose();
    _buildingController.dispose();
    _barangayController.dispose();
    _cityController.dispose();
    _landmarkController.dispose();
    _gatePassController.dispose();
    super.dispose();
  }

  void _emitAddress() {
    widget.onAddressChanged(
      ServiceAddress(
        propertyType: _propertyType,
        unitOrHouseNo: _unitController.text,
        buildingOrSubdivision: _buildingController.text,
        barangay: _barangayController.text,
        city: _cityController.text,
        landmark: _landmarkController.text,
        gatePassNotes: _gatePassController.text,
        latitude: _lat,
        longitude: _lng,
        formattedMapAddress: _formattedMapAddress,
      ),
    );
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
    final isCondoOrHotel =
        _propertyType == 'Condominium' ||
        _propertyType == 'Hotel / Serviced Residence';
    final isAutomotive =
        widget.business.category.toLowerCase().contains('auto') ||
        widget.business.slug.toLowerCase().contains('car-wash');

    final currencyCode = widget.business.currency;
    final formattedFee = widget.travelFee <= 0
        ? 'FREE (Within ${((widget.business.serviceArea['free_radius_km'] as num?)?.toDouble() ?? 3.0).toStringAsFixed(0)} km)'
        : PlatformConfig.formatCurrency(
            widget.travelFee,
            currencyCode: currencyCode,
          );

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          children: [
            Icon(Icons.home_work_outlined, size: 20, color: accent),
            const SizedBox(width: 8),
            Expanded(
              child: Text(
                'Home Service Location & Access',
                style: TextStyle(
                  fontSize: 18,
                  fontWeight: FontWeight.w800,
                  color: textPrimary,
                ),
              ),
            ),
          ],
        ),
        const SizedBox(height: 4),
        Text(
          'Pin your exact gate/lobby and fill out Philippine address details so our verified crew can clear security smoothly.',
          style: TextStyle(fontSize: 12.5, color: textSecondary),
        ),
        const SizedBox(height: 14),

        if (widget.showMapPicker) ...[
          LocationPinPicker(
            initialLatitude: _lat ?? widget.business.latitude ?? 14.5547,
            initialLongitude: _lng ?? widget.business.longitude ?? 121.0244,
            height: 180,
            label: 'Pin Service Location (Optional GPS / Map Pin)',
            onLocationChanged: (loc) {
              setState(() {
                _lat = loc.latitude;
                _lng = loc.longitude;
                _formattedMapAddress = loc.formattedAddress;
                if (_cityController.text.trim().isEmpty &&
                    loc.city != null &&
                    loc.city!.trim().isNotEmpty) {
                  _cityController.text = loc.city!.trim();
                }
              });
              _emitAddress();
            },
          ),
          const SizedBox(height: 14),
        ],

        // Property Type selector
        Text(
          'Property Type *',
          style: TextStyle(
            fontSize: 12.5,
            fontWeight: FontWeight.w700,
            color: textPrimary,
          ),
        ),
        const SizedBox(height: 6),
        // Gene - Dec, 30, 2026: set explicit dropdownColor and menu text style so options 2-5 stay visible on CanvasKit
        DropdownButtonFormField<String>(
          initialValue: _propertyType,
          isExpanded: true,
          dropdownColor: isDark ? NeumorphicColors.darkSurface : Colors.white,
          style: TextStyle(
            fontSize: 13.5,
            fontWeight: FontWeight.w600,
            color: textPrimary,
          ),
          decoration: InputDecoration(
            filled: true,
            fillColor: isDark
                ? NeumorphicColors.darkSurface
                : NeumorphicColors.lightSurface,
            border: OutlineInputBorder(
              borderRadius: BorderRadius.circular(14),
              borderSide: BorderSide(
                color: isDark ? Colors.white12 : Colors.black12,
              ),
            ),
            contentPadding: const EdgeInsets.symmetric(
              horizontal: 14,
              vertical: 12,
            ),
          ),
          items: ServiceAddress.propertyTypes
              .map(
                (type) => DropdownMenuItem<String>(
                  value: type,
                  child: Text(
                    type,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      fontSize: 13.5,
                      fontWeight: FontWeight.w600,
                      color: textPrimary,
                    ),
                  ),
                ),
              )
              .toList(),
          onChanged: (val) {
            if (val != null) {
              setState(() => _propertyType = val);
              _emitAddress();
            }
          },
        ),
        const SizedBox(height: 12),

        if (isCondoOrHotel) ...[
          Container(
            padding: const EdgeInsets.all(12),
            margin: const EdgeInsets.only(bottom: 12),
            decoration: BoxDecoration(
              color: NeumorphicColors.warningFor(isDark)
                  .withValues(alpha: 0.12),
              borderRadius: BorderRadius.circular(12),
              border: Border.all(
                color: NeumorphicColors.warningFor(isDark)
                    .withValues(alpha: 0.4),
              ),
            ),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Icon(
                  Icons.security_rounded,
                  size: 18,
                  color: NeumorphicColors.warningFor(isDark),
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: Text(
                    isAutomotive
                        ? 'Condo Parking Notice: Most PH condos (DMCI, SMDC, Avida, Megaworld) require a Gate Pass / Work Permit and restrict basement parking to Waterless Eco-Wash only. Visitor parking fees are shouldered by client unless waived.'
                        : 'Condo / Hotel Notice: Please coordinate a Visitor Gate Pass or Lobby Endorsement so our verified therapist can check in with valid ID.',
                    style: TextStyle(
                      fontSize: 11.5,
                      color: textPrimary,
                      height: 1.35,
                    ),
                  ),
                ),
              ],
            ),
          ),
        ],

        NeumorphicTextField(
          controller: _unitController,
          labelText: isCondoOrHotel
              ? 'Unit / Floor / Tower & Slot # *'
              : 'House / Block & Lot / Street # *',
          hintText: isCondoOrHotel
              ? 'e.g. Unit 14B Tower 2 • Parking Slot B2-18'
              : 'e.g. Blk 4 Lot 12 Acacia St.',
          onChanged: (_) => _emitAddress(),
        ),
        const SizedBox(height: 12),

        NeumorphicTextField(
          controller: _buildingController,
          labelText: isCondoOrHotel
              ? 'Condo / Building / Hotel Name *'
              : 'Subdivision / Village / Compound *',
          hintText: isCondoOrHotel
              ? 'e.g. One Serendra / Jazz Residences'
              : 'e.g. BF Homes / Ayala Alabang Village',
          onChanged: (_) => _emitAddress(),
        ),
        const SizedBox(height: 12),

        NeumorphicTextField(
          controller: _barangayController,
          labelText: 'Barangay *',
          hintText: 'e.g. Brgy. Bel-Air / Brgy. Fort Bonifacio',
          onChanged: (_) => _emitAddress(),
        ),
        const SizedBox(height: 12),

        NeumorphicTextField(
          controller: _cityController,
          labelText: 'City / Municipality *',
          hintText: 'e.g. Makati / Taguig / Quezon City',
          onChanged: (_) => _emitAddress(),
        ),
        const SizedBox(height: 12),

        NeumorphicTextField(
          controller: _landmarkController,
          labelText: 'Nearest Landmark / Gate Instructions *',
          hintText: 'e.g. Near South Gate beside blue convenience store',
          onChanged: (_) => _emitAddress(),
        ),
        const SizedBox(height: 12),

        NeumorphicTextField(
          controller: _gatePassController,
          labelText: 'Gate Pass / Guard / Parking Notes (Optional)',
          hintText: 'e.g. Endorsed to Guard Cruz, Tower 2 service elevator',
          maxLines: 2,
          onChanged: (_) => _emitAddress(),
        ),
        const SizedBox(height: 14),

        // Live Coverage & Mobilization Fee summary card
        NeumorphicContainer(
          borderRadius: 14,
          isInset: true,
          padding: const EdgeInsets.all(14),
          border: Border.all(
            color: widget.isOutOfCoverage
                ? NeumorphicColors.errorFor(isDark).withValues(alpha: 0.5)
                : accent.withValues(alpha: 0.35),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  Icon(
                    widget.isOutOfCoverage
                        ? Icons.location_off_rounded
                        : Icons.local_shipping_outlined,
                    size: 18,
                    color: widget.isOutOfCoverage
                        ? NeumorphicColors.errorFor(isDark)
                        : accent,
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Text(
                      widget.isOutOfCoverage
                          ? 'Outside Current Service Area'
                          : 'Mobilization & Dispatch Summary',
                      style: TextStyle(
                        fontSize: 13,
                        fontWeight: FontWeight.w800,
                        color: widget.isOutOfCoverage
                            ? NeumorphicColors.errorFor(isDark)
                            : textPrimary,
                      ),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 8),
              Wrap(
                spacing: 10,
                runSpacing: 6,
                children: [
                  if (widget.distanceKm != null)
                    Text(
                      'Est. Distance: ${widget.distanceKm!.toStringAsFixed(1)} km',
                      style: TextStyle(fontSize: 12, color: textSecondary),
                    ),
                  Text(
                    'Mobilization Fee: $formattedFee',
                    style: TextStyle(
                      fontSize: 12.5,
                      fontWeight: FontWeight.w700,
                      color: widget.isOutOfCoverage
                          ? NeumorphicColors.errorFor(isDark)
                          : accent,
                    ),
                  ),
                ],
              ),
              if (widget.isOutOfCoverage) ...[
                const SizedBox(height: 6),
                Text(
                  'Supported areas: ${widget.business.coveredCities.isNotEmpty ? widget.business.coveredCities.join(', ') : 'Within ${widget.business.maxServiceRadiusKm.toStringAsFixed(0)} km of hub'}.',
                  style: TextStyle(
                    fontSize: 11.5,
                    color: NeumorphicColors.errorFor(isDark),
                  ),
                ),
              ],
            ],
          ),
        ),
        const SizedBox(height: 20),
        const Divider(height: 1),
        const SizedBox(height: 20),
      ],
    );
  }
}
