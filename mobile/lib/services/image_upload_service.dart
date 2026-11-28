import 'dart:convert';
import 'package:flutter/material.dart';
import 'package:image_picker/image_picker.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

class ImageUploadService {
  static final _picker = ImagePicker();

  /// Picks an image from gallery, compresses it, and returns either a Supabase public URL or a base64 Data URI.
  static Future<String?> pickAndUploadImage({
    ImageSource source = ImageSource.gallery,
    int maxWidth = 1200,
    int maxHeight = 1200,
    int imageQuality = 85,
  }) async {
    try {
      final XFile? file = await _picker.pickImage(
        source: source,
        maxWidth: maxWidth.toDouble(),
        maxHeight: maxHeight.toDouble(),
        imageQuality: imageQuality,
      );
      if (file == null) return null;

      final bytes = await file.readAsBytes();
      if (bytes.isEmpty) return null;

      // 1. Try uploading to Supabase Storage bucket 'logos'
      try {
        final client = Supabase.instance.client;
        final ext = file.path.split('.').last.toLowerCase();
        final mimeType = (ext == 'png') ? 'image/png' : 'image/jpeg';
        final fileName = 'prov_${DateTime.now().millisecondsSinceEpoch}_${file.name.replaceAll(RegExp(r'[^a-zA-Z0-9._-]'), '_')}';
        await client.storage.from('logos').uploadBinary(
          fileName,
          bytes,
          fileOptions: FileOptions(contentType: mimeType, upsert: true),
        );
        final url = client.storage.from('logos').getPublicUrl(fileName);
        if (url.isNotEmpty) return url;
      } catch (_) {
        // Fallback to Base64 Data URI if storage bucket is unavailable
      }

      // 2. Base64 Data URL (stored directly in DB logo_url)
      final base64Str = base64Encode(bytes);
      final mime = (file.path.toLowerCase().endsWith('.png')) ? 'image/png' : 'image/jpeg';
      return 'data:$mime;base64,$base64Str';
    } catch (e) {
      debugPrint('Error picking image: $e');
      return null;
    }
  }

  /// Builds an image widget supporting Network URLs, Base64 data URIs, and fallback widgets.
  static Widget buildImage(
    String? urlOrBase64, {
    BoxFit fit = BoxFit.cover,
    double? width,
    double? height,
    Widget? fallback,
    Widget Function(BuildContext, Object, StackTrace?)? errorBuilder,
    Widget Function(BuildContext, Widget, ImageChunkEvent?)? loadingBuilder,
  }) {
    if (urlOrBase64 == null || urlOrBase64.trim().isEmpty) {
      return fallback ?? const SizedBox.shrink();
    }
    final clean = urlOrBase64.trim();
    if (clean.startsWith('data:image')) {
      try {
        final b64 = clean.split(',').last;
        final bytes = base64Decode(b64);
        return Image.memory(
          bytes,
          fit: fit,
          width: width,
          height: height,
          errorBuilder: errorBuilder ?? (_, __, ___) => fallback ?? const SizedBox.shrink(),
        );
      } catch (_) {
        return fallback ?? const SizedBox.shrink();
      }
    }

    return Image.network(
      clean,
      fit: fit,
      width: width,
      height: height,
      errorBuilder: errorBuilder ?? (_, __, ___) => fallback ?? const SizedBox.shrink(),
      loadingBuilder: loadingBuilder,
    );
  }

  /// Returns an ImageProvider supporting both Network and Memory (Base64) images.
  static ImageProvider? getImageProvider(String? urlOrBase64) {
    if (urlOrBase64 == null || urlOrBase64.trim().isEmpty) return null;
    final clean = urlOrBase64.trim();
    if (clean.startsWith('data:image')) {
      try {
        final b64 = clean.split(',').last;
        return MemoryImage(base64Decode(b64));
      } catch (_) {
        return null;
      }
    }
    return NetworkImage(clean);
  }
}

