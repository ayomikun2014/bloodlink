// ============================================================================
// lib/models/access_code_model.dart
//
// Represents one row in the blood_access_codes table.
//
// An admin generates a code and shares it (verbally, by message, on a notice
// board) with hospital staff. Anyone holding a valid code can self-register
// as staff from the "Hospital Staff" tab on the register screen. The code
// stays valid for any number of registrations — there is no expiry and no
// per-use limit — until an admin revokes or deletes it.
// ============================================================================

import 'package:bloodlink/core/utils/db_parse.dart';

/// An admin-issued code that authorises self-registration as hospital staff.
///
/// Immutable — use [copyWith] to create modified copies.
class AccessCodeModel {
  final String id;
  final String code;

  /// Admin's own note for what this code was issued for
  /// (e.g. "General Hospital — Nursing Dept"). Purely descriptive.
  final String? label;

  /// UID of the admin who generated this code.
  final String? createdBy;

  /// Whether the code currently accepts new registrations.
  final bool isActive;

  /// Running count of how many staff have registered with this code.
  final int usesCount;

  final DateTime createdAt;

  /// When the code was revoked. Null while [isActive] is true.
  final DateTime? revokedAt;

  const AccessCodeModel({
    required this.id,
    required this.code,
    this.label,
    this.createdBy,
    required this.isActive,
    required this.usesCount,
    required this.createdAt,
    this.revokedAt,
  });

  // ── Database ──────────────────────────────────────────────────────────────

  factory AccessCodeModel.fromMap(Map<String, dynamic> map, String id) {
    return AccessCodeModel(
      id: id,
      code: map['code'] as String? ?? '',
      label: map['label'] as String?,
      createdBy: map['createdBy'] as String? ?? map['created_by'] as String?,
      isActive: Db.boolOr(map['isActive'] ?? map['is_active'], true),
      usesCount: Db.intOr(map['usesCount'] ?? map['uses_count'], 0),
      createdAt: Db.dateOr(
        map['createdAt'] ?? map['created_at'],
        DateTime.now(),
      ),
      revokedAt: Db.date(map['revokedAt'] ?? map['revoked_at']),
    );
  }

  Map<String, dynamic> toMap() {
    return {
      'code': code,
      'label': label,
      'createdBy': createdBy,
      'isActive': isActive,
      'usesCount': usesCount,
      'createdAt': Db.iso(createdAt),
      'revokedAt': Db.iso(revokedAt),
    };
  }

  // ── copyWith ──────────────────────────────────────────────────────────────

  AccessCodeModel copyWith({
    bool? isActive,
    int? usesCount,
    DateTime? revokedAt,
    bool clearRevokedAt = false,
  }) {
    return AccessCodeModel(
      id: id,
      code: code,
      label: label,
      createdBy: createdBy,
      isActive: isActive ?? this.isActive,
      usesCount: usesCount ?? this.usesCount,
      createdAt: createdAt,
      revokedAt: clearRevokedAt ? null : revokedAt ?? this.revokedAt,
    );
  }

  @override
  String toString() =>
      'AccessCodeModel(code: $code, active: $isActive, uses: $usesCount)';
}
