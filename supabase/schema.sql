-- ============================================================================
-- BloodLink — Supabase / PostgreSQL schema
--
-- Replaces the former Firestore layout:
--     blood_system/app/{blood_users, blood_donors, blood_units,
--                       blood_requests, blood_donations, blood_logs}
--     blood_system/app/blood_users/{uid}/blood_notifications
--
-- ██ WHY THE COLUMN NAMES ARE camelCase AND QUOTED ██
--     The Dart models' toMap()/fromMap() use camelCase keys ('fullName',
--     'bloodGroup', 'isEligible', ...) and the services filter on those exact
--     strings. Naming the Postgres columns identically means the entire Dart
--     data layer keeps working with zero renaming — no silent typo can slip in
--     across ~150 field mappings. PostgREST passes these identifiers straight
--     through, so `.eq('bloodGroup', 'O-')` resolves correctly.
--
--     The cost: every reference in raw SQL must be double-quoted. That is a
--     deliberate, one-time cost paid here so the app layer stays untouched.
--
-- Run this ONCE in: Supabase Dashboard -> SQL Editor -> New query -> Run.
-- It is idempotent: safe to re-run.
-- ============================================================================

-- ── Extensions ──────────────────────────────────────────────────────────────
create extension if not exists "pgcrypto";   -- gen_random_uuid()
create extension if not exists "pg_net";     -- async HTTP from triggers -> Edge Functions


-- ============================================================================
-- SECTION 1 — TABLES
-- ============================================================================

-- ── 1.1  blood_users ────────────────────────────────────────────────────────
-- One row per account (donor, staff, admin). PK mirrors auth.users.id, exactly
-- as the Firestore doc ID mirrored the Firebase Auth uid.
create table if not exists public.blood_users (
  uid                     uuid primary key references auth.users(id) on delete cascade,
  "fullName"              text        not null default '',
  email                   text        not null default '',
  phone                   text        not null default '',
  role                    text        not null default 'donor'
                          check (role in ('donor', 'staff', 'admin')),
  "bloodGroup"            text        not null default '',
  gender                  text        not null default 'male'
                          check (gender in ('male', 'female')),
  "dateOfBirth"           timestamptz not null default '1990-01-01',
  "photoUrl"              text,
  "fcmToken"              text,
  hospital                text,
  -- Staff only. jsonb {"latitude": <double>, "longitude": <double>} — same
  -- shape as blood_donors.location. Captured at registration, editable later
  -- from the raise-request screen.
  "hospitalLocation"      jsonb,
  "isActive"              boolean     not null default true,
  "createdAt"             timestamptz not null default now(),
  "verificationStatus"    text        not null default 'pending'
                          check ("verificationStatus" in ('pending', 'verified', 'scheduled')),
  "bloodTestUrl"          text,
  "scheduledTestDate"     timestamptz,
  "scheduledTestHospital" text,
  "scheduledTestAddress"  text,
  "scheduledTestIsPaid"   boolean,
  "scheduledTestCost"     text,
  "scheduledTestNotes"    text
);

-- Phone must be unique — AuthService checked this with a query before insert.
-- Enforcing it here makes the rule impossible to bypass from a client.
create unique index if not exists blood_users_phone_key
  on public.blood_users (phone) where phone <> '';

create index if not exists blood_users_role_idx        on public.blood_users (role);
create index if not exists blood_users_bloodgroup_idx  on public.blood_users ("bloodGroup");
create index if not exists blood_users_createdat_idx   on public.blood_users ("createdAt" desc);
-- Covers DonorService.findCandidates() step 1.
create index if not exists blood_users_candidate_idx
  on public.blood_users ("bloodGroup", role, "verificationStatus", "isActive");

-- Safe to re-run against a database created before "hospitalLocation" existed —
-- `create table if not exists` above does nothing on an existing table, so the
-- column has to be added explicitly here.
alter table public.blood_users add column if not exists "hospitalLocation" jsonb;


-- ── 1.2  blood_donors ───────────────────────────────────────────────────────
-- Donor-only profile. PK = the same uid as blood_users, as before.
-- `location` is jsonb {"latitude": <double>, "longitude": <double>} — the
-- exact shape the Dart GeoPoint class serialises to. No PostGIS needed:
-- distance is already computed in Dart by LocationService.distanceKm().
create table if not exists public.blood_donors (
  uid                   uuid primary key references public.blood_users(uid) on delete cascade,
  "weightKg"            double precision not null default 0,
  "lastDonationDate"    timestamptz,
  "totalDonations"      integer     not null default 0,
  "availableToDonate"   boolean     not null default true,
  "isEligible"          boolean     not null default false,
  "ineligibilityReason" text,
  location              jsonb,
  address               text        not null default '',
  "medicalConditions"   text[]      not null default '{}',
  "updatedAt"           timestamptz not null default now()
);

create index if not exists blood_donors_updatedat_idx on public.blood_donors ("updatedAt" desc);
-- Covers DonorService.findCandidates() step 2.
create index if not exists blood_donors_eligible_idx
  on public.blood_donors ("isEligible", "availableToDonate");


-- ── 1.3  blood_units ────────────────────────────────────────────────────────
create table if not exists public.blood_units (
  id                 uuid primary key default gen_random_uuid(),
  "bloodGroup"       text        not null default '',
  "volumeMl"         integer     not null default 450,
  "collectionDate"   timestamptz not null default now(),
  "expiryDate"       timestamptz not null default now(),
  status             text        not null default 'available'
                     check (status in ('available', 'reserved', 'used', 'expired', 'discarded')),
  "donorId"          uuid        references public.blood_users(uid) on delete set null,
  "donorName"        text        not null default '',
  "donationId"       uuid,
  "storageLocation"  text        not null default '',
  "addedBy"          text        not null default '',
  "usedForRequestId" uuid,
  "reserveReason"    text,
  "createdAt"        timestamptz not null default now()
);

create index if not exists blood_units_status_idx      on public.blood_units (status);
create index if not exists blood_units_group_idx       on public.blood_units ("bloodGroup");
create index if not exists blood_units_addedby_idx     on public.blood_units ("addedBy");
-- Covers the FIFO reservation scan and the stock-by-group aggregation.
create index if not exists blood_units_stock_idx
  on public.blood_units (status, "bloodGroup", "expiryDate");


-- ── 1.4  blood_requests ─────────────────────────────────────────────────────
-- `donorResponses` keeps the Firestore shape: a jsonb map keyed by donor uid,
-- each value {status, respondedAt, updatedAt}. Every BloodRequestModel getter
-- (pendingResponderCount, arrivedCount, ...) reads it unchanged.
create table if not exists public.blood_requests (
  id                 uuid primary key default gen_random_uuid(),
  "requesterId"      text        not null default '',
  "requesterName"    text        not null default '',
  "patientName"      text        not null default '',
  "bloodGroup"       text        not null default '',
  "unitsNeeded"      integer     not null default 1,
  "unitsFulfilled"   integer     not null default 0,
  urgency            text        not null default 'routine'
                     check (urgency in ('routine', 'urgent', 'emergency')),
  status             text        not null default 'pending'
                     check (status in ('pending', 'matched', 'fulfilled', 'cancelled')),
  hospital           text        not null default '',
  location           jsonb,
  reason             text        not null default '',
  "matchedDonorIds"  text[]      not null default '{}',
  "donorResponses"   jsonb       not null default '{}'::jsonb,
  "notifiedDonorIds" text[]      not null default '{}',
  "aiMatchSummary"   text,
  "createdAt"        timestamptz not null default now(),
  "fulfilledAt"      timestamptz
);

create index if not exists blood_requests_status_idx      on public.blood_requests (status);
create index if not exists blood_requests_requester_idx   on public.blood_requests ("requesterId");
create index if not exists blood_requests_createdat_idx   on public.blood_requests ("createdAt" desc);
create index if not exists blood_requests_open_idx
  on public.blood_requests (status, "bloodGroup", "createdAt" desc);


-- ── 1.5  blood_donations ────────────────────────────────────────────────────
create table if not exists public.blood_donations (
  id             uuid primary key default gen_random_uuid(),
  "donorId"      uuid        references public.blood_users(uid) on delete set null,
  "donorName"    text        not null default '',
  "bloodGroup"   text        not null default '',
  "volumeMl"     integer     not null default 450,
  "donationDate" timestamptz not null default now(),
  location       text        not null default '',   -- hospital NAME here, not GPS
  "verifiedBy"   text        not null default '',
  "requestId"    uuid        references public.blood_requests(id) on delete set null,
  status         text        not null default 'scheduled'
                 check (status in ('scheduled', 'completed', 'cancelled')),
  notes          text,
  "createdAt"    timestamptz not null default now()
);

create index if not exists blood_donations_donor_idx  on public.blood_donations ("donorId");
create index if not exists blood_donations_date_idx   on public.blood_donations ("donationDate" desc);
-- Covers getDonationsInRange() and countDonationsThisMonth().
create index if not exists blood_donations_range_idx
  on public.blood_donations (status, "donationDate");


-- ── 1.6  blood_notifications ────────────────────────────────────────────────
-- Was a Firestore SUBcollection under each user; now one flat table filtered by
-- "userId". Behaviour is identical because every read was already scoped by uid.
create table if not exists public.blood_notifications (
  id          uuid primary key default gen_random_uuid(),
  "userId"    uuid        not null references public.blood_users(uid) on delete cascade,
  title       text        not null default '',
  body        text        not null default '',
  type        text        not null default 'request'
              check (type in ('request', 'reminder', 'eligibility', 'system')),
  data        jsonb       not null default '{}'::jsonb,
  "isRead"    boolean     not null default false,
  "createdAt" timestamptz not null default now()
);

create index if not exists blood_notifications_user_idx
  on public.blood_notifications ("userId", "createdAt" desc);
create index if not exists blood_notifications_unread_idx
  on public.blood_notifications ("userId", "isRead");


-- ── 1.7  blood_logs ─────────────────────────────────────────────────────────
-- Append-only audit trail. Never updated, never deleted.
create table if not exists public.blood_logs (
  id            uuid primary key default gen_random_uuid(),
  action        text not null,
  "performedBy" text,
  details       jsonb not null default '{}'::jsonb,
  "timestamp"   timestamptz not null default now()
);

create index if not exists blood_logs_timestamp_idx on public.blood_logs ("timestamp" desc);


-- ── 1.8  blood_access_codes ─────────────────────────────────────────────────
-- Lets an admin authorise hospital staff to self-register instead of the admin
-- creating each account by hand. One code can be shared with an entire
-- department — it stays valid for any number of registrations until an admin
-- revokes or deletes it (no expiry, no per-use limit).
--
-- A code only ever grants the 'staff' role. Admin accounts are never
-- self-registerable — see SUPABASE_SETUP.md step 4.
create table if not exists public.blood_access_codes (
  id           uuid primary key default gen_random_uuid(),
  code         text        not null unique,
  label        text,
  "createdBy"  uuid        references public.blood_users(uid) on delete set null,
  "isActive"   boolean     not null default true,
  "usesCount"  integer     not null default 0,
  "createdAt"  timestamptz not null default now(),
  "revokedAt"  timestamptz
);

create index if not exists blood_access_codes_active_idx
  on public.blood_access_codes ("isActive");


-- ── 1.9  blood_alerts ───────────────────────────────────────────────────────
-- Emergency SMS dispatch queue. Inserting a row fires the send-sms-alert
-- Edge Function (see SECTION 6), replacing the onBloodAlertCreated function.
create table if not exists public.blood_alerts (
  id             uuid primary key default gen_random_uuid(),
  condition      text   not null,
  "hospitalName" text   not null,
  address        text   not null,
  recipients     text[] not null default '{}',
  "createdBy"    text,
  "createdAt"    timestamptz not null default now()
);


-- ============================================================================
-- SECTION 2 — ROLE HELPERS
--
-- SECURITY DEFINER is REQUIRED here. These functions read blood_users from
-- inside blood_users' own RLS policies; without SECURITY DEFINER that recurses
-- infinitely and every query fails with "infinite recursion detected".
-- ============================================================================

create or replace function public.auth_role()
returns text
language sql
stable
security definer
set search_path = public
as $$
  select role from public.blood_users where uid = auth.uid();
$$;

create or replace function public.is_staff_or_admin()
returns boolean
language sql
stable
security definer
set search_path = public
as $$
  select coalesce(
    (select role in ('staff', 'admin') from public.blood_users where uid = auth.uid()),
    false
  );
$$;

create or replace function public.is_admin()
returns boolean
language sql
stable
security definer
set search_path = public
as $$
  select coalesce(
    (select role = 'admin' from public.blood_users where uid = auth.uid()),
    false
  );
$$;


-- ── 2.1  Privileged-column guard on blood_users ─────────────────────────────
--
-- ⚠️  THIS CLOSES A PRIVILEGE-ESCALATION HOLE. Do not remove it.
--
-- blood_users_update permits `uid = auth.uid()`, which is required so people
-- can edit their own name, phone and photo. But RLS in Postgres is row-level,
-- not column-level: that same policy also let a user write ANY column on their
-- own row — including `role`. UserService.updateUser() sends the whole model
-- (role included) on every profile save, so the escalation was a single
-- PostgREST call away:
--
--     PATCH /rest/v1/blood_users?uid=eq.<own uid>   {"role":"admin"}
--
-- Any donor could make themselves an administrator. `is_staff_or_admin()` in
-- the same policy made it worse: staff could rewrite anyone else's row too.
-- The header of this file claims "even a tampered client cannot escalate";
-- that was only ever true of the registration path, not the update path.
--
-- A trigger is used rather than a policy because only a trigger can compare
-- OLD and NEW to see whether a *specific column* changed.
--
-- Trusted SECURITY DEFINER functions (registration, verify_user) legitimately
-- set these columns. They announce themselves by setting a transaction-local
-- flag, which cannot be forged over PostgREST: `set_config(..., true)` is
-- scoped to the current transaction, and a client has no way to open one and
-- call set_config before its own statement.
create or replace function public.guard_blood_users_privileged_columns()
returns trigger
language plpgsql
security definer
set search_path = public
as $$
begin
  -- Nothing privileged changed — ordinary profile edit, allow.
  if new.role = old.role
     and new."isActive" = old."isActive"
     and new."verificationStatus" = old."verificationStatus" then
    return new;
  end if;

  -- A trusted server-side function is performing the change.
  if coalesce(current_setting('bloodlink.privileged', true), '') = 'on' then
    return new;
  end if;

  -- Admins may change role / activation / verification from the admin panel.
  if public.is_admin() then
    return new;
  end if;

  raise exception
    'Not allowed to change role, isActive or verificationStatus'
    using errcode = '42501';
end;
$$;

drop trigger if exists blood_users_privileged_guard on public.blood_users;
create trigger blood_users_privileged_guard
  before update on public.blood_users
  for each row execute function public.guard_blood_users_privileged_columns();


-- ============================================================================
-- SECTION 3 — ROW LEVEL SECURITY
--
-- Mirrors firestore.rules one-for-one. Read that file's comments alongside
-- these policies: same intent, different syntax.
-- ============================================================================

alter table public.blood_users         enable row level security;
alter table public.blood_donors        enable row level security;
alter table public.blood_units         enable row level security;
alter table public.blood_requests      enable row level security;
alter table public.blood_donations     enable row level security;
alter table public.blood_notifications enable row level security;
alter table public.blood_logs          enable row level security;
alter table public.blood_alerts        enable row level security;
alter table public.blood_access_codes  enable row level security;

-- ── 3.1  blood_users ────────────────────────────────────────────────────────
drop policy if exists blood_users_select on public.blood_users;
create policy blood_users_select on public.blood_users
  for select to authenticated
  using (uid = auth.uid() or public.is_staff_or_admin());

-- A brand-new signup has no blood_users row yet, so is_staff_or_admin() is
-- false for them. `uid = auth.uid()` is what lets registration insert its own
-- profile row — same as the Firestore `request.auth.uid == uid` create rule.
drop policy if exists blood_users_insert on public.blood_users;
create policy blood_users_insert on public.blood_users
  for insert to authenticated
  with check (uid = auth.uid() or public.is_admin());

drop policy if exists blood_users_update on public.blood_users;
create policy blood_users_update on public.blood_users
  for update to authenticated
  using (uid = auth.uid() or public.is_staff_or_admin())
  with check (uid = auth.uid() or public.is_staff_or_admin());

drop policy if exists blood_users_delete on public.blood_users;
create policy blood_users_delete on public.blood_users
  for delete to authenticated
  using (public.is_admin() or uid = auth.uid());

-- ── 3.2  blood_donors ───────────────────────────────────────────────────────
drop policy if exists blood_donors_select on public.blood_donors;
create policy blood_donors_select on public.blood_donors
  for select to authenticated
  using (uid = auth.uid() or public.is_staff_or_admin());

drop policy if exists blood_donors_insert on public.blood_donors;
create policy blood_donors_insert on public.blood_donors
  for insert to authenticated
  with check (uid = auth.uid());

drop policy if exists blood_donors_update on public.blood_donors;
create policy blood_donors_update on public.blood_donors
  for update to authenticated
  using (uid = auth.uid() or public.is_staff_or_admin())
  with check (uid = auth.uid() or public.is_staff_or_admin());

drop policy if exists blood_donors_delete on public.blood_donors;
create policy blood_donors_delete on public.blood_donors
  for delete to authenticated
  using (public.is_admin() or uid = auth.uid());

-- ── 3.3  blood_units — staff/admin only, exactly as before ──────────────────
drop policy if exists blood_units_all on public.blood_units;
create policy blood_units_all on public.blood_units
  for all to authenticated
  using (public.is_staff_or_admin())
  with check (public.is_staff_or_admin());

-- ── 3.4  blood_requests ─────────────────────────────────────────────────────
-- Any signed-in user may READ (donors need to see open requests).
drop policy if exists blood_requests_select on public.blood_requests;
create policy blood_requests_select on public.blood_requests
  for select to authenticated
  using (true);

drop policy if exists blood_requests_insert on public.blood_requests;
create policy blood_requests_insert on public.blood_requests
  for insert to authenticated
  with check (public.is_staff_or_admin());

-- Direct UPDATEs are staff/admin only. Donors change requests exclusively
-- through the SECURITY DEFINER RPCs in SECTION 4, which constrain precisely
-- which fields move — the same job the Firestore `affectedKeys().hasOnly(...)`
-- rule did, but enforced in one place instead of re-derived per client write.
drop policy if exists blood_requests_update on public.blood_requests;
create policy blood_requests_update on public.blood_requests
  for update to authenticated
  using (public.is_staff_or_admin())
  with check (public.is_staff_or_admin());

drop policy if exists blood_requests_delete on public.blood_requests;
create policy blood_requests_delete on public.blood_requests
  for delete to authenticated
  using (public.is_admin());

-- ── 3.5  blood_donations ────────────────────────────────────────────────────
drop policy if exists blood_donations_select on public.blood_donations;
create policy blood_donations_select on public.blood_donations
  for select to authenticated
  using ("donorId" = auth.uid() or public.is_staff_or_admin());

drop policy if exists blood_donations_write on public.blood_donations;
create policy blood_donations_write on public.blood_donations
  for insert to authenticated
  with check (public.is_staff_or_admin());

drop policy if exists blood_donations_update on public.blood_donations;
create policy blood_donations_update on public.blood_donations
  for update to authenticated
  using (public.is_staff_or_admin())
  with check (public.is_staff_or_admin());

drop policy if exists blood_donations_delete on public.blood_donations;
create policy blood_donations_delete on public.blood_donations
  for delete to authenticated
  using (public.is_admin());

-- ── 3.6  blood_notifications ────────────────────────────────────────────────
-- ⚠️  PRIVACY: this deliberately does NOT grant staff blanket read access.
--     It used to be `or public.is_staff_or_admin()`, which let ANY staff
--     account select every row in this table — i.e. read every donor's
--     private notification history (eligibility results, medical scheduling,
--     which requests they were matched to). Staff accounts are SELF-registered
--     with an access code, so a single leaked code exposed every donor's inbox.
--     Nothing in the app needs it: notifications are only ever read via
--     NotificationService.streamForUser/streamUnreadCount, always for the
--     signed-in user's own uid. Admin is kept for support purposes only.
drop policy if exists blood_notifications_select on public.blood_notifications;
create policy blood_notifications_select on public.blood_notifications
  for select to authenticated
  using ("userId" = auth.uid() or public.is_admin());

drop policy if exists blood_notifications_insert on public.blood_notifications;
create policy blood_notifications_insert on public.blood_notifications
  for insert to authenticated
  with check ("userId" = auth.uid() or public.is_staff_or_admin());

drop policy if exists blood_notifications_update on public.blood_notifications;
create policy blood_notifications_update on public.blood_notifications
  for update to authenticated
  using ("userId" = auth.uid())
  with check ("userId" = auth.uid());

-- Same reasoning as the select policy above: staff had blanket delete rights
-- over every user's inbox, which nothing in the app uses (clearAllNotifications
-- only ever passes the signed-in user's own uid).
drop policy if exists blood_notifications_delete on public.blood_notifications;
create policy blood_notifications_delete on public.blood_notifications
  for delete to authenticated
  using ("userId" = auth.uid() or public.is_admin());

-- ── 3.7  blood_logs — append-only ───────────────────────────────────────────
drop policy if exists blood_logs_insert on public.blood_logs;
create policy blood_logs_insert on public.blood_logs
  for insert to authenticated
  with check (true);

drop policy if exists blood_logs_select on public.blood_logs;
create policy blood_logs_select on public.blood_logs
  for select to authenticated
  using (public.is_staff_or_admin());

-- No UPDATE or DELETE policy exists, so with RLS on, both are denied for
-- every non-service_role caller. That is the `allow update, delete: if false`
-- rule from firestore.rules.

-- ── 3.8  blood_alerts ───────────────────────────────────────────────────────
drop policy if exists blood_alerts_insert on public.blood_alerts;
create policy blood_alerts_insert on public.blood_alerts
  for insert to authenticated
  with check (public.is_staff_or_admin());

drop policy if exists blood_alerts_select on public.blood_alerts;
create policy blood_alerts_select on public.blood_alerts
  for select to authenticated
  using (public.is_staff_or_admin());

-- ── 3.9  blood_access_codes — admin only ────────────────────────────────────
--
-- Nobody else can SELECT this table — a code's validity is checked through
-- the is_access_code_valid() SECURITY DEFINER function below instead, which
-- answers only "yes/no", never revealing the codes themselves. That is what
-- keeps a code as good as a shared secret rather than something anyone signed
-- in (or not signed in at all) could browse.
drop policy if exists blood_access_codes_admin_all on public.blood_access_codes;
create policy blood_access_codes_admin_all on public.blood_access_codes
  for all to authenticated
  using (public.is_admin())
  with check (public.is_admin());


-- ============================================================================
-- SECTION 4 — RPC FUNCTIONS
--
-- These replace the Firestore write batches and transactions. Each one runs
-- inside a single Postgres transaction, so they are genuinely atomic — a
-- stronger guarantee than the client-side batches they replace.
--
-- They are SECURITY DEFINER because donors must be able to change specific
-- fields on a request they do not otherwise own. Each function checks the
-- caller's identity itself.
-- ============================================================================

-- ── 4.1  register_donor_profile ─────────────────────────────────────────────
-- Replaces AuthService.registerDonor()'s two-document batch write.
-- Called immediately after supabase.auth.signUp() succeeds.
create or replace function public.register_donor_profile(
  p_user  jsonb,
  p_donor jsonb
)
returns void
language plpgsql
security definer
set search_path = public
as $$
declare
  v_uid     uuid := auth.uid();
  v_claimed uuid := nullif(p_user->>'uid', '')::uuid;
begin
  if v_uid is null then
    raise exception 'Not authenticated' using errcode = '28000';
  end if;

  -- ⚠️  The row is keyed on auth.uid(), NOT on the uid the client sent. That is
  --     what stops a client writing a profile onto someone else's account, so
  --     it must stay. But it also means that if the session is not the account
  --     that was just signed up, this function silently OVERWRITES the signed-in
  --     user's profile with the new registrant's details — which is exactly what
  --     happened when a second staff member was registered from a device still
  --     signed in as the first. Verifying the client's claimed uid turns that
  --     silent data corruption into a loud, debuggable failure.
  if v_claimed is not null and v_claimed <> v_uid then
    raise exception
      'Session mismatch: signed in as %, but registering %. Sign out before registering a new account, and check that "Confirm email" is OFF in Supabase Auth settings.',
      v_uid, v_claimed
      using errcode = '42501';
  end if;

  -- Authorises the role/verificationStatus writes below past
  -- guard_blood_users_privileged_columns (transaction-local).
  perform set_config('bloodlink.privileged', 'on', true);

  -- role is forced to 'donor' here, not taken from p_user. This is the server
  -- side of the "the client can never choose staff or admin" rule.
  insert into public.blood_users
  select * from jsonb_populate_record(
    null::public.blood_users,
    p_user || jsonb_build_object('uid', v_uid, 'role', 'donor')
  )
  on conflict (uid) do update set
    "fullName" = excluded."fullName",
    email = excluded.email,
    phone = excluded.phone,
    role = excluded.role,
    hospital = excluded.hospital,
    "bloodGroup" = excluded."bloodGroup",
    gender = excluded.gender,
    "dateOfBirth" = excluded."dateOfBirth",
    "verificationStatus" = excluded."verificationStatus",
    "isActive" = excluded."isActive",
    "bloodTestUrl" = excluded."bloodTestUrl",
    "fcmToken" = excluded."fcmToken";

  insert into public.blood_donors
  select * from jsonb_populate_record(
    null::public.blood_donors,
    p_donor || jsonb_build_object('uid', v_uid)
  )
  on conflict (uid) do update set
    "weightKg" = excluded."weightKg",
    address = excluded.address,
    location = excluded.location,
    "updatedAt" = excluded."updatedAt";
end;
$$;


-- ── 4.2  respond_to_request ─────────────────────────────────────────────────
-- Replaces RequestService.respondToRequest()'s Firestore transaction.
-- arrayUnion semantics: appending an existing donor id is a no-op.
create or replace function public.respond_to_request(
  p_request_id uuid,
  p_donor_id   uuid
)
returns void
language plpgsql
security definer
set search_path = public
as $$
declare
  v_now  timestamptz := now();
  v_rows integer;
begin
  if auth.uid() is null then
    raise exception 'Not authenticated' using errcode = '28000';
  end if;
  -- A donor may only respond as themselves; staff/admin may act on their behalf.
  if auth.uid() <> p_donor_id and not public.is_staff_or_admin() then
    raise exception 'Not allowed to respond on behalf of another donor'
      using errcode = '42501';
  end if;

  update public.blood_requests
     set "matchedDonorIds" = case
           when p_donor_id::text = any("matchedDonorIds") then "matchedDonorIds"
           else array_append("matchedDonorIds", p_donor_id::text)
         end,
         status = 'matched',
         "donorResponses" = jsonb_set(
           coalesce("donorResponses", '{}'::jsonb),
           array[p_donor_id::text],
           jsonb_build_object(
             'status',      'committed',
             'respondedAt', to_jsonb(v_now),
             'updatedAt',   to_jsonb(v_now)
           ),
           true
         )
   where id = p_request_id;

  get diagnostics v_rows = row_count;
  if v_rows = 0 then
    raise exception 'Request no longer exists.' using errcode = 'P0002';
  end if;
end;
$$;


-- ── 4.3  update_donor_response_status ───────────────────────────────────────
-- 'committed' -> 'onMyWay' -> 'arrived'
create or replace function public.update_donor_response_status(
  p_request_id uuid,
  p_donor_id   uuid,
  p_status     text
)
returns void
language plpgsql
security definer
set search_path = public
as $$
begin
  if auth.uid() is null then
    raise exception 'Not authenticated' using errcode = '28000';
  end if;
  if auth.uid() <> p_donor_id and not public.is_staff_or_admin() then
    raise exception 'Not allowed' using errcode = '42501';
  end if;

  update public.blood_requests
     set "donorResponses" = jsonb_set(
           jsonb_set(
             coalesce("donorResponses", '{}'::jsonb),
             array[p_donor_id::text, 'status'],
             to_jsonb(p_status),
             true
           ),
           array[p_donor_id::text, 'updatedAt'],
           to_jsonb(now()),
           true
         )
   where id = p_request_id;
end;
$$;


-- ── 4.4  approve_donor_response ─────────────────────────────────────────────
-- Staff/admin approve a responding donor's APPLICATION — this only screens the
-- donor in, it does NOT touch unitsFulfilled or inventory. That happens later,
-- once the donor has actually arrived and record_donation() is called (see
-- 4.8) — approving someone who commits is not the same event as blood actually
-- being collected, and counting it here let staff "fulfil" a request before a
-- single donor had physically shown up.
-- SELECT ... FOR UPDATE is what makes two nurses approving simultaneously safe.
create or replace function public.approve_donor_response(
  p_request_id uuid,
  p_donor_id   uuid
)
returns void
language plpgsql
security definer
set search_path = public
as $$
declare
  v_req         public.blood_requests%rowtype;
  v_prev_status text;
  v_now         timestamptz := now();
begin
  if not public.is_staff_or_admin() then
    raise exception 'Only staff or admin may approve a donor response'
      using errcode = '42501';
  end if;

  select * into v_req from public.blood_requests where id = p_request_id for update;
  if not found then
    return;
  end if;

  v_prev_status := v_req."donorResponses" #>> array[p_donor_id::text, 'status'];
  if v_prev_status in ('approved', 'onMyWay', 'arrived', 'fulfilled') then
    return;  -- already past the application stage — nothing to approve
  end if;

  update public.blood_requests
     set "donorResponses" = jsonb_set(
           jsonb_set(
             coalesce("donorResponses", '{}'::jsonb),
             array[p_donor_id::text, 'status'], to_jsonb('approved'::text), true
           ),
           array[p_donor_id::text, 'updatedAt'], to_jsonb(v_now), true
         )
   where id = p_request_id;
end;
$$;


-- ── 4.5  decline_donor_response ─────────────────────────────────────────────
-- unitsFulfilled is no longer touched here — approve_donor_response stopped
-- incrementing it (see 4.4), so there is nothing to give back. A donor whose
-- blood was already collected (status = 'fulfilled') cannot be declined —
-- that donation already happened and record_donation() is its own audit trail.
create or replace function public.decline_donor_response(
  p_request_id uuid,
  p_donor_id   uuid
)
returns void
language plpgsql
security definer
set search_path = public
as $$
declare
  v_req         public.blood_requests%rowtype;
  v_prev_status text;
  v_now         timestamptz := now();
begin
  if not public.is_staff_or_admin() then
    raise exception 'Only staff or admin may decline a donor response'
      using errcode = '42501';
  end if;

  select * into v_req from public.blood_requests where id = p_request_id for update;
  if not found then
    return;
  end if;

  v_prev_status := v_req."donorResponses" #>> array[p_donor_id::text, 'status'];
  if v_prev_status in ('declined', 'fulfilled') then
    return;
  end if;

  update public.blood_requests
     set "donorResponses" = jsonb_set(
           jsonb_set(
             coalesce("donorResponses", '{}'::jsonb),
             array[p_donor_id::text, 'status'], to_jsonb('declined'::text), true
           ),
           array[p_donor_id::text, 'updatedAt'], to_jsonb(v_now), true
         )
   where id = p_request_id;
end;
$$;


-- ── 4.6  record_notified — FieldValue.arrayUnion(donorIds) ──────────────────
create or replace function public.record_notified(
  p_request_id uuid,
  p_donor_ids  text[]
)
returns void
language plpgsql
security definer
set search_path = public
as $$
begin
  if auth.uid() is null then
    raise exception 'Not authenticated' using errcode = '28000';
  end if;

  update public.blood_requests
     set "notifiedDonorIds" = (
           select array(
             select distinct e
             from unnest("notifiedDonorIds" || p_donor_ids) as e
           )
         )
   where id = p_request_id;
end;
$$;


-- ── 4.7  fulfil_request ─────────────────────────────────────────────────────
create or replace function public.fulfil_request(
  p_request_id  uuid,
  p_units_added integer
)
returns void
language plpgsql
security definer
set search_path = public
as $$
declare
  v_req       public.blood_requests%rowtype;
  v_current   integer;
  v_fulfilled boolean;
begin
  if not public.is_staff_or_admin() then
    raise exception 'Only staff or admin may fulfil a request' using errcode = '42501';
  end if;

  select * into v_req from public.blood_requests where id = p_request_id for update;
  if not found then
    return;
  end if;

  v_current   := coalesce(v_req."unitsFulfilled", 0) + p_units_added;
  v_fulfilled := v_current >= coalesce(v_req."unitsNeeded", 0);

  update public.blood_requests
     set "unitsFulfilled" = v_current,
         status        = case when v_fulfilled then 'fulfilled' else status end,
         "fulfilledAt" = case when v_fulfilled then now() else "fulfilledAt" end
   where id = p_request_id;
end;
$$;


-- ── 4.8  record_donation ────────────────────────────────────────────────────
-- The spine of the system. Replaces DonationService.recordDonation()'s batch.
-- Does ALL of this atomically:
--   1. insert the donation record
--   2. insert the blood unit
--   3. update the donor (lastDonationDate, totalDonations, eligibility)
--   4. increment the linked request's unitsFulfilled
--   5. mark the request fulfilled if it is now complete
--   6. when linked to a request, mark that donor's response 'fulfilled' — the
--      one moment blood is actually collected and saved to inventory, distinct
--      from 'approved' (application screened) and 'arrived' (donor showed up).
--
-- NOTE: eligibility is NOT recomputed here. EligibilityService.check() in Dart
-- remains the single source of truth for that rule; its result arrives as
-- p_donor_update. Duplicating the rule in SQL would let the two drift apart.
create or replace function public.record_donation(
  p_donation     jsonb,
  p_unit         jsonb,
  p_donor_uid    uuid,
  p_donor_update jsonb,
  p_request_id   uuid default null
)
returns uuid
language plpgsql
security definer
set search_path = public
as $$
declare
  v_donation_id uuid;
  v_fulfilled   integer;
  v_needed      integer;
begin
  if not public.is_staff_or_admin() then
    raise exception 'Only staff or admin may record a donation' using errcode = '42501';
  end if;

  -- 1. Donation record
  insert into public.blood_donations
  select * from jsonb_populate_record(null::public.blood_donations, p_donation)
  returning id into v_donation_id;

  -- 2. Blood unit
  insert into public.blood_units
  select * from jsonb_populate_record(null::public.blood_units, p_unit);

  -- 3 + 4. Donor counts and eligibility. Only the fields we own are touched, so
  -- a concurrent location write from the donor's phone is not clobbered.
  update public.blood_donors
     set "lastDonationDate"    = (p_donor_update ->> 'lastDonationDate')::timestamptz,
         "totalDonations"      = (p_donor_update ->> 'totalDonations')::integer,
         "isEligible"          = (p_donor_update ->> 'isEligible')::boolean,
         "ineligibilityReason" = p_donor_update ->> 'ineligibilityReason',
         "updatedAt"           = (p_donor_update ->> 'updatedAt')::timestamptz
   where uid = p_donor_uid;

  -- 5. Linked request
  if p_request_id is not null then
    update public.blood_requests
       set "unitsFulfilled" = coalesce("unitsFulfilled", 0) + 1,
           "donorResponses" = jsonb_set(
             jsonb_set(
               coalesce("donorResponses", '{}'::jsonb),
               array[p_donor_uid::text, 'status'], to_jsonb('fulfilled'::text), true
             ),
             array[p_donor_uid::text, 'updatedAt'], to_jsonb(now()), true
           )
     where id = p_request_id
     returning "unitsFulfilled", "unitsNeeded" into v_fulfilled, v_needed;

    if v_fulfilled is not null and v_fulfilled >= coalesce(v_needed, 0) then
      update public.blood_requests
         set status = 'fulfilled',
             "fulfilledAt" = now()
       where id = p_request_id;
    end if;
  end if;

  return v_donation_id;
end;
$$;


-- ── 4.9  notify_donors_of_request ───────────────────────────────────────────
-- Replaces NotificationService.notifyDonorsOfRequest()'s batch: bulk-insert the
-- notification rows AND record who was notified, atomically.
create or replace function public.notify_donors_of_request(
  p_notifications jsonb,   -- json array of notification rows
  p_request_id    uuid,
  p_donor_ids     text[]
)
returns void
language plpgsql
security definer
set search_path = public
as $$
begin
  if not public.is_staff_or_admin() then
    raise exception 'Only staff or admin may notify donors' using errcode = '42501';
  end if;

  insert into public.blood_notifications
  select * from jsonb_populate_recordset(
    null::public.blood_notifications,
    p_notifications
  );

  update public.blood_requests
     set "notifiedDonorIds" = (
           select array(
             select distinct e
             from unnest("notifiedDonorIds" || p_donor_ids) as e
           )
         )
   where id = p_request_id;
end;
$$;


-- ── 4.10  verify_user ───────────────────────────────────────────────────────
-- Replaces UserService.verifyUser()'s batch. p_donor is the donor row already
-- recomputed by EligibilityService in Dart, or null when the user has no donor
-- profile (staff/admin accounts).
create or replace function public.verify_user(
  p_uid   uuid,
  p_donor jsonb default null
)
returns void
language plpgsql
security definer
set search_path = public
as $$
begin
  if not public.is_staff_or_admin() then
    raise exception 'Only staff or admin may verify a user' using errcode = '42501';
  end if;

  -- Authorises the verificationStatus/isActive writes below past
  -- guard_blood_users_privileged_columns. Transaction-local, so it cannot leak
  -- into any other statement.
  perform set_config('bloodlink.privileged', 'on', true);

  update public.blood_users
     set "verificationStatus"    = 'verified',
         "scheduledTestDate"     = null,
         "scheduledTestHospital" = null,
         "scheduledTestAddress"  = null,
         "scheduledTestIsPaid"   = null,
         "scheduledTestCost"     = null,
         "scheduledTestNotes"    = null,
         "isActive"              = true
   where uid = p_uid;

  -- `p_donor <> 'null'::jsonb` matters: a JSON null arriving over PostgREST
  -- lands as the jsonb value 'null', which is NOT SQL NULL and would pass a
  -- bare `is not null` check — then every field below would evaluate to NULL
  -- and wipe the donor's eligibility.
  if p_donor is not null and p_donor <> 'null'::jsonb then
    update public.blood_donors
       set "isEligible"          = (p_donor ->> 'isEligible')::boolean,
           "ineligibilityReason" = p_donor ->> 'ineligibilityReason',
           "updatedAt"           = (p_donor ->> 'updatedAt')::timestamptz
     where uid = p_uid;
  end if;
end;
$$;


-- ── 4.11  count_donations_this_month ────────────────────────────────────────
-- Replaces the Firestore count() aggregation — returns a number without
-- transferring any rows.
create or replace function public.count_donations_this_month()
returns integer
language sql
stable
security definer
set search_path = public
as $$
  select count(*)::integer
  from public.blood_donations
  where status = 'completed'
    and "donationDate" >= date_trunc('month', now())
    and "donationDate" <  date_trunc('month', now()) + interval '1 month';
$$;


-- ── 4.12  generate_access_code ───────────────────────────────────────────────
-- Admin-only. Mints a random 8-character code and inserts it in one step, so
-- the admin never sees or has to invent a code themselves — just a label like
-- "General Hospital — Nursing Dept" to remember what it was for.
--
-- The character set excludes 0/O and 1/I so a code read aloud over the phone,
-- or handwritten on a whiteboard, can't be misheard or miscopied.
--
-- Looping on unique_violation rather than pre-checking existence keeps this a
-- single round trip in the overwhelmingly common case (no collision) while
-- still being correct in the astronomically rare one.
create or replace function public.generate_access_code(p_label text default null)
returns public.blood_access_codes
language plpgsql
security definer
set search_path = public
as $$
declare
  v_code text;
  v_row  public.blood_access_codes;
begin
  if not public.is_admin() then
    raise exception 'Only an administrator may generate access codes'
      using errcode = '42501';
  end if;

  loop
    select string_agg(
      substr('ABCDEFGHJKLMNPQRSTUVWXYZ23456789', (random() * 32)::int + 1, 1),
      ''
    )
    into v_code
    from generate_series(1, 8);

    begin
      insert into public.blood_access_codes ("code", "label", "createdBy")
      values (v_code, nullif(trim(p_label), ''), auth.uid())
      returning * into v_row;
      exit;
    exception when unique_violation then
      -- Collision on an 8-char/32-symbol code is a ~1-in-a-trillion event.
      -- Loop and try again rather than surfacing it to the admin.
    end;
  end loop;

  return v_row;
end;
$$;


-- ── 4.13  is_access_code_valid ───────────────────────────────────────────────
-- Callable by anon: the register screen checks this BEFORE creating the Auth
-- account, so a mistyped or revoked code fails fast with a friendly message
-- instead of leaving behind an Auth user with no profile. The actual
-- authoritative check — the one that can't be raced — happens again inside
-- register_staff_profile below.
create or replace function public.is_access_code_valid(p_code text)
returns boolean
language sql
stable
security definer
set search_path = public
as $$
  select exists(
    select 1 from public.blood_access_codes
    where code = upper(trim(p_code)) and "isActive" = true
  );
$$;

grant execute on function public.is_access_code_valid(text) to anon, authenticated;


-- ── 4.14  register_staff_profile ─────────────────────────────────────────────
-- Replaces the admin-creates-staff flow. Called immediately after
-- supabase.auth.signUp() succeeds, exactly like register_donor_profile.
--
-- SELECT ... FOR UPDATE locks the code row for the duration of this
-- transaction, so a code being revoked by an admin at the exact instant
-- someone is registering with it resolves one way or the other cleanly —
-- never both "the registration succeeded" and "the revoke succeeded" at once.
--
-- role is forced to 'staff' and verificationStatus to 'verified' here, not
-- taken from p_user: the access code IS the vetting step (an admin chose to
-- hand it out), so a self-registered staff member starts trusted, the same as
-- one an admin used to create by hand. This can never produce an admin
-- account — that stays a manual, deliberate action (SUPABASE_SETUP.md step 4).
create or replace function public.register_staff_profile(
  p_code text,
  p_user jsonb
)
returns void
language plpgsql
security definer
set search_path = public
as $$
declare
  v_uid     uuid := auth.uid();
  v_claimed uuid := nullif(p_user->>'uid', '')::uuid;
  v_code_id uuid;
begin
  if v_uid is null then
    raise exception 'Not authenticated' using errcode = '28000';
  end if;

  -- See the identical guard in register_donor_profile (4.1) for the full
  -- reasoning. Without it, registering a second staff account from a device
  -- still signed in as the first one overwrote the FIRST staff member's
  -- profile row with the second one's details.
  if v_claimed is not null and v_claimed <> v_uid then
    raise exception
      'Session mismatch: signed in as %, but registering %. Sign out before registering a new account, and check that "Confirm email" is OFF in Supabase Auth settings.',
      v_uid, v_claimed
      using errcode = '42501';
  end if;

  select id into v_code_id
  from public.blood_access_codes
  where code = upper(trim(p_code)) and "isActive" = true
  for update;

  if v_code_id is null then
    raise exception 'This access code is invalid or has been revoked.'
      using errcode = 'P0002';
  end if;

  -- Authorises the role/verificationStatus writes below past
  -- guard_blood_users_privileged_columns (transaction-local).
  perform set_config('bloodlink.privileged', 'on', true);

  insert into public.blood_users
  select * from jsonb_populate_record(
    null::public.blood_users,
    p_user || jsonb_build_object(
      'uid', v_uid,
      'role', 'staff',
      'verificationStatus', 'verified'
    )
  )
  on conflict (uid) do update set
    "fullName" = excluded."fullName",
    email = excluded.email,
    phone = excluded.phone,
    role = excluded.role,
    hospital = excluded.hospital,
    "hospitalLocation" = excluded."hospitalLocation",
    "bloodGroup" = excluded."bloodGroup",
    gender = excluded.gender,
    "dateOfBirth" = excluded."dateOfBirth",
    "verificationStatus" = excluded."verificationStatus",
    "isActive" = excluded."isActive",
    "fcmToken" = excluded."fcmToken";

  update public.blood_access_codes
     set "usesCount" = "usesCount" + 1
   where id = v_code_id;
end;
$$;


-- ── 4.15  Existence checks for the registration form ────────────────────────
-- The register screen warns "this phone/email is already taken" BEFORE
-- submitting. RLS deliberately stops an anonymous visitor from selecting
-- blood_users, so these SECURITY DEFINER functions answer the one question the
-- form needs — does it exist, yes or no — without exposing a single row.
--
-- This leaks nothing new: attempting to sign up with a taken email already
-- returns "This email is already registered."
create or replace function public.is_phone_registered(p_phone text)
returns boolean
language sql
stable
security definer
set search_path = public
as $$
  select exists(select 1 from public.blood_users where phone = p_phone);
$$;

create or replace function public.is_email_registered(p_email text)
returns boolean
language sql
stable
security definer
set search_path = public
as $$
  select exists(
    select 1 from public.blood_users
    where lower(email) = lower(trim(p_email))
  );
$$;

grant execute on function public.is_phone_registered(text) to anon, authenticated;
grant execute on function public.is_email_registered(text) to anon, authenticated;


-- ── 4.16  notify_request_owner ──────────────────────────────────────────────
-- Lets a DONOR send a notification to the staff member who raised a request.
--
-- ── WHY THIS FUNCTION HAS TO EXIST ──────────────────────────────────────────
-- The app used to do this straight from the client via
-- NotificationService.sendToRole(staff), and it silently did nothing every
-- single time. Two RLS rules blocked it, neither of which raised an error the
-- user could see:
--
--   1. blood_users_select is `uid = auth.uid() or is_staff_or_admin()`, so a
--      donor selecting "all staff uids" got back ZERO rows — and sendToRole
--      early-returns on an empty list, so it looked like a success.
--   2. blood_notifications_insert is `"userId" = auth.uid() or
--      is_staff_or_admin()`, so a donor writing a row addressed to a staff uid
--      would have been rejected anyway.
--
-- That is why staff only ever saw their own welcome notification and never a
-- "donor committed" / "on my way" / "arrived" alert.
--
-- SECURITY: the recipient is derived server-side from the request row — the
-- caller cannot choose who to notify, so this is not a spam vector. The caller
-- must also actually be involved in the request (its requester, or a donor who
-- has responded to it).
--
-- It also fixes a targeting bug: sendToRole notified EVERY staff account in the
-- system. This notifies only the staff member who raised that request.
create or replace function public.notify_request_owner(
  p_request_id uuid,
  p_title      text,
  p_body       text,
  p_type       text default 'system',
  p_data       jsonb default '{}'::jsonb
)
returns void
language plpgsql
security definer
set search_path = public
as $$
declare
  v_uid       uuid := auth.uid();
  v_owner     uuid;
  v_responded boolean;
begin
  if v_uid is null then
    raise exception 'Not authenticated' using errcode = '28000';
  end if;

  select "requesterId" into v_owner
  from public.blood_requests
  where id = p_request_id;

  if v_owner is null then
    return;  -- request gone; nothing to notify
  end if;

  -- Caller must be the requester, or a donor with a response on this request.
  v_responded := exists (
    select 1 from public.blood_requests
    where id = p_request_id
      and ("donorResponses" ? v_uid::text or v_uid::text = any("matchedDonorIds"))
  );

  if v_uid <> v_owner and not v_responded then
    raise exception 'Not a participant in this request' using errcode = '42501';
  end if;

  -- Don't notify yourself when staff act on their own request.
  if v_owner = v_uid then
    return;
  end if;

  insert into public.blood_notifications
    (id, "userId", title, body, type, data, "isRead", "createdAt")
  values
    (gen_random_uuid(), v_owner, p_title, p_body,
     case when p_type in ('request','reminder','eligibility','system')
          then p_type else 'system' end,
     coalesce(p_data, '{}'::jsonb), false, now());
end;
$$;

grant execute on function public.notify_request_owner(uuid, text, text, text, jsonb)
  to authenticated;


-- ============================================================================
-- SECTION 5 — REALTIME
--
-- Supabase streams are opt-in per table. Without this the app's .stream()
-- calls return the first snapshot and then never update again — the UI would
-- look "frozen" rather than throw, so this section is easy to forget and
-- expensive to debug.
--
-- REPLICA IDENTITY FULL is needed so RLS can be evaluated against DELETE
-- events (the old row is otherwise not sent).
-- ============================================================================

alter table public.blood_users         replica identity full;
alter table public.blood_donors        replica identity full;
alter table public.blood_units         replica identity full;
alter table public.blood_requests      replica identity full;
alter table public.blood_donations     replica identity full;
alter table public.blood_notifications replica identity full;
alter table public.blood_logs          replica identity full;
alter table public.blood_access_codes  replica identity full;

do $$
declare
  t text;
begin
  -- blood_logs is included because the admin dashboard and reports screens
  -- stream the audit trail live, without it those two views would show the
  -- log as it stood when the screen opened and then never move again.
  --
  -- blood_access_codes is included so the admin's code list updates live —
  -- e.g. the uses count ticking up right after someone registers with it.
  foreach t in array array[
    'blood_users', 'blood_donors', 'blood_units',
    'blood_requests', 'blood_donations', 'blood_notifications',
    'blood_logs', 'blood_access_codes'
  ]
  loop
    if not exists (
      select 1 from pg_publication_tables
      where pubname = 'supabase_realtime'
        and schemaname = 'public'
        and tablename = t
    ) then
      execute format('alter publication supabase_realtime add table public.%I', t);
    end if;
  end loop;
end;
$$;


-- ============================================================================
-- ── 6.0  Automatically create profile row when an Auth user is created ─────
-- Syncs user metadata (full_name, phone, role, hospital) from auth.users to
-- blood_users (and blood_donors for donor accounts) if a user is created via
-- Supabase Dashboard or client auth.
create or replace function public.handle_new_auth_user()
returns trigger
language plpgsql
security definer
set search_path = public
as $$
declare
  v_role text := coalesce(new.raw_user_meta_data->>'role', new.raw_user_meta_data->>'provider_type', new.raw_user_meta_data->>'providerType', 'donor');
  v_name text := coalesce(new.raw_user_meta_data->>'full_name', new.raw_user_meta_data->>'fullName', new.raw_user_meta_data->>'display_name', new.raw_user_meta_data->>'displayName', new.raw_user_meta_data->>'name', '');
  v_phone text := coalesce(new.phone, new.raw_user_meta_data->>'phone', new.raw_user_meta_data->>'phone_number', '');
  v_hospital text := new.raw_user_meta_data->>'hospital';
begin
  if v_role not in ('donor', 'staff', 'admin') then
    v_role := 'donor';
  end if;

  insert into public.blood_users (
    uid,
    "fullName",
    email,
    phone,
    role,
    hospital,
    "isActive",
    "createdAt",
    "verificationStatus"
  )
  values (
    new.id,
    v_name,
    coalesce(new.email, ''),
    v_phone,
    v_role,
    v_hospital,
    true,
    now(),
    case when v_role = 'donor' then 'pending' else 'verified' end
  )
  on conflict (uid) do update
  set "fullName" = case when public.blood_users."fullName" = '' then excluded."fullName" else public.blood_users."fullName" end,
      phone = case when public.blood_users.phone = '' then excluded.phone else public.blood_users.phone end,
      email = case when public.blood_users.email = '' then excluded.email else public.blood_users.email end,
      hospital = coalesce(public.blood_users.hospital, excluded.hospital);

  if v_role = 'donor' then
    insert into public.blood_donors (uid, address, "updatedAt")
    values (new.id, '', now())
    on conflict (uid) do nothing;
  end if;

  return new;
end;
$$;

drop trigger if exists on_auth_user_created on auth.users;
create trigger on_auth_user_created
  after insert on auth.users
  for each row execute function public.handle_new_auth_user();



-- ── 6.1  Delete the Auth account when the profile row is deleted ────────────
-- Replaces the onUserDeleted Cloud Function. A trigger is simpler and instant:
-- no Edge Function round-trip, no service-role key in flight, and it cannot be
-- skipped. The ON DELETE CASCADE from auth.users back to blood_users makes the
-- reverse direction a harmless no-op, so there is no infinite loop.
create or replace function public.handle_blood_user_deleted()
returns trigger
language plpgsql
security definer
set search_path = public, auth
as $$
begin
  -- Guarded because this fires in BOTH directions. Deleting the profile row
  -- deletes the Auth account (the intended path), but deleting the Auth
  -- account from the dashboard cascades back to this row and re-enters here
  -- mid-delete. Swallowing that keeps dashboard deletions working.
  begin
    delete from auth.users where id = old.uid;
  exception when others then
    raise warning 'Could not delete auth account for %: %', old.uid, sqlerrm;
  end;
  return old;
end;
$$;

drop trigger if exists on_blood_user_deleted on public.blood_users;
create trigger on_blood_user_deleted
  after delete on public.blood_users
  for each row execute function public.handle_blood_user_deleted();


-- ── 6.2  Fire the push notification Edge Function on new notification ───────
-- Replaces the onNotificationCreated Cloud Function.
--
-- Reads the project URL and service role key from Supabase Vault. Store them
-- once (see SUPABASE_SETUP.md step 6):
--   select vault.create_secret('https://<ref>.supabase.co', 'project_url');
--   select vault.create_secret('<service_role_key>',        'service_role_key');
--
-- net.http_post is asynchronous: the INSERT commits immediately and the push is
-- dispatched in the background, so a slow or failing FCM call can never block
-- or roll back writing the notification to the user's inbox.
create or replace function public.handle_notification_created()
returns trigger
language plpgsql
security definer
set search_path = public, vault, net
as $$
declare
  v_url text;
  v_key text;
begin
  select decrypted_secret into v_url from vault.decrypted_secrets where name = 'project_url';
  select decrypted_secret into v_key from vault.decrypted_secrets where name = 'service_role_key';

  if v_url is null or v_key is null then
    -- Secrets not configured yet. The in-app inbox still works; only the
    -- background push is skipped.
    return new;
  end if;

  -- ⚠️  The exception block is load-bearing, not defensive padding.
  --     This is an AFTER INSERT trigger, so an error raised here would roll
  --     back the INSERT itself — meaning a misconfigured pg_net, a missing
  --     `net` schema, or a transient network fault would stop donors from
  --     receiving the notification AT ALL, not merely stop the push.
  --     Failing to buzz a phone must never cost someone their blood request.
  begin
    perform net.http_post(
      url     := v_url || '/functions/v1/send-push',
      headers := jsonb_build_object(
        'Content-Type',  'application/json',
        'Authorization', 'Bearer ' || v_key
      ),
      -- ⚠️  The key here is 'uid', NOT 'userId'. A Cloudflare layer in front of
      --     this project's Edge Functions corrupts any POST body whose JSON
      --     contains the literal key "userId", causing send-push's req.json()
      --     to throw before the function body ever runs — every push silently
      --     failed because of this, independent of the FIREBASE_SERVICE_ACCOUNT
      --     secret. Confirmed by direct curl testing against the deployed
      --     function. Do not rename this back to 'userId'.
      body    := jsonb_build_object(
        'uid',   new."userId",
        'title',  new.title,
        'body',   new.body,
        'data',   new.data
      )
    );
  exception when others then
    raise warning 'send-push dispatch failed for user %: %', new."userId", sqlerrm;
  end;

  return new;
end;
$$;

drop trigger if exists on_notification_created on public.blood_notifications;
create trigger on_notification_created
  after insert on public.blood_notifications
  for each row execute function public.handle_notification_created();


-- ── 6.3  Fire the SMS Edge Function on new blood alert ──────────────────────
-- Replaces the onBloodAlertCreated Cloud Function.
create or replace function public.handle_blood_alert_created()
returns trigger
language plpgsql
security definer
set search_path = public, vault, net
as $$
declare
  v_url text;
  v_key text;
begin
  select decrypted_secret into v_url from vault.decrypted_secrets where name = 'project_url';
  select decrypted_secret into v_key from vault.decrypted_secrets where name = 'service_role_key';

  if v_url is null or v_key is null then
    return new;
  end if;

  -- Same reasoning as handle_notification_created: a dispatch failure must not
  -- roll back the alert row that recorded it.
  begin
    perform net.http_post(
      url     := v_url || '/functions/v1/send-sms-alert',
      headers := jsonb_build_object(
        'Content-Type',  'application/json',
        'Authorization', 'Bearer ' || v_key
      ),
      body    := jsonb_build_object(
        'condition',    new.condition,
        'hospitalName', new."hospitalName",
        'address',      new.address,
        'recipients',   to_jsonb(new.recipients)
      )
    );
  exception when others then
    raise warning 'send-sms-alert dispatch failed for alert %: %', new.id, sqlerrm;
  end;

  return new;
end;
$$;

drop trigger if exists on_blood_alert_created on public.blood_alerts;
create trigger on_blood_alert_created
  after insert on public.blood_alerts
  for each row execute function public.handle_blood_alert_created();


-- ============================================================================
-- SECTION 7 — STORAGE
--
-- Replaces Firebase Storage paths:
--   blood_system/profile_photos/<uid>.jpg  ->  bucket 'profile-photos', object '<uid>.jpg'
--   blood_system/blood_tests/<uid>.jpg     ->  bucket 'blood-tests',    object '<uid>.jpg'
--
-- ⚠️  BOTH BUCKETS ARE PUBLIC-READ. That matches the old behaviour exactly:
--     Firebase getDownloadURL() returned a permanent, unauthenticated URL, and
--     storage.rules already let ANY signed-in user read every blood test doc.
--     Blood test results are medical records, so if you want them locked down,
--     see the note at the end of SUPABASE_SETUP.md — it is a two-line change,
--     but it requires switching the UI to signed URLs, which is why it is not
--     the default here.
-- ============================================================================

insert into storage.buckets (id, name, public)
values ('profile-photos', 'profile-photos', true)
on conflict (id) do nothing;

insert into storage.buckets (id, name, public)
values ('blood-tests', 'blood-tests', true)
on conflict (id) do nothing;

-- Anyone may read (public buckets).
drop policy if exists "profile photos are readable" on storage.objects;
create policy "profile photos are readable" on storage.objects
  for select using (bucket_id = 'profile-photos');

drop policy if exists "blood tests are readable" on storage.objects;
create policy "blood tests are readable" on storage.objects
  for select using (bucket_id = 'blood-tests');

-- A user may only write their OWN file — same rule as storage.rules, which
-- required `fileName == request.auth.uid + '.jpg'`.
drop policy if exists "own profile photo write" on storage.objects;
create policy "own profile photo write" on storage.objects
  for insert to authenticated
  with check (bucket_id = 'profile-photos' and name = auth.uid()::text || '.jpg');

drop policy if exists "own profile photo update" on storage.objects;
create policy "own profile photo update" on storage.objects
  for update to authenticated
  using (bucket_id = 'profile-photos' and name = auth.uid()::text || '.jpg');

drop policy if exists "own blood test write" on storage.objects;
create policy "own blood test write" on storage.objects
  for insert to authenticated
  with check (bucket_id = 'blood-tests' and name = auth.uid()::text || '.jpg');

drop policy if exists "own blood test update" on storage.objects;
create policy "own blood test update" on storage.objects
  for update to authenticated
  using (bucket_id = 'blood-tests' and name = auth.uid()::text || '.jpg');


-- ============================================================================
-- SECTION 8 — GRANTS
-- ============================================================================

-- service_role is what every Edge Function authenticates as (createClient with
-- SUPABASE_SERVICE_ROLE_KEY) — send-push, record_donation's callers, etc. all
-- go through it. It bypasses RLS, but bypassing RLS is not the same as having
-- the underlying object-level GRANTs: without USAGE on this schema, every
-- Edge Function query failed with "permission denied for schema public",
-- which silently broke push notifications from day one (visible in the
-- function's own error response, not in the trigger that fired it, since the
-- trigger's exception handler only logs a warning — see 6.2).
grant usage on schema public to anon, authenticated, service_role;
grant select, insert, update, delete on all tables in schema public to authenticated, service_role;
grant execute on all functions in schema public to authenticated, service_role;

-- Without this, every grant above only applies to objects that already exist
-- at the moment this script runs — a table or function added later would
-- silently need this whole section re-run. This keeps future ones covered.
alter default privileges in schema public
  grant select, insert, update, delete on tables to authenticated, service_role;
alter default privileges in schema public
  grant execute on functions to authenticated, service_role;

-- Done. Next: SUPABASE_SETUP.md step 3 (disable email confirmation).
