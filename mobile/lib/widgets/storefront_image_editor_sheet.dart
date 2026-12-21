import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:google_fonts/google_fonts.dart';

/// Interactive storefront poster editor allowing providers to pan, zoom,
/// rotate, flip, switch aspect ratio (16:9 banner, 4:3 card, 1:1 square),
/// adjust brightness/contrast, and export a cropped PNG without native plugins.
class StorefrontImageEditorSheet extends StatefulWidget {
  final Uint8List imageBytes;
  final String title;
  final double initialAspectRatio;

  const StorefrontImageEditorSheet({
    super.key,
    required this.imageBytes,
    this.title = 'Adjust & Crop Storefront Poster',
    this.initialAspectRatio = 16 / 9,
  });

  /// Opens the editor as a full-height modal bottom sheet and returns the
  /// cropped PNG bytes, or `null` if the user cancels.
  static Future<Uint8List?> show(
    BuildContext context, {
    required Uint8List imageBytes,
    String title = 'Adjust & Crop Storefront Poster',
    double initialAspectRatio = 16 / 9,
  }) {
    return showModalBottomSheet<Uint8List>(
      context: context,
      isScrollControlled: true,
      enableDrag: false,
      backgroundColor: Colors.transparent,
      builder: (_) => StorefrontImageEditorSheet(
        imageBytes: imageBytes,
        title: title,
        initialAspectRatio: initialAspectRatio,
      ),
    );
  }

  @override
  State<StorefrontImageEditorSheet> createState() =>
      _StorefrontImageEditorSheetState();
}

class _StorefrontImageEditorSheetState
    extends State<StorefrontImageEditorSheet> {
  final GlobalKey _cropKey = GlobalKey();
  final TransformationController _transformCtrl = TransformationController();

  late double _aspectRatio;
  double _zoom = 1.0;
  int _quarterTurns = 0;
  bool _flipHorizontal = false;
  double _brightness = 0.0; // -0.35 .. +0.35
  double _contrast = 1.0; // 0.75 .. 1.40
  bool _isExporting = false;
  bool _syncingZoom = false;

  static const _presets = <({String label, double ratio})>[
    (label: '16:9 Banner', ratio: 16 / 9),
    (label: '4:3 Card', ratio: 4 / 3),
    (label: '1:1 Square', ratio: 1.0),
  ];

  @override
  void initState() {
    super.initState();
    _aspectRatio = widget.initialAspectRatio;
    _transformCtrl.addListener(_onTransformChanged);
  }

  @override
  void dispose() {
    _transformCtrl.removeListener(_onTransformChanged);
    _transformCtrl.dispose();
    super.dispose();
  }

  void _onTransformChanged() {
    if (_syncingZoom) return;
    final currentScale = _transformCtrl.value.getMaxScaleOnAxis().clamp(1.0, 4.0);
    if ((currentScale - _zoom).abs() > 0.02 && mounted) {
      setState(() => _zoom = currentScale);
    }
  }

  void _applyZoom(double value) {
    final nextScale = value.clamp(1.0, 4.0);
    _syncingZoom = true;
    final current = _transformCtrl.value;
    final prevScale = current.getMaxScaleOnAxis();
    final tx = current.getTranslation().x;
    final ty = current.getTranslation().y;
    final ratio = prevScale == 0 ? 1.0 : (nextScale / prevScale);
    _transformCtrl.value = Matrix4.identity()
      ..translate(tx * ratio, ty * ratio)
      ..scale(nextScale);
    _syncingZoom = false;
    setState(() => _zoom = nextScale);
  }

  void _resetAll() {
    _syncingZoom = true;
    _transformCtrl.value = Matrix4.identity();
    _syncingZoom = false;
    setState(() {
      _zoom = 1.0;
      _quarterTurns = 0;
      _flipHorizontal = false;
      _brightness = 0.0;
      _contrast = 1.0;
      _aspectRatio = widget.initialAspectRatio;
    });
  }

  List<double> _buildColorMatrix() {
    final c = _contrast;
    final b = _brightness * 255.0;
    final t = (1.0 - c) * 128.0 + b;
    return <double>[
      c, 0, 0, 0, t,
      0, c, 0, 0, t,
      0, 0, c, 0, t,
      0, 0, 0, 1, 0,
    ];
  }

  Future<void> _exportCroppedPng() async {
    if (_isExporting) return;
    setState(() => _isExporting = true);
    try {
      await WidgetsBinding.instance.endOfFrame;
      final boundary =
          _cropKey.currentContext?.findRenderObject() as RenderRepaintBoundary?;
      if (boundary == null) {
        if (mounted) Navigator.pop(context, widget.imageBytes);
        return;
      }
      final ui.Image image = await boundary.toImage(pixelRatio: 2.5);
      final ByteData? byteData =
          await image.toByteData(format: ui.ImageByteFormat.png);
      image.dispose();
      if (!mounted) return;
      if (byteData != null) {
        Navigator.pop(context, byteData.buffer.asUint8List());
      } else {
        Navigator.pop(context, widget.imageBytes);
      }
    } catch (_) {
      if (mounted) Navigator.pop(context, widget.imageBytes);
    } finally {
      if (mounted) setState(() => _isExporting = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final maxHeight = MediaQuery.of(context).size.height * 0.92;
    return Container(
      constraints: BoxConstraints(maxHeight: maxHeight),
      decoration: const BoxDecoration(
        color: Color(0xFF0B1220),
        borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
      ),
      child: SafeArea(
        top: false,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            // Header
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 14, 12, 10),
              child: Row(
                children: [
                  Expanded(
                    child: Text(
                      widget.title,
                      style: GoogleFonts.poppins(
                        color: Colors.white,
                        fontSize: 15.5,
                        fontWeight: FontWeight.w600,
                      ),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                    ),
                  ),
                  TextButton(
                    onPressed: _isExporting ? null : _resetAll,
                    child: Text(
                      'Reset',
                      style: GoogleFonts.poppins(
                        color: const Color(0xFF93C5FD),
                        fontSize: 12.5,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                  ),
                  IconButton(
                    onPressed: _isExporting ? null : () => Navigator.pop(context),
                    icon: const Icon(Icons.close, color: Colors.white70),
                  ),
                ],
              ),
            ),
            const Divider(height: 1, color: Color(0xFF1E293B)),

            // Crop viewport
            Flexible(
              child: SingleChildScrollView(
                padding: const EdgeInsets.fromLTRB(16, 16, 16, 12),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Text(
                      'Drag to reposition · Pinch or slide to zoom',
                      style: GoogleFonts.poppins(
                        color: const Color(0xFF94A3B8),
                        fontSize: 11.5,
                      ),
                    ),
                    const SizedBox(height: 12),
                    ClipRRect(
                      borderRadius: BorderRadius.circular(14),
                      child: AspectRatio(
                        aspectRatio: _aspectRatio,
                        child: Stack(
                          fit: StackFit.expand,
                          children: [
                            RepaintBoundary(
                              key: _cropKey,
                              child: ColoredBox(
                                color: const Color(0xFF0F172A),
                                child: ClipRect(
                                  child: InteractiveViewer(
                                    transformationController: _transformCtrl,
                                    minScale: 1.0,
                                    maxScale: 4.0,
                                    boundaryMargin: const EdgeInsets.all(260),
                                    child: Center(
                                      child: ColorFiltered(
                                        colorFilter: ColorFilter.matrix(
                                          _buildColorMatrix(),
                                        ),
                                        child: Transform.flip(
                                          flipX: _flipHorizontal,
                                          child: RotatedBox(
                                            quarterTurns: _quarterTurns,
                                            child: Image.memory(
                                              widget.imageBytes,
                                              fit: BoxFit.cover,
                                              width: double.infinity,
                                              height: double.infinity,
                                            ),
                                          ),
                                        ),
                                      ),
                                    ),
                                  ),
                                ),
                              ),
                            ),
                            // Visual rule-of-thirds overlay (excluded from exported PNG)
                            IgnorePointer(
                              child: CustomPaint(
                                painter: _CropGridPainter(),
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                    const SizedBox(height: 16),

                    // Aspect ratio chips & Rotate / Flip controls
                    SingleChildScrollView(
                      scrollDirection: Axis.horizontal,
                      child: Row(
                        children: [
                          for (final preset in _presets) ...[
                            _chipButton(
                              label: preset.label,
                              selected: (_aspectRatio - preset.ratio).abs() < 0.01,
                              onTap: () => setState(() {
                                _aspectRatio = preset.ratio;
                              }),
                            ),
                            const SizedBox(width: 8),
                          ],
                          _iconAction(
                            icon: Icons.rotate_right,
                            label: 'Rotate',
                            onTap: () => setState(
                              () => _quarterTurns = (_quarterTurns + 1) % 4,
                            ),
                          ),
                          const SizedBox(width: 8),
                          _iconAction(
                            icon: Icons.flip,
                            label: 'Flip',
                            selected: _flipHorizontal,
                            onTap: () => setState(
                              () => _flipHorizontal = !_flipHorizontal,
                            ),
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(height: 14),

                    // Adjustment sliders
                    _sliderRow(
                      icon: Icons.zoom_in,
                      label: 'Zoom',
                      valueText: '${_zoom.toStringAsFixed(1)}x',
                      value: _zoom,
                      min: 1.0,
                      max: 4.0,
                      onChanged: _applyZoom,
                    ),
                    _sliderRow(
                      icon: Icons.brightness_6_outlined,
                      label: 'Brightness',
                      valueText: '${(_brightness * 100).round()}',
                      value: _brightness,
                      min: -0.35,
                      max: 0.35,
                      onChanged: (v) => setState(() => _brightness = v),
                    ),
                    _sliderRow(
                      icon: Icons.contrast,
                      label: 'Contrast',
                      valueText: '${(_contrast * 100).round()}%',
                      value: _contrast,
                      min: 0.75,
                      max: 1.40,
                      onChanged: (v) => setState(() => _contrast = v),
                    ),
                  ],
                ),
              ),
            ),

            // Footer buttons
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 8, 16, 16),
              child: Row(
                children: [
                  Expanded(
                    child: OutlinedButton(
                      onPressed:
                          _isExporting ? null : () => Navigator.pop(context),
                      style: OutlinedButton.styleFrom(
                        foregroundColor: Colors.white,
                        side: const BorderSide(color: Color(0xFF334155)),
                        padding: const EdgeInsets.symmetric(vertical: 13),
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(12),
                        ),
                      ),
                      child: Text(
                        'Cancel',
                        style: GoogleFonts.poppins(fontWeight: FontWeight.w600),
                      ),
                    ),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    flex: 2,
                    child: ElevatedButton.icon(
                      onPressed: _isExporting ? null : _exportCroppedPng,
                      icon: _isExporting
                          ? const SizedBox(
                              width: 16,
                              height: 16,
                              child: CircularProgressIndicator(
                                strokeWidth: 2,
                                color: Colors.white,
                              ),
                            )
                          : const Icon(Icons.check, size: 18),
                      label: Text(
                        _isExporting ? 'Applying...' : 'Apply & Save Poster',
                        style: GoogleFonts.poppins(fontWeight: FontWeight.w600),
                      ),
                      style: ElevatedButton.styleFrom(
                        backgroundColor: const Color(0xFF0052CC),
                        foregroundColor: Colors.white,
                        padding: const EdgeInsets.symmetric(vertical: 13),
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(12),
                        ),
                        elevation: 0,
                      ),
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

  Widget _chipButton({
    required String label,
    required bool selected,
    required VoidCallback onTap,
  }) =>
      InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(10),
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 11, vertical: 7),
          decoration: BoxDecoration(
            color: selected
                ? const Color(0xFF0052CC)
                : const Color(0xFF1E293B),
            borderRadius: BorderRadius.circular(10),
            border: Border.all(
              color: selected
                  ? const Color(0xFF60A5FA)
                  : const Color(0xFF334155),
            ),
          ),
          child: Text(
            label,
            style: GoogleFonts.poppins(
              color: Colors.white,
              fontSize: 11.5,
              fontWeight: FontWeight.w600,
            ),
          ),
        ),
      );

  Widget _iconAction({
    required IconData icon,
    required String label,
    bool selected = false,
    required VoidCallback onTap,
  }) =>
      InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(10),
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
          decoration: BoxDecoration(
            color: selected
                ? const Color(0xFF0052CC)
                : const Color(0xFF1E293B),
            borderRadius: BorderRadius.circular(10),
            border: Border.all(
              color: selected
                  ? const Color(0xFF60A5FA)
                  : const Color(0xFF334155),
            ),
          ),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(icon, size: 15, color: Colors.white),
              const SizedBox(width: 4),
              Text(
                label,
                style: GoogleFonts.poppins(
                  color: Colors.white,
                  fontSize: 11.5,
                  fontWeight: FontWeight.w600,
                ),
              ),
            ],
          ),
        ),
      );

  Widget _sliderRow({
    required IconData icon,
    required String label,
    required String valueText,
    required double value,
    required double min,
    required double max,
    required ValueChanged<double> onChanged,
  }) =>
      Row(
        children: [
          Icon(icon, size: 16, color: const Color(0xFF94A3B8)),
          const SizedBox(width: 8),
          SizedBox(
            width: 72,
            child: Text(
              label,
              style: GoogleFonts.poppins(
                color: const Color(0xFFE2E8F0),
                fontSize: 12,
                fontWeight: FontWeight.w500,
              ),
            ),
          ),
          Expanded(
            child: SliderTheme(
              data: SliderTheme.of(context).copyWith(
                activeTrackColor: const Color(0xFF3B82F6),
                inactiveTrackColor: const Color(0xFF334155),
                thumbColor: Colors.white,
                overlayColor: const Color(0xFF3B82F6).withValues(alpha: 0.2),
                trackHeight: 3,
              ),
              child: Slider(
                value: value.clamp(min, max),
                min: min,
                max: max,
                onChanged: onChanged,
              ),
            ),
          ),
          SizedBox(
            width: 42,
            child: Text(
              valueText,
              textAlign: TextAlign.right,
              style: GoogleFonts.poppins(
                color: const Color(0xFF94A3B8),
                fontSize: 11.5,
                fontWeight: FontWeight.w600,
              ),
            ),
          ),
        ],
      );
}

class _CropGridPainter extends CustomPainter {
  @override
  void paint(Canvas canvas, Size size) {
    final borderPaint = Paint()
      ..color = Colors.white.withValues(alpha: 0.75)
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1.5;
    final gridPaint = Paint()
      ..color = Colors.white.withValues(alpha: 0.28)
      ..strokeWidth = 0.8;

    final rect = Offset.zero & size;
    canvas.drawRect(rect.deflate(0.75), borderPaint);

    // Rule of thirds lines
    final thirdW = size.width / 3;
    final thirdH = size.height / 3;
    canvas.drawLine(Offset(thirdW, 0), Offset(thirdW, size.height), gridPaint);
    canvas.drawLine(
      Offset(thirdW * 2, 0),
      Offset(thirdW * 2, size.height),
      gridPaint,
    );
    canvas.drawLine(Offset(0, thirdH), Offset(size.width, thirdH), gridPaint);
    canvas.drawLine(
      Offset(0, thirdH * 2),
      Offset(size.width, thirdH * 2),
      gridPaint,
    );
  }

  @override
  bool shouldRepaint(covariant CustomPainter oldDelegate) => false;
}
