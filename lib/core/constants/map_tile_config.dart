// Gene - Nov, 22, 2026: Centralized OpenStreetMap tile configuration with zero-API-key dark mode filter & ODbL attribution
// Gene - December, 2, 2026: Added configurable commercial tile URL/API key support (--dart-define=MAP_TILE_URL / MAP_TILE_API_KEY) and aligned userAgentPackageName with Android applicationId
import 'package:flutter/material.dart';
import 'package:flutter_map/flutter_map.dart';

class MapTileConfig {
  MapTileConfig._();

  /*
  static const String osmUrlTemplate = 'https://tile.openstreetmap.org/{z}/{x}/{y}.png';
  static const String userAgentPackageName = 'com.bookit.app';
  */
  static const String osmUrlTemplate =
      'https://tile.openstreetmap.org/{z}/{x}/{y}.png';
  static const String customTileUrlTemplate = String.fromEnvironment(
    'MAP_TILE_URL',
    defaultValue: '',
  );
  static const String customTileApiKey = String.fromEnvironment(
    'MAP_TILE_API_KEY',
    defaultValue: '',
  );
  static const String customTileAttribution = String.fromEnvironment(
    'MAP_TILE_ATTRIBUTION',
    defaultValue: '© OpenStreetMap contributors',
  );
  static const String userAgentPackageName = 'com.bookit.bookit';

  static String get resolvedUrlTemplate {
    final custom = customTileUrlTemplate.trim();
    if (custom.isEmpty) return osmUrlTemplate;
    return custom.replaceAll('{apiKey}', customTileApiKey.trim());
  }

  static String get tileUrlTemplate => resolvedUrlTemplate;

  static String get attributionText => customTileUrlTemplate.trim().isNotEmpty
      ? customTileAttribution
      : '© OpenStreetMap contributors';

  /// Dark-mode color matrix that smoothly inverts & dims OSM light map tiles into a deep slate aesthetic.
  static const ColorFilter darkTileColorFilter = ColorFilter.matrix(<double>[
    -0.88,
    0.0,
    0.0,
    0.0,
    238.0,
    0.0,
    -0.88,
    0.0,
    0.0,
    240.0,
    0.0,
    0.0,
    -0.85,
    0.0,
    248.0,
    0.0,
    0.0,
    0.0,
    1.0,
    0.0,
  ]);

  static Color backgroundColor(bool isDark) =>
      isDark ? const Color(0xFF141923) : const Color(0xFFE8ECEF);

  /*
  static Widget buildTileLayer({required bool isDark}) {
    final tileLayer = TileLayer(
      urlTemplate: resolvedUrlTemplate,
      userAgentPackageName: userAgentPackageName,
    );
    if (!isDark) return tileLayer;
    return ColorFiltered(colorFilter: darkTileColorFilter, child: tileLayer);
  }
  */
  // Gene - December, 2, 2026: Pass empty subdomains (OSM tile policy) and apply dark filter via tileBuilder directly on TileLayer
  static Widget buildTileLayer({required bool isDark}) {
    return TileLayer(
      urlTemplate: resolvedUrlTemplate,
      subdomains: const [],
      userAgentPackageName: userAgentPackageName,
      tileBuilder: isDark
          ? (context, tileWidget, tile) => ColorFiltered(
              colorFilter: darkTileColorFilter,
              child: tileWidget,
            )
          : null,
    );
  }

  static Widget buildAttribution({
    required bool isDark,
    Alignment alignment = Alignment.bottomRight,
    EdgeInsets padding = const EdgeInsets.all(6),
  }) {
    return Align(
      alignment: alignment,
      child: Padding(
        padding: padding,
        child: IgnorePointer(
          child: Container(
            padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
            decoration: BoxDecoration(
              color: (isDark ? const Color(0xFF1A1F2C) : Colors.white)
                  .withValues(alpha: 0.78),
              borderRadius: BorderRadius.circular(6),
            ),
            child: Text(
              customTileUrlTemplate.trim().isNotEmpty
                  ? customTileAttribution
                  : '© OpenStreetMap contributors',
              style: TextStyle(
                fontSize: 9,
                fontWeight: FontWeight.w500,
                color: isDark ? Colors.white70 : Colors.black54,
              ),
            ),
          ),
        ),
      ),
    );
  }
}
