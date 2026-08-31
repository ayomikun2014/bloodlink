// ============================================================================
// lib/core/enums/app_enums.dart
//
// Every enum stored in Firestore has:
//   .value          — the lowercase string written to the database
//   .fromString()   — safe parser (won't throw on unknown input)
//   .displayName    — human-readable label for the UI
//
// WHY ENUMS: without them one screen writes "Emergency" and another writes
// "emergency" and the query silently returns nothing. Enums eliminate typos.
// ============================================================================

// ── UserRole ─────────────────────────────────────────────────────────────────

/// The role a user account is assigned at registration.
/// `donor`  — a blood donor using the mobile app.
/// `staff`  — hospital / blood bank staff who manage inventory and requests.
/// `admin`  — system administrator with full access including the web panel.
enum UserRole {
  donor('donor'),
  staff('staff'),
  admin('admin');

  const UserRole(this.value);

  /// The string written to Firestore. Never use .name — use .value.
  final String value;

  /// Safely parse a Firestore string back to a [UserRole].
  /// Defaults to [UserRole.donor] on any unknown input.
  static UserRole fromString(String? s) {
    assert(
      s == null || const ['donor', 'staff', 'admin'].contains(s),
      'Unknown UserRole "$s" in Firestore — check the role field.',
    );
    return switch (s) {
      'staff' => UserRole.staff,
      'admin' => UserRole.admin,
      _ => UserRole.donor,
    };
  }

  /// Human-readable label for display in the UI.
  String get displayName => switch (this) {
        UserRole.donor => 'Donor',
        UserRole.staff => 'Staff',
        UserRole.admin => 'Administrator',
      };
}

// ── Gender ────────────────────────────────────────────────────────────────────

enum Gender {
  male('male'),
  female('female');

  const Gender(this.value);
  final String value;

  static Gender fromString(String? s) {
    assert(
      s == null || const ['male', 'female'].contains(s),
      'Unknown Gender "$s" in Firestore — check the gender field.',
    );
    return switch (s) {
      'female' => Gender.female,
      _ => Gender.male,
    };
  }

  String get displayName => switch (this) {
        Gender.male => 'Male',
        Gender.female => 'Female',
      };
}

// ── RequestUrgency ────────────────────────────────────────────────────────────

/// How urgently a patient needs blood.
/// Used to sort the open-requests list and determine notification aggressiveness.
enum RequestUrgency {
  routine('routine'),
  urgent('urgent'),
  emergency('emergency');

  const RequestUrgency(this.value);
  final String value;

  static RequestUrgency fromString(String? s) {
    assert(
      s == null || const ['routine', 'urgent', 'emergency'].contains(s),
      'Unknown RequestUrgency "$s" in Firestore — check the urgency field.',
    );
    return switch (s) {
      'urgent' => RequestUrgency.urgent,
      'emergency' => RequestUrgency.emergency,
      _ => RequestUrgency.routine,
    };
  }

  String get displayName => switch (this) {
        RequestUrgency.routine => 'Routine',
        RequestUrgency.urgent => 'Urgent',
        RequestUrgency.emergency => 'Emergency',
      };

  /// Numeric priority used for sorting. Higher number = higher priority.
  int get priority => switch (this) {
        RequestUrgency.emergency => 3,
        RequestUrgency.urgent => 2,
        RequestUrgency.routine => 1,
      };
}

// ── RequestStatus ─────────────────────────────────────────────────────────────

enum RequestStatus {
  pending('pending'),
  matched('matched'),
  fulfilled('fulfilled'),
  cancelled('cancelled');

  const RequestStatus(this.value);
  final String value;

  static RequestStatus fromString(String? s) {
    assert(
      s == null || const ['pending', 'matched', 'fulfilled', 'cancelled'].contains(s),
      'Unknown RequestStatus "$s" in Firestore — check the status field.',
    );
    return switch (s) {
      'matched' => RequestStatus.matched,
      'fulfilled' => RequestStatus.fulfilled,
      'cancelled' => RequestStatus.cancelled,
      _ => RequestStatus.pending,
    };
  }

  String get displayName => switch (this) {
        RequestStatus.pending => 'Pending',
        RequestStatus.matched => 'Donor Matched',
        RequestStatus.fulfilled => 'Fulfilled',
        RequestStatus.cancelled => 'Cancelled',
      };
}

// ── UnitStatus ────────────────────────────────────────────────────────────────

/// Lifecycle state of a single blood bag in inventory.
enum UnitStatus {
  available('available'),
  reserved('reserved'),
  used('used'),
  expired('expired'),
  discarded('discarded');

  const UnitStatus(this.value);
  final String value;

  // ⚠️  SAFETY: an unknown status defaulting to 'available' could make a
  // discarded or used blood bag appear issuable. The assert below will catch
  // this in debug mode. In production the unit will appear available, which is
  // safer than crashing — but the data integrity issue must be investigated.
  static UnitStatus fromString(String? s) {
    assert(
      s == null ||
          const ['available', 'reserved', 'used', 'expired', 'discarded']
              .contains(s),
      'Unknown UnitStatus "$s" in Firestore — a blood unit may be misclassified!',
    );
    return switch (s) {
      'reserved' => UnitStatus.reserved,
      'used' => UnitStatus.used,
      'expired' => UnitStatus.expired,
      'discarded' => UnitStatus.discarded,
      _ => UnitStatus.available,
    };
  }

  String get displayName => switch (this) {
        UnitStatus.available => 'Available',
        UnitStatus.reserved => 'Reserved',
        UnitStatus.used => 'Used',
        UnitStatus.expired => 'Expired',
        UnitStatus.discarded => 'Discarded',
      };
}

// ── DonationStatus ────────────────────────────────────────────────────────────

enum DonationStatus {
  scheduled('scheduled'),
  completed('completed'),
  cancelled('cancelled');

  const DonationStatus(this.value);
  final String value;

  static DonationStatus fromString(String? s) {
    assert(
      s == null || const ['scheduled', 'completed', 'cancelled'].contains(s),
      'Unknown DonationStatus "$s" in Firestore — check the status field.',
    );
    return switch (s) {
      'completed' => DonationStatus.completed,
      'cancelled' => DonationStatus.cancelled,
      _ => DonationStatus.scheduled,
    };
  }

  String get displayName => switch (this) {
        DonationStatus.scheduled => 'Scheduled',
        DonationStatus.completed => 'Completed',
        DonationStatus.cancelled => 'Cancelled',
      };
}

// ── NotificationType ──────────────────────────────────────────────────────────

enum NotificationType {
  request('request'),
  reminder('reminder'),
  eligibility('eligibility'),
  system('system');

  const NotificationType(this.value);
  final String value;

  static NotificationType fromString(String? s) {
    // No assert here: this runs inside NotificationModel.fromMap, which is
    // called from a realtime stream's .map() transformer (see
    // NotificationService.streamForUser). An assert throwing there kills the
    // ENTIRE inbox stream on one bad row — every other field in this codebase
    // fails soft to a fallback specifically to avoid that (see db_parse.dart).
    // This bug is exactly why the badge count kept working (it counts raw
    // rows, no model parsing) while the notification list silently went
    // empty: streamUnreadCount never went through this parser at all.
    return switch (s) {
      'reminder' => NotificationType.reminder,
      'eligibility' => NotificationType.eligibility,
      'system' => NotificationType.system,
      _ => NotificationType.request,
    };
  }

  String get displayName => switch (this) {
        NotificationType.request => 'Blood Request',
        NotificationType.reminder => 'Reminder',
        NotificationType.eligibility => 'Eligibility Update',
        NotificationType.system => 'System',
      };
}

// ── ViewState ─────────────────────────────────────────────────────────────────

/// UI state used by Providers to drive loading indicators and error banners.
enum ViewState {
  idle('idle'),
  loading('loading'),
  success('success'),
  error('error');

  const ViewState(this.value);
  final String value;

  static ViewState fromString(String? s) => switch (s) {
        'loading' => ViewState.loading,
        'success' => ViewState.success,
        'error' => ViewState.error,
        _ => ViewState.idle,
      };

  String get displayName => switch (this) {
        ViewState.idle => 'Idle',
        ViewState.loading => 'Loading',
        ViewState.success => 'Success',
        ViewState.error => 'Error',
      };
}
