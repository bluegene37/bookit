// Gene - Nov, 05, 2026: Storefront QR Standee Studio widget for generating print-ready counter acrylics and door posters
import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
// Gene - Nov, 22, 2026: Added Riverpod + PlatformConfig imports for DB-driven standee presets and branding
import 'package:flutter_riverpod/flutter_riverpod.dart';
/*
// Gene - Dec, 23, 2026: import qr and web download helper for real printable SVG QR standees
import 'package:qr/qr.dart';
*/
// Gene - Dec, 25, 2026: qr_flutter re-exports QrCode/QrImage, so skip duplicate qr import
import 'package:qr_flutter/qr_flutter.dart';
import 'package:url_launcher/url_launcher.dart';

import '../../../../core/utils/web_file_download.dart';

import '../../../../core/theme/neumorphic_colors.dart';
import '../../../../core/widgets/neumorphic_container.dart';
import '../../../../core/widgets/neumorphic_button.dart';
import '../../../../core/widgets/neumorphic_text_field.dart';
import '../../../../models/business.dart';
import '../../../../models/platform_config.dart';
import '../../../../services/platform_config_service.dart';

enum StandeeFormat {
  deskStandee,
  doorPoster;

  String get label {
    switch (this) {
      case StandeeFormat.deskStandee:
        return 'Acrylic Desk Standee (A5)';
      case StandeeFormat.doorPoster:
        return 'Storefront Door Poster (A4)';
    }
  }

  String get dimensions {
    switch (this) {
      case StandeeFormat.deskStandee:
        return 'A5 • 148 × 210 mm (5.8 × 8.3 in)';
      case StandeeFormat.doorPoster:
        return 'A4 • 210 × 297 mm (8.3 × 11.7 in)';
    }
  }

  String get printButtonLabel {
    switch (this) {
      case StandeeFormat.deskStandee:
        return 'Print Standee';
      case StandeeFormat.doorPoster:
        return 'Print Poster';
    }
  }
}

class QrStandeeStudioCard extends StatefulWidget {
  final Business business;

  const QrStandeeStudioCard({super.key, required this.business});

  @override
  State<QrStandeeStudioCard> createState() => _QrStandeeStudioCardState();
}

class _QrStandeeStudioCardState extends State<QrStandeeStudioCard> {
  /*
  static const List<String> _headlinePresets = [
    'Scan to Book in 30 Seconds',
    "Walk-Ins Welcome — Check Today's Openings",
    'Reserve Your Spot Now',
  ];
  */

  late String _headline;
  late TextEditingController _customHeadlineController;
  StandeeFormat _format = StandeeFormat.deskStandee;
  // Gene - Nov, 22, 2026: Track whether initial headline synced from PlatformConfig without breaking Scope-less widget tests
  bool _didSyncConfigHeadline = false;

  /*
  String get _bookingUrl =>
      'https://bookit.app/book/${widget.business.id}?ref=storefront_qr';
  */
  PlatformConfig _platformConfig(BuildContext context) {
    try {
      return ProviderScope.containerOf(
        context,
        listen: false,
      ).read(activePlatformConfigProvider);
    } catch (_) {
      return PlatformConfig.defaults();
    }
  }

  String _normalizedBaseUrl(StandeePresets presets) {
    final trimmed = presets.publicBaseUrl.trim().replaceAll(RegExp(r'/+$'), '');
    /*
    return trimmed.isNotEmpty ? trimmed : 'https://bookit.app';
    */
    // Gene - Dec, 19, 2026: fall back to bookit.genexis.dev instead of bookit.app
    return trimmed.isNotEmpty ? trimmed : 'https://bookit.genexis.dev';
  }

  String _bookingUrlFor(StandeePresets presets) =>
      '${_normalizedBaseUrl(presets)}/book/${widget.business.id}?ref=storefront_qr';

  String _displayUrlFor(StandeePresets presets) =>
      '${_normalizedBaseUrl(presets).replaceFirst(RegExp(r'^https?://'), '')}/book/${widget.business.id}';

  @override
  void initState() {
    super.initState();
    // _headline = _headlinePresets.first;
    _headline = PlatformConfig.defaults().standeePresets.headlines.first;
    _customHeadlineController = TextEditingController(text: _headline);
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (!_didSyncConfigHeadline) {
      _didSyncConfigHeadline = true;
      final headlines = _platformConfig(context).standeePresets.headlines;
      final defaultFirst =
          PlatformConfig.defaults().standeePresets.headlines.first;
      if (headlines.isNotEmpty &&
          _headline == defaultFirst &&
          headlines.first != _headline) {
        _headline = headlines.first;
        _customHeadlineController.text = _headline;
      }
    }
  }

  @override
  void dispose() {
    _customHeadlineController.dispose();
    super.dispose();
  }

  // Gene - Dec, 23, 2026: build a real inline SVG QR code for printable standee exports
  String _buildQrSvg(String data, {int size = 240}) {
    final qrCode = QrCode.fromData(
      data: data,
      errorCorrectLevel: QrErrorCorrectLevel.M,
    );
    final qrImage = QrImage(qrCode);
    final count = qrImage.moduleCount;
    final rects = StringBuffer();
    for (int row = 0; row < count; row++) {
      for (int col = 0; col < count; col++) {
        if (qrImage.isDark(row, col)) {
          rects.write('<rect x="$col" y="$row" width="1" height="1"/>');
        }
      }
    }
    return '<svg xmlns="http://www.w3.org/2000/svg" viewBox="-2 -2 ${count + 4} ${count + 4}" width="$size" height="$size" shape-rendering="crispEdges"><rect x="-2" y="-2" width="${count + 4}" height="${count + 4}" fill="#ffffff"/><g fill="#0f172a">$rects</g></svg>';
  }

  void _copyLink(String bookingUrl) {
    // Clipboard.setData(ClipboardData(text: _bookingUrl));
    // Gene - Nov, 22, 2026: Copy dynamic DB-driven public booking URL
    Clipboard.setData(ClipboardData(text: bookingUrl));
    ScaffoldMessenger.of(context).showSnackBar(
      const SnackBar(
        content: Text('Booking link copied to clipboard!'),
        backgroundColor: NeumorphicColors.tealPrimary,
        duration: Duration(seconds: 2),
      ),
    );
  }

  void _showPrintDialog() {
    // Gene - Nov, 22, 2026: Pass DB-driven standee URL & app branding into printable modal
    final config = _platformConfig(context);
    final bookingUrl = _bookingUrlFor(config.standeePresets);
    final displayUrl = _displayUrlFor(config.standeePresets);
    final appName = config.branding.appName;
    showDialog(
      context: context,
      builder: (ctx) {
        return Dialog(
          backgroundColor: Colors.transparent,
          insetPadding: const EdgeInsets.symmetric(
            horizontal: 24,
            vertical: 24,
          ),
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 480),
            child: SingleChildScrollView(
              child: NeumorphicContainer(
                borderRadius: 24,
                padding: const EdgeInsets.all(24),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Row(
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      children: [
                        Row(
                          children: [
                            const Icon(
                              Icons.print_rounded,
                              color: NeumorphicColors.tealPrimary,
                              size: 22,
                            ),
                            const SizedBox(width: 8),
                            const Text(
                              'Print Preview',
                              style: TextStyle(
                                fontSize: 18,
                                fontWeight: FontWeight.w800,
                              ),
                            ),
                          ],
                        ),
                        IconButton(
                          tooltip: 'Close print preview',
                          icon: const Icon(Icons.close_rounded),
                          onPressed: () => Navigator.of(ctx).pop(),
                        ),
                      ],
                    ),
                    const SizedBox(height: 12),
                    Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 12,
                        vertical: 6,
                      ),
                      decoration: BoxDecoration(
                        color: NeumorphicColors.tealPrimary.withValues(
                          alpha: 0.1,
                        ),
                        borderRadius: BorderRadius.circular(8),
                      ),
                      child: Text(
                        '${_format.label} • ${_format.dimensions}',
                        style: const TextStyle(
                          fontSize: 12,
                          fontWeight: FontWeight.w600,
                          color: NeumorphicColors.tealPrimary,
                        ),
                      ),
                    ),
                    const SizedBox(height: 18),
                    // Mockup preview inside dialog
                    ConstrainedBox(
                      constraints: const BoxConstraints(maxHeight: 400),
                      child: SingleChildScrollView(
                        child: _buildPrintableStandee(
                          isPrintPreview: true,
                          bookingUrl: bookingUrl,
                          displayUrl: displayUrl,
                          appName: appName,
                        ),
                      ),
                    ),
                    const SizedBox(height: 20),
                    Row(
                      mainAxisAlignment: MainAxisAlignment.end,
                      children: [
                        TextButton(
                          onPressed: () => Navigator.of(ctx).pop(),
                          child: const Text('Cancel'),
                        ),
                        const SizedBox(width: 12),
                        NeumorphicButton(
                          isPrimary: true,
                          height: 44,
                          padding: const EdgeInsets.symmetric(horizontal: 20),
                          // Gene - December, 2, 2026: Open real print-ready HTML standee document & copy storefront booking link instead of fake SnackBar (#34)
                          onPressed: () async {
                            final messenger = ScaffoldMessenger.of(context);
                            Navigator.of(ctx).pop();
                            final safeTitle = const HtmlEscape().convert(
                              widget.business.name,
                            );
                            final safeHeadline = const HtmlEscape().convert(
                              _headline,
                            );
                            final safeUrl = const HtmlEscape().convert(
                              bookingUrl,
                            );
                            final safeDisplay = const HtmlEscape().convert(
                              displayUrl,
                            );
                            final safeFormat = const HtmlEscape().convert(
                              _format.label,
                            );
                            final qrSvg = _buildQrSvg(bookingUrl);
                            final htmlDoc =
                                '''<!DOCTYPE html>
<html><head><meta charset="utf-8"><title>$safeTitle - $safeFormat</title>
<style>body{font-family:system-ui,sans-serif;text-align:center;max-width:520px;margin:40px auto;padding:36px;border:2px solid #0f766e;border-radius:20px}h1{margin:0 0 8px;font-size:26px}h2{color:#0f766e;font-size:18px;margin:8px 0 20px}.qr{display:inline-block;padding:12px;border:1px solid #cbd5e1;border-radius:14px;background:#fff}.url{font-family:monospace;background:#f1f5f9;padding:10px 14px;border-radius:10px;display:inline-block;margin-top:16px}@media print{.no-print{display:none}}</style>
</head><body><h1>$safeTitle</h1><h2>$safeHeadline</h2><div class="qr">$qrSvg</div><p>Format: $safeFormat</p><div class="url">$safeDisplay</div><p style="margin-top:14px;font-size:12px;color:#475569">Direct Booking Link: $safeUrl</p><p class="no-print"><button onclick="window.print()" style="margin-top:16px;padding:10px 20px;background:#0f766e;color:#fff;border:none;border-radius:8px;font-weight:700;cursor:pointer">Print Standee</button></p></body></html>''';
                            await Clipboard.setData(
                              ClipboardData(text: bookingUrl),
                            );
                            if (kIsWeb) {
                              await triggerWebFileDownload(
                                content: htmlDoc,
                                filename:
                                    'bookit-standee-${widget.business.slug}.html',
                                mimeType: 'text/html;charset=utf-8',
                              );
                            } else {
                              final uri = Uri.dataFromString(
                                htmlDoc,
                                mimeType: 'text/html',
                                encoding: utf8,
                                parameters: const {'charset': 'utf-8'},
                              );
                              try {
                                await launchUrl(
                                  uri,
                                  mode: LaunchMode.externalApplication,
                                );
                              } catch (_) {}
                            }
                            messenger.showSnackBar(
                              SnackBar(
                                content: Text(
                                  'Opened printable ${_format.label} sheet & copied booking URL.',
                                ),
                                backgroundColor: NeumorphicColors.tealPrimary,
                              ),
                            );
                          },
                          child: const Text('Send to Printer'),
                        ),
                      ],
                    ),
                  ],
                ),
              ),
            ),
          ),
        );
      },
    );
  }

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final textPrimary = isDark
        ? NeumorphicColors.darkTextPrimary
        : NeumorphicColors.lightTextPrimary;
    final textSecondary = isDark
        ? NeumorphicColors.darkTextSecondary
        : NeumorphicColors.lightTextSecondary;
    // Gene - Nov, 22, 2026: Resolve DB-driven standee presets, branding, and business terminology
    final config = _platformConfig(context);
    final headlinePresets = config.standeePresets.headlines;
    final bookingUrl = _bookingUrlFor(config.standeePresets);
    final displayUrl = _displayUrlFor(config.standeePresets);
    final appName = config.branding.appName;
    final bookingPlural = '${widget.business.bookingLabel.toLowerCase()}s';

    return NeumorphicContainer(
      borderRadius: 20,
      padding: const EdgeInsets.all(20),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          // Header
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              NeumorphicContainer(
                isCircle: true,
                width: 44,
                height: 44,
                child: const Icon(
                  Icons.qr_code_2_rounded,
                  color: NeumorphicColors.tealPrimary,
                  size: 24,
                ),
              ),
              const SizedBox(width: 14),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      'Storefront QR & Marketing Standee',
                      style: TextStyle(
                        fontSize: 18,
                        fontWeight: FontWeight.w800,
                        color: textPrimary,
                      ),
                    ),
                    const SizedBox(height: 4),
                    Text(
                      // 'Turn walk-in foot traffic into confirmed appointments with an acrylic counter standee or door poster with a vector QR code.',
                      'Turn walk-in foot traffic into confirmed $bookingPlural with an acrylic counter standee or door poster with a vector QR code.',
                      style: TextStyle(
                        fontSize: 12,
                        color: textSecondary,
                        height: 1.35,
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
          const SizedBox(height: 20),

          // Format Selector (Standee A5 vs Poster A4)
          Text(
            'Select Display Format',
            style: TextStyle(
              fontSize: 14,
              fontWeight: FontWeight.w700,
              color: textPrimary,
            ),
          ),
          const SizedBox(height: 10),
          Row(
            children: [
              Expanded(
                child: _buildFormatOption(
                  format: StandeeFormat.deskStandee,
                  icon: Icons.desktop_windows_outlined,
                  subtitle: 'Desk / Counter Mockup',
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: _buildFormatOption(
                  format: StandeeFormat.doorPoster,
                  icon: Icons.picture_in_picture_rounded,
                  subtitle: 'Storefront Door / Wall',
                ),
              ),
            ],
          ),
          const SizedBox(height: 20),

          // Headline Presets
          Text(
            'Standee Headline & Call to Action',
            style: TextStyle(
              fontSize: 14,
              fontWeight: FontWeight.w700,
              color: textPrimary,
            ),
          ),
          const SizedBox(height: 10),
          Wrap(
            spacing: 8,
            runSpacing: 8,
            // children: _headlinePresets.map((preset) {
            children: headlinePresets.map((preset) {
              final isSelected = _headline == preset;
              return GestureDetector(
                onTap: () {
                  setState(() {
                    _headline = preset;
                    _customHeadlineController.text = preset;
                  });
                },
                child: Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 12,
                    vertical: 8,
                  ),
                  decoration: BoxDecoration(
                    color: isSelected
                        ? NeumorphicColors.tealPrimary
                        : (isDark
                              ? Colors.white.withValues(alpha: 0.05)
                              : Colors.black.withValues(alpha: 0.04)),
                    borderRadius: BorderRadius.circular(12),
                    border: Border.all(
                      color: isSelected
                          ? NeumorphicColors.tealPrimary
                          : (isDark ? Colors.white12 : Colors.black12),
                    ),
                  ),
                  child: Text(
                    preset,
                    style: TextStyle(
                      fontSize: 12,
                      fontWeight: isSelected
                          ? FontWeight.w700
                          : FontWeight.w500,
                      color: isSelected
                          ? Colors.white
                          : (isDark ? Colors.white70 : Colors.black87),
                    ),
                  ),
                ),
              );
            }).toList(),
          ),
          const SizedBox(height: 12),

          // Custom Headline Input
          NeumorphicTextField(
            controller: _customHeadlineController,
            hintText: 'Customize display headline...',
            prefixIcon: const Icon(Icons.edit_note_rounded, size: 20),
            onChanged: (val) {
              setState(() {
                // _headline = val.trim().isEmpty ? _headlinePresets.first : val;
                _headline = val.trim().isEmpty ? headlinePresets.first : val;
              });
            },
          ),
          const SizedBox(height: 24),

          // Live Acrylic Standee Preview Centerpiece
          Center(
            child: _buildAcrylicDisplayContainer(
              child: _buildPrintableStandee(
                isPrintPreview: false,
                bookingUrl: bookingUrl,
                displayUrl: displayUrl,
                appName: appName,
              ),
            ),
          ),
          const SizedBox(height: 24),

          // Bottom Actions
          Row(
            children: [
              Expanded(
                child: NeumorphicButton(
                  height: 48,
                  icon: Icons.copy_rounded,
                  // onPressed: _copyLink,
                  onPressed: () => _copyLink(bookingUrl),
                  child: const Text('Copy Link'),
                ),
              ),
              const SizedBox(width: 14),
              Expanded(
                child: NeumorphicButton(
                  height: 48,
                  isPrimary: true,
                  icon: Icons.print_rounded,
                  onPressed: _showPrintDialog,
                  child: Text(_format.printButtonLabel),
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }

  Widget _buildFormatOption({
    required StandeeFormat format,
    required IconData icon,
    required String subtitle,
  }) {
    final isSelected = _format == format;
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final accent = isDark
        ? NeumorphicColors.tealLight
        : NeumorphicColors.tealPrimary;

    return GestureDetector(
      onTap: () => setState(() => _format = format),
      child: NeumorphicContainer(
        borderRadius: 14,
        isInset: isSelected,
        border: isSelected ? Border.all(color: accent, width: 2) : null,
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 12),
        child: Row(
          children: [
            Icon(
              icon,
              size: 20,
              color: isSelected
                  ? accent
                  : (isDark ? Colors.white60 : Colors.black54),
            ),
            const SizedBox(width: 8),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    format.label,
                    style: TextStyle(
                      fontSize: 12,
                      fontWeight: FontWeight.w700,
                      color: isSelected
                          ? accent
                          : (isDark ? Colors.white : Colors.black87),
                    ),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                  ),
                  Text(
                    subtitle,
                    style: TextStyle(
                      fontSize: 10,
                      color: isDark
                          ? NeumorphicColors.darkTextSecondary
                          : NeumorphicColors.lightTextSecondary,
                    ),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }

  /// Wraps the printable card in an acrylic desk stand or poster frame effect
  Widget _buildAcrylicDisplayContainer({required Widget child}) {
    final isDesk = _format == StandeeFormat.deskStandee;

    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        // Acrylic glassy body
        Container(
          width: isDesk ? 290 : 310,
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(16),
            border: Border.all(
              color: Colors.white.withValues(alpha: 0.8),
              width: isDesk ? 2.5 : 1.5,
            ),
            boxShadow: [
              BoxShadow(
                color: Colors.black.withValues(alpha: 0.12),
                blurRadius: 18,
                offset: const Offset(0, 8),
              ),
              if (isDesk)
                BoxShadow(
                  color: NeumorphicColors.tealPrimary.withValues(alpha: 0.08),
                  blurRadius: 24,
                  offset: const Offset(0, 4),
                ),
            ],
          ),
          child: ClipRRect(
            borderRadius: BorderRadius.circular(14),
            child: child,
          ),
        ),

        // Acrylic Base (Desk Standee only)
        if (isDesk) ...[
          Container(
            width: 220,
            height: 10,
            margin: const EdgeInsets.only(top: 2),
            decoration: BoxDecoration(
              gradient: const LinearGradient(
                colors: [
                  Color(0xFFE2E8F0),
                  Color(0xFF94A3B8),
                  Color(0xFFCBD5E1),
                ],
              ),
              borderRadius: const BorderRadius.vertical(
                bottom: Radius.circular(6),
              ),
              boxShadow: [
                BoxShadow(
                  color: Colors.black.withValues(alpha: 0.2),
                  blurRadius: 6,
                  offset: const Offset(0, 3),
                ),
              ],
            ),
          ),
        ],
      ],
    );
  }

  /// The printable high-contrast white artwork with QR code, business details, and call-to-action
  Widget _buildPrintableStandee({
    required bool isPrintPreview,
    required String bookingUrl,
    required String displayUrl,
    required String appName,
  }) {
    final qrSize = _format == StandeeFormat.deskStandee ? 150.0 : 170.0;
    final business = widget.business;

    return Container(
      color: Colors.white,
      padding: EdgeInsets.symmetric(
        horizontal: 20,
        vertical: _format == StandeeFormat.deskStandee ? 22 : 26,
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          // Business category pill
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
            decoration: BoxDecoration(
              color: const Color(0xFFF1F5F9),
              borderRadius: BorderRadius.circular(6),
              border: Border.all(color: const Color(0xFFE2E8F0)),
            ),
            child: Text(
              business.category.replaceAll('_', ' ').toUpperCase(),
              style: const TextStyle(
                fontSize: 10,
                fontWeight: FontWeight.w700,
                letterSpacing: 1.0,
                color: Color(0xFF475569),
              ),
            ),
          ),
          const SizedBox(height: 10),

          // Business Name
          Text(
            business.name,
            textAlign: TextAlign.center,
            style: const TextStyle(
              fontSize: 18,
              fontWeight: FontWeight.w900,
              color: Color(0xFF0F172A),
              letterSpacing: -0.3,
            ),
          ),
          if (business.address != null && business.address!.isNotEmpty) ...[
            const SizedBox(height: 4),
            Text(
              business.address!,
              textAlign: TextAlign.center,
              style: const TextStyle(fontSize: 11, color: Color(0xFF64748B)),
            ),
          ],
          const SizedBox(height: 14),

          // Decorative divider
          Container(
            width: 48,
            height: 2,
            decoration: BoxDecoration(
              color: NeumorphicColors.tealPrimary,
              borderRadius: BorderRadius.circular(1),
            ),
          ),
          const SizedBox(height: 14),

          // Dynamic Headline
          Text(
            _headline,
            textAlign: TextAlign.center,
            maxLines: 2,
            overflow: TextOverflow.ellipsis,
            style: const TextStyle(
              fontSize: 14,
              fontWeight: FontWeight.w800,
              color: NeumorphicColors.tealPrimary,
              height: 1.25,
            ),
          ),
          const SizedBox(height: 14),

          // QR Code Container
          Container(
            padding: const EdgeInsets.all(10),
            decoration: BoxDecoration(
              color: Colors.white,
              borderRadius: BorderRadius.circular(12),
              border: Border.all(color: const Color(0xFFE2E8F0), width: 1.5),
              boxShadow: [
                BoxShadow(
                  color: Colors.black.withValues(alpha: 0.04),
                  blurRadius: 8,
                  offset: const Offset(0, 2),
                ),
              ],
            ),
            child: Semantics(
              image: true,
              label: 'Storefront booking QR code for ${business.name}',
              child: QrImageView(
                // data: _bookingUrl,
                data: bookingUrl,
                version: QrVersions.auto,
                size: qrSize,
                backgroundColor: Colors.white,
                eyeStyle: const QrEyeStyle(
                  eyeShape: QrEyeShape.square,
                  color: Color(0xFF0F172A),
                ),
                dataModuleStyle: const QrDataModuleStyle(
                  dataModuleShape: QrDataModuleShape.square,
                  color: Color(0xFF0F172A),
                ),
              ),
            ),
          ),
          const SizedBox(height: 12),

          // Instructions
          const FittedBox(
            fit: BoxFit.scaleDown,
            child: Row(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                Icon(
                  Icons.camera_alt_outlined,
                  size: 14,
                  color: Color(0xFF64748B),
                ),
                SizedBox(width: 5),
                Text(
                  'Point camera to scan & book',
                  style: TextStyle(
                    fontSize: 11,
                    fontWeight: FontWeight.w600,
                    color: Color(0xFF334155),
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: 6),
          Text(
            // 'bookit.app/book/${business.id}',
            displayUrl,
            style: const TextStyle(
              fontSize: 10,
              fontFamily: 'monospace',
              /*
              color: Color(0xFF94A3B8),
              */
              // Gene - Dec, 25, 2026: darken standee URL text on white from 2.56:1 to 7.58:1
              color: Color(0xFF475569),
            ),
          ),
          const SizedBox(height: 12),

          // Footer branding
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
            decoration: BoxDecoration(
              color: const Color(0xFFF8FAFC),
              borderRadius: BorderRadius.circular(8),
            ),
            child: FittedBox(
              fit: BoxFit.scaleDown,
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  const Icon(
                    Icons.verified_outlined,
                    size: 12,
                    color: NeumorphicColors.tealPrimary,
                  ),
                  const SizedBox(width: 4),
                  Text(
                    // 'Powered by BookIt',
                    // Gene - Nov, 22, 2026: Dynamic app branding from PlatformConfig
                    'Powered by $appName',
                    style: const TextStyle(
                      fontSize: 9,
                      fontWeight: FontWeight.w600,
                      color: Color(0xFF64748B),
                    ),
                  ),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }
}
