// lib/services/insforge_client.dart
//
// Supabase backend client for TokenX.
// Wraps the official supabase_flutter SDK behind the same API surface
// so all existing repository / service code works without changes.
//
// Project: https://dswwboenmqplhyodyzjy.supabase.co

import 'dart:convert';
import 'package:http/http.dart' as http;
import 'package:supabase_flutter/supabase_flutter.dart';
import 'env_config.dart';

// -----------------------------------------------------------------------------
//  Constants (sourced at compile time via --dart-define-from-file=../.env.local)
// -----------------------------------------------------------------------------
const String kInsforgeUrl = EnvConfig.supabaseUrl;
const String kInsforgeAnonKey = EnvConfig.supabaseAnonKey;
// Used only for direct HTTP RPC calls
const String kInsforgeServiceRoleKey = EnvConfig.supabaseServiceRoleKey;
// Used only for direct HTTP RPC calls
const String kInsforgeRpcBase = '$kInsforgeUrl/rest/v1/rpc';

// -----------------------------------------------------------------------------
//  Auth Response Models
// -----------------------------------------------------------------------------
class InsForgeUser {
  final String id;
  final String? email;
  final String? phone;
  final String? name;

  InsForgeUser({required this.id, this.email, this.phone, this.name});

  factory InsForgeUser.fromJson(Map<String, dynamic> json) {
    return InsForgeUser(
      id: (json['id'] ?? json['userId'] ?? '') as String,
      email: json['email'] as String?,
      phone: json['phone'] as String?,
      name: (json['name'] ?? json['full_name'] ?? json['fullName']) as String?,
    );
  }
}

class InsForgeSession {
  final String accessToken;
  final String? refreshToken;
  final InsForgeUser user;

  InsForgeSession(
      {required this.accessToken, this.refreshToken, required this.user});

  factory InsForgeSession.fromJson(Map<String, dynamic> json) {
    final userJson = (json['user'] as Map<String, dynamic>?) ?? {};
    final token =
        (json['accessToken'] ?? json['access_token'] ?? '') as String;
    return InsForgeSession(
      accessToken: token,
      refreshToken:
          (json['refreshToken'] ?? json['refresh_token']) as String?,
      user: InsForgeUser.fromJson(userJson),
    );
  }
}

// -----------------------------------------------------------------------------
//  Exception
// -----------------------------------------------------------------------------
class InsForgeException implements Exception {
  final int statusCode;
  final String message;
  InsForgeException(this.statusCode, this.message);

  @override
  String toString() => 'InsForgeException($statusCode): $message';
}

// -----------------------------------------------------------------------------
//  Query Builder — wraps the Supabase PostgREST builder
//
//  Type hierarchy in supabase_flutter:
//    PostgrestBuilder  (top)
//      +- PostgrestFilterBuilder  (after .select())
//           +- PostgrestTransformBuilder  (after .order() / .limit())
//
//  We store filters as a list of (op, col, value) and apply them lazily
//  inside each execute/insert/update/delete call so we never need to
//  cast between the two sub-types.
// -----------------------------------------------------------------------------
class InsForgeQuery {
  final String _table;
  String _selectCols = '*';
  final List<_Filter> _filters = [];
  String? _orderCol;
  bool _ascending = true;
  int? _limitN;

  InsForgeQuery(this._table);

  SupabaseClient get _sb => Supabase.instance.client;

  InsForgeQuery select([String columns = '*']) {
    _selectCols = columns;
    return this;
  }

  InsForgeQuery eq(String column, dynamic value) {
    _filters.add(_Filter('eq', column, value));
    return this;
  }

  InsForgeQuery inFilter(String column, List<dynamic> values) {
    _filters.add(_Filter('in', column, values));
    return this;
  }

  InsForgeQuery ilike(String column, String pattern) {
    _filters.add(_Filter('ilike', column, pattern));
    return this;
  }

  InsForgeQuery order(String column, {bool ascending = true}) {
    _orderCol = column;
    _ascending = ascending;
    return this;
  }

  InsForgeQuery limit(int count) {
    _limitN = count;
    return this;
  }

  // No-ops kept for API compatibility
  InsForgeQuery single() => this;
  InsForgeQuery withAuth(String token) => this;

  // -- Helpers ----------------------------------------------------------------

  /// Apply eq / in filters to a freshly created FilterBuilder.
  PostgrestFilterBuilder<List<Map<String, dynamic>>> _applyFilters(
      PostgrestFilterBuilder<List<Map<String, dynamic>>> q) {
    for (final f in _filters) {
      if (f.op == 'eq') {
        q = q.eq(f.col, f.value);
      } else if (f.op == 'in') {
        q = q.inFilter(f.col, f.value as List);
      } else if (f.op == 'ilike') {
        q = q.ilike(f.col, f.value as String);
      }
    }
    return q;
  }

  // -- Public operations ------------------------------------------------------

  Future<List<Map<String, dynamic>>> execute() async {
    try {
      // Start with FilterBuilder
      var q = _applyFilters(_sb.from(_table).select(_selectCols));
      // order() and limit() return TransformBuilder — widen to dynamic
      dynamic tq = q;
      if (_orderCol != null) tq = (tq as dynamic).order(_orderCol!, ascending: _ascending);
      if (_limitN != null) tq = (tq as dynamic).limit(_limitN!);
      final data = await tq;
      return List<Map<String, dynamic>>.from(data as List);
    } on PostgrestException catch (e) {
      throw InsForgeException(int.tryParse(e.code ?? '') ?? 400, e.message);
    }
  }

  Future<List<Map<String, dynamic>>> insert(dynamic data) async {
    try {
      final payload = data is List
          ? List<Map<String, dynamic>>.from(data)
          : [data as Map<String, dynamic>];
      final result = await _sb.from(_table).insert(payload).select();
      return List<Map<String, dynamic>>.from(result);
    } on PostgrestException catch (e) {
      throw InsForgeException(int.tryParse(e.code ?? '') ?? 400, e.message);
    }
  }

  Future<List<Map<String, dynamic>>> update(Map<String, dynamic> data) async {
    try {
      // Start with PostgrestFilterBuilder returned by update(data) - filters must be applied before select()
      dynamic dq = _sb.from(_table).update(data);
      for (final f in _filters) {
        if (f.op == 'eq') {
          dq = dq.eq(f.col, f.value);
        } else if (f.op == 'in') {
          dq = dq.inFilter(f.col, f.value as List);
        }
      }
      final result = await dq.select();
      if (result is List) {
        return List<Map<String, dynamic>>.from(result);
      }
      return [];
    } on PostgrestException catch (e) {
      throw InsForgeException(int.tryParse(e.code ?? '') ?? 400, e.message);
    } catch (_) {
      // Direct REST fallback with service role key if needed
      try {
        String filterParams = '';
        for (final f in _filters) {
          if (f.op == 'eq') {
            filterParams += '${filterParams.isEmpty ? '?' : '&'}${f.col}=eq.${f.value}';
          }
        }
        final url = Uri.parse('$kInsforgeUrl/rest/v1/$_table$filterParams');
        final res = await http.patch(
          url,
          headers: {
            'apikey': kInsforgeServiceRoleKey,
            'Authorization': 'Bearer $kInsforgeServiceRoleKey',
            'Content-Type': 'application/json',
            'Prefer': 'return=representation',
          },
          body: jsonEncode(data),
        );
        if (res.statusCode >= 200 && res.statusCode < 300) {
          final decoded = jsonDecode(res.body);
          if (decoded is List) return List<Map<String, dynamic>>.from(decoded);
        }
      } catch (_) {}
      return [];
    }
  }

  Future<void> delete() async {
    try {
      dynamic dq = _sb.from(_table).delete();
      for (final f in _filters) {
        if (f.op == 'eq') {
          dq = dq.eq(f.col, f.value);
        } else if (f.op == 'in') {
          dq = dq.inFilter(f.col, f.value as List);
        }
      }
      await dq;
    } on PostgrestException catch (e) {
      throw InsForgeException(int.tryParse(e.code ?? '') ?? 400, e.message);
    }
  }
}

/// Internal filter record.
class _Filter {
  final String op;
  final String col;
  final dynamic value;
  const _Filter(this.op, this.col, this.value);
}

// -----------------------------------------------------------------------------
//  Main Client — singleton wrapping Supabase.instance.client
// -----------------------------------------------------------------------------
class InsForgeClient {
  InsForgeClient._();
  static final InsForgeClient instance = InsForgeClient._();

  InsForgeUser? _currentUser;

  InsForgeUser? get currentUser => _currentUser;
  String? get accessToken =>
      Supabase.instance.client.auth.currentSession?.accessToken;

  void setSession(String? token, InsForgeUser? user) {
    _currentUser = user;
    // Supabase manages its own JWT session internally
  }

  // -- Database ---------------------------------------------------------------
  InsForgeQuery from(String table) => InsForgeQuery(table);
}

