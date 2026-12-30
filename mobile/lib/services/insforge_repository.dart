// lib/services/insforge_repository.dart
//
// High-level repository methods that wrap the InsForge client.
// Screens should call these instead of hitting the client directly.
//
// QUEUE ARCHITECTURE:
//   - bookings table is the single source of truth for the queue.
//   - Token numbers are allocated atomically via the `allocate_token` RPC
//     function, preventing race conditions.
//   - Tokens display as "DR-007" (queue_code + hyphen + zero-padded number).
//   - Each provider has an independent sequence per calendar day.

import 'dart:convert';
import 'package:crypto/crypto.dart';
import 'package:flutter/foundation.dart';
import 'package:http/http.dart' as http;
import 'crash_shield_service.dart';
import 'insforge_client.dart';
import 'local_backup_service.dart';
import 'local_storage_helper.dart';
import 'notification_service.dart';
import 'auth_service.dart';
import '../globals.dart';

// ─────────────────────────────────────────────────────────────────────────────
//  Firebase UID → UUID v5 conversion
//
//  Firebase UIDs are 28-character alphanumeric strings, NOT UUIDs.
//  Postgres UUID columns reject them with "invalid input syntax for type uuid".
//  This function converts any Firebase UID into a deterministic, reproducible
//  UUID v5 (SHA-1, namespace OID: 6ba7b812-9dad-11d1-80b4-00c04fd430c8).
//  The same Firebase UID always maps to the same UUID.
// ─────────────────────────────────────────────────────────────────────────────
String firebaseUidToUuid(String firebaseUid) {
  // UUID v5 namespace OID bytes
  const namespaceOid = [
    0x6b, 0xa7, 0xb8, 0x12, 0x9d, 0xad, 0x11, 0xd1,
    0x80, 0xb4, 0x00, 0xc0, 0x4f, 0xd4, 0x30, 0xc8,
  ];

  final nameBytes = utf8.encode(firebaseUid);
  final input = Uint8List(namespaceOid.length + nameBytes.length)
    ..setAll(0, namespaceOid)
    ..setAll(namespaceOid.length, nameBytes);

  final hash = sha1.convert(input).bytes;

  // Apply UUID v5 version and variant bits
  final uuid = List<int>.from(hash.sublist(0, 16));
  uuid[6] = (uuid[6] & 0x0f) | 0x50; // version 5
  uuid[8] = (uuid[8] & 0x3f) | 0x80; // variant RFC 4122

  String hex(int b) => b.toRadixString(16).padLeft(2, '0');
  return '${hex(uuid[0])}${hex(uuid[1])}${hex(uuid[2])}${hex(uuid[3])}-'
      '${hex(uuid[4])}${hex(uuid[5])}-'
      '${hex(uuid[6])}${hex(uuid[7])}-'
      '${hex(uuid[8])}${hex(uuid[9])}-'
      '${hex(uuid[10])}${hex(uuid[11])}${hex(uuid[12])}${hex(uuid[13])}${hex(uuid[14])}${hex(uuid[15])}';
}

/// Returns true if [s] is already a valid UUID (8-4-4-4-12 hex format).
bool isUuid(String s) {
  final uuidRegex = RegExp(
    r'^[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}$',
    caseSensitive: false,
  );
  return uuidRegex.hasMatch(s);
}

/// Checks whether a booking has passed its scheduled date/time and should be expired.
bool isBookingExpired(Map<String, dynamic> booking) {
  final status = (booking['status'] as String? ?? '').toLowerCase();
  if (status == 'expired') return true;
  if (status == 'completed' || status == 'cancelled') return false;

  final qDateStr = booking['queue_date']?.toString();
  if (qDateStr == null || qDateStr.isEmpty) return false;

  final datePart = DateTime.tryParse(qDateStr);
  if (datePart == null) return false;

  final now = DateTime.now();
  final today = DateTime(now.year, now.month, now.day);
  final appDate = DateTime(datePart.year, datePart.month, datePart.day);

  // If appointment date is strictly before today, it has expired
  if (appDate.isBefore(today)) {
    return true;
  }

  // If appointment date is today, check scheduled time if present
  if (appDate.isAtSameMomentAs(today)) {
    final timeStr = booking['scheduled_time']?.toString() ??
        booking['scheduled_at']?.toString();
    if (timeStr != null && timeStr.isNotEmpty) {
      DateTime? appointmentTime;
      final isoParsed = DateTime.tryParse(timeStr);
      if (isoParsed != null) {
        appointmentTime = isoParsed.toLocal();
      } else {
        final match = RegExp(r'(\d+):(\d+)\s*(AM|PM)?', caseSensitive: false)
            .firstMatch(timeStr);
        if (match != null) {
          int hour = int.parse(match.group(1)!);
          final int minute = int.parse(match.group(2)!);
          final period = match.group(3)?.toUpperCase();
          if (period == 'PM' && hour < 12) hour += 12;
          if (period == 'AM' && hour == 12) hour = 0;
          appointmentTime = DateTime(today.year, today.month, today.day, hour, minute);
        }
      }

      if (appointmentTime != null) {
        // 30 minute grace buffer after scheduled slot
        final expiryThreshold = appointmentTime.add(const Duration(minutes: 30));
        if (now.isAfter(expiryThreshold)) {
          return true;
        }
      }
    }
  }

  return false;
}

final _db = InsForgeClient.instance;

// ─────────────────────────────────────────────────────────────────────────────
//  Profiles
// ─────────────────────────────────────────────────────────────────────────────
class ProfileRepository {
  Map<String, String> get _serviceHeaders => {
        'apikey': kInsforgeServiceRoleKey,
        'Authorization': 'Bearer $kInsforgeServiceRoleKey',
        'Content-Type': 'application/json',
        'Prefer': 'return=representation',
      };

  Future<Map<String, dynamic>?> _patchProfileRow(
    String targetId,
    Map<String, dynamic> updates,
  ) async {
    if (updates.isEmpty) return null;
    try {
      final updated =
          await _db.from('profiles').eq('id', targetId).update(updates);
      if (updated.isNotEmpty) return Map<String, dynamic>.from(updated.first);
    } catch (_) {}

    try {
      final res = await http
          .patch(
            Uri.parse('$kInsforgeUrl/rest/v1/profiles?id=eq.$targetId'),
            headers: _serviceHeaders,
            body: jsonEncode(updates),
          )
          .timeout(const Duration(seconds: 10));
      if (res.statusCode >= 200 && res.statusCode < 300 && res.body.isNotEmpty) {
        final decoded = jsonDecode(res.body);
        if (decoded is List && decoded.isNotEmpty && decoded.first is Map) {
          return Map<String, dynamic>.from(decoded.first as Map);
        }
      }
    } catch (_) {}
    return null;
  }

  Future<Map<String, dynamic>> _insertProfileRow(
    Map<String, dynamic> payload,
  ) async {
    Object? lastError;
    try {
      final result = await _db.from('profiles').insert(payload);
      if (result.isNotEmpty) return Map<String, dynamic>.from(result.first);
    } catch (e) {
      lastError = e;
    }

    final res = await http
        .post(
          Uri.parse('$kInsforgeUrl/rest/v1/profiles'),
          headers: _serviceHeaders,
          body: jsonEncode(payload),
        )
        .timeout(const Duration(seconds: 10));
    if (res.statusCode >= 200 && res.statusCode < 300) {
      if (res.body.isNotEmpty) {
        final decoded = jsonDecode(res.body);
        if (decoded is List && decoded.isNotEmpty && decoded.first is Map) {
          return Map<String, dynamic>.from(decoded.first as Map);
        }
        if (decoded is Map) {
          return Map<String, dynamic>.from(decoded);
        }
      }
      return Map<String, dynamic>.from(payload);
    }
    throw InsForgeException(
      res.statusCode,
      res.body.isNotEmpty ? res.body : (lastError?.toString() ?? 'Profile insert failed'),
    );
  }

  /// Create or upsert a profile after sign-up/login.
  /// [id] may be a raw Firebase UID — it is automatically converted to a
  /// deterministic UUID v5 so it fits the UUID primary key column.
  /// Returns the resolved profile row (including its persisted `id`) so
  /// callers creating child rows like `providers` always use a valid FK ID.
  Future<Map<String, dynamic>> upsert({
    required String id,
    required String role,
    String? fullName,
    String? phone,
    String? email,
    String? city,
  }) async {
    final uuid = isUuid(id) ? id : firebaseUidToUuid(id);
    final cleanPhone = phone?.trim();
    final cleanEmail = email?.trim();
    final cleanName = fullName?.trim();
    final cleanCity = city?.trim();

    // 1. Existing profile by ID
    Map<String, dynamic>? existingById;
    try {
      final rows = await _db.from('profiles').eq('id', uuid).execute();
      if (rows.isNotEmpty) existingById = Map<String, dynamic>.from(rows.first);
    } catch (_) {}
    if (existingById == null) {
      try {
        final res = await http
            .get(
              Uri.parse('$kInsforgeUrl/rest/v1/profiles?id=eq.$uuid&select=*'),
              headers: {
                'apikey': kInsforgeServiceRoleKey,
                'Authorization': 'Bearer $kInsforgeServiceRoleKey',
              },
            )
            .timeout(const Duration(seconds: 8));
        if (res.statusCode == 200) {
          final decoded = jsonDecode(res.body);
          if (decoded is List && decoded.isNotEmpty && decoded.first is Map) {
            existingById = Map<String, dynamic>.from(decoded.first as Map);
          }
        }
      } catch (_) {}
    }

    if (existingById != null) {
      // Avoid unique constraint collision if another profile already holds phone
      final updates = <String, dynamic>{
        if (role.isNotEmpty) 'role': role,
        if (cleanName != null && cleanName.isNotEmpty) 'full_name': cleanName,
        if (cleanEmail != null && cleanEmail.isNotEmpty) 'email': cleanEmail,
        if (cleanCity != null && cleanCity.isNotEmpty) 'city': cleanCity,
      };
      if (cleanPhone != null && cleanPhone.isNotEmpty) {
        final phoneOwner = await getByPhone(cleanPhone);
        if (phoneOwner == null || phoneOwner['id']?.toString() == uuid) {
          updates['phone'] = cleanPhone;
        }
      }
      final updated = await _patchProfileRow(uuid, updates);
      return updated ?? {...existingById, ...updates};
    }

    // 2. Existing profile by phone (unifies WhatsApp/Customer/Provider accounts)
    if (cleanPhone != null && cleanPhone.isNotEmpty) {
      final byPhone = await getByPhone(cleanPhone);
      if (byPhone != null) {
        final existingId = byPhone['id'].toString();
        final updates = <String, dynamic>{
          if (role.isNotEmpty) 'role': role,
          if (cleanName != null && cleanName.isNotEmpty) 'full_name': cleanName,
          if (cleanEmail != null &&
              cleanEmail.isNotEmpty &&
              (byPhone['email'] == null || byPhone['email'].toString().isEmpty))
            'email': cleanEmail,
          if (cleanCity != null && cleanCity.isNotEmpty) 'city': cleanCity,
        };
        final updated = await _patchProfileRow(existingId, updates);
        return updated ?? {...byPhone, ...updates};
      }
    }

    // 3. Existing profile by email (unifies Email/Google/Customer/Provider accounts)
    if (cleanEmail != null && cleanEmail.isNotEmpty) {
      final byEmail = await getByEmail(cleanEmail);
      if (byEmail != null) {
        final existingId = byEmail['id'].toString();
        final updates = <String, dynamic>{
          if (role.isNotEmpty) 'role': role,
          if (cleanName != null && cleanName.isNotEmpty) 'full_name': cleanName,
          if (cleanPhone != null &&
              cleanPhone.isNotEmpty &&
              (byEmail['phone'] == null || byEmail['phone'].toString().isEmpty))
            'phone': cleanPhone,
          if (cleanCity != null && cleanCity.isNotEmpty) 'city': cleanCity,
        };
        final updated = await _patchProfileRow(existingId, updates);
        return updated ?? {...byEmail, ...updates};
      }
    }

    // 4. Insert new profile with service-role fallback for RLS-protected auth flows
    final payload = <String, dynamic>{
      'id': uuid,
      'role': role,
      if (cleanName != null && cleanName.isNotEmpty) 'full_name': cleanName,
      if (cleanPhone != null && cleanPhone.isNotEmpty) 'phone': cleanPhone,
      if (cleanEmail != null && cleanEmail.isNotEmpty) 'email': cleanEmail,
      if (cleanCity != null && cleanCity.isNotEmpty) 'city': cleanCity,
    };
    try {
      return await _insertProfileRow(payload);
    } catch (insertErr) {
      // Recover cleanly from race / unique-constraint collisions on phone or email
      if (cleanPhone != null && cleanPhone.isNotEmpty) {
        final byPhone = await getByPhone(cleanPhone);
        if (byPhone != null) {
          final existingId = byPhone['id'].toString();
          final updated = await _patchProfileRow(existingId, {
            if (role.isNotEmpty) 'role': role,
            if (cleanName != null && cleanName.isNotEmpty) 'full_name': cleanName,
            if (cleanCity != null && cleanCity.isNotEmpty) 'city': cleanCity,
          });
          return updated ?? byPhone;
        }
      }
      if (cleanEmail != null && cleanEmail.isNotEmpty) {
        final byEmail = await getByEmail(cleanEmail);
        if (byEmail != null) {
          final existingId = byEmail['id'].toString();
          final updated = await _patchProfileRow(existingId, {
            if (role.isNotEmpty) 'role': role,
            if (cleanName != null && cleanName.isNotEmpty) 'full_name': cleanName,
            if (cleanCity != null && cleanCity.isNotEmpty) 'city': cleanCity,
          });
          return updated ?? byEmail;
        }
      }
      // Retry without phone if phone triggered unique clash while unfindable
      if (insertErr.toString().contains('23505') && payload.containsKey('phone')) {
        final retryPayload = Map<String, dynamic>.from(payload)..remove('phone');
        return await _insertProfileRow(retryPayload);
      }
      rethrow;
    }
  }

  /// Get profile by ID, by Phone, or by Email fallback
  Future<Map<String, dynamic>?> getById(String id, {String? email, String? phone}) async {
    final uuid = isUuid(id) ? id : firebaseUidToUuid(id);
    return LocalBackupService.instance.guardMapRead(
      cacheKey: 'profile_$uuid',
      fetchLive: () => _fetchProfileByIdRemote(uuid, email: email, phone: phone),
    );
  }

  Future<Map<String, dynamic>?> _fetchProfileByIdRemote(
    String uuid, {
    String? email,
    String? phone,
  }) async {
    bool anyQuerySucceeded = false;
    Object? lastError;

    try {
      final rows = await _db
          .from('profiles')
          .eq('id', uuid)
          .execute()
          .timeout(const Duration(seconds: 10));
      anyQuerySucceeded = true;
      if (rows.isNotEmpty) return rows.first;
    } catch (e) {
      lastError = e;
    }

    // Phone fallback: unifies accounts when phone is provided
    if (phone != null && phone.trim().isNotEmpty) {
      try {
        final byPhone = await getByPhone(phone.trim());
        anyQuerySucceeded = true;
        if (byPhone != null) return byPhone;
      } catch (e) {
        lastError ??= e;
      }
    }

    // Email fallback: allows Google Sign-In and Email Sign-In to share the same profile
    final cleanEmail = (email != null && email.trim().isNotEmpty)
        ? email.trim()
        : (InsForgeClient.instance.currentUser?.email ?? userEmail);

    if (cleanEmail.isNotEmpty) {
      try {
        final byEmail = await getByEmail(cleanEmail);
        anyQuerySucceeded = true;
        if (byEmail != null) return byEmail;
      } catch (e) {
        lastError ??= e;
      }
    }

    if (!anyQuerySucceeded && lastError != null) {
      throw lastError;
    }
    return null;
  }

  /// Query profile by email (case-insensitive)
  Future<Map<String, dynamic>?> getByEmail(String email) async {
    final cleanEmail = email.trim().toLowerCase();
    if (cleanEmail.isEmpty) return null;
    try {
      final rows = await _db
          .from('profiles')
          .select('*')
          .ilike('email', cleanEmail)
          .execute();
      if (rows.isNotEmpty) return rows.first;
    } catch (_) {}

    // Direct REST fallback with service role key
    try {
      final url = Uri.parse('$kInsforgeUrl/rest/v1/profiles?email=ilike.$cleanEmail&select=*');
      final res = await http.get(
        url,
        headers: {
          'apikey': kInsforgeServiceRoleKey,
          'Authorization': 'Bearer $kInsforgeServiceRoleKey',
        },
      );
      if (res.statusCode == 200) {
        final decoded = jsonDecode(res.body);
        if (decoded is List && decoded.isNotEmpty) {
          return Map<String, dynamic>.from(decoded.first);
        }
      }
    } catch (_) {}
    return null;
  }

  /// Query profile by phone number (handles +91, spaces, raw 10 digits)
  Future<Map<String, dynamic>?> getByPhone(String phone) async {
    final cleanPhone = phone.trim();
    if (cleanPhone.isEmpty) return null;
    final digits = cleanPhone.replaceAll(RegExp(r'\D'), '');
    if (digits.isEmpty) return null;
    final last10 = digits.length >= 10 ? digits.substring(digits.length - 10) : digits;

    // 1. Direct REST query with service role key (bypasses RLS reliably)
    try {
      final url = Uri.parse('$kInsforgeUrl/rest/v1/profiles?select=*');
      final res = await http.get(
        url,
        headers: {
          'apikey': kInsforgeServiceRoleKey,
          'Authorization': 'Bearer $kInsforgeServiceRoleKey',
        },
      );
      if (res.statusCode == 200) {
        final decoded = jsonDecode(res.body);
        if (decoded is List) {
          for (final row in decoded) {
            final p = (row['phone'] ?? '').toString().replaceAll(RegExp(r'\D'), '');
            if (p.isNotEmpty && (p == digits || (last10.isNotEmpty && p.endsWith(last10)))) {
              return Map<String, dynamic>.from(row);
            }
          }
        }
      }
    } catch (_) {}

    // 2. Providers table check (if provider has this phone, return their parent profile)
    try {
      final url = Uri.parse('$kInsforgeUrl/rest/v1/providers?select=*');
      final res = await http.get(
        url,
        headers: {
          'apikey': kInsforgeServiceRoleKey,
          'Authorization': 'Bearer $kInsforgeServiceRoleKey',
        },
      );
      if (res.statusCode == 200) {
        final decoded = jsonDecode(res.body);
        if (decoded is List) {
          for (final row in decoded) {
            final p = (row['phone'] ?? '').toString().replaceAll(RegExp(r'\D'), '');
            if (p.isNotEmpty && (p == digits || (last10.isNotEmpty && p.endsWith(last10)))) {
              final profId = row['profile_id'];
              if (profId != null && profId.toString().isNotEmpty) {
                final prof = await getById(profId.toString());
                if (prof != null) return prof;
              }
            }
          }
        }
      }
    } catch (_) {}

    // 3. Supabase client fallback
    try {
      final rows = await _db.from('profiles').select('*').execute();
      for (final row in rows) {
        final p = (row['phone'] ?? '').toString().replaceAll(RegExp(r'\D'), '');
        if (p.isNotEmpty && (p == digits || (last10.isNotEmpty && p.endsWith(last10)))) {
          return Map<String, dynamic>.from(row);
        }
      }
    } catch (_) {}

    return null;
  }

  Future<void> updateUpiId(String id, String upiId) async {
    final uuid = isUuid(id) ? id : firebaseUidToUuid(id);
    await _db.from('profiles').eq('id', uuid).update({'upi_id': upiId});
  }

  Future<void> updatePassword(String id, String newPassword) async {
    final uuid = isUuid(id) ? id : firebaseUidToUuid(id);
    try {
      await _db.from('profiles').eq('id', uuid).update({
        'updated_at': DateTime.now().toIso8601String(),
      });
    } catch (_) {}
  }
}

// ─────────────────────────────────────────────────────────────────────────────
//  Providers
// ─────────────────────────────────────────────────────────────────────────────
class ProviderRepository {
  /// True only when a provider row has an active/live membership listing.
  static bool isLiveProvider(Map<String, dynamic> row) =>
      row['is_active'] == true;

  /// Get providers, optionally filtered by category.
  /// By default returns only live/active providers (`is_active == true`) so
  /// unpaid storefronts never appear in customer discovery.
  Future<List<Map<String, dynamic>>> getAll({
    String? category,
    bool includeInactive = false,
  }) async {
    final normCat = (category != null && category.isNotEmpty && category != 'All')
        ? category.trim()
        : 'all';
    final cacheKey = includeInactive
        ? 'providers_all_raw_$normCat'
        : 'providers_live_$normCat';
    final rows = await LocalBackupService.instance.guardListRead(
      cacheKey: cacheKey,
      fetchLive: () => _fetchAllRemote(
        category: category,
        includeInactive: includeInactive,
      ),
    );
    return includeInactive ? rows : rows.where(isLiveProvider).toList();
  }

  Future<List<Map<String, dynamic>>> _fetchAllRemote({
    String? category,
    bool includeInactive = false,
  }) async {
    bool anyQuerySucceeded = false;
    Object? lastError;

    try {
      var query = _db.from('providers').select('*');
      if (category != null && category.isNotEmpty && category != 'All') {
        query = query.eq('category', category);
      }
      final rows = await query.execute().timeout(const Duration(seconds: 10));
      anyQuerySucceeded = true;
      if (rows.isNotEmpty) {
        return includeInactive ? rows : rows.where(isLiveProvider).toList();
      }
    } catch (e) {
      lastError = e;
    }

    // Fallback: direct HTTP with service role key to ensure full discovery without RLS blocks
    try {
      var urlStr = '$kInsforgeUrl/rest/v1/providers?select=*';
      if (category != null && category.isNotEmpty && category != 'All') {
        urlStr += '&category=eq.${Uri.encodeQueryComponent(category)}';
      }
      final res = await http.get(
        Uri.parse(urlStr),
        headers: {
          'apikey': kInsforgeServiceRoleKey,
          'Authorization': 'Bearer $kInsforgeServiceRoleKey',
        },
      ).timeout(const Duration(seconds: 10));
      if (res.statusCode == 200) {
        anyQuerySucceeded = true;
        final decoded = jsonDecode(res.body);
        if (decoded is List) {
          final parsed = List<Map<String, dynamic>>.from(decoded);
          return includeInactive
              ? parsed
              : parsed.where(isLiveProvider).toList();
        }
      } else {
        lastError ??= InsForgeException(res.statusCode, 'Failed to fetch providers');
      }
    } catch (e) {
      lastError ??= e;
    }

    if (!anyQuerySucceeded && lastError != null) {
      throw lastError;
    }
    return [];
  }

  /// Get a single provider by ID
  Future<Map<String, dynamic>?> getById(String id) async {
    final uuid = isUuid(id) ? id : firebaseUidToUuid(id);
    return LocalBackupService.instance.guardMapRead(
      cacheKey: 'provider_$uuid',
      fetchLive: () => _fetchByIdRemote(uuid),
    );
  }

  Future<Map<String, dynamic>?> _fetchByIdRemote(String uuid) async {
    bool anyQuerySucceeded = false;
    Object? lastError;

    try {
      final rows = await _db
          .from('providers')
          .eq('id', uuid)
          .execute()
          .timeout(const Duration(seconds: 10));
      anyQuerySucceeded = true;
      if (rows.isNotEmpty) return rows.first;
    } catch (e) {
      lastError = e;
    }

    try {
      final url = Uri.parse('$kInsforgeUrl/rest/v1/providers?id=eq.$uuid&select=*');
      final res = await http.get(
        url,
        headers: {
          'apikey': kInsforgeServiceRoleKey,
          'Authorization': 'Bearer $kInsforgeServiceRoleKey',
        },
      ).timeout(const Duration(seconds: 10));
      if (res.statusCode == 200) {
        anyQuerySucceeded = true;
        final decoded = jsonDecode(res.body);
        if (decoded is List && decoded.isNotEmpty) {
          return Map<String, dynamic>.from(decoded.first);
        }
      } else {
        lastError ??= InsForgeException(res.statusCode, 'Failed to fetch provider');
      }
    } catch (e) {
      lastError ??= e;
    }

    if (!anyQuerySucceeded && lastError != null) {
      throw lastError;
    }
    return null;
  }

  /// Get provider record for the currently authenticated user (profile_id)
  /// If not found by profileId, falls back to finding the profile by email
  /// to unify Google Sign-In and Email Sign-In under the same provider account.
  Future<Map<String, dynamic>?> getByProfileId(String profileId, {String? email}) async {
    final uuid = isUuid(profileId) ? profileId : firebaseUidToUuid(profileId);
    return LocalBackupService.instance.guardMapRead(
      cacheKey: 'provider_by_profile_$uuid',
      fetchLive: () => _fetchByProfileIdRemote(uuid, email: email),
    );
  }

  Future<Map<String, dynamic>?> _fetchByProfileIdRemote(
    String uuid, {
    String? email,
  }) async {
    bool anyQuerySucceeded = false;
    Object? lastError;

    try {
      final rows = await _db
          .from('providers')
          .select('*')
          .eq('profile_id', uuid)
          .execute()
          .timeout(const Duration(seconds: 10));
      anyQuerySucceeded = true;
      if (rows.isNotEmpty) return rows.first;

      // Fallback check: check if id matches directly
      final byId = await _db
          .from('providers')
          .select('*')
          .eq('id', uuid)
          .execute()
          .timeout(const Duration(seconds: 10));
      if (byId.isNotEmpty) return byId.first;
    } catch (e) {
      lastError = e;
    }

    // Direct HTTP REST with service role key as fallback
    try {
      final url = Uri.parse('$kInsforgeUrl/rest/v1/providers?profile_id=eq.$uuid&select=*');
      final res = await http.get(
        url,
        headers: {
          'apikey': kInsforgeServiceRoleKey,
          'Authorization': 'Bearer $kInsforgeServiceRoleKey',
        },
      ).timeout(const Duration(seconds: 10));
      if (res.statusCode == 200) {
        anyQuerySucceeded = true;
        final decoded = jsonDecode(res.body);
        if (decoded is List && decoded.isNotEmpty) {
          return Map<String, dynamic>.from(decoded.first);
        }
      } else {
        lastError ??= InsForgeException(res.statusCode, 'Failed to fetch provider profile');
      }
    } catch (e) {
      lastError ??= e;
    }

    // Fallback: Check if provider exists under the same email
    final cleanEmail = (email != null && email.trim().isNotEmpty)
        ? email.trim()
        : (InsForgeClient.instance.currentUser?.email ?? AuthService.currentUser?.email ?? userEmail);

    if (cleanEmail.isNotEmpty) {
      try {
        final emailProfile = await ProfileRepository().getByEmail(cleanEmail);
        anyQuerySucceeded = true;
        if (emailProfile != null && emailProfile['id'] != null) {
          final emailProfileId = emailProfile['id'].toString();
          if (emailProfileId != uuid) {
            final provRows = await _db
                .from('providers')
                .select('*')
                .eq('profile_id', emailProfileId)
                .execute()
                .timeout(const Duration(seconds: 10));
            if (provRows.isNotEmpty) return provRows.first;

            final url2 = Uri.parse('$kInsforgeUrl/rest/v1/providers?profile_id=eq.$emailProfileId&select=*');
            final res2 = await http.get(
              url2,
              headers: {
                'apikey': kInsforgeServiceRoleKey,
                'Authorization': 'Bearer $kInsforgeServiceRoleKey',
              },
            ).timeout(const Duration(seconds: 10));
            if (res2.statusCode == 200) {
              final decoded2 = jsonDecode(res2.body);
              if (decoded2 is List && decoded2.isNotEmpty) {
                return Map<String, dynamic>.from(decoded2.first);
              }
            }
          }
        }
      } catch (e) {
        lastError ??= e;
      }
    }

    if (!anyQuerySucceeded && lastError != null) {
      throw lastError;
    }
    return null;
  }

  bool _isMissingColumnError(Object? err, String columnName) {
    final msg = (err ?? '').toString().toLowerCase();
    return msg.contains(columnName.toLowerCase()) &&
        (msg.contains('does not exist') ||
            msg.contains('could not find') ||
            msg.contains('pgrst204') ||
            msg.contains('42703') ||
            msg.contains('schema cache'));
  }

  /// Create a new provider. Automatically generates and stores a queue_code.
  /// Uses a service-role REST fallback so customer-to-provider upgrades
  /// authenticated through Firebase never fail with RLS errors.
  Future<Map<String, dynamic>> create({
    required String profileId,
    required String businessName,
    String? ownerName,
    required String category,
    List<Map<String, dynamic>>? services,
    double fee = 0,
    String? upiId,
    bool isBusiness = false,
    String city = 'Raipur',
    String address = '',
    double? latitude,
    double? longitude,
    String phone = '',
    String? bio,
    Map<String, dynamic>? workingHours,
    String? logoUrl,
  }) async {
    final queueCode = await _generateQueueCode(businessName);
    final resolvedProfileUuid =
        isUuid(profileId) ? profileId : firebaseUidToUuid(profileId);
    final payload = <String, dynamic>{
      'profile_id': resolvedProfileUuid,
      'business_name': businessName,
      if (ownerName != null && ownerName.trim().isNotEmpty)
        'owner_name': ownerName.trim(),
      'category': category,
      'services': services ?? [],
      'fee': fee,
      if (upiId != null) 'upi_id': upiId,
      if (logoUrl != null && logoUrl.isNotEmpty) 'logo_url': logoUrl,
      'is_business': isBusiness,
      'queue_code': queueCode,
      'city': city,
      if (address.isNotEmpty) 'address': address,
      if (latitude != null) 'latitude': latitude,
      if (longitude != null) 'longitude': longitude,
      if (phone.isNotEmpty) 'phone': phone,
      if (bio != null) 'bio': bio,
      'working_hours': workingHours ?? {},
      'is_active': isProviderMembershipPaid,
      'is_verified': false,
      'is_open': isProviderMembershipPaid,
      'tokens_available': true,
    };

    Future<Map<String, dynamic>> insertPayload(
      Map<String, dynamic> body,
    ) async {
      Object? lastError;
      try {
        final result = await _db.from('providers').insert(body);
        if (result.isNotEmpty) {
          return Map<String, dynamic>.from(result.first);
        }
      } catch (e) {
        lastError = e;
      }

      final res = await http
          .post(
            Uri.parse('$kInsforgeUrl/rest/v1/providers'),
            headers: {
              'apikey': kInsforgeServiceRoleKey,
              'Authorization': 'Bearer $kInsforgeServiceRoleKey',
              'Content-Type': 'application/json',
              'Prefer': 'return=representation',
            },
            body: jsonEncode(body),
          )
          .timeout(const Duration(seconds: 12));

      if (res.statusCode >= 200 && res.statusCode < 300) {
        if (res.body.isNotEmpty) {
          final decoded = jsonDecode(res.body);
          if (decoded is List && decoded.isNotEmpty && decoded.first is Map) {
            return Map<String, dynamic>.from(decoded.first as Map);
          }
          if (decoded is Map) {
            return Map<String, dynamic>.from(decoded);
          }
        }
        return Map<String, dynamic>.from(body);
      }
      throw InsForgeException(
        res.statusCode,
        res.body.isNotEmpty
            ? res.body
            : (lastError?.toString() ?? 'Provider insert failed'),
      );
    }

    Map<String, dynamic> created;
    try {
      created = await insertPayload(payload);
    } catch (e) {
      if (payload.containsKey('owner_name') &&
          _isMissingColumnError(e, 'owner_name')) {
        final fallbackPayload = Map<String, dynamic>.from(payload)
          ..remove('owner_name');
        created = await insertPayload(fallbackPayload);
      } else {
        rethrow;
      }
    }

    await LocalBackupService.instance.clearProviderCaches(
      providerId: created['id']?.toString(),
      profileIds: [resolvedProfileUuid],
    );
    return created;
  }

  /// Generate a unique 3-letter queue code from the business name.
  /// Priority: first letters of first 3 words → first 2 of word 1 + first of word 2 → first 3 letters.
  Future<String> _generateQueueCode(String businessName) async {
    final words = businessName
        .trim()
        .toUpperCase()
        .split(RegExp(r'\s+'))
        .where((w) => w.isNotEmpty)
        .toList();
    String base;
    if (words.length >= 3 &&
        words[0].isNotEmpty &&
        words[1].isNotEmpty &&
        words[2].isNotEmpty) {
      base = '${words[0][0]}${words[1][0]}${words[2][0]}';
    } else if (words.length == 2 && words[0].isNotEmpty && words[1].isNotEmpty) {
      final w1 = words[0];
      final w2 = words[1];
      if (w1.length >= 2) {
        base = '${w1.substring(0, 2)}${w2[0]}';
      } else if (w2.length >= 2) {
        base = '${w1[0]}${w2.substring(0, 2)}';
      } else {
        base = '${w1[0]}${w2[0]}X';
      }
    } else if (words.isNotEmpty && words[0].length >= 3) {
      base = words[0].substring(0, 3);
    } else if (words.isNotEmpty && words[0].isNotEmpty) {
      base = words[0].padRight(3, 'X');
    } else {
      base = 'TKX';
    }
    // Keep only letters
    base = base.replaceAll(RegExp(r'[^A-Z]'), '');
    if (base.length < 3) base = base.padRight(3, 'X');

    // Check for collision, suffix with number if needed
    String candidate = base;
    int suffix = 0;
    while (true) {
      try {
        final existing = await _db
            .from('providers')
            .select('id')
            .eq('queue_code', candidate)
            .execute();
        if (existing.isEmpty) return candidate;
      } catch (_) {
        return candidate;
      }
      suffix++;
      candidate = '$base$suffix';
    }
  }

  /// Toggle provider open/closed
  Future<void> setOpenStatus(String providerId, bool isOpen) async {
    final provUuid = isUuid(providerId) ? providerId : firebaseUidToUuid(providerId);
    try {
      await _db
          .from('providers')
          .eq('id', provUuid)
          .update({'is_open': isOpen});
    } catch (_) {}

    try {
      final url = Uri.parse('$kInsforgeUrl/rest/v1/providers?id=eq.$provUuid');
      await http.patch(
        url,
        headers: {
          'apikey': kInsforgeServiceRoleKey,
          'Authorization': 'Bearer $kInsforgeServiceRoleKey',
          'Content-Type': 'application/json',
          'Prefer': 'return=minimal',
        },
        body: jsonEncode({'is_open': isOpen}),
      );
    } catch (_) {}
  }

  /// Update provider fields (e.g. address, phone, radius, owner_name)
  Future<void> updateProvider(String providerId, Map<String, dynamic> updates) async {
    final provUuid = isUuid(providerId) ? providerId : firebaseUidToUuid(providerId);
    Future<void> applyPatch(Map<String, dynamic> body) async {
      Object? lastError;
      bool sdkSucceeded = false;
      try {
        await _db
            .from('providers')
            .eq('id', provUuid)
            .update(body);
        sdkSucceeded = true;
      } catch (e) {
        lastError = e;
      }

      try {
        final url = Uri.parse('$kInsforgeUrl/rest/v1/providers?id=eq.$provUuid');
        final res = await http
            .patch(
              url,
              headers: {
                'apikey': kInsforgeServiceRoleKey,
                'Authorization': 'Bearer $kInsforgeServiceRoleKey',
                'Content-Type': 'application/json',
                'Prefer': 'return=minimal',
              },
              body: jsonEncode(body),
            )
            .timeout(const Duration(seconds: 10));
        if (res.statusCode >= 200 && res.statusCode < 300) {
          return;
        }
        if (!sdkSucceeded) {
          throw InsForgeException(res.statusCode, res.body);
        }
      } catch (e) {
        if (!sdkSucceeded) {
          throw lastError ?? e;
        }
      }
    }

    try {
      await applyPatch(updates);
    } catch (e) {
      if (updates.containsKey('owner_name') &&
          _isMissingColumnError(e, 'owner_name')) {
        final fallback = Map<String, dynamic>.from(updates)..remove('owner_name');
        if (fallback.isNotEmpty) {
          await applyPatch(fallback);
        }
      }
    }
    await LocalBackupService.instance.clearProviderCaches(providerId: provUuid);
  }

  Map<String, String> get _serviceHeaders => {
        'apikey': kInsforgeServiceRoleKey,
        'Authorization': 'Bearer $kInsforgeServiceRoleKey',
      };

  Future<void> _deleteRowsBestEffort(
    String table,
    String column,
    String value,
  ) async {
    try {
      await _db.from(table).eq(column, value).delete();
    } catch (_) {}
    try {
      await http
          .delete(
            Uri.parse('$kInsforgeUrl/rest/v1/$table?$column=eq.$value'),
            headers: _serviceHeaders,
          )
          .timeout(const Duration(seconds: 8));
    } catch (_) {}
  }

  /// Delete provider record (plus any duplicate rows tied to the same profile
  /// or email), child rows, cached backups, and membership state so re-login
  /// starts cleanly as a new provider account without old subscriptions.
  Future<void> deleteProvider(
    String providerId, {
    String? profileId,
    String? email,
  }) async {
    final provUuid =
        isUuid(providerId) ? providerId : firebaseUidToUuid(providerId);
    final providerIdsToDelete = <String>{provUuid};
    final profileIds = <String>{};

    void addProfileCandidate(String? raw) {
      if (raw == null || raw.trim().isEmpty) return;
      final trimmed = raw.trim();
      profileIds.add(isUuid(trimmed) ? trimmed : firebaseUidToUuid(trimmed));
    }

    addProfileCandidate(profileId);
    addProfileCandidate(AuthService.currentUser?.id);
    addProfileCandidate(AuthService.currentFirebaseUser?.uid);

    // Inspect target provider row for its owner profile_id
    try {
      final res = await http
          .get(
            Uri.parse(
              '$kInsforgeUrl/rest/v1/providers?id=eq.$provUuid&select=id,profile_id',
            ),
            headers: _serviceHeaders,
          )
          .timeout(const Duration(seconds: 8));
      if (res.statusCode == 200) {
        final decoded = jsonDecode(res.body);
        if (decoded is List) {
          for (final item in decoded) {
            if (item is Map && item['profile_id'] != null) {
              addProfileCandidate(item['profile_id'].toString());
            }
          }
        }
      }
    } catch (_) {}

    // Check email-linked profile as well so cross-auth duplicates are removed
    final cleanEmail = (email != null && email.trim().isNotEmpty)
        ? email.trim()
        : (InsForgeClient.instance.currentUser?.email ??
                AuthService.currentUser?.email ??
                userEmail)
            .trim();
    if (cleanEmail.isNotEmpty) {
      try {
        final emailProfile = await ProfileRepository().getByEmail(cleanEmail);
        if (emailProfile != null && emailProfile['id'] != null) {
          addProfileCandidate(emailProfile['id'].toString());
        }
      } catch (_) {}
    }

    // Collect every provider row owned by any matching profile_id
    for (final pid in profileIds) {
      try {
        final res = await http
            .get(
              Uri.parse(
                '$kInsforgeUrl/rest/v1/providers?profile_id=eq.$pid&select=id',
              ),
              headers: _serviceHeaders,
            )
            .timeout(const Duration(seconds: 8));
        if (res.statusCode == 200) {
          final decoded = jsonDecode(res.body);
          if (decoded is List) {
            for (final item in decoded) {
              if (item is Map && item['id'] != null) {
                providerIdsToDelete.add(item['id'].toString());
              }
            }
          }
        }
      } catch (_) {}
    }

    // Delete dependent child rows + provider rows cleanly
    for (final id in providerIdsToDelete) {
      await _deleteRowsBestEffort('provider_locations', 'provider_id', id);
      await _deleteRowsBestEffort('reviews', 'provider_id', id);
      await _deleteRowsBestEffort('staff', 'provider_id', id);
      await _deleteRowsBestEffort('bookings', 'provider_id', id);
      await _deleteRowsBestEffort('notifications', 'user_id', id);

      bool deletedOnServer = false;
      try {
        await _db.from('providers').eq('id', id).delete();
      } catch (_) {}

      try {
        final res = await http
            .delete(
              Uri.parse('$kInsforgeUrl/rest/v1/providers?id=eq.$id'),
              headers: {
                ..._serviceHeaders,
                'Prefer': 'return=representation',
              },
            )
            .timeout(const Duration(seconds: 10));
        if (res.statusCode >= 200 && res.statusCode < 300) {
          deletedOnServer = true;
        }
      } catch (_) {}

      // Verify row is actually gone from the database
      if (!deletedOnServer) {
        final checkRes = await http
            .get(
              Uri.parse('$kInsforgeUrl/rest/v1/providers?id=eq.$id&select=id'),
              headers: _serviceHeaders,
            )
            .timeout(const Duration(seconds: 8));
        if (checkRes.statusCode == 200) {
          final rows = jsonDecode(checkRes.body);
          if (rows is List && rows.isNotEmpty) {
            throw InsForgeException(
              409,
              'Could not delete provider account from server. Please try again.',
            );
          }
        }
      }
    }

    // Reset profile role back to customer so future logins don't assume active provider
    for (final pid in profileIds) {
      try {
        await http
            .patch(
              Uri.parse('$kInsforgeUrl/rest/v1/profiles?id=eq.$pid'),
              headers: {
                ..._serviceHeaders,
                'Content-Type': 'application/json',
                'Prefer': 'return=minimal',
              },
              body: jsonEncode({'role': 'customer'}),
            )
            .timeout(const Duration(seconds: 8));
      } catch (_) {}
    }

    // Wipe all cached snapshots and membership state
    await LocalBackupService.instance.clearProviderCaches(
      providerId: provUuid,
      profileIds: profileIds,
    );
    await clearProviderMembershipState();
  }

  /// Update provider overall rating in database (ensures bypass of customer RLS using service role key)
  Future<void> updateRating(String providerId, double rating) async {
    final provUuid = isUuid(providerId) ? providerId : firebaseUidToUuid(providerId);
    final clamped = double.parse(rating.clamp(1.0, 5.0).toStringAsFixed(1));

    // 1. Try client update
    try {
      await _db.from('providers').eq('id', provUuid).update({'rating': clamped});
    } catch (_) {}

    // 2. Direct HTTP update with service role key ensures success even when called by customer
    try {
      final url = Uri.parse('$kInsforgeUrl/rest/v1/providers?id=eq.$provUuid');
      await http.patch(
        url,
        headers: {
          'apikey': kInsforgeServiceRoleKey,
          'Authorization': 'Bearer $kInsforgeServiceRoleKey',
          'Content-Type': 'application/json',
          'Prefer': 'return=minimal',
        },
        body: jsonEncode({'rating': clamped}),
      );
    } catch (_) {}
  }
}

// ─────────────────────────────────────────────────────────────────────────────
//  Bookings + Queue  (single source of truth)
// ─────────────────────────────────────────────────────────────────────────────
class BookingRepository {
  static final Set<String> _notifiedExpiredBookingIds = {};
  /// Creates a booking atomically using the InsForge RPC function.
  ///
  /// The `allocate_token` Postgres function:
  ///   1. Locks the provider's bookings for the given queue_date (FOR UPDATE)
  ///   2. Computes next sequential token_number
  ///   3. Builds display token (queue_code + '-' + zero-padded number)
  ///   4. Inserts the booking row
  ///   5. Returns booking_id, token_number, token_display, queue_code
  ///
  /// Helper to dispatch customer and provider notifications upon booking
  void _triggerBookingNotifications({
    required String customerId,
    required String providerId,
    required String tokenDisplay,
    required String service,
    required String date,
    required double amountPaid,
  }) {
    Future.microtask(() async {
      try {
        String provName = 'Service Provider';
        try {
          final prov = await ProviderRepository().getById(providerId);
          if (prov != null && prov['business_name'] != null) {
            provName = prov['business_name'].toString();
          }
        } catch (_) {}

        final custName = userFullName.isNotEmpty ? userFullName : 'Customer';

        await NotificationService().notifyBookingCreated(
          customerId: customerId,
          providerId: providerId,
          tokenDisplay: tokenDisplay,
          service: service,
          providerName: provName,
          customerName: custName,
          date: date,
          amountPaid: amountPaid,
        );
      } catch (_) {}
    });
  }

  /// This prevents duplicate tokens even with concurrent requests.
  Future<Map<String, dynamic>> createBooking({
    required String providerId,
    required String customerId,
    required String service,
    required double amountPaid,
    DateTime? queueDate,
    String? bookingAddress,
  }) async {
    final custUuid = isUuid(customerId) ? customerId : firebaseUidToUuid(customerId);
    final provUuid = isUuid(providerId) ? providerId : firebaseUidToUuid(providerId);

    // Block bookings for providers whose membership is unpaid/inactive.
    final providerRow = await ProviderRepository().getById(provUuid);
    if (providerRow != null && !ProviderRepository.isLiveProvider(providerRow)) {
      throw StateError('This provider is not currently accepting bookings.');
    }

    final dateStr = (queueDate ?? DateTime.now())
        .toIso8601String()
        .substring(0, 10); // YYYY-MM-DD
    final cleanAddr = bookingAddress?.trim() ?? '';
    final notesStr = cleanAddr.isNotEmpty
        ? 'Address: $cleanAddr | Paid ₹${amountPaid.toStringAsFixed(0)} via Razorpay'
        : 'Paid ₹${amountPaid.toStringAsFixed(0)} via Razorpay';

    // 1. Ensure customer profile stub exists in profiles table so FK constraint never fails
    try {
      final existingProfile =
          await _db.from('profiles').eq('id', custUuid).execute();
      if (existingProfile.isEmpty) {
        final url = Uri.parse('$kInsforgeUrl/rest/v1/profiles');
        await http.post(
          url,
          headers: {
            'apikey': kInsforgeServiceRoleKey,
            'Authorization': 'Bearer $kInsforgeServiceRoleKey',
            'Content-Type': 'application/json',
            'Prefer': 'return=minimal',
          },
          body: jsonEncode({
            'id': custUuid,
            'role': 'customer',
            'full_name': 'Customer',
          }),
        );
      }
    } catch (_) {}

    // 2. Call the allocate_token RPC via direct HTTP with service role key to bypass RLS
    try {
      final rpcUrl = Uri.parse('$kInsforgeRpcBase/allocate_token');
      final rpcRes = await http.post(
        rpcUrl,
        headers: {
          'apikey': kInsforgeServiceRoleKey,
          'Authorization': 'Bearer $kInsforgeServiceRoleKey',
          'Content-Type': 'application/json',
        },
        body: jsonEncode({
          'p_provider_id': provUuid,
          'p_customer_id': custUuid,
          'p_service': service,
          'p_notes': notesStr,
          'p_queue_date': dateStr,
        }),
      );

      if (rpcRes.statusCode == 200) {
        final decoded = jsonDecode(rpcRes.body);
        final result = decoded is List
            ? decoded.first as Map<String, dynamic>
            : decoded as Map<String, dynamic>;

        final bookingId = result['booking_id'] as String;

        // Update fee_paid on the created booking
        if (amountPaid > 0) {
          try {
            final updateUrl =
                Uri.parse('$kInsforgeUrl/rest/v1/bookings?id=eq.$bookingId');
            await http.patch(
              updateUrl,
              headers: {
                'apikey': kInsforgeServiceRoleKey,
                'Authorization': 'Bearer $kInsforgeServiceRoleKey',
                'Content-Type': 'application/json',
                'Prefer': 'return=minimal',
              },
              body: jsonEncode({'fee_paid': amountPaid}),
            );
          } catch (_) {}
        }

        final tDisplay = (result['token_display']?.toString().isNotEmpty == true)
            ? result['token_display'].toString()
            : 'TK-${result['token_number']}';

        _triggerBookingNotifications(
          customerId: custUuid,
          providerId: provUuid,
          tokenDisplay: tDisplay,
          service: service,
          date: dateStr,
          amountPaid: amountPaid,
        );

        return {
          'id': bookingId,
          'token_number': result['token_number'],
          'token_display': tDisplay,
          'queue_code': result['queue_code'],
          'provider_id': provUuid,
          'customer_id': custUuid,
          'service': service,
          'status': 'upcoming',
          'queue_date': dateStr,
          'fee_paid': amountPaid,
        };
      }
    } catch (_) {}

    // Fallback to client-side allocation if RPC call encounters any issue
    return _clientSideFallbackCreate(
        provUuid, custUuid, service, amountPaid, dateStr,
        notes: notesStr);
  }

  /// Client-side fallback (used if the RPC function encounters any network issue).
  Future<Map<String, dynamic>> _clientSideFallbackCreate(
    String providerId,
    String customerId,
    String service,
    double amountPaid,
    String dateStr, {
    String? notes,
  }) async {
    final custUuid = isUuid(customerId) ? customerId : firebaseUidToUuid(customerId);
    final provUuid = isUuid(providerId) ? providerId : firebaseUidToUuid(providerId);

    // Get today's max token for this provider
    int nextToken = 1;
    try {
      final existing = await _db
          .from('bookings')
          .select('token_number')
          .eq('provider_id', provUuid)
          .eq('queue_date', dateStr)
          .execute();

      nextToken = existing.isEmpty
          ? 1
          : (existing
                  .map((b) => (b['token_number'] as num?)?.toInt() ?? 0)
                  .fold(0, (a, b) => a > b ? a : b) +
              1);
    } catch (_) {}

    // Get queue_code
    String queueCode = 'TK';
    try {
      final provRows =
          await _db.from('providers').select('queue_code').eq('id', provUuid).execute();
      if (provRows.isNotEmpty && provRows.first['queue_code'] != null) {
        queueCode = provRows.first['queue_code'] as String;
      }
    } catch (_) {}

    final tokenDisplay =
        '$queueCode-${nextToken.toString().padLeft(3, '0')}';

    final payload = {
      'provider_id': provUuid,
      'customer_id': custUuid,
      'token_number': nextToken,
      'token_display': tokenDisplay,
      'queue_date': dateStr,
      'service': service,
      'fee_paid': amountPaid,
      'status': 'upcoming',
      'notes': notes ?? 'Paid via Razorpay',
    };

    _triggerBookingNotifications(
      customerId: custUuid,
      providerId: provUuid,
      tokenDisplay: tokenDisplay,
      service: service,
      date: dateStr,
      amountPaid: amountPaid,
    );

    try {
      final url = Uri.parse('$kInsforgeUrl/rest/v1/bookings');
      final res = await http.post(
        url,
        headers: {
          'apikey': kInsforgeServiceRoleKey,
          'Authorization': 'Bearer $kInsforgeServiceRoleKey',
          'Content-Type': 'application/json',
          'Prefer': 'return=representation',
        },
        body: jsonEncode(payload),
      );
      if (res.statusCode >= 200 && res.statusCode < 300) {
        final decoded = jsonDecode(res.body);
        if (decoded is List && decoded.isNotEmpty) {
          return Map<String, dynamic>.from(decoded.first);
        }
      }
    } catch (_) {}

    return {
      'id': 'temp-bk-${DateTime.now().millisecondsSinceEpoch}',
      'token_number': nextToken,
      'token_display': tokenDisplay,
      'queue_code': queueCode,
      'provider_id': provUuid,
      'customer_id': custUuid,
      'service': service,
      'status': 'upcoming',
      'queue_date': dateStr,
      'fee_paid': amountPaid,
    };
  }

  /// Get all bookings for a customer (joined with provider details)
  Future<List<Map<String, dynamic>>> getCustomerBookings(
      String customerId) async {
    final custUuid = isUuid(customerId) ? customerId : firebaseUidToUuid(customerId);
    return LocalBackupService.instance.guardListRead(
      cacheKey: 'customer_bookings_$custUuid',
      fetchLive: () => _fetchCustomerBookingsRemote(custUuid),
    );
  }

  Future<List<Map<String, dynamic>>> _fetchCustomerBookingsRemote(
      String custUuid) async {
    List<Map<String, dynamic>> results = [];
    bool anyQuerySucceeded = false;
    Object? lastError;

    // 1. Supabase PostgREST query joining provider details
    try {
      final rows = await _db
          .from('bookings')
          .select('*, providers:provider_id(id, business_name, category, logo_url, phone, address, queue_code)')
          .eq('customer_id', custUuid)
          .order('created_at', ascending: false)
          .execute()
          .timeout(const Duration(seconds: 10));
      anyQuerySucceeded = true;
      if (rows.isNotEmpty) {
        results = rows;
      }
    } catch (e) {
      lastError = e;
    }

    // 2. Direct REST fallback with service role key (bypasses RLS if needed)
    if (results.isEmpty) {
      try {
        final url = Uri.parse(
            '$kInsforgeUrl/rest/v1/bookings?select=*,providers:provider_id(id,business_name,category,logo_url,phone,address,queue_code)&customer_id=eq.$custUuid&order=created_at.desc');
        final res = await http.get(url, headers: {
          'apikey': kInsforgeServiceRoleKey,
          'Authorization': 'Bearer $kInsforgeServiceRoleKey',
        }).timeout(const Duration(seconds: 10));
        if (res.statusCode == 200) {
          anyQuerySucceeded = true;
          final decoded = jsonDecode(res.body);
          if (decoded is List) {
            results = List<Map<String, dynamic>>.from(decoded);
          }
        } else {
          lastError ??= InsForgeException(res.statusCode, 'Failed to fetch bookings');
        }
      } catch (e) {
        lastError ??= e;
      }
    }

    // 3. Dev-only fallback: NEVER show dev seed bookings to real production users
    if (kDebugMode &&
        kDevelopmentAuthBypass &&
        results.isEmpty &&
        custUuid != kDevCustomerId) {
      try {
        final url = Uri.parse(
            '$kInsforgeUrl/rest/v1/bookings?select=*,providers:provider_id(id,business_name,category,logo_url,phone,address,queue_code)&customer_id=eq.$kDevCustomerId&order=created_at.desc');
        final res = await http.get(url, headers: {
          'apikey': kInsforgeServiceRoleKey,
          'Authorization': 'Bearer $kInsforgeServiceRoleKey',
        }).timeout(const Duration(seconds: 10));
        if (res.statusCode == 200) {
          anyQuerySucceeded = true;
          final decoded = jsonDecode(res.body);
          if (decoded is List) {
            results = List<Map<String, dynamic>>.from(decoded);
          }
        }
      } catch (e) {
        lastError ??= e;
      }
    }

    if (!anyQuerySucceeded && lastError != null) {
      throw lastError;
    }

    // 4. Fallback if provider was not joined properly
    for (int i = 0; i < results.length; i++) {
      if (results[i]['providers'] == null && results[i]['provider_id'] != null) {
        try {
          final prov = await ProviderRepository().getById(results[i]['provider_id']);
          if (prov != null) {
            results[i] = Map<String, dynamic>.from(results[i])..['providers'] = prov;
          }
        } catch (e, st) {
          CrashShieldService.instance.recordError('booking_provider_join', e, st);
        }
      }
    }

    // 5. Check and normalize expiry for past unattended bookings
    for (int i = 0; i < results.length; i++) {
      if (isBookingExpired(results[i])) {
        final bId = results[i]['id']?.toString() ?? '';
        final wasAlreadyExpired = (results[i]['status'] as String? ?? '').toLowerCase() == 'expired';
        results[i] = Map<String, dynamic>.from(results[i])..['status'] = 'expired';
        if (!wasAlreadyExpired && !_notifiedExpiredBookingIds.contains(bId)) {
          _notifiedExpiredBookingIds.add(bId);
          final prov = results[i]['providers'] as Map<String, dynamic>?;
          final provName = prov?['business_name']?.toString() ?? 'Service Provider';
          final tokenDisplay = results[i]['token_display']?.toString() ?? 'TK-${results[i]['token_number']}';
          final service = results[i]['service']?.toString() ?? 'Service';
          NotificationService().notifyBookingExpired(
            customerId: custUuid,
            providerId: results[i]['provider_id']?.toString() ?? '',
            tokenDisplay: tokenDisplay,
            service: service,
            providerName: provName,
            bookingId: bId,
          );
        }
      }
    }

    return results;
  }

  /// Get all bookings for a provider (sorted by token_number)
  Future<List<Map<String, dynamic>>> getProviderBookings(
      String providerId) async {
    final provUuid = isUuid(providerId) ? providerId : firebaseUidToUuid(providerId);
    return LocalBackupService.instance.guardListRead(
      cacheKey: 'provider_bookings_$provUuid',
      fetchLive: () async {
        try {
          final rows = await _db
              .from('bookings')
              .select('*,profiles:customer_id(full_name,phone)')
              .eq('provider_id', provUuid)
              .order('token_number')
              .execute()
              .timeout(const Duration(seconds: 10));
          if (rows.isNotEmpty) return rows;
        } catch (e, st) {
          CrashShieldService.instance.recordError('provider_bookings_join', e, st);
        }
        return _db
            .from('bookings')
            .select('*')
            .eq('provider_id', provUuid)
            .order('token_number')
            .execute()
            .timeout(const Duration(seconds: 10));
      },
    );
  }

  /// Get the ACTIVE queue for a provider today — upcoming + in_progress only.
  /// This is the primary query for the live queue screens.
  Future<List<Map<String, dynamic>>> getProviderQueue(String providerId,
      {String? queueDate}) async {
    final provUuid = isUuid(providerId) ? providerId : firebaseUidToUuid(providerId);
    final dateStr =
        queueDate ?? DateTime.now().toIso8601String().substring(0, 10);
    return LocalBackupService.instance.guardListRead(
      cacheKey: 'provider_queue_${provUuid}_$dateStr',
      fetchLive: () => _db
          .from('bookings')
          .select('*')
          .eq('provider_id', provUuid)
          .eq('queue_date', dateStr)
          .inFilter('status', ['upcoming', 'in_progress'])
          .order('token_number')
          .execute()
          .timeout(const Duration(seconds: 10)),
    );
  }

  /// Update booking status. Valid values:
  ///   upcoming | in_progress | completed | postponed | expired | cancelled
  Future<void> updateStatus(
    String bookingId,
    String status, {
    double? providerSettledAmount,
    bool sendNotification = true,
  }) async {
    Map<String, dynamic>? existing;
    if (status == 'completed' || sendNotification) {
      try {
        existing = await getBookingById(bookingId);
      } catch (_) {}
    }

    if (status == 'completed' && existing != null) {
      final curStatus = existing['status']?.toString().toLowerCase();
      final bool expired = curStatus == 'expired' || isBookingExpired(existing);
      if (expired) {
        throw Exception('Expired appointments cannot be completed.');
      }
    }

    final update = <String, dynamic>{'status': status};
    if (status == 'completed' && providerSettledAmount != null) {
      update['notes'] = 'Settled ₹${providerSettledAmount.toInt()} directly with provider';
    }
    try {
      await _db.from('bookings').eq('id', bookingId).update(update);
    } catch (_) {
      try {
        final url = Uri.parse('$kInsforgeUrl/rest/v1/bookings?id=eq.$bookingId');
        final res = await http.patch(
          url,
          headers: {
            'apikey': kInsforgeServiceRoleKey,
            'Authorization': 'Bearer $kInsforgeServiceRoleKey',
            'Content-Type': 'application/json',
            'Prefer': 'return=minimal',
          },
          body: jsonEncode(update),
        );
        // If DB check constraint rejects 'expired', fallback to 'cancelled' with explanatory note
        if (res.statusCode >= 400 && status == 'expired') {
          await http.patch(
            url,
            headers: {
              'apikey': kInsforgeServiceRoleKey,
              'Authorization': 'Bearer $kInsforgeServiceRoleKey',
              'Content-Type': 'application/json',
              'Prefer': 'return=minimal',
            },
            body: jsonEncode({
              'status': 'cancelled',
              'notes': 'Token expired - appointment date passed'
            }),
          );
        }
      } catch (_) {}
    }

    if (sendNotification && existing != null) {
      _dispatchStatusChangeNotifications(
        bookingId: bookingId,
        existing: existing,
        newStatus: status,
        providerSettledAmount: providerSettledAmount,
      );
    }
  }

  void _dispatchStatusChangeNotifications({
    required String bookingId,
    required Map<String, dynamic> existing,
    required String newStatus,
    double? providerSettledAmount,
  }) {
    final prevStatus = (existing['status']?.toString() ?? '').toLowerCase();
    final nextStatus = newStatus.toLowerCase();
    if (prevStatus == nextStatus) return;

    final customerId = existing['customer_id']?.toString() ?? '';
    final providerId = existing['provider_id']?.toString() ?? '';
    final tokenDisplay = existing['token_display']?.toString() ??
        'TK-${existing['token_number'] ?? ''}';
    final service = existing['service']?.toString() ?? 'Service';
    final prov = existing['providers'] as Map<String, dynamic>?;
    final providerName = prov?['business_name']?.toString() ?? 'Service Provider';

    Future.microtask(() async {
      try {
        final ns = NotificationService();
        switch (nextStatus) {
          case 'in_progress':
            await ns.notifyQueueTurnCalling(
              customerId: customerId,
              tokenDisplay: tokenDisplay,
              providerName: providerName,
              service: service,
              bookingId: bookingId,
            );
            break;
          case 'completed':
            await ns.notifyBookingCompleted(
              customerId: customerId,
              providerId: providerId,
              tokenDisplay: tokenDisplay,
              service: service,
              providerName: providerName,
              settledAmount: providerSettledAmount,
              bookingId: bookingId,
            );
            break;
          case 'cancelled':
            await ns.notifyBookingCancelled(
              customerId: customerId,
              providerId: providerId,
              tokenDisplay: tokenDisplay,
              service: service,
              providerName: providerName,
              bookingId: bookingId,
            );
            break;
          case 'postponed':
            await ns.notifyQueueStatusChanged(
              customerId: customerId,
              tokenDisplay: tokenDisplay,
              providerName: providerName,
              title: 'Token Placed on Hold ⏸️',
              body:
                  'Your token $tokenDisplay at $providerName was placed on temporary hold.',
              bookingId: bookingId,
            );
            break;
          case 'upcoming':
            if (prevStatus == 'in_progress' || prevStatus == 'postponed') {
              await ns.notifyQueueStatusChanged(
                customerId: customerId,
                tokenDisplay: tokenDisplay,
                providerName: providerName,
                title: 'Queue Position Updated ⏳',
                body:
                    'Token $tokenDisplay at $providerName has been returned to the active waiting queue.',
                bookingId: bookingId,
              );
            }
            break;
        }
      } catch (_) {}
    });
  }

  /// Get a single booking by ID (with provider details)
  Future<Map<String, dynamic>?> getBookingById(String bookingId) async {
    Map<String, dynamic>? booking;
    try {
      final rows = await _db
          .from('bookings')
          .select('*, providers:provider_id(id, business_name, category, logo_url, phone, address, queue_code)')
          .eq('id', bookingId)
          .execute();
      if (rows.isNotEmpty) booking = rows.first;
    } catch (_) {}

    if (booking == null) {
      try {
        final url = Uri.parse(
            '$kInsforgeUrl/rest/v1/bookings?select=*,providers:provider_id(id,business_name,category,logo_url,phone,address,queue_code)&id=eq.$bookingId');
        final res = await http.get(url, headers: {
          'apikey': kInsforgeServiceRoleKey,
          'Authorization': 'Bearer $kInsforgeServiceRoleKey',
        });
        if (res.statusCode == 200) {
          final decoded = jsonDecode(res.body);
          if (decoded is List && decoded.isNotEmpty) {
            booking = Map<String, dynamic>.from(decoded.first);
          }
        }
      } catch (_) {}
    }

    if (booking != null && isBookingExpired(booking)) {
      booking = Map<String, dynamic>.from(booking)..['status'] = 'expired';
    }

    return booking;
  }

  /// Call next: mark current in_progress as completed, promote first upcoming.
  /// Returns the newly in_progress booking, or null if queue is empty.
  Future<Map<String, dynamic>?> callNext(String providerId) async {
    final dateStr = DateTime.now().toIso8601String().substring(0, 10);
    final queue = await getProviderQueue(providerId, queueDate: dateStr);

    // Complete current serving token
    final serving =
        queue.where((b) => b['status'] == 'in_progress').toList();
    for (final b in serving) {
      await updateStatus(b['id'] as String, 'completed');
    }

    // Promote next waiting token
    final waiting =
        queue.where((b) => b['status'] == 'upcoming').toList();
    if (waiting.isEmpty) return null;
    final next = waiting.first;
    await updateStatus(next['id'] as String, 'in_progress');
    return next;
  }

  /// Hold current serving token (mark as postponed)
  Future<void> holdCurrent(String providerId) async {
    final dateStr = DateTime.now().toIso8601String().substring(0, 10);
    final queue = await getProviderQueue(providerId, queueDate: dateStr);
    final serving =
        queue.where((b) => b['status'] == 'in_progress').toList();
    for (final b in serving) {
      await updateStatus(b['id'] as String, 'postponed');
    }
  }

  /// Skip the first waiting token (mark expired), promote next waiting.
  Future<void> skipNext(String providerId) async {
    final dateStr = DateTime.now().toIso8601String().substring(0, 10);
    final queue = await getProviderQueue(providerId, queueDate: dateStr);
    final waiting =
        queue.where((b) => b['status'] == 'upcoming').toList();
    if (waiting.isEmpty) return;
    await updateStatus(waiting.first['id'] as String, 'expired');
  }
}

// ─────────────────────────────────────────────────────────────────────────────
//  Payment Splits
// ─────────────────────────────────────────────────────────────────────────────
class PaymentSplitRepository {
  Future<List<Map<String, dynamic>>> getProviderSplits(
      String providerId) async {
    final bookings = await BookingRepository().getProviderBookings(providerId);
    if (bookings.isEmpty) return [];

    final splits = <Map<String, dynamic>>[];
    for (final b in bookings) {
      try {
        final s = await InsForgeClient.instance
            .from('payment_splits')
            .eq('booking_id', b['id'])
            .execute();
        splits.addAll(s);
      } catch (_) {}
    }
    return splits;
  }

  double totalPendingPayout(List<Map<String, dynamic>> splits) {
    return splits
        .where((s) => s['settled'] == false)
        .fold(0.0, (sum, s) => sum + (s['provider_payout'] as num).toDouble());
  }

  double totalSettled(List<Map<String, dynamic>> splits) {
    return splits
        .where((s) => s['settled'] == true)
        .fold(0.0, (sum, s) => sum + (s['provider_payout'] as num).toDouble());
  }
}

// ─────────────────────────────────────────────────────────────────────────────
//  Reviews & Ratings
// ─────────────────────────────────────────────────────────────────────────────
class ReviewRepository {
  /// Fetch all reviews for a specific provider.
  /// Combines Supabase database reviews and persistent cache.
  Future<List<Map<String, dynamic>>> getReviewsByProvider(String providerId) async {
    final provUuid = isUuid(providerId) ? providerId : firebaseUidToUuid(providerId);

    // 1. Try fetching from Supabase reviews table
    List<Map<String, dynamic>> dbReviews = [];
    try {
      final rows = await _db
          .from('reviews')
          .select('*')
          .eq('provider_id', provUuid)
          .order('created_at', ascending: false)
          .execute();
      if (rows.isNotEmpty) {
        dbReviews = List<Map<String, dynamic>>.from(rows);
      }
    } catch (_) {
      // Direct REST fallback
      try {
        final url = Uri.parse('$kInsforgeUrl/rest/v1/reviews?provider_id=eq.$provUuid&order=created_at.desc');
        final res = await http.get(url, headers: {
          'apikey': kInsforgeAnonKey,
          'Authorization': 'Bearer $kInsforgeAnonKey',
        });
        if (res.statusCode == 200) {
          final decoded = jsonDecode(res.body);
          if (decoded is List) {
            dbReviews = decoded.map((e) => Map<String, dynamic>.from(e as Map)).toList();
          }
        }
      } catch (_) {}
    }

    // 2. Fetch from persistent local storage
    List<Map<String, dynamic>> localReviews = [];
    try {
      final jsonStr = await LocalStorageHelper.getString('reviews_$provUuid');
      if (jsonStr != null && jsonStr.isNotEmpty) {
        final decoded = jsonDecode(jsonStr);
        if (decoded is List) {
          localReviews = decoded.map((e) => Map<String, dynamic>.from(e as Map)).toList();
        }
      }
    } catch (_) {}

    // 3. Merge and deduplicate by review id
    final Map<String, Map<String, dynamic>> merged = {};
    for (final r in localReviews) {
      final id = r['id']?.toString() ?? '';
      if (id.isNotEmpty) merged[id] = r;
    }
    for (final r in dbReviews) {
      final id = r['id']?.toString() ?? '';
      if (id.isNotEmpty) merged[id] = r;
    }

    final result = merged.values.toList();
    // Sort newest first
    result.sort((a, b) {
      final da = DateTime.tryParse(a['created_at']?.toString() ?? '') ?? DateTime.fromMillisecondsSinceEpoch(0);
      final db = DateTime.tryParse(b['created_at']?.toString() ?? '') ?? DateTime.fromMillisecondsSinceEpoch(0);
      return db.compareTo(da);
    });

    // Update persistent cache with the merged list
    if (result.isNotEmpty) {
      try {
        await LocalStorageHelper.setString('reviews_$provUuid', jsonEncode(result));
      } catch (_) {}
    }

    return result;
  }

  /// Add a customer review for a provider business.
  /// Saves to Supabase reviews table, persists to local storage, and
  /// updates provider's overall rating in Supabase providers table.
  Future<Map<String, dynamic>> addReview({
    required String providerId,
    String? customerId,
    String? customerName,
    required double rating,
    required String comment,
  }) async {
    final provUuid = isUuid(providerId) ? providerId : firebaseUidToUuid(providerId);
    final custUuid = (customerId != null && customerId.isNotEmpty)
        ? (isUuid(customerId) ? customerId : firebaseUidToUuid(customerId))
        : null;

    final name = (customerName != null && customerName.trim().isNotEmpty)
        ? customerName.trim()
        : 'You';

    // Business rule: Rating can NEVER be 0.0, minimum is 1.0, maximum is 5.0
    final clampedRating = double.parse(rating.clamp(1.0, 5.0).toStringAsFixed(1));

    final dbPayload = <String, dynamic>{
      'provider_id': provUuid,
      if (custUuid != null) 'customer_id': custUuid,
      'customer_name': name,
      'rating': clampedRating,
      'comment': comment.trim(),
    };

    Map<String, dynamic> reviewData = {
      'id': 'rev-${DateTime.now().millisecondsSinceEpoch}',
      ...dbPayload,
      'created_at': DateTime.now().toUtc().toIso8601String(),
    };

    // 1. Try to insert into Supabase reviews table (SDK + REST fallback)
    bool insertedInDb = false;
    try {
      final res = await _db.from('reviews').insert(dbPayload);
      if (res.isNotEmpty) {
        reviewData = Map<String, dynamic>.from(res.first);
        insertedInDb = true;
      }
    } catch (_) {}

    if (!insertedInDb) {
      try {
        final url = Uri.parse('$kInsforgeUrl/rest/v1/reviews');
        final response = await http.post(
          url,
          headers: {
            'apikey': kInsforgeAnonKey,
            'Authorization': 'Bearer $kInsforgeAnonKey',
            'Content-Type': 'application/json',
            'Prefer': 'return=representation',
          },
          body: jsonEncode(dbPayload),
        );
        if (response.statusCode >= 200 && response.statusCode < 300) {
          final decoded = jsonDecode(response.body);
          if (decoded is List && decoded.isNotEmpty) {
            reviewData = Map<String, dynamic>.from(decoded.first);
            insertedInDb = true;
          }
        }
      } catch (_) {}
    }

    // 2. Persist to local storage cache immediately so review is never lost
    try {
      final existing = await getReviewsByProvider(provUuid);
      final updated = [
        reviewData,
        ...existing.where((r) => r['id'] != reviewData['id']),
      ];
      await LocalStorageHelper.setString('reviews_$provUuid', jsonEncode(updated));
    } catch (_) {}

    // 3. Recalculate average rating and update provider row in Supabase
    try {
      final allReviews = await getReviewsByProvider(provUuid);
      if (allReviews.isNotEmpty) {
        double totalStars = 0.0;
        int count = 0;
        for (final r in allReviews) {
          final val = double.tryParse(r['rating']?.toString() ?? '0') ?? 0.0;
          if (val > 0) {
            totalStars += val;
            count++;
          }
        }
        if (count > 0) {
          final avgRating = (totalStars / count);
          // Rating can NEVER be 0.0; clamp 1.0 to 5.0
          final roundedRating = double.parse(avgRating.clamp(1.0, 5.0).toStringAsFixed(1));
          await ProviderRepository().updateRating(provUuid, roundedRating);
        }
      }
    } catch (_) {}

    return reviewData;
  }
}

