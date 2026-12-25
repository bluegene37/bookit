// Gene - Dec, 25, 2026: privacy-first live technician GPS tracker card shown only during en_route status
import 'package:flutter/material.dart';
import 'package:flutter_map/flutter_map.dart';
import 'package:latlong2/latlong.dart';

import '../../../../core/constants/map_tile_config.dart';
import '../../../../core/theme/neumorphic_colors.dart';
import '../../../../models/booking.dart';
import '../../../../models/dispatch_location.dart';

class LiveDispatchTrackerCard extends StatelessWidget {
  final Booking booking;
  final DispatchLocation? location;

  const LiveDispatchTrackerCard({
    super.key,
    required this.booking,
    required this.location,
  });

  @override
  Widget build(BuildContext context) {
    // Privacy-first hard gate: hide coordinates completely once booking leaves en_route
    if (booking.status != 'en_route' ||
        location == null ||
        !location!.hasCoordinates) {
      return const SizedBox.shrink();
    }

    final loc = location!;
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
    final surface = isDark
        ? NeumorphicColors.darkHighlight
        : NeumorphicColors.lightSurface;

    final providerPoint = LatLng(loc.latitude!, loc.longitude!);
    final destAddress = booking.parsedServiceAddress;
    final LatLng? destPoint =
        (destAddress.latitude != null && destAddress.longitude != null)
        ? LatLng(destAddress.latitude!, destAddress.longitude!)
        : null;

    final center = destPoint != null
        ? LatLng(
            (providerPoint.latitude + destPoint.latitude) / 2,
            (providerPoint.longitude + destPoint.longitude) / 2,
          )
        : providerPoint;

    return Container(
      margin: const EdgeInsets.only(top: 12),
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: surface,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: accent.withValues(alpha: 0.35)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Icon(Icons.navigation_rounded, size: 18, color: accent),
              const SizedBox(width: 8),
              Expanded(
                child: Text(
                  'Live Provider ETA',
                  style: TextStyle(
                    fontSize: 14,
                    fontWeight: FontWeight.w800,
                    color: textPrimary,
                  ),
                ),
              ),
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                decoration: BoxDecoration(
                  color: NeumorphicColors.tealPrimary,
                  borderRadius: BorderRadius.circular(20),
                ),
                child: const Text(
                  'En-route only',
                  style: TextStyle(
                    fontSize: 10.5,
                    fontWeight: FontWeight.w700,
                    color: Colors.white,
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 8),
          Wrap(
            spacing: 8,
            runSpacing: 6,
            children: [
              _MetricChip(
                icon: Icons.schedule_rounded,
                label: loc.formattedEta,
                accent: accent,
                textPrimary: textPrimary,
                isDark: isDark,
              ),
              _MetricChip(
                icon: Icons.route_rounded,
                label: loc.formattedDistance,
                accent: accent,
                textPrimary: textPrimary,
                isDark: isDark,
              ),
              if (booking.staffName != null && booking.staffName!.isNotEmpty)
                _MetricChip(
                  icon: Icons.person_pin_circle_outlined,
                  label: booking.staffName!,
                  accent: accent,
                  textPrimary: textPrimary,
                  isDark: isDark,
                ),
            ],
          ),
          const SizedBox(height: 10),
          ClipRRect(
            borderRadius: BorderRadius.circular(12),
            child: SizedBox(
              height: 150,
              width: double.infinity,
              child: FlutterMap(
                options: MapOptions(
                  initialCenter: center,
                  initialZoom: 13.5,
                  backgroundColor: MapTileConfig.backgroundColor(isDark),
                  interactionOptions: const InteractionOptions(
                    flags: InteractiveFlag.pinchZoom | InteractiveFlag.drag,
                  ),
                ),
                children: [
                  MapTileConfig.buildTileLayer(isDark: isDark),
                  if (destPoint != null)
                    PolylineLayer(
                      polylines: [
                        Polyline(
                          points: [providerPoint, destPoint],
                          color: NeumorphicColors.tealPrimary,
                          strokeWidth: 4,
                        ),
                      ],
                    ),
                  MarkerLayer(
                    markers: [
                      Marker(
                        point: providerPoint,
                        width: 36,
                        height: 36,
                        child: Container(
                          decoration: BoxDecoration(
                            color: NeumorphicColors.tealPrimary,
                            shape: BoxShape.circle,
                            border: Border.all(color: Colors.white, width: 2),
                          ),
                          child: const Icon(
                            Icons.directions_car_rounded,
                            size: 18,
                            color: Colors.white,
                          ),
                        ),
                      ),
                      if (destPoint != null)
                        Marker(
                          point: destPoint,
                          width: 36,
                          height: 36,
                          child: Container(
                            decoration: BoxDecoration(
                              color: NeumorphicColors.error,
                              shape: BoxShape.circle,
                              border: Border.all(color: Colors.white, width: 2),
                            ),
                            child: const Icon(
                              Icons.home_rounded,
                              size: 18,
                              color: Colors.white,
                            ),
                          ),
                        ),
                    ],
                  ),
                  MapTileConfig.buildAttribution(isDark: isDark),
                ],
              ),
            ),
          ),
          const SizedBox(height: 8),
          Text(
            'Live GPS stops automatically as soon as your provider arrives.',
            style: TextStyle(fontSize: 11.5, color: textSecondary),
          ),
        ],
      ),
    );
  }
}

class _MetricChip extends StatelessWidget {
  final IconData icon;
  final String label;
  final Color accent;
  final Color textPrimary;
  final bool isDark;

  const _MetricChip({
    required this.icon,
    required this.label,
    required this.accent,
    required this.textPrimary,
    required this.isDark,
  });

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
      decoration: BoxDecoration(
        color: accent.withValues(alpha: isDark ? 0.16 : 0.10),
        borderRadius: BorderRadius.circular(10),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(icon, size: 14, color: accent),
          const SizedBox(width: 5),
          Flexible(
            child: Text(
              label,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(
                fontSize: 12,
                fontWeight: FontWeight.w700,
                color: textPrimary,
              ),
            ),
          ),
        ],
      ),
    );
  }
}
