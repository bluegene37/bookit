// Gene - Nov 06, 2026: Implemented DiscoveryMapView with interactive OpenStreetMap, clinic pin markers, auto-fit camera bounds, and floating bottom preview card
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_map/flutter_map.dart';
import 'package:latlong2/latlong.dart' hide Path;
import 'package:go_router/go_router.dart';
import 'package:bookit/core/theme/neumorphic_colors.dart';
import 'package:bookit/core/widgets/neumorphic_container.dart';
import 'package:bookit/core/widgets/safe_network_image.dart';
import 'package:bookit/models/business.dart';
import 'package:bookit/services/location_geocoding_service.dart';
// Gene - Nov, 22, 2026: Added PlatformConfigService import for DB-driven default map coordinates
import 'package:bookit/services/platform_config_service.dart';
// Gene - Nov, 22, 2026: Added MapTileConfig import for zero-API-key OpenStreetMap tile layer & attribution
import 'package:bookit/core/constants/map_tile_config.dart';

final isDiscoveryMapViewProvider = StateProvider<bool>((ref) => false);
final selectedDiscoveryBusinessProvider = StateProvider<Business?>(
  (ref) => null,
);

class DiscoveryMapView extends ConsumerStatefulWidget {
  final List<Business> businesses;

  const DiscoveryMapView({super.key, required this.businesses});

  @override
  ConsumerState<DiscoveryMapView> createState() => _DiscoveryMapViewState();
}

class _RegionCluster {
  final String label;
  final double anchorLat;
  final double anchorLng;
  final List<Business> businesses;

  _RegionCluster({
    required this.label,
    required this.anchorLat,
    required this.anchorLng,
    required this.businesses,
  });
}

class _DiscoveryMapViewState extends ConsumerState<DiscoveryMapView> {
  late final MapController _mapController;
  bool _isLocating = false;
  // Gene - Dec, 19, 2026: track active region cluster so Fit All stays at city scale
  int _activeRegionIndex = 0;

  @override
  void initState() {
    super.initState();
    _mapController = MapController();
  }

  @override
  void didUpdateWidget(covariant DiscoveryMapView oldWidget) {
    super.didUpdateWidget(oldWidget);
    final branding = ref.read(activePlatformConfigProvider).branding;
    final clusters = _buildRegionClusters(
      widget.businesses,
      branding.defaultLatitude,
      branding.defaultLongitude,
    );
    if (clusters.isEmpty) {
      _activeRegionIndex = 0;
    } else if (_activeRegionIndex >= clusters.length) {
      _activeRegionIndex = 0;
    }
  }

  // Gene - December, 2, 2026: Dispose MapController on unmount to prevent listener leaks (#36)
  @override
  void dispose() {
    _mapController.dispose();
    super.dispose();
  }

  String _clusterLabelFor(Business b, int fallbackIndex) {
    final rawCity = b.city?.trim() ?? '';
    if (rawCity.isNotEmpty) {
      if (rawCity.contains('/')) {
        final parts = rawCity
            .split('/')
            .map((p) => p.trim())
            .where((p) => p.isNotEmpty)
            .toList();
        if (parts.length >= 2) return parts[1];
        if (parts.isNotEmpty) return parts.first;
      }
      return rawCity;
    }
    return 'Region $fallbackIndex';
  }

  List<_RegionCluster> _buildRegionClusters(
    List<Business> businesses,
    double defLat,
    double defLng,
  ) {
    final clusters = <_RegionCluster>[];
    for (final b in businesses) {
      final lat = b.latitude ?? defLat;
      final lng = b.longitude ?? defLng;
      _RegionCluster? target;
      for (final c in clusters) {
        // if ((lat - c.anchorLat).abs() <= 15.0 &&
        //     (lng - c.anchorLng).abs() <= 15.0) {
        // Gene - Dec, 30, 2026: use 2.5-degree (~275 km) cluster radius so Metro Manila and Cebu separate cleanly
        if ((lat - c.anchorLat).abs() <= 2.5 &&
            (lng - c.anchorLng).abs() <= 2.5) {
          target = c;
          break;
        }
      }
      if (target != null) {
        target.businesses.add(b);
      } else {
        clusters.add(
          _RegionCluster(
            label: _clusterLabelFor(b, clusters.length + 1),
            anchorLat: lat,
            anchorLng: lng,
            businesses: [b],
          ),
        );
      }
    }
    return clusters;
  }

  /*
  LatLngBounds _calculateBounds() {
    // Gene - Nov, 22, 2026: Resolve default coordinates from DB-driven branding config
    final branding = ref.read(activePlatformConfigProvider).branding;
    final defLat = branding.defaultLatitude;
    final defLng = branding.defaultLongitude;
    if (widget.businesses.isEmpty) {
      return LatLngBounds(
        LatLng(defLat - 0.06, defLng - 0.08),
        LatLng(defLat + 0.06, defLng + 0.08),
      );
    }

    double minLat = 90.0, maxLat = -90.0;
    double minLng = 180.0, maxLng = -180.0;

    for (final b in widget.businesses) {
      final lat = b.latitude ?? defLat;
      final lng = b.longitude ?? defLng;
      if (lat < minLat) minLat = lat;
      if (lat > maxLat) maxLat = lat;
      if (lng < minLng) minLng = lng;
      if (lng > maxLng) maxLng = lng;
    }

    // Add padding margin if single point
    if (minLat == maxLat && minLng == maxLng) {
      minLat -= 0.02;
      maxLat += 0.02;
      minLng -= 0.02;
      maxLng += 0.02;
    }

    return LatLngBounds(LatLng(minLat, minLng), LatLng(maxLat, maxLng));
  }

  void _fitAllPins() {
    try {
      final bounds = _calculateBounds();
      _mapController.fitCamera(
        CameraFit.bounds(bounds: bounds, padding: const EdgeInsets.all(50)),
      );
    } catch (_) {}
  }
  */
  // Gene - Dec, 19, 2026: fit bounds per region cluster instead of spanning across the Pacific
  LatLngBounds _calculateBounds({int? regionIndex}) {
    final branding = ref.read(activePlatformConfigProvider).branding;
    final defLat = branding.defaultLatitude;
    final defLng = branding.defaultLongitude;
    if (widget.businesses.isEmpty) {
      return LatLngBounds(
        LatLng(defLat - 0.06, defLng - 0.08),
        LatLng(defLat + 0.06, defLng + 0.08),
      );
    }

    final clusters = _buildRegionClusters(widget.businesses, defLat, defLng);
    int resolvedIdx =
        regionIndex ?? _activeRegionIndex.clamp(0, clusters.length - 1);
    if (regionIndex == null) {
      final selected = ref.read(selectedDiscoveryBusinessProvider);
      if (selected != null) {
        final matchIdx = clusters.indexWhere(
          (c) => c.businesses.any((b) => b.id == selected.id),
        );
        if (matchIdx != -1) resolvedIdx = matchIdx;
      }
    }
    final scoped =
        clusters[resolvedIdx.clamp(0, clusters.length - 1)].businesses;

    double minLat = 90.0, maxLat = -90.0;
    double minLng = 180.0, maxLng = -180.0;

    for (final b in scoped) {
      final lat = b.latitude ?? defLat;
      final lng = b.longitude ?? defLng;
      if (lat < minLat) minLat = lat;
      if (lat > maxLat) maxLat = lat;
      if (lng < minLng) minLng = lng;
      if (lng > maxLng) maxLng = lng;
    }

    if (minLat == maxLat && minLng == maxLng) {
      minLat -= 0.02;
      maxLat += 0.02;
      minLng -= 0.02;
      maxLng += 0.02;
    }

    return LatLngBounds(LatLng(minLat, minLng), LatLng(maxLat, maxLng));
  }

  void _fitAllPins({int? regionIndex}) {
    try {
      final bounds = _calculateBounds(regionIndex: regionIndex);
      _mapController.fitCamera(
        CameraFit.bounds(bounds: bounds, padding: const EdgeInsets.all(50)),
      );
    } catch (_) {}
  }

  void _selectRegion(int idx, List<_RegionCluster> clusters) {
    if (idx < 0 || idx >= clusters.length) return;
    setState(() => _activeRegionIndex = idx);
    final selected = ref.read(selectedDiscoveryBusinessProvider);
    if (selected != null &&
        !clusters[idx].businesses.any((b) => b.id == selected.id)) {
      ref.read(selectedDiscoveryBusinessProvider.notifier).state = null;
    }
    _fitAllPins(regionIndex: idx);
  }

  Future<void> _locateUser() async {
    setState(() => _isLocating = true);
    final geocoder = ref.read(locationGeocodingServiceProvider);
    final loc = await geocoder.getCurrentLocation();
    if (mounted) {
      setState(() => _isLocating = false);
      if (loc != null) {
        _mapController.move(LatLng(loc.latitude, loc.longitude), 14.5);
      } else {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text(
              'Could not detect GPS location. Please check browser permissions.',
            ),
            behavior: SnackBarBehavior.floating,
          ),
        );
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final accent = isDark
        ? NeumorphicColors.tealLight
        : NeumorphicColors.tealPrimary;
    final selectedBusiness = ref.watch(selectedDiscoveryBusinessProvider);

    final branding = ref.watch(activePlatformConfigProvider).branding;
    final defLat = branding.defaultLatitude;
    final defLng = branding.defaultLongitude;
    final clusters = _buildRegionClusters(widget.businesses, defLat, defLng);
    final activeRegion = clusters.isEmpty
        ? 0
        : _activeRegionIndex.clamp(0, clusters.length - 1);

    /*
    // Gene - Nov 06, 2026: CARTO basemaps now return an "API KEY REQUIRED" watermark without a key
    final tileUrl = isDark
        ? 'https://{s}.basemaps.cartocdn.com/dark_all/{z}/{x}/{y}@2x.png'
        : 'https://{s}.basemaps.cartocdn.com/rastertiles/voyager/{z}/{x}/{y}@2x.png';
    */

    final initialCenter = widget.businesses.isNotEmpty
        ? LatLng(
            widget.businesses.first.latitude ?? defLat,
            widget.businesses.first.longitude ?? defLng,
          )
        : LatLng(defLat, defLng);

    return Stack(
      children: [
        // Full Interactive OpenStreetMap Canvas
        FlutterMap(
          mapController: _mapController,
          /*
          // Gene - Nov 06, 2026: Previous MapOptions without theme-matched canvas backgroundColor
          options: MapOptions(
            initialCenter: initialCenter,
            initialZoom: 13.0,
            interactionOptions: const InteractionOptions(flags: InteractiveFlag.all),
            onTap: (tapPos, point) {
              if (selectedBusiness != null) {
                ref.read(selectedDiscoveryBusinessProvider.notifier).state = null;
              }
            },
          ),
          */
          // Gene - Nov, 22, 2026: Added theme-aware MapOptions backgroundColor for smooth OSM tile loading
          options: MapOptions(
            initialCenter: initialCenter,
            initialZoom: 13.0,
            backgroundColor: MapTileConfig.backgroundColor(isDark),
            interactionOptions: const InteractionOptions(
              flags: InteractiveFlag.all,
            ),
            onTap: (tapPos, point) {
              if (selectedBusiness != null) {
                ref.read(selectedDiscoveryBusinessProvider.notifier).state =
                    null;
              }
            },
          ),
          children: [
            /*
            // Gene - Nov 06, 2026: Legacy CARTO TileLayer replaced by free zero-key OpenStreetMap tiles
            TileLayer(
              urlTemplate: tileUrl,
              subdomains: const ['a', 'b', 'c', 'd'],
              userAgentPackageName: 'com.bookit.app',
            ),
            */
            // Gene - Nov, 22, 2026: Switched to zero-API-key OpenStreetMap tiles with dark-mode color filter
            MapTileConfig.buildTileLayer(isDark: isDark),
            MarkerLayer(
              markers: widget.businesses.map((biz) {
                final isSelected = selectedBusiness?.id == biz.id;
                final pos = LatLng(
                  biz.latitude ?? defLat,
                  biz.longitude ?? defLng,
                );
                return Marker(
                  point: pos,
                  /*
                  width: isSelected ? 56 : 46,
                  height: isSelected ? 56 : 46,
                  */
                  // Gene - Dec, 23, 2026: keep pins at least 48x48 and keyboard focusable
                  width: isSelected ? 56 : 48,
                  height: isSelected ? 56 : 48,
                  alignment: Alignment.topCenter,
                  child: Semantics(
                    button: true,
                    selected: isSelected,
                    label: biz.name,
                    child: FocusableActionDetector(
                      mouseCursor: SystemMouseCursors.click,
                      actions: <Type, Action<Intent>>{
                        ActivateIntent: CallbackAction<ActivateIntent>(
                          onInvoke: (_) {
                            ref
                                    .read(
                                      selectedDiscoveryBusinessProvider
                                          .notifier,
                                    )
                                    .state =
                                biz;
                            _mapController.move(pos, 15.0);
                            return null;
                          },
                        ),
                      },
                      child: GestureDetector(
                        onTap: () {
                          ref
                                  .read(
                                    selectedDiscoveryBusinessProvider.notifier,
                                  )
                                  .state =
                              biz;
                          _mapController.move(pos, 15.0);
                        },
                        child: _DiscoveryPin(
                          accent: accent,
                          isSelected: isSelected,
                          name: biz.name,
                          category: biz.category,
                        ),
                      ),
                    ),
                  ),
                );
              }).toList(),
            ),
            // Gene - Nov, 22, 2026: Render subtle non-interactive OpenStreetMap ODbL attribution badge
            MapTileConfig.buildAttribution(
              isDark: isDark,
              alignment: Alignment.topLeft,
              padding: const EdgeInsets.all(10),
            ),
          ],
        ),

        // Gene - Dec, 19, 2026: show region switcher pills when businesses span multiple regions
        if (clusters.length > 1)
          Positioned(
            top: 44,
            left: 10,
            right: 68,
            child: SingleChildScrollView(
              scrollDirection: Axis.horizontal,
              child: Row(
                children: List.generate(clusters.length, (idx) {
                  final cluster = clusters[idx];
                  final isActive = idx == activeRegion;
                  return Padding(
                    padding: const EdgeInsets.only(right: 8),
                    child: Semantics(
                      button: true,
                      selected: isActive,
                      label:
                          '${cluster.label} region (${cluster.businesses.length})',
                      // Gene - Dec, 23, 2026: support keyboard activation on region pills
                      child: FocusableActionDetector(
                        mouseCursor: SystemMouseCursors.click,
                        actions: <Type, Action<Intent>>{
                          ActivateIntent: CallbackAction<ActivateIntent>(
                            onInvoke: (_) {
                              _selectRegion(idx, clusters);
                              return null;
                            },
                          ),
                        },
                        child: GestureDetector(
                          behavior: HitTestBehavior.opaque,
                          onTap: () => _selectRegion(idx, clusters),
                          child: Container(
                            constraints: const BoxConstraints(minHeight: 48),
                            alignment: Alignment.center,
                            child: Container(
                              padding: const EdgeInsets.symmetric(
                                horizontal: 12,
                                vertical: 7,
                              ),
                              decoration: BoxDecoration(
                                color: isActive
                                    ? NeumorphicColors.tealPrimary
                                    : (isDark
                                          ? const Color(0xFF1E2330)
                                                .withValues(alpha: 0.94)
                                          : Colors.white.withValues(
                                              alpha: 0.95,
                                            )),
                                borderRadius: BorderRadius.circular(20),
                                border: Border.all(
                                  color: isActive
                                      ? NeumorphicColors.tealPrimary
                                      : (isDark
                                            ? Colors.white24
                                            : Colors.black12),
                                ),
                                boxShadow: [
                                  BoxShadow(
                                    color: Colors.black.withValues(alpha: 0.14),
                                    blurRadius: 8,
                                    offset: const Offset(0, 2),
                                  ),
                                ],
                              ),
                              child: Row(
                                mainAxisSize: MainAxisSize.min,
                                children: [
                                  Icon(
                                    Icons.location_on_rounded,
                                    size: 14,
                                    color: isActive ? Colors.white : accent,
                                  ),
                                  const SizedBox(width: 4),
                                  Text(
                                    '${cluster.label} (${cluster.businesses.length})',
                                    style: TextStyle(
                                      fontSize: 12,
                                      fontWeight: FontWeight.w700,
                                      color: isActive
                                          ? Colors.white
                                          : (isDark
                                                ? NeumorphicColors
                                                      .darkTextPrimary
                                                : NeumorphicColors
                                                      .lightTextPrimary),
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
                }),
              ),
            ),
          ),

        // Floating Map Controls: "Locate Me" & "Fit All"
        Positioned(
          top: 16,
          right: 16,
          child: Column(
            children: [
              _MapControlButton(
                icon: Icons.my_location,
                tooltip: 'Locate Me',
                isLoading: _isLocating,
                onTap: _locateUser,
                isDark: isDark,
                accent: accent,
              ),
              const SizedBox(height: 8),
              _MapControlButton(
                icon: Icons.crop_free_rounded,
                tooltip: 'Fit All Locations',
                onTap: _fitAllPins,
                isDark: isDark,
                accent: accent,
              ),
            ],
          ),
        ),

        // Floating Bottom Preview Card when a clinic pin is selected
        if (selectedBusiness != null)
          Positioned(
            left: 16,
            right: 16,
            bottom: 24,
            child: _ClinicMapPreviewCard(
              business: selectedBusiness,
              accent: accent,
              isDark: isDark,
              onClose: () {
                ref.read(selectedDiscoveryBusinessProvider.notifier).state =
                    null;
              },
            ),
          ),
      ],
    );
  }
}

class _MapControlButton extends StatelessWidget {
  final IconData icon;
  final String tooltip;
  final VoidCallback onTap;
  final bool isLoading;
  final bool isDark;
  final Color accent;

  const _MapControlButton({
    required this.icon,
    required this.tooltip,
    required this.onTap,
    this.isLoading = false,
    required this.isDark,
    required this.accent,
  });

  @override
  Widget build(BuildContext context) {
    return Material(
      color: Colors.transparent,
      child: Tooltip(
        message: tooltip,
        child: InkWell(
          onTap: isLoading ? null : onTap,
          borderRadius: BorderRadius.circular(12),
          /*
          child: Container(
            width: 40,
            height: 40,
          */
          // Gene - Dec, 23, 2026: meet 48x48 tap target size for map controls
          child: Container(
            width: 48,
            height: 48,
            decoration: BoxDecoration(
              color: isDark
                  ? const Color(0xFF1E2330).withValues(alpha: 0.92)
                  : Colors.white.withValues(alpha: 0.92),
              borderRadius: BorderRadius.circular(12),
              boxShadow: [
                BoxShadow(
                  color: Colors.black.withValues(alpha: 0.2),
                  blurRadius: 6,
                  offset: const Offset(0, 2),
                ),
              ],
            ),
            child: Center(
              child: isLoading
                  ? SizedBox(
                      width: 18,
                      height: 18,
                      child: CircularProgressIndicator(
                        strokeWidth: 2,
                        color: accent,
                      ),
                    )
                  : Icon(icon, size: 20, color: accent),
            ),
          ),
        ),
      ),
    );
  }
}

class _DiscoveryPin extends StatelessWidget {
  final Color accent;
  final bool isSelected;
  final String name;
  final String category;

  const _DiscoveryPin({
    required this.accent,
    required this.isSelected,
    required this.name,
    this.category = '',
  });

  // Gene - December, 2, 2026: Render category-aware map pin icon instead of hardcoded medical cross (#39)
  IconData _iconForCategory(String raw) {
    final c = raw.toLowerCase();
    if (c.contains('auto') ||
        c.contains('car') ||
        c.contains('wash') ||
        c.contains('detail')) {
      return Icons.directions_car_rounded;
    }
    if (c.contains('spa') || c.contains('wellness') || c.contains('massage')) {
      return Icons.spa_rounded;
    }
    if (c.contains('salon') ||
        c.contains('barber') ||
        c.contains('hair') ||
        c.contains('beauty')) {
      return Icons.content_cut_rounded;
    }
    if (c.contains('hotel') ||
        c.contains('stay') ||
        c.contains('retreat') ||
        c.contains('resort') ||
        c.contains('villa')) {
      return Icons.hotel_rounded;
    }
    if (c.contains('home') ||
        c.contains('clean') ||
        c.contains('aircon') ||
        c.contains('repair')) {
      return Icons.home_repair_service_rounded;
    }
    if (c.contains('dental') ||
        c.contains('medical') ||
        c.contains('clinic') ||
        c.contains('health')) {
      return Icons.medical_services_rounded;
    }
    return Icons.storefront_rounded;
  }

  @override
  Widget build(BuildContext context) {
    return AnimatedScale(
      scale: isSelected ? 1.15 : 1.0,
      duration: const Duration(milliseconds: 200),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Container(
            padding: const EdgeInsets.all(6),
            decoration: BoxDecoration(
              color: isSelected ? Colors.amber : accent,
              shape: BoxShape.circle,
              border: Border.all(color: Colors.white, width: 2),
              boxShadow: [
                BoxShadow(
                  color: (isSelected ? Colors.amber : accent).withValues(
                    alpha: 0.5,
                  ),
                  blurRadius: isSelected ? 10 : 6,
                  spreadRadius: isSelected ? 2 : 1,
                ),
              ],
            ),
            child: Icon(
              _iconForCategory(category),
              size: isSelected ? 18 : 15,
              color: isSelected ? Colors.black87 : Colors.white,
            ),
          ),
          Container(
            width: 6,
            height: 4,
            decoration: BoxDecoration(
              color: isSelected ? Colors.amber : accent,
              shape: BoxShape.circle,
            ),
          ),
        ],
      ),
    );
  }
}

class _ClinicMapPreviewCard extends StatelessWidget {
  final Business business;
  final Color accent;
  final bool isDark;
  final VoidCallback onClose;

  const _ClinicMapPreviewCard({
    required this.business,
    required this.accent,
    required this.isDark,
    required this.onClose,
  });

  @override
  Widget build(BuildContext context) {
    return NeumorphicContainer(
      borderRadius: 20,
      padding: const EdgeInsets.all(14),
      border: Border.all(color: accent.withValues(alpha: 0.4), width: 1.5),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              // Clinic Thumbnail
              ClipRRect(
                borderRadius: BorderRadius.circular(12),
                child: SizedBox(
                  width: 70,
                  height: 70,
                  child: SafeNetworkImage(
                    imageUrl: business.bannerUrl ?? '',
                    width: 70,
                    height: 70,
                    fit: BoxFit.cover,
                  ),
                ),
              ),
              const SizedBox(width: 12),

              // Title, rating, address
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      children: [
                        Expanded(
                          child: Text(
                            business.name,
                            style: TextStyle(
                              fontSize: 15,
                              fontWeight: FontWeight.w700,
                              color: isDark
                                  ? NeumorphicColors.darkTextPrimary
                                  : NeumorphicColors.lightTextPrimary,
                            ),
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                          ),
                        ),
                        /*
                        InkWell(
                          onTap: onClose,
                          borderRadius: BorderRadius.circular(12),
                          child: Padding(
                            padding: const EdgeInsets.all(4),
                            child: Icon(
                              Icons.close,
                              size: 16,
                              color: isDark ? Colors.white54 : Colors.black45,
                            ),
                          ),
                        ),
                        */
                        // Gene - Dec, 23, 2026: use 48x48 IconButton with tooltip for preview close
                        IconButton(
                          tooltip: 'Close preview',
                          constraints: const BoxConstraints(
                            minWidth: 48,
                            minHeight: 48,
                          ),
                          onPressed: onClose,
                          icon: Icon(
                            Icons.close,
                            size: 18,
                            color: isDark ? Colors.white70 : Colors.black54,
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 3),
                    Row(
                      children: [
                        const Icon(Icons.star, color: Colors.amber, size: 13),
                        const SizedBox(width: 3),
                        Text(
                          business.ratingAvg.toStringAsFixed(1),
                          style: TextStyle(
                            fontSize: 12,
                            fontWeight: FontWeight.w700,
                            color: isDark
                                ? NeumorphicColors.darkTextPrimary
                                : NeumorphicColors.lightTextPrimary,
                          ),
                        ),
                        const SizedBox(width: 8),
                        /*
                        Text(
                          business.category,
                          style: TextStyle(
                            fontSize: 11,
                            color: isDark ? Colors.white54 : Colors.black54,
                          ),
                        ),
                        */
                        // Gene - Dec, 25, 2026: use AA secondary text colors on map preview card
                        Text(
                          business.category,
                          style: TextStyle(
                            fontSize: 11,
                            color: isDark
                                ? NeumorphicColors.darkTextSecondary
                                : NeumorphicColors.lightTextSecondary,
                          ),
                        ),
                      ],
                    ),
                    if (business.address != null) ...[
                      const SizedBox(height: 3),
                      /*
                      Text(
                        '${business.address!}, ${business.city ?? ''}',
                        style: TextStyle(
                          fontSize: 11,
                          color: isDark ? Colors.white38 : Colors.black38,
                        ),
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                      ),
                      */
                      Text(
                        '${business.address!}, ${business.city ?? ''}',
                        style: TextStyle(
                          fontSize: 11,
                          color: isDark
                              ? NeumorphicColors.darkTextSecondary
                              : NeumorphicColors.lightTextSecondary,
                        ),
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                      ),
                    ],
                  ],
                ),
              ),
            ],
          ),
          const SizedBox(height: 10),

          // Action row
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                decoration: BoxDecoration(
                  color: accent.withValues(alpha: 0.12),
                  borderRadius: BorderRadius.circular(8),
                ),
                child: Text(
                  business.bookingModel.displayName.split('(').first.trim(),
                  style: TextStyle(
                    fontSize: 10,
                    fontWeight: FontWeight.w600,
                    color: accent,
                  ),
                ),
              ),
              ElevatedButton.icon(
                onPressed: () => context.push('/business/${business.id}'),
                style: ElevatedButton.styleFrom(
                  /*
                  backgroundColor: accent,
                  */
                  // Gene - Dec, 25, 2026: use tealPrimary so white text keeps 6.83:1 contrast in dark mode
                  backgroundColor: NeumorphicColors.tealPrimary,
                  foregroundColor: Colors.white,
                  elevation: 0,
                  minimumSize: const Size(48, 48),
                  padding: const EdgeInsets.symmetric(
                    horizontal: 14,
                    vertical: 8,
                  ),
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(12),
                  ),
                ),
                icon: const Icon(Icons.calendar_today_rounded, size: 13),
                label: const Text(
                  'Book Now',
                  style: TextStyle(fontSize: 12, fontWeight: FontWeight.w700),
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }
}
