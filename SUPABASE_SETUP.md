# BloodLink — Supabase Setup

Everything below is a one-time setup. Work through it top to bottom; each step
says what to do and how to know it worked.

**Your project**

| | |
|---|---|
| Project URL | `https://your-project-ref.supabase.co` |
| Project ref | `your-project-ref` |
| Publishable key | `your-supabase-publishable-key` |

Both are already filled into [supabase_config.dart](lib/core/constants/supabase_config.dart) — you don't need to edit any Dart.

---

## What moved where

| Was (Firebase) | Is now |
|---|---|
| Firestore database | Supabase Postgres (`supabase/schema.sql`) |
| Firestore security rules | Row Level Security policies (same file, SECTION 3) |
| Firestore batches / transactions | Postgres RPC functions (SECTION 4) |
| Firebase Storage | Supabase Storage buckets (SECTION 7) |
| Firebase Auth | Supabase Auth |
| `onNotificationCreated` Cloud Function | DB trigger → `send-push` Edge Function → FCM |
| `onBloodAlertCreated` Cloud Function | DB trigger → `send-sms-alert` Edge Function |
| `onUserDeleted` Cloud Function | DB trigger (no function needed) |
| admin creates every staff account by hand | Admin generates an access code (Admin → Staff → Access Codes); staff self-register with it from the "Hospital Staff" tab on the register screen |
| **Firebase Cloud Messaging** | **unchanged — still FCM, still free** |
| **Firebase Hosting** | **unchanged — still hosts the web admin panel** |

---

## Step 1 — Install the Supabase CLI

Needed only for deploying Edge Functions (steps 8–9). Everything else is done in the browser.

```bash
npm install -g supabase
```

Verify:

```bash
supabase --version
```

---

## Step 2 — Create the database

1. Open the [SQL Editor](https://supabase.com/dashboard/project/your-project-ref/sql/new).
2. Open `supabase/schema.sql` from this project, copy the **entire** file.
3. Paste it into the editor and click **Run**.

It is idempotent — safe to run again if you change something later.

**How to know it worked:** go to **Table Editor**. You should see 8 tables:
`blood_users`, `blood_donors`, `blood_units`, `blood_requests`,
`blood_donations`, `blood_notifications`, `blood_logs`, `blood_alerts`.

---

## Step 3 — Turn OFF email confirmation

⚠️ **The app will not work until you do this.** Registration signs the donor in
immediately and then writes their profile row. With confirmation on, `signUp`
returns no session, so `auth.uid()` is null and the profile insert is rejected
by RLS — registration fails with a permissions error.

1. Go to **Authentication → Sign In / Providers → Email**.
2. Turn **Confirm email** OFF.
3. Save.

---

## Step 4 — Create the admin account

The old code created `admin@bloodlink.com` automatically on first launch. That
is gone on purpose: it only worked because the Firebase client SDK lets *anyone*
create an account, which means anyone could have minted themselves an admin.
Create it once here instead.

**4a. Create the login**

1. Go to **Authentication → Users → Add user → Create new user**.
2. Email `admin@bloodlink.com`, password `bloodlink`.
3. Tick **Auto Confirm User**.
4. Create, then **copy the new user's UID**.

**4b. Create the profile row**

In the SQL Editor, paste this and replace `PASTE_UID_HERE`:

```sql
insert into public.blood_users (
  uid, "fullName", email, phone, role, "bloodGroup", gender,
  "dateOfBirth", hospital, "isActive", "verificationStatus"
) values (
  'PASTE_UID_HERE',
  'System Administrator',
  'admin@bloodlink.com',
  '+15550199',
  'admin',
  'O+',
  'male',
  '1985-01-01',
  'System Administrator',
  true,
  'verified'
)
on conflict (uid) do update set role = 'admin', "isActive" = true;
```

The admin login screen still pre-fills these credentials, so nothing in the UI changes.

> Change that password before anyone else can reach the panel — it is hard-coded
> in [admin_login_screen.dart](lib/views/auth/admin_login_screen.dart) as a
> development convenience.

---

## Step 5 — Check the storage buckets

`schema.sql` already created them. Confirm under **Storage**:

- `profile-photos` — public
- `blood-tests` — public

If they are missing, re-run SECTION 7 of the schema.

---

## Step 6 — Store the Vault secrets

The database triggers need to call your Edge Functions, so they need the project
URL and the service role key. They are stored encrypted in Supabase Vault rather
than pasted into the trigger source.

1. Copy your **service role key** from **Project Settings → API Keys** (the
   `service_role` one — it is secret, never put it in the app).
2. In the SQL Editor, run:

```sql
select vault.create_secret('https://your-project-ref.supabase.co', 'project_url');
select vault.create_secret('PASTE_SERVICE_ROLE_KEY_HERE', 'service_role_key');
```

Verify (shows names only, not values):

```sql
select name from vault.secrets;
```

> If you ever need to change one, use
> `select vault.update_secret((select id from vault.secrets where name = 'service_role_key'), 'NEW_KEY');`

---

## Step 7 — Get the Firebase service account (for push)

`send-push` talks to FCM's HTTP v1 API, which needs a service account.
**This is still free** — FCM is on the Spark plan.

1. Open the [Firebase service accounts page](https://console.firebase.google.com/project/backend-testing-d4ece/settings/serviceaccounts/adminsdk).
2. Click **Generate new private key** → a `.json` file downloads.
3. Keep that file handy for step 9. Do **not** commit it to the repo.

---

## Step 8 — Link the CLI to your project

✅ **Already done.** `supabase/config.toml` and `supabase/.temp/linked-project.json`
show this project is linked to `your-project-ref`.

If the CLI ever asks you to log in again:

```bash
supabase login
```

```bash
supabase link --project-ref your-project-ref
```

---

## Step 9 — Set secrets and deploy the Edge Functions

**9a. Set the secrets**

Point this at the JSON file you downloaded in step 7:

```bash
supabase secrets set FIREBASE_SERVICE_ACCOUNT="$(cat /path/to/serviceAccountKey.json)"
```

On Windows PowerShell:

```bash
supabase secrets set FIREBASE_SERVICE_ACCOUNT=(Get-Content -Raw C:\path\to\serviceAccountKey.json)
```

For the SMS alerts (skip if you don't want SMS — the rest still works):

```bash
supabase secrets set EBULKSMS_EMAIL=your@email.com EBULKSMS_API_KEY=your_api_key
```

`SUPABASE_URL`, `SUPABASE_ANON_KEY` and `SUPABASE_SERVICE_ROLE_KEY` are injected
automatically — you do not set those.

**9b. Deploy**

```bash
supabase functions deploy send-push
```

```bash
supabase functions deploy send-sms-alert
```

**How to know it worked:** **Edge Functions** in the dashboard lists both.

---

## Step 10 — Run the app

```bash
flutter pub get
```

Mobile:

```bash
flutter run
```

Web admin panel:

```bash
flutter run -d chrome
```

---

## Step 11 — Deploy the web admin panel

Firebase Hosting is unchanged and free on the Spark plan.

```bash
flutter build web
```

```bash
firebase deploy --only hosting
```

---

## Verification checklist

Work through these in order — each one exercises a different piece of the stack.

| # | Do this | Expected | Proves |
|---|---|---|---|
| 1 | Register a new donor on mobile | Lands on the donor home screen | Auth + `register_donor_profile` transaction + RLS |
| 2 | Check **Table Editor → blood_users** and **blood_donors** | One new row in each, same `uid` | Both writes committed atomically |
| 3 | Log in to the web panel as admin | Dashboard loads with stats | Admin role + RLS read access |
| 4 | In **Admin → Donors**, verify that donor | Status flips to verified on the donor's phone **without reopening the app** | Realtime is on |
| 5a | Generate a code in **Admin → Staff → Access Codes** | Code appears in the list with 0 uses | `generate_access_code` RPC |
| 5b | Register on the "Hospital Staff" tab using that code | Lands on the staff home screen; the code's use count ticks up to 1 live in the admin panel | `register_staff_profile` transaction + realtime |
| 6 | Log in as staff, create a blood request | Appears in the donor's request list | Request insert + compatibility filter |
| 7 | Tap "I'm coming" as the donor | Nurse's screen shows the donor as committed, live | `respond_to_request` RPC |
| 8 | Record a donation as the nurse | Donor's total +1, unit appears in inventory, request count +1 | `record_donation` transaction |
| 9 | Close the app entirely and trigger a notification | Phone buzzes | DB trigger → `send-push` → FCM |
| 10 | Upload a profile photo | New photo shows immediately | Storage + cache-busting URL |

---

## Troubleshooting

**"new row violates row-level security policy" on registration**
Email confirmation is still on. Redo step 3.

**Screens load once then never update**
The table is not in the realtime publication. Re-run SECTION 5 of `schema.sql`,
then check:

```sql
select tablename from pg_publication_tables where pubname = 'supabase_realtime';
```

You should see all seven streamed tables.

**"infinite recursion detected in policy for relation blood_users"**
The `auth_role()` / `is_staff_or_admin()` / `is_admin()` helpers lost their
`SECURITY DEFINER`. Re-run SECTION 2 of `schema.sql`.

**Push never arrives, but in-app notifications do**
The write path is fine; the delivery path is not. Check in order:

1. `supabase functions logs send-push` — look for the actual error.
2. `select name from vault.secrets;` — both secrets present?
3. Is `FIREBASE_SERVICE_ACCOUNT` set, and is it the **whole** JSON file?
4. Does the user's row have an `fcmToken`? It is null until they grant
   notification permission, and it is cleared on logout by design.

**Push never arrives on the web admin panel**
Expected. Web push needs a `firebase-messaging-sw.js` service worker in `web/`,
which this project has never had. Mobile push is unaffected. In-app
notifications work everywhere.

**Staff creation fails with 403**
The account you are signed in as does not have `role = 'admin'` in
`blood_users`. Check step 4b actually inserted the row.

**"Could not find the function public.xxx"**
`schema.sql` did not finish. Re-run it and watch for an error part-way through.

---

## Security notes

Two things worth a deliberate decision rather than a default:

**1. The `blood-tests` bucket is public-read.**

This matches the old behaviour exactly — Firebase's `getDownloadURL()` returned
a permanent unauthenticated URL, and `storage.rules` already let any signed-in
user read every blood test document. But these are medical records, and a public
URL is guessable if you know a user's uid.

To lock it down: set the bucket to private in the dashboard, then change
`_publicUrl` in [supabase_service.dart](lib/services/supabase_service.dart) to
issue a signed URL:

```dart
await storage.from(bucket).createSignedUrl(path, 3600);
```

The catch, and the reason it is not the default: signed URLs **expire**. The URL
is stored in `blood_users.bloodTestUrl` and rendered later, so you would also
need to re-sign on read rather than persist the URL. That is a real change to
the admin verification screen, not a config toggle.

**2. The admin password is hard-coded in the login screen.**

`admin@bloodlink.com` / `bloodlink` are pre-filled in
[admin_login_screen.dart](lib/views/auth/admin_login_screen.dart). Fine for a
demo; change both the password and that pre-fill before this is reachable by
anyone else.

**What is safe:** the publishable key in `supabase_config.dart` is meant to ship
in clients. It identifies the project, it does not grant access — RLS decides
what each request can actually read or write, based on the signed-in user's JWT.
The `service_role` key is the dangerous one, and it exists only in Edge Function
secrets. It is not in the Flutter app anywhere.
