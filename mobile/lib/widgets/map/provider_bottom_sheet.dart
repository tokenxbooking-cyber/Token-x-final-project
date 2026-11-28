// lib/widgets/map/provider_bottom_sheet.dart
//
// Bottom sheet shown when user taps a provider marker on the map.
// Uses TokenX design language exactly.

import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';
import '../../models/provider_model.dart';
import '../../services/location_service.dart';
import '../../services/map_config.dart';

class ProviderBottomSheet extends StatelessWidget {
  final ProviderModel provider;
  final LatLng? userLocation;
  final VoidCallback? onGetToken;
  final VoidCallback? onDirections;

  const ProviderBottomSheet({
    super.key,
    required this.provider,
    this.userLocation,
    this.onGetToken,
    this.onDirections,
  });

  static void show(
    BuildContext context,
    ProviderModel provider, {
    LatLng? userLocation,
    VoidCallback? onGetToken,
    VoidCallback? onDirections,
  }) {
    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (_) => ProviderBottomSheet(
        provider: provider,
        userLocation: userLocation,
        onGetToken: onGetToken,
        onDirections: onDirections,
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final distanceStr = _computeDistance();
    final tokenStatus = _tokenStatus();

    return Container(
      decoration: const BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          // ── Handle ─────────────────────────────────────────────────────
          const SizedBox(height: 12),
          Container(
            width: 40,
            height: 4,
            decoration: BoxDecoration(
              color: const Color(0xFFE4E2E1),
              borderRadius: BorderRadius.circular(2),
            ),
          ),
          const SizedBox(height: 16),

          // ── Content ────────────────────────────────────────────────────
          Padding(
            padding: const EdgeInsets.fromLTRB(20, 0, 20, 24),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                // Header row
                Row(
                  children: [
                    // Provider type icon matching map category marker color
                    Builder(
                      builder: (_) {
                        final catStyle = categoryStyleFor(provider.category);
                        return Container(
                          width: 52,
                          height: 52,
                          decoration: BoxDecoration(
                            color: catStyle.color.withValues(alpha: 0.14),
                            shape: BoxShape.circle,
                          ),
                          child: Icon(
                            catStyle.icon,
                            color: catStyle.color,
                            size: 26,
                          ),
                        );
                      },
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          // Name + Verified badge
                          Row(
                            children: [
                              Flexible(
                                child: Text(
                                  provider.businessName,
                                  style: GoogleFonts.poppins(
                                    fontSize: 17,
                                    fontWeight: FontWeight.w700,
                                    color: const Color(0xFF1B1C1C),
                                  ),
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                ),
                              ),
                              if (provider.isVerified) ...[
                                const SizedBox(width: 6),
                                const Icon(
                                  Icons.verified,
                                  size: 16,
                                  color: Color(0xFF0052CC),
                                ),
                              ],
                            ],
                          ),
                          const SizedBox(height: 2),
                          Text(
                            provider.category,
                            style: GoogleFonts.poppins(
                              fontSize: 12,
                              color: const Color(0xFF737685),
                            ),
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 16),

                // ── Stats Row ─────────────────────────────────────────────
                Row(
                  children: [
                    _stat(Icons.star, '${provider.rating.toStringAsFixed(1)}',
                        const Color(0xFFFFB800)),
                    const SizedBox(width: 16),
                    if (distanceStr != null)
                      _stat(Icons.location_on_outlined, distanceStr,
                          const Color(0xFF737685)),
                    const Spacer(),
                    // Token status chip
                    Container(
                      padding: const EdgeInsets.symmetric(
                          horizontal: 10, vertical: 4),
                      decoration: BoxDecoration(
                        color: tokenStatus.$2,
                        borderRadius: BorderRadius.circular(20),
                      ),
                      child: Text(
                        tokenStatus.$1,
                        style: GoogleFonts.poppins(
                          fontSize: 11,
                          fontWeight: FontWeight.w600,
                          color: tokenStatus.$3,
                        ),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 16),
                const Divider(color: Color(0xFFF0EDED), height: 1),
                const SizedBox(height: 16),

                // ── Token info ────────────────────────────────────────────
                Row(
                  children: [
                    Expanded(
                      child: _infoTile(
                        'Current Token',
                        '#${provider.currentToken}',
                        Icons.confirmation_number_outlined,
                      ),
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: _infoTile(
                        'Est. Wait',
                        provider.estimatedWaitMinutes > 0
                            ? '${provider.estimatedWaitMinutes} min'
                            : 'No wait',
                        Icons.schedule,
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 20),

                // ── Action Buttons ────────────────────────────────────────
                Row(
                  children: [
                    Expanded(
                      child: SizedBox(
                        height: 48,
                        child: ElevatedButton(
                          onPressed: () {
                            Navigator.pop(context);
                            onGetToken?.call();
                          },
                          style: ElevatedButton.styleFrom(
                            backgroundColor: const Color(0xFF0052CC),
                            foregroundColor: Colors.white,
                            shape: RoundedRectangleBorder(
                                borderRadius: BorderRadius.circular(12)),
                            elevation: 0,
                          ),
                          child: Text(
                            'Get Token',
                            style: GoogleFonts.poppins(
                                fontWeight: FontWeight.w600),
                          ),
                        ),
                      ),
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: SizedBox(
                        height: 48,
                        child: OutlinedButton.icon(
                          onPressed: () {
                            Navigator.pop(context);
                            onDirections?.call();
                          },
                          icon: const Icon(Icons.directions, size: 18),
                          label: Text(
                            'Directions',
                            style: GoogleFonts.poppins(
                                fontWeight: FontWeight.w600),
                          ),
                          style: OutlinedButton.styleFrom(
                            foregroundColor: const Color(0xFF0052CC),
                            side: const BorderSide(color: Color(0xFF0052CC)),
                            shape: RoundedRectangleBorder(
                                borderRadius: BorderRadius.circular(12)),
                          ),
                        ),
                      ),
                    ),
                  ],
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _stat(IconData icon, String text, Color color) => Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(icon, size: 14, color: color),
          const SizedBox(width: 4),
          Text(
            text,
            style: GoogleFonts.poppins(
              fontSize: 13,
              color: const Color(0xFF434654),
            ),
          ),
        ],
      );

  Widget _infoTile(String label, String value, IconData icon) => Container(
        padding: const EdgeInsets.all(12),
        decoration: BoxDecoration(
          color: const Color(0xFFF4F6FA),
          borderRadius: BorderRadius.circular(12),
        ),
        child: Row(
          children: [
            Icon(icon, size: 18, color: const Color(0xFF0052CC)),
            const SizedBox(width: 8),
            Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(label,
                    style: GoogleFonts.poppins(
                        fontSize: 10, color: const Color(0xFF737685))),
                Text(value,
                    style: GoogleFonts.poppins(
                        fontSize: 14,
                        fontWeight: FontWeight.w700,
                        color: const Color(0xFF1B1C1C))),
              ],
            ),
          ],
        ),
      );

  /// Returns (label, bgColor, textColor)
  (String, Color, Color) _tokenStatus() {
    if (!provider.isOpen) {
      return ('Closed', const Color(0xFFF0EDED), const Color(0xFF737685));
    }
    if (!provider.tokensAvailable) {
      return ('Tokens Full', const Color(0xFFFFDAD6), const Color(0xFF93000A));
    }
    if (provider.estimatedWaitMinutes > 30) {
      return ('Limited', const Color(0xFFFEF3C7), const Color(0xFF92400E));
    }
    return (
      'Tokens Available',
      const Color(0xFFDCFCE7),
      const Color(0xFF166534)
    );
  }

  String? _computeDistance() {
    if (userLocation == null ||
        provider.latitude == null ||
        provider.longitude == null) return null;
    final from = userLocation!;
    final to = LatLng(provider.latitude!, provider.longitude!);
    final km = haversineKm(from, to);
    return formatDistance(km);
  }
}
