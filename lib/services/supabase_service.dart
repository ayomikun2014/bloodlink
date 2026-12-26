// ============================================================================
// lib/services/supabase_service.dart
//
// Base service that every other service extends or composes.
// Replaces the old FirebaseService — same role, same method names, same
// contracts, so the services built on top of it barely changed.
//
// WHY: without this, every service repeats the same try/catch + map boilerplate
// for every database read. Centralising it means one fix propagates everywhere.
//
// ARCHITECTURE: SupabaseService is the ONLY class (other than DbTables) that is
// allowed to hold a reference to the Supabase client. Services that extend
// SupabaseService get it through inheritance. Never reach for
// Supabase.instance.client from UI or provider code.
// ============================================================================

import 'dart:io';
import 'dart:typed_data';

import 'package:firebase_messaging/firebase_messaging.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import 'package:bloodlink/core/constants/db_tables.dart';
import 'package:bloodlink/core/errors/app_exception.dart';

/// Base class providing typed Supabase helpers and SDK accessors.
///
/// All BloodLink services extend this class.
class SupabaseService {
  // ── SDK instances ─────────────────────────────────────────────────────────

  /// The Supabase client (database, auth, storage, realtime, functions).
  SupabaseClient get db => Supabase.instance.client;

  /// Authentication client.
  GoTrueClient get auth => db.auth;

  /// Storage client.
  SupabaseStorageClient get storage => db.storage;

  /// Firebase Cloud Messaging — the ONLY piece of Firebase still in the app.
  /// FCM is free on the Spark plan; it was Cloud Functions that needed Blaze.
  /// Push delivery is triggered server-side by the send-push Edge Function.
  FirebaseMessaging get messaging => FirebaseMessaging.instance;

  // ── Current user ──────────────────────────────────────────────────────────

  /// The id of the currently signed-in user, or null if not logged in.
  String? get currentUid => auth.currentUser?.id;

  // ── Generic read helpers ──────────────────────────────────────────────────
  //
  // These wrap every database call in a try/catch and re-throw AppException so
  // callers never need to handle a raw PostgrestException.
  //
  // Each takes the query builder itself (which is a Future) rather than a table
  // name, so services keep full freedom to compose filters while still getting
  // uniform mapping and error handling.

  /// Awaits a single-row query and maps it to [T].
  ///
  /// Returns null when the row does not exist — pair it with `.maybeSingle()`,
  /// not `.single()`, which throws on an empty result.
  Future<T?> getDoc<T>(
    Future<Map<String, dynamic>?> query,
    T Function(Map<String, dynamic> data, String id) fromMap, {
    String idKey = DbTables.idKey,
  }) async {
    try {
      final row = await query;
      if (row == null) return null;
      return fromMap(row, '${row[idKey]}');
    } catch (e) {
      throw AppException.fromDatabase(e);
    }
  }

  /// Awaits a multi-row query and maps the results to a list of [T].
  ///
  /// Returns an empty list when the query finds no rows.
  Future<List<T>> getList<T>(
    Future<List<Map<String, dynamic>>> query,
    T Function(Map<String, dynamic> data, String id) fromMap, {
    String idKey = DbTables.idKey,
  }) async {
    try {
      final rows = await query;
      return rows.map((r) => fromMap(r, '${r[idKey]}')).toList();
    } catch (e) {
      throw AppException.fromDatabase(e);
    }
  }

  // ── Generic stream helpers ────────────────────────────────────────────────
  //
  // ⚠️  Supabase realtime streams accept at most ONE filter and cannot express
  //     compound conditions. Where a query needs more than that, the service
  //     filters the remaining conditions in Dart via mapRows/.map() — see
  //     RequestService.streamRequestsForDonor for the pattern. The result set
  //     is identical; only where the filtering happens differs.
  //
  // ⚠️  A stream only emits updates if its table is in the supabase_realtime
  //     publication. schema.sql SECTION 5 adds all six streamed tables. Without
  //     it a stream yields its first snapshot and then goes quiet — the UI
  //     looks frozen rather than erroring, which is a nasty thing to debug.

  /// Maps a realtime row stream to a live list of [T].
  Stream<List<T>> streamList<T>(
    Stream<List<Map<String, dynamic>>> stream,
    T Function(Map<String, dynamic> data, String id) fromMap, {
    String idKey = DbTables.idKey,
  }) {
    return stream
        .map((rows) => rows.map((r) => fromMap(r, '${r[idKey]}')).toList())
        .handleError((Object e) {
          throw AppException.fromDatabase(e);
        });
  }

  /// Maps a realtime row stream to a live single nullable [T].
  ///
  /// Emits null when the row is deleted or the filter matches nothing.
  Stream<T?> streamDoc<T>(
    Stream<List<Map<String, dynamic>>> stream,
    T Function(Map<String, dynamic> data, String id) fromMap, {
    String idKey = DbTables.idKey,
  }) {
    return stream
        .map((rows) {
          if (rows.isEmpty) return null;
          final row = rows.first;
          return fromMap(row, '${row[idKey]}');
        })
        .handleError((Object e) {
          throw AppException.fromDatabase(e);
        });
  }

  /// Maps already-fetched rows to models. Used when a stream needs extra
  /// filtering in Dart before mapping.
  List<T> mapRows<T>(
    List<Map<String, dynamic>> rows,
    T Function(Map<String, dynamic> data, String id) fromMap, {
    String idKey = DbTables.idKey,
  }) {
    return rows.map((r) => fromMap(r, '${r[idKey]}')).toList();
  }

  // ── Storage helpers ───────────────────────────────────────────────────────
  //
  // upsert: true because a user re-uploading their photo overwrites the same
  // object name ("<uid>.jpg"); without it the second upload fails as a duplicate.
  //
  // ── WHY THE ?v= SUFFIX ────────────────────────────────────────────────────
  // Supabase public URLs are stable AND CDN-cached. Overwriting the object does
  // not change its URL, so a donor who updates their photo would keep seeing
  // the old one until the cache expired — and cached_network_image would hold
  // it longer still. Appending the upload time makes each new upload a distinct
  // URL, forcing both caches to refetch. Firebase avoided this by baking a
  // fresh token into every download URL; this is the equivalent.

  /// Uploads a profile photo and returns its public URL.
  Future<String> uploadProfilePhoto(String uid, File file) async {
    try {
      final path = DbTables.profilePhotoPath(uid);
      await storage
          .from(DbTables.profilePhotoBucket)
          .upload(
            path,
            file,
            fileOptions: const FileOptions(
              contentType: 'image/jpeg',
              upsert: true,
            ),
          );
      return _publicUrl(DbTables.profilePhotoBucket, path);
    } catch (e) {
      throw AppException.fromStorage(e);
    }
  }

  /// Uploads a blood test verification document and returns its public URL.
  Future<String> uploadBloodTestDocument(String uid, File file) async {
    try {
      final path = DbTables.bloodTestPath(uid);
      await storage
          .from(DbTables.bloodTestBucket)
          .upload(
            path,
            file,
            fileOptions: const FileOptions(
              contentType: 'image/jpeg',
              upsert: true,
            ),
          );
      return _publicUrl(DbTables.bloodTestBucket, path);
    } catch (e) {
      throw AppException.fromStorage(e);
    }
  }

  /// Uploads blood test document bytes (the web path, where dart:io File is
  /// unavailable) and returns its public URL.
  Future<String> uploadBloodTestBytes(String uid, Uint8List bytes) async {
    try {
      final path = DbTables.bloodTestPath(uid);
      await storage
          .from(DbTables.bloodTestBucket)
          .uploadBinary(
            path,
            bytes,
            fileOptions: const FileOptions(
              contentType: 'image/jpeg',
              upsert: true,
            ),
          );
      return _publicUrl(DbTables.bloodTestBucket, path);
    } catch (e) {
      throw AppException.fromStorage(e);
    }
  }

  String _publicUrl(String bucket, String path) {
    final base = storage.from(bucket).getPublicUrl(path);
    return '$base?v=${DateTime.now().millisecondsSinceEpoch}';
  }

  // ── Audit logging ─────────────────────────────────────────────────────────

  /// Writes an audit entry to blood_logs.
  ///
  /// Call this after any significant write operation (registration, donation
  /// confirmed, request fulfilled, user deactivated, etc.) so there is always
  /// an audit trail for the admin to review.
  ///
  /// This method is fire-and-forget — it does NOT throw on failure so a logging
  /// error never blocks the main operation.
  ///
  /// The `timestamp` column is omitted deliberately: its `default now()` is
  /// evaluated by Postgres, so the recorded time cannot be influenced by a
  /// device with a wrong clock. That is what FieldValue.serverTimestamp() gave.
  Future<void> log(String action, {Map<String, dynamic>? details}) async {
    try {
      await db.from(DbTables.logs).insert({
        'action': action,
        'performedBy': currentUid,
        'details': details ?? <String, dynamic>{},
      });
    } catch (_) {
      // Logging must never crash the calling code.
      // In production, hook this up to a remote monitoring service.
    }
  }

  /// Live stream of the most recent audit log rows, newest first.
  ///
  /// Returns raw rows rather than a model because the audit view renders the
  /// `details` jsonb generically — every action type stores a different shape
  /// in there, so there is no one model that would fit.
  ///
  /// Reading this is restricted to staff and admins by RLS.
  Stream<List<Map<String, dynamic>>> streamRecentLogs({int limit = 50}) {
    return db
        .from(DbTables.logs)
        .stream(primaryKey: [DbTables.idKey])
        .order('timestamp', ascending: false)
        .limit(limit);
  }
}
