import 'dart:convert';
import 'dart:typed_data';
import 'package:flutter/material.dart';
import 'package:http/http.dart' as http;
import 'package:image_picker/image_picker.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../widgets/storefront_image_editor_sheet.dart';

class ImageUploadService {
  static final _picker = ImagePicker();

  /// Picks an image file and returns its raw bytes, or null if cancelled.
  static Future<Uint8List?> pickImageBytes({
    ImageSource source = ImageSource.gallery,
    int maxWidth = 1600,
    int maxHeight = 1600,
    int imageQuality = 90,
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
      return bytes.isEmpty ? null : bytes;
    } catch (e) {
      debugPrint('Error picking image bytes: $e');
      return null;
    }
  }

  /// Uploads raw image bytes to Supabase Storage ('logos') or falls back to a Data URI.
  static Future<String?> uploadImageBytes(
    Uint8List bytes, {
    String extension = 'png',
  }) async {
    if (bytes.isEmpty) return null;
    final normExt = extension.toLowerCase().replaceAll('.', '');
    final safeExt = (normExt == 'jpg' || normExt == 'jpeg') ? 'jpg' : 'png';
    final mimeType = safeExt == 'jpg' ? 'image/jpeg' : 'image/png';

    try {
      final client = Supabase.instance.client;
      final fileName = 'prov_${DateTime.now().millisecondsSinceEpoch}.$safeExt';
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

    return 'data:$mimeType;base64,${base64Encode(bytes)}';
  }

  /// Loads raw bytes from either a base64 Data URI or a remote image URL.
  static Future<Uint8List?> resolveBytesFromUrlOrDataUri(
    String urlOrBase64,
  ) async {
    final clean = urlOrBase64.trim().replaceAll('#fit=contain', '');
    if (clean.isEmpty) return null;
    if (clean.startsWith('data:image')) {
      try {
        return base64Decode(clean.split(',').last);
      } catch (_) {
        return null;
      }
    }
    try {
      final res =
          await http.get(Uri.parse(clean)).timeout(const Duration(seconds: 12));
      if (res.statusCode >= 200 &&
          res.statusCode < 300 &&
          res.bodyBytes.isNotEmpty) {
        return res.bodyBytes;
      }
    } catch (e) {
      debugPrint('Error loading image bytes for editing: $e');
    }
    return null;
  }

  /// Picks an image, opens the interactive adjust & crop editor, and uploads the result.
  static Future<String?> pickEditAndUploadStorefrontImage(
    BuildContext context, {
    ImageSource source = ImageSource.gallery,
  }) async {
    final picked = await pickImageBytes(source: source);
    if (picked == null || !context.mounted) return null;
    final edited = await StorefrontImageEditorSheet.show(
      context,
      imageBytes: picked,
    );
    if (edited == null) return null;
    return uploadImageBytes(edited, extension: 'png');
  }

  /// Opens the interactive adjust & crop editor on an existing poster URL or Data URI.
  static Future<String?> editExistingStorefrontImage(
    BuildContext context,
    String urlOrBase64,
  ) async {
    final existingBytes = await resolveBytesFromUrlOrDataUri(urlOrBase64);
    if (existingBytes == null || !context.mounted) return null;
    final edited = await StorefrontImageEditorSheet.show(
      context,
      imageBytes: existingBytes,
    );
    if (edited == null) return null;
    return uploadImageBytes(edited, extension: 'png');
  }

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

      final ext = file.path.split('.').last.toLowerCase();
      return uploadImageBytes(bytes, extension: ext);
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

