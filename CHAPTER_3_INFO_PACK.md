# BloodLink — Chapter 3 Information Pack
### *System Methodology and System Design*

> **What this document is:** a factual extraction of everything in the BloodLink codebase
> that Chapter 3 needs — methodology, architecture, algorithms, database schema, security
> design and interface descriptions. It is **source material to be fed to an AI (or written
> up by hand) into a full Chapter 3**. It is not the chapter itself.
>
> Every number, rule, table, column and screen listed here was read directly out of the
> project files. Nothing is invented. File paths are given so any claim can be verified.

---

## ⚠️ READ THIS FIRST — one thing you asked for does not exist in the project

You asked to *"add the network python engine, that we firstly use"*.

**There is no Python anywhere in this project.** I searched the entire codebase
(`lib/`, `supabase/`, `web/`, `android/`, config files) for `.py` files and for any
reference to Python, Flask, FastAPI, TensorFlow, scikit-learn or a neural network. There
are **zero** results. There is also no external HTTP API being called by the app — no
prediction endpoint, no ML server.

What the system **actually** has, and what you should write about instead, is:

| What you may have been thinking of | What the project really contains |
|---|---|
| "Python matching engine" | **`MatchingService`** — a rule-based, weighted multi-criteria scoring engine written in **Dart**, running **on-device / offline** (`lib/services/matching_service.dart`) |
| "AI / neural network" | A **deterministic weighted-scoring algorithm** + a **3-month simple moving average** demand forecast. No machine learning, no model training, no external AI API. |
| "Network engine" | The **Supabase Realtime** layer (WebSocket streams) + **PostgreSQL RPC transactions** + **FCM push pipeline** |

**Two honest options for your chapter:**

1. **(Recommended)** Describe the real engine truthfully. It is genuinely defensible
   academically: it is a *Weighted Multi-Criteria Decision Analysis (MCDA) / weighted
   scoring model* with normalisation — a recognised technique. Section 4 of this document
   gives you the full mathematics, weights and pseudocode. This is stronger than pretending
   to have an ML model you cannot demonstrate in a defence.
2. If you genuinely built a separate Python prototype earlier (e.g. a Jupyter notebook or a
   script you used to test the scoring formula before porting it to Dart), tell me and I
   will document it as the *"algorithm prototyping phase"* of the methodology. But it is
   not in this folder, so I cannot describe it for you.

A `pubspec.yaml` comment and an unused `aiMatchSummary` column hint that an AI service was
**planned** at some point, but no such code exists in the project today. Do not claim it.

**Other honest gaps to be aware of (so your defence doesn't get ambushed):**
- Haemoglobin (Hb) screening is **not** implemented — the code explicitly documents this as
  a nurse-performed manual step (`lib/services/eligibility_service.dart`).
- The emergency SMS Edge Function (`send-sms-alert`) exists and works, but **nothing in the
  app currently writes to `blood_alerts`** — the capability is deployed but has no caller.
- The `blood-tests` storage bucket is **public-read**. These are medical records. The code
  documents this as inherited behaviour with a known fix. Mention it in "Limitations".

---

## 1. System Identity — the facts sheet

| Item | Value |
|---|---|
| System name | **BloodLink** |
| Full description | *BloodLink — Intelligent Blood Bank Management System* (`pubspec.yaml`) |
| Version | 1.0.0+1 |
| Type | Cross-platform (Android mobile + Web) blood bank management and donor-matching system |
| Core problem solved | Connecting hospitals with emergency blood needs to compatible, eligible, nearby, rested donors in real time — while managing physical blood stock, expiry and traceability |
| User classes (3) | **Donor** (mobile), **Hospital Staff / Nurse** (mobile), **Administrator** (web panel) |
| Clinical standards referenced | WHO blood transfusion safety guidelines, Nigerian NBTS standards, AABB Technical Manual (20th ed.) |

---

## 2. SYSTEM METHODOLOGY

### 2.1 The methodology to claim
**Agile / Iterative and Incremental Development, applied within an Object-Oriented Analysis
and Design (OOAD) framework, supported by Evolutionary Prototyping.**

This is not a guess — it is what the evidence in the codebase shows.

### 2.2 Justification (evidence you can cite in the chapter)

**Evidence 1 — The system was migrated backend-first, mid-development.**
The codebase contains extensive documented evidence of a full backend migration from
**Google Firebase (Firestore + Cloud Functions + Firebase Storage)** to
**Supabase (PostgreSQL + Row Level Security + Edge Functions + Supabase Storage)**,
while the presentation and business-logic layers were left **untouched**. See the header of
`supabase/schema.sql` and `lib/core/constants/db_tables.dart`.

The stated reason: **Cloud Functions required Firebase's paid Blaze plan**, whereas the
equivalent server-side compute is free on Supabase. Firebase Cloud Messaging (FCM) was
deliberately retained *only* for push delivery because messaging is free on the Spark plan.

> **This is the single strongest methodology argument in your whole project.** A Waterfall
> methodology cannot absorb a complete backend replacement after implementation has begun.
> An iterative/incremental methodology can, *and the layered architecture is what made it
> survivable* — because the UI talks to Providers, Providers talk to Services, and only
> Services talk to the database, replacing the database touched **one layer only**.

**Evidence 2 — Defects were found in operation and fixed in later iterations.**
The code documents specific bugs discovered *after* a feature was working and corrected in a
subsequent iteration. These are ideal to cite as evidence of the *iterate → test → refine*
cycle:
- A **privilege-escalation vulnerability**: RLS in PostgreSQL is row-level, not column-level,
  so a donor editing their own profile could send `{"role":"admin"}` and become an
  administrator. Fixed by adding a `BEFORE UPDATE` trigger that compares OLD and NEW values
  (`schema.sql` §2.1).
- A **silent notification-inbox failure**: an `assert` inside an enum parser was throwing
  from within a realtime stream's `.map()`, killing the entire inbox stream on one malformed
  row — while the unread badge (which counted raw rows) kept working, masking the bug
  (`lib/core/enums/app_enums.dart`).
- A **missing schema GRANT** that broke push notifications from day one, invisibly, because
  the trigger's exception handler only logged a warning (`schema.sql` §8).
- A **transactional inconsistency**: request fulfilment was originally computed *outside* the
  write batch, so a crash could leave a request holding all its units but still reading
  "pending". Moved inside the same transaction (`lib/services/donation_service.dart`).
- A **premature-fulfilment logic error**: approving a donor's *application* was incorrectly
  counting toward `unitsFulfilled`, letting staff mark a request fulfilled before any donor
  physically arrived. Separated into two distinct events (`schema.sql` §4.4).

**Evidence 3 — Business rules were externalised for change.**
Every clinical and business threshold lives in one file, `lib/core/constants/app_constants.dart`,
with the explicit comment: *"Change a rule once here and it automatically takes effect
everywhere."* Designing for cheap change is an agile design decision.

**Evidence 4 — Features were added incrementally on top of a working base.**
Staff self-registration via admin-issued access codes was added to replace an earlier flow
where an administrator created every staff account by hand. The older flow worked; the newer
one is an increment (`lib/views/auth/register_screen.dart`, `schema.sql` §1.8).

### 2.3 The iterative phases (structure your methodology section like this)

| Phase | Activity in BloodLink |
|---|---|
| 1. Requirements elicitation | Study of existing manual blood-bank workflow; WHO/NBTS/AABB clinical standards review; identification of 3 actors (donor, staff, admin) |
| 2. Analysis & OO modelling | Use-case identification, entity/class modelling (8 model classes), enumeration of every state machine (7 enums) |
| 3. Architectural design | 4-layer architecture; MVVM-style separation via the Provider pattern; single-source-of-truth constants |
| 4. Database design | Normalised relational schema, 9 tables, indexes, constraints, RLS policies, 16 transactional stored procedures |
| 5. Algorithm design | Eligibility rule engine; ABO/Rh compatibility matrix; weighted donor-ranking model; FIFO inventory rule; moving-average forecast |
| 6. Iterative implementation | Feature-by-feature build: auth → donor portal → staff portal → matching → inventory → admin analytics → access codes |
| 7. Testing & refinement | Defect discovery and correction (see Evidence 2); logic-preserving backend migration |
| 8. Deployment | Android build; Flutter Web build deployed to Firebase Hosting; database + Edge Functions deployed to Supabase |

### 2.4 Supporting methods to mention
- **Object-Oriented Analysis and Design (OOAD)** — the system is modelled entirely as
  classes: `UserModel`, `DonorModel`, `BloodRequestModel`, `BloodUnitModel`,
  `DonationModel`, `NotificationModel`, `AccessCodeModel`, `DonorCandidate`. Behaviour is
  encapsulated in service classes. Enumerations model every finite state.
- **Structured System Analysis** — for the DFD / ERD deliverables in your chapter.
- **Evolutionary prototyping** — the Firebase implementation functioned as the working
  prototype whose lessons produced the Supabase production design.

### 2.5 Justification of the chosen methodology (for the chapter's argument)
1. Requirements evolved during development (access codes, verification workflow) — Waterfall
   forbids this; Agile expects it.
2. A whole backend was replaced mid-project — only an iterative process survives that.
3. The system is safety-critical (an incompatible transfusion can kill), so each increment
   had to be verified before the next was layered on top.
4. It was built by a small team, where Agile's low ceremony is appropriate.

### 2.6 Method of data collection / fact-finding (fill in with what you actually did)
Standard options to describe: observation of the manual blood bank process, interviews with
hospital/blood-bank staff, review of existing records and request forms, and review of
clinical literature (WHO, NBTS, AABB) — the last one you can prove, because those standards
are cited directly in the code.

---

## 3. SYSTEM ARCHITECTURE

### 3.1 Architectural style: 4-layer client–server architecture with a Backend-as-a-Service (BaaS)

```
┌──────────────────────────────────────────────────────────────┐
│ LAYER 1 — PRESENTATION (Views / Widgets)                     │
│ 34 Flutter screens + 18 reusable widgets                     │
│ Donor portal │ Staff portal │ Admin web panel                │
└───────────────────────────┬──────────────────────────────────┘
                            │ listens to / calls
┌───────────────────────────▼──────────────────────────────────┐
│ LAYER 2 — STATE MANAGEMENT (Providers — the ViewModel)       │
│ 10 ChangeNotifier providers, injected via MultiProvider       │
│ Holds ViewState (idle/loading/success/error) + cached data    │
└───────────────────────────┬──────────────────────────────────┘
                            │ calls
┌───────────────────────────▼──────────────────────────────────┐
│ LAYER 3 — BUSINESS LOGIC (Services)                          │
│ 13 service classes. Pure-logic services (Eligibility,        │
│ Matching) have ZERO database dependency and are unit-testable│
└───────────────────────────┬──────────────────────────────────┘
                            │ PostgREST / Realtime / RPC / Storage
┌───────────────────────────▼──────────────────────────────────┐
│ LAYER 4 — DATA & BACKEND (Supabase)                          │
│ PostgreSQL (9 tables) │ Auth │ Row Level Security │           │
│ 16 stored procedures │ Realtime WebSockets │ Storage buckets │
│ 3 Deno Edge Functions │ + Firebase Cloud Messaging (push)    │
└──────────────────────────────────────────────────────────────┘
```

**The architectural rule the project enforces (quote this):** *"UI → Provider → Service →
Supabase (strict architecture)"* — and `SupabaseService` is the **only** class permitted to
hold a reference to the Supabase client. A view may never touch the database directly.

### 3.2 Design patterns identified in the system

| Pattern | Where it is used | Why |
|---|---|---|
| **MVVM (Model–View–ViewModel)** | Views ← Providers ← Models | Separates UI from state |
| **Provider / Dependency Injection** | `main.dart` — `MultiProvider` wires 13 services into 10 providers | Testability, single instances |
| **Observer** | `ChangeNotifier` + `notifyListeners()`; Supabase realtime `.stream()` | UI reacts automatically to data changes |
| **Repository / Service Layer** | `lib/services/*` | Isolates data access; is what made the Firebase→Supabase migration possible |
| **Template Method / Base Class** | `SupabaseService` provides `getDoc`, `getList`, `streamDoc`, `streamList`, `log` | Removes duplicated try/catch + mapping boilerplate |
| **Strategy / Rule Engine** | `EligibilityService`, `MatchingService` | Pure functions: models in → result out |
| **Singleton (constants)** | `AppConstants`, `DbTables`, `AppRoutes`, `BloodCompatibility` — all `abstract final class` | One single source of truth per concern |
| **State pattern** | 7 enums each with `.value` / `.fromString()` / `.displayName` | Prevents the classic "Emergency" vs "emergency" query-mismatch bug |
| **Data Mapper** | `toMap()` / `fromMap()` on every model | Clean domain ↔ persistence boundary |

### 3.3 Technology stack

| Layer | Technology | Version / detail |
|---|---|---|
| Language | **Dart** | SDK ^3.11.5 |
| Framework | **Flutter** | Android + Web from one codebase |
| State management | `provider` | ^6.1.2 |
| Backend (BaaS) | **Supabase** (`supabase_flutter`) | ^2.8.0 — Postgres, Auth, Storage, Realtime, Edge Functions |
| Database | **PostgreSQL** | with `pgcrypto` and `pg_net` extensions |
| Server-side compute | **Deno / TypeScript** Edge Functions | 3 functions |
| Push notifications | **Firebase Cloud Messaging** | `firebase_core` ^3.13.1, `firebase_messaging` ^15.2.5 (FCM HTTP v1 API) |
| Local notifications | `flutter_local_notifications` | ^18.0.1 |
| Geolocation | `geolocator` | ^13.0.2 — device GPS chip, no paid API |
| Maps | `flutter_map` + `latlong2` | ^7.0.2 / ^0.9.1 — **OpenStreetMap tiles, no API key, free** |
| Reverse geocoding | **OpenStreetMap Nominatim** | free |
| Charts | `fl_chart` | ^0.70.2 |
| Typography | `google_fonts` (Inter / Outfit) | ^6.2.1 |
| Images | `image_picker`, `cached_network_image` | ^1.1.2 / ^3.4.1 |
| Local cache | `shared_preferences` | ^2.5.3 |
| Formatting | `intl` | ^0.20.2 |
| IDs | `uuid` | ^4.5.1 |
| HTTP | `http` | ^1.4.0 |
| Linting | `flutter_lints` | ^6.0.0 |
| Web hosting | **Firebase Hosting** (admin panel, SPA rewrites) | `firebase.json` |
| SMS gateway | **EbulkSMS** JSON API | via Edge Function |

**Cost-design note worth a paragraph in the chapter:** the entire stack was deliberately
assembled from free tiers — OpenStreetMap instead of Google Maps (no API key anywhere),
Supabase Edge Functions instead of Firebase Cloud Functions (no Blaze plan), FCM retained
because messaging is free on Spark. Device GPS is read directly from the hardware, so
location costs nothing. This is a legitimate *non-functional requirement* (affordability /
sustainability for a Nigerian teaching-hospital deployment) that you can defend.

---

## 4. THE CORE ALGORITHMS
*(This is the intellectual content of Chapter 3 — give it the most space.)*

### 4.1 Algorithm 1 — ABO/Rh Blood Compatibility Matrix
`lib/core/utils/blood_compatibility.dart`

Encoded as *"which donor groups can this recipient safely receive from"*, because that is
the actual clinical decision — the patient's group determines which donors are safe.

| Recipient | Can receive from |
|---|---|
| O− | O− |
| O+ | O−, O+ |
| A− | O−, A− |
| A+ | O−, O+, A−, A+ |
| B− | O−, B− |
| B+ | O−, O+, B−, B+ |
| AB− | O−, A−, B−, AB− |
| AB+ | O−, O+, A−, A+, B−, B+, AB−, AB+ (universal recipient) |

- **O− is the universal donor**; **AB+ is the universal recipient**.
- The inverse function `canDonateTo(donorGroup)` is *derived by inverting the matrix*, not
  stored twice — so the two views can never disagree. This is a good design point to make.
- **Fail-safe design:** an unknown or empty blood group returns an **empty list** and
  `isCompatible()` returns **false**. The safe default is "not compatible" — the system
  will never suggest a transfusion it is unsure about.

### 4.2 Algorithm 2 — Donor Eligibility Rule Engine
`lib/services/eligibility_service.dart` — pure logic, **zero database dependency**

Rules are evaluated **in order** and the **first failure short-circuits** and is returned.

| # | Rule | Threshold | Source of threshold |
|---|---|---|---|
| 1 | Account must be active | `isActive = true` | System policy |
| 1a | Account must be verified | `verificationStatus = 'verified'` | System policy |
| 2 | Minimum age | **18 years** | Nigerian NBTS standard (WHO allows 17–18) |
| 3 | Maximum age | **65 years** | Cardiovascular risk rises above this |
| 4 | Minimum weight | **50 kg** | Below this the volume removed is unsafe |
| 5 | No disqualifying medical condition | HIV, Hepatitis B, Hepatitis C, Cancer, Heart disease | Conservative screening list |
| 6 | Donation cooldown elapsed | **90 days (~3 months)** | WHO / NBTS whole-blood standard |
| — | *Haemoglobin ≥ 12.5 g/dL (F) / 13.5 g/dL (M)* | **NOT IMPLEMENTED** | Requires a day-of fingerprick test; documented as a manual nurse step |

**Two design decisions worth writing up:**
1. **Privacy-preserving messaging.** When a donor fails on a medical condition, the system
   *never names the condition back to them*. The message is generic: *"Based on your medical
   history, you are not currently able to donate blood."*
2. **Non-judgemental tone.** Every rejection message is deliberately warm and thanks the
   user. This is an explicit UX design principle in the code.

The engine returns an `EligibilityResult { isEligible, reason, eligibleFrom }`, where
`eligibleFrom` is populated **only** for cooldown failures — so the UI can render a
countdown instead of a flat rejection.

### 4.3 Algorithm 3 — ⭐ The Donor Matching & Ranking Engine
`lib/services/matching_service.dart` — **the centrepiece of the system**

Classified academically as a **Weighted Multi-Criteria Decision Analysis (MCDA) model with
score normalisation**. Rule-based, deterministic, offline, and explainable.

#### Stage 1 — Hard filters (elimination, not scoring)
A candidate is discarded immediately if **any** of these fail. No amount of proximity can
overcome incompatibility:
```
if (!user.isActive)                                     → reject
if (!donor.isEligible)                                  → reject
if (!donor.availableToDonate)                           → reject
if (!BloodCompatibility.isCompatible(donor, request))   → reject
```

#### Stage 2 — Weighted scoring of survivors

| Criterion | Max points | Rationale documented in code |
|---|---|---|
| Exact blood-group match | **35** | Preserves scarce O− for patients who genuinely need it, instead of burning it on a patient O+ could serve |
| Compatible (non-exact) match | **22** | Still clinically safe, but ranked below an exact match |
| Proximity to hospital | **30** | Closer donors respond faster in an emergency |
| Rest since last donation | **20** | A donor rested 6 months is less fatigued than one at the 3-month minimum |
| Reliability (donation history) | **15** | Proven donors actually show up; rewards consistency |

#### The scoring functions (put these in your chapter as numbered equations)

**Blood group score**
```
S_group = 35   if donorGroup == requestGroup       (exact)
        = 22   if compatible but not identical
```

**Proximity score** — linear decay from full points at 0 km to zero at the search radius
`R = 20.0 km` (`AppConstants.defaultSearchRadiusKm`):
```
S_prox = 30                        , if d ≤ 0
       = 30 × (1 − d / R)          , if 0 < d < R
       = 0                         , if d ≥ R
```
where `d` is the great-circle distance in km between the donor's stored GPS point and the
hospital's GPS point, computed by `Geolocator.distanceBetween()` (Haversine-family geodesic
calculation) and rounded to 1 decimal place.

**Rest score** — stepped function of days since last donation, `t`:
```
S_rest = 20            , if no previous donation (first-time donor = maximally rested)
       = 20            , if t ≥ 180 days   (6+ months — ideal)
       = 15  (20×0.75) , if 120 ≤ t < 180  (~4 months)
       = 8   (20×0.40) , if  90 ≤ t < 120  (just past cooldown)
       = 0             , if t < 90         (safety net — should already be filtered)
```

**Reliability score** — linear up to a cap of `C = 10` donations, so a 50-donation veteran
cannot dominate purely on history:
```
S_rel = 15 × min(n, 10) / 10        , where n = totalDonations
```

**⭐ The normalisation step — the most sophisticated idea in the algorithm**

The final score is **not** a raw sum out of 100. It is a percentage of the points the donor
*could have earned given the data actually available*:

```
Score = round( (Σ earned points / Σ possible points) × 100 )   , clamped to [0, 100]
```

When **either** the donor's GPS location **or** the hospital's location is unknown, the
30-point proximity criterion is removed from **both** the numerator and the denominator —
rather than scoring it as zero.

> **Why this matters (write this in the chapter):** if proximity were scored as a flat zero
> when GPS is missing, *every* donor without a saved location would be dragged down toward
> ~50%, making scores meaningless and incomparable. Normalising against *available* criteria
> keeps a well-rested, exact-match donor with no GPS scoring correctly high. This is the
> engine's answer to the real-world problem of incomplete data.

#### Stage 3 — Deterministic tie-breaking (3 levels)
```
1. Higher normalised score wins
2. If tied → exact blood-group match wins over merely-compatible
3. If still tied → higher total donation count wins
```

#### Stage 4 — Explainability
Every scored donor carries a human-readable `reason` string assembled from the criteria that
fired, e.g.:

> *"Exact O− match, 3.2 km away, rested 154d, 4 prior donations."*

> **Academic point worth making:** because the model is rule-based rather than a trained
> classifier, **every ranking decision is fully explainable to the clinician**. In a
> safety-critical medical context, an explainable deterministic model is preferable to an
> opaque ML model that cannot justify why it ranked one donor above another. Frame this as a
> *deliberate design choice*, not a limitation.

#### The full 4-step matching pipeline
`lib/providers/matching_provider.dart` orchestrates:
```
Step 1  DonorService.findCandidates(compatibleGroups)
        → Query 1: blood_users WHERE bloodGroup IN (compatible list)
                     AND role='donor' AND isActive AND verificationStatus='verified'
        → Query 2: blood_donors WHERE uid IN (...) AND isEligible AND availableToDonate
        → Join the two result sets in Dart
Step 2  LocationService.getCurrentPosition()
        → the staff member's GPS position, used as the hospital's proxy location
Step 3  MatchingService.rank()
        → hard filter, weighted score, normalise, sort
Step 4  NotificationService.notifyDonorsOfRequest()
        → batch-write notification rows → triggers push to each device
```
The UI shows **one** loading state across all four steps, and if any step fails the others
still run — partial results are shown rather than a total failure.

**Performance note for the chapter:** candidate retrieval is a cheap **indexed** query
(a composite index `blood_users_candidate_idx` on `(bloodGroup, role, verificationStatus, isActive)`
exists precisely to cover it), then distance filtering happens client-side in Dart. The code
documents the production scaling path: use the **PostGIS** extension for the initial
geo-filter at tens-of-thousands-of-donors scale. Cite this as *"designed with a documented
scalability path."*

### 4.4 Algorithm 4 — FIFO Inventory Management
`lib/services/inventory_service.dart`

- **FIFO by expiry:** when reserving units for a request, always select the units expiring
  **soonest** first. This is a real clinical rule that **reduces blood wastage**.
- **Compatibility-aware reservation:** reservation does not search only for the exact blood
  group — it uses the compatibility matrix to find any safe group.
- **Automatic expiry sweep:** `markExpiredUnits()` flags expired `available` units so they
  can never appear as usable stock.
- Shelf life: **42 days** from collection (AABB standard for CPD-anticoagulated whole blood
  stored at 1–6 °C). Standard bag volume **450 mL**.
- Stock alert thresholds per blood group: **≤ 5 units = low stock**, **≤ 2 units = critical**.
- Expiry warning window: **7 days**.

### 4.5 Algorithm 5 — Demand Forecasting
`lib/providers/analytics_provider.dart`

A **3-month Simple Moving Average (SMA)** over the last 6 months of request history, computed
per blood group:
```
Forecast(group) = ⌈ (x_{m-2} + x_{m-1} + x_m) / 3 ⌉
```
where `x_i` = number of requests for that blood group in month *i*. If fewer than 3 months of
history exist, it averages whatever window is available. Result is rounded **up** (`ceil`) —
a deliberate conservative bias: under-stocking blood is more dangerous than over-stocking.

Described in the code as *"fast, offline, and deterministic."* **This is statistics, not AI —
describe it as time-series forecasting by simple moving average.**

---

## 5. DATABASE DESIGN

### 5.1 Design decisions to explain in the chapter
1. **Relational (PostgreSQL) chosen over NoSQL.** The migration off Firestore gave the system
   ACID transactions, foreign-key referential integrity, `CHECK` constraints, and
   `SELECT … FOR UPDATE` row locking — all of which matter enormously when two nurses can
   click "approve" on the same request at the same instant.
2. **camelCase quoted column names.** Unusual for PostgreSQL, and deliberate: the Dart models'
   `toMap()`/`fromMap()` use camelCase keys, so naming the columns identically meant the
   entire Dart data layer migrated with **zero renaming across ~150 field mappings** and no
   silent typo could slip in. The cost — every raw-SQL reference must be double-quoted — was a
   consciously accepted one-time price.
3. **Idempotent schema script.** Every statement uses `IF NOT EXISTS` / `CREATE OR REPLACE`,
   so the entire 1,712-line schema can be safely re-run.
4. **`jsonb` used selectively**, not everywhere: for GPS points (`{latitude, longitude}`), the
   `donorResponses` map keyed by donor uid, and audit-log detail payloads. Everything else is
   properly normalised into columns.

### 5.2 Entity list (9 tables)

| # | Table | Purpose | PK |
|---|---|---|---|
| 1 | `blood_users` | One row per account — donor, staff or admin | `uid` (mirrors `auth.users.id`) |
| 2 | `blood_donors` | Donor-only clinical profile | `uid` (= `blood_users.uid`) |
| 3 | `blood_units` | Every physical bag of blood in the fridge | `id` (uuid) |
| 4 | `blood_requests` | Patient blood requests raised by staff | `id` (uuid) |
| 5 | `blood_donations` | One record per pint actually given | `id` (uuid) |
| 6 | `blood_notifications` | In-app notification inbox | `id` (uuid) |
| 7 | `blood_logs` | Append-only audit trail | `id` (uuid) |
| 8 | `blood_access_codes` | Admin-issued staff self-registration codes | `id` (uuid) |
| 9 | `blood_alerts` | Emergency SMS dispatch queue | `id` (uuid) |

### 5.3 Full Data Dictionary

#### Table 1 — `blood_users`
| Column | Type | Constraint / Default | Description |
|---|---|---|---|
| uid | uuid | **PK**, FK → `auth.users(id)` ON DELETE CASCADE | Account identifier |
| fullName | text | NOT NULL, default '' | Full name |
| email | text | NOT NULL, default '' | Email address |
| phone | text | NOT NULL, **UNIQUE** (partial index where phone ≠ '') | Phone number |
| role | text | NOT NULL, default 'donor', **CHECK IN ('donor','staff','admin')** | Access level |
| bloodGroup | text | NOT NULL, default '' | ABO/Rh group |
| gender | text | NOT NULL, **CHECK IN ('male','female')** | Gender |
| dateOfBirth | timestamptz | NOT NULL | Used to compute age for eligibility |
| photoUrl | text | nullable | Supabase Storage URL |
| fcmToken | text | nullable | Device push token |
| hospital | text | nullable | Staff only — hospital name |
| hospitalLocation | jsonb | nullable | Staff only — `{latitude, longitude}` |
| isActive | boolean | NOT NULL, default true | Account activation flag |
| createdAt | timestamptz | NOT NULL, default now() | Registration timestamp |
| verificationStatus | text | NOT NULL, default 'pending', **CHECK IN ('pending','verified','scheduled')** | Verification state |
| bloodTestUrl | text | nullable | Uploaded blood-test result image |
| scheduledTestDate | timestamptz | nullable | Booked test date |
| scheduledTestHospital | text | nullable | Test centre name |
| scheduledTestAddress | text | nullable | Test centre address |
| scheduledTestIsPaid | boolean | nullable | Free or paid test |
| scheduledTestCost | text | nullable | Cost if paid |
| scheduledTestNotes | text | nullable | Additional notes |

*Indexes:* `role`, `bloodGroup`, `createdAt DESC`, and the composite matching index
`(bloodGroup, role, verificationStatus, isActive)`.

#### Table 2 — `blood_donors`
| Column | Type | Constraint / Default | Description |
|---|---|---|---|
| uid | uuid | **PK**, FK → `blood_users(uid)` CASCADE | Same id as the user row (1:1) |
| weightKg | double precision | NOT NULL, default 0 | Weight — eligibility rule 4 |
| lastDonationDate | timestamptz | nullable | Drives the 90-day cooldown |
| totalDonations | integer | NOT NULL, default 0 | Reliability score input |
| availableToDonate | boolean | NOT NULL, default true | Donor's own availability toggle |
| isEligible | boolean | NOT NULL, default false | Cached output of the eligibility engine |
| ineligibilityReason | text | nullable | Human-readable reason |
| location | jsonb | nullable | `{latitude, longitude}` — proximity score input |
| address | text | NOT NULL, default '' | Residential address |
| medicalConditions | text[] | NOT NULL, default '{}' | Self-reported conditions |
| updatedAt | timestamptz | NOT NULL, default now() | Last profile update |

*Indexes:* `updatedAt DESC`, composite `(isEligible, availableToDonate)`.

#### Table 3 — `blood_units`
| Column | Type | Constraint / Default | Description |
|---|---|---|---|
| id | uuid | **PK**, default `gen_random_uuid()` | Bag ID |
| bloodGroup | text | NOT NULL | Group of the unit |
| volumeMl | integer | NOT NULL, default 450 | Collected volume |
| collectionDate | timestamptz | NOT NULL | Date drawn |
| expiryDate | timestamptz | NOT NULL | Auto-computed = collection + 42 days |
| status | text | NOT NULL, **CHECK IN ('available','reserved','used','expired','discarded')** | Lifecycle state |
| donorId | uuid | FK → `blood_users(uid)` ON DELETE SET NULL | Null for anonymous/external units |
| donorName | text | NOT NULL, default '' | Denormalised for display |
| donationId | uuid | nullable | Link to the donation record |
| storageLocation | text | NOT NULL, default '' | Fridge/shelf location |
| addedBy | text | NOT NULL, default '' | Staff member who catalogued it |
| usedForRequestId | uuid | nullable | Request it was issued against |
| reserveReason | text | nullable | Why it was reserved |
| createdAt | timestamptz | NOT NULL, default now() | Record creation |

*Indexes:* `status`, `bloodGroup`, `addedBy`, and composite `(status, bloodGroup, expiryDate)`
which exists specifically to cover the **FIFO reservation scan** and stock aggregation.

#### Table 4 — `blood_requests`
| Column | Type | Constraint / Default | Description |
|---|---|---|---|
| id | uuid | **PK** | Request ID |
| requesterId | text | NOT NULL | Staff member who raised it |
| requesterName | text | NOT NULL | Denormalised name |
| patientName | text | NOT NULL, default '' | Optional — may be 'Anonymous' |
| bloodGroup | text | NOT NULL | Group required |
| unitsNeeded | integer | NOT NULL, default 1 | Units required |
| unitsFulfilled | integer | NOT NULL, default 0 | Units collected so far |
| urgency | text | NOT NULL, **CHECK IN ('routine','urgent','emergency')** | Priority (1/2/3) |
| status | text | NOT NULL, **CHECK IN ('pending','matched','fulfilled','cancelled')** | Lifecycle |
| hospital | text | NOT NULL | Hospital name |
| location | jsonb | nullable | Hospital GPS — proximity score input |
| reason | text | NOT NULL | Clinical/transfusion reason |
| matchedDonorIds | text[] | NOT NULL, default '{}' | Donors who committed |
| donorResponses | jsonb | NOT NULL, default '{}' | Map: donorUid → `{status, respondedAt, updatedAt}` |
| notifiedDonorIds | text[] | NOT NULL, default '{}' | Donors already alerted (prevents re-spam) |
| aiMatchSummary | text | nullable | **Unused — legacy column, no writer** |
| createdAt | timestamptz | NOT NULL, default now() | Raised at |
| fulfilledAt | timestamptz | nullable | Completed at |

*Donor response state machine:* `committed → onMyWay → arrived`, then staff resolve it to
approved / declined / no-show.

#### Table 5 — `blood_donations`
| Column | Type | Constraint / Default | Description |
|---|---|---|---|
| id | uuid | **PK** | Donation ID |
| donorId | uuid | FK → `blood_users(uid)` SET NULL | Donor |
| donorName | text | NOT NULL | Denormalised |
| bloodGroup | text | NOT NULL | Group donated |
| volumeMl | integer | NOT NULL, default 450 | Volume (validated 200–600 mL in UI) |
| donationDate | timestamptz | NOT NULL | Date collected |
| location | text | NOT NULL | **Hospital NAME here, not GPS** |
| verifiedBy | text | NOT NULL | Nurse who confirmed |
| requestId | uuid | FK → `blood_requests(id)` SET NULL | Linked request, if any |
| status | text | NOT NULL, **CHECK IN ('scheduled','completed','cancelled')** | State |
| notes | text | nullable | Clinical notes |
| createdAt | timestamptz | NOT NULL, default now() | Record creation |

#### Table 6 — `blood_notifications`
| Column | Type | Constraint / Default | Description |
|---|---|---|---|
| id | uuid | **PK** | Notification ID |
| userId | uuid | NOT NULL, FK → `blood_users(uid)` CASCADE | Recipient |
| title | text | NOT NULL | Headline |
| body | text | NOT NULL | Message body |
| type | text | NOT NULL, **CHECK IN ('request','reminder','eligibility','system')** | Category |
| data | jsonb | NOT NULL, default '{}' | Deep-link payload (e.g. requestId) |
| isRead | boolean | NOT NULL, default false | Read flag |
| createdAt | timestamptz | NOT NULL, default now() | Sent at |

#### Table 7 — `blood_logs` (append-only audit trail — never updated, never deleted)
| Column | Type | Description |
|---|---|---|
| id | uuid | **PK** |
| action | text | e.g. `unit_added`, `request_created`, `donor_verified` |
| performedBy | text | Actor uid |
| details | jsonb | Action-specific payload |
| timestamp | timestamptz | When |

#### Table 8 — `blood_access_codes`
| Column | Type | Description |
|---|---|---|
| id | uuid | **PK** |
| code | text | NOT NULL, **UNIQUE** — minted server-side |
| label | text | Optional description (e.g. "Theatre department") |
| createdBy | uuid | FK → `blood_users(uid)` SET NULL |
| isActive | boolean | NOT NULL, default true |
| usesCount | integer | NOT NULL, default 0 — increments per registration |
| createdAt / revokedAt | timestamptz | Lifecycle timestamps |

**Design note:** one code can be shared with an entire department and stays valid for **any
number** of registrations until an admin revokes it — no expiry, no per-use limit. A code
**only ever grants the `staff` role**; admin accounts are never self-registerable.

#### Table 9 — `blood_alerts`
| Column | Type | Description |
|---|---|---|
| id | uuid | **PK** |
| condition | text | e.g. 'Emergency' |
| hospitalName / address | text | Location details |
| recipients | text[] | Phone numbers |
| createdBy | text | Actor |
| createdAt | timestamptz | Queued at |

> Inserting a row here fires the `send-sms-alert` Edge Function. **Currently no app code
> writes to this table** — capability deployed, caller not yet built.

### 5.4 Relationships (for your ERD)
```
auth.users  1 ──── 1  blood_users        (uid mirrors the Auth id; CASCADE delete)
blood_users 1 ──── 1  blood_donors       (shared PK — a donor account has exactly one profile)
blood_users 1 ──── ∞  blood_units        (donorId; SET NULL — unit survives donor deletion)
blood_users 1 ──── ∞  blood_donations    (donorId; SET NULL)
blood_users 1 ──── ∞  blood_notifications(userId; CASCADE)
blood_users 1 ──── ∞  blood_requests     (requesterId — staff raises requests)
blood_users 1 ──── ∞  blood_access_codes (createdBy — admin issues codes)
blood_requests 1 ─── ∞ blood_donations   (requestId; SET NULL)
blood_requests 1 ─── ∞ blood_units       (usedForRequestId)
blood_requests ∞ ─── ∞ blood_users       (donors — via matchedDonorIds[] and donorResponses jsonb)
blood_donations 1 ─ 1  blood_units       (donationId — one donation produces one unit)
```

**Cardinality point for the chapter:** the donor↔request relationship is genuinely
many-to-many (one request notifies many donors; one donor can respond to many requests) and
is implemented as a `text[]` array plus a `jsonb` response map rather than a junction table —
a deliberate carry-over of the document shape that keeps every read to a single row fetch.

---

## 6. SECURITY DESIGN
*(This deserves its own section in Chapter 3 — most student projects have nothing to say here.)*

### 6.1 Defence in depth — five independent layers

**Layer 1 — Authentication.** Supabase Auth (email/password) issues JWTs. `auth.uid()` is
available inside every database policy and stored procedure.

**Layer 2 — Row Level Security (RLS).** Enabled on **all 9 tables**. Every policy was
migrated one-for-one from the original Firestore security rules. Three `SECURITY DEFINER`
helper functions resolve the caller's role: `auth_role()`, `is_staff_or_admin()`, `is_admin()`.

> **Technical detail worth including:** these helpers *must* be `SECURITY DEFINER`, because
> they read `blood_users` from inside `blood_users`' own RLS policies — without it, PostgreSQL
> recurses infinitely and every query fails with *"infinite recursion detected."*

**Layer 3 — Column-level privilege guard (a trigger).** RLS in PostgreSQL is *row*-level, not
*column*-level. The policy that lets a user edit their own name and phone also let them write
**any** column on their own row — including `role`. Because `UserService.updateUser()` sends
the whole model on every profile save, privilege escalation was one PostgREST call away:
```
PATCH /rest/v1/blood_users?uid=eq.<own uid>   {"role":"admin"}
```
**Any donor could have made themselves an administrator.**

The fix is a `BEFORE UPDATE` trigger — `guard_blood_users_privileged_columns()` — because
**only a trigger can compare OLD and NEW to see whether a specific column changed**. It
allows the change only if (a) no privileged column changed, or (b) a trusted server-side
function announced itself via a transaction-local `set_config()` flag that a client cannot
forge, or (c) the caller is a verified admin.

> This is the single best security paragraph available in your project. It shows a real
> vulnerability, correctly analysed, and correctly fixed — with an explanation of *why a
> policy could not do the job and a trigger could*.

**Layer 4 — Server-side role enforcement in stored procedures.** `register_donor_profile()`
overwrites whatever role it is handed with `'donor'`; `register_staff_profile()` forces
`'staff'`. Role is therefore **never** client-chosen. Administrator accounts are created once
manually from the Supabase dashboard and are never self-registerable.

**Layer 5 — Storage policies.** A user may write **only their own file**, enforced by the
policy `name = auth.uid()::text || '.jpg'`.

### 6.2 Transaction safety / concurrency control
All read-modify-write operations run as PostgreSQL stored procedures using
`SELECT … FOR UPDATE` row locking:
- Two donors tapping *"I'm coming"* at the same instant are **both** recorded.
- Two nurses approving simultaneously **cannot** double-count a unit.

The most important transaction is `record_donation()`, which performs **five operations
atomically**:
```
1. Insert the donation record into blood_donations
2. Create a blood unit in blood_units (expiry auto-computed = collection + 42 days)
3. Update the donor row: lastDonationDate = today, totalDonations += 1
4. Recompute eligibility (the 90-day cooldown clock restarts)
5. If linked to a request: increment unitsFulfilled and mark the request
   fulfilled when the count is complete
```
> *"If any step fails, NOTHING is written. One nurse tapping 'confirm donation' updates five
> things atomically — that's the spine of the whole system."*

### 6.3 Audit trail
`blood_logs` is append-only (RLS permits INSERT and SELECT, never UPDATE or DELETE). Every
significant action writes a log row, streamed live into the admin Reports screen.

### 6.4 Known security limitations (state these honestly in Limitations)
- Both storage buckets are **public-read**. Blood test results are medical records; the code
  documents this as inherited behaviour with a documented two-line fix requiring the UI to
  switch to signed URLs.
- Hb screening is not automated and depends on the nurse performing it manually.

---

## 7. THE REAL-TIME & NOTIFICATION SUBSYSTEM
*(This is the closest thing you have to a "network engine" — describe it here.)*

### 7.1 Realtime data streaming
Supabase Realtime is **opt-in per table**. Eight tables are added to the `supabase_realtime`
publication and set to `REPLICA IDENTITY FULL` (required so RLS can be evaluated against
DELETE events, since the old row is otherwise not transmitted). The Flutter app subscribes via
`.stream()`, so stock levels, request statuses, notification inboxes, the audit log and access
code usage counts all update **live, without polling and without a refresh button**.

### 7.2 The push notification pipeline (end-to-end)
```
Nurse taps "Notify Matched Candidates"
   │
   ▼
App INSERTs N rows into blood_notifications  (one per ranked donor)
   │
   ├─► (a) Row appears instantly in the recipient's in-app inbox
   │        via the Supabase Realtime stream
   │
   └─► (b) Trigger  on_notification_created  fires
             │
             ▼
        pg_net makes an ASYNCHRONOUS HTTP call → send-push Edge Function (Deno)
             │
             ▼
        Function mints an OAuth2 token by signing a JWT with the Firebase
        service-account RSA key using Web Crypto (no external dependency),
        caches it in module scope for ~1 hour
             │
             ▼
        Looks up the recipient's fcmToken → FCM HTTP v1 API → device buzzes
        (even with the app closed)
```

**Two design points worth writing up:**
1. **`pg_net` is asynchronous by design.** The `INSERT` commits immediately and the push goes
   out in the background — so a slow or failing FCM call can **never** block or roll back the
   act of writing the notification to the inbox. Delivery is decoupled from persistence.
2. **The client never calls FCM directly.** Doing so would require shipping a server key
   inside the app binary. All privileged dispatch happens server-side in the Edge Function.

### 7.3 The three Edge Functions (Deno/TypeScript, serverless)
| Function | Trigger | Purpose |
|---|---|---|
| `send-push` | `on_notification_created` | Dispatches FCM push (replaces the old `onNotificationCreated` Cloud Function) |
| `send-sms-alert` | `on_blood_alert_created` | Emergency SMS blast via the EbulkSMS JSON API (replaces `onBloodAlertCreated`) |
| `send-sms` | direct invoke | General SMS sending |

### 7.4 Database automation (triggers)
| Trigger | Fires on | Action |
|---|---|---|
| `on_auth_user_created` | New `auth.users` row | Auto-creates the matching `blood_users` (+ `blood_donors`) profile row |
| `on_blood_user_deleted` | Profile row deleted | Deletes the corresponding Auth account |
| `on_notification_created` | New notification | Calls `send-push` |
| `on_blood_alert_created` | New alert | Calls `send-sms-alert` |
| `blood_users_privileged_guard` | BEFORE UPDATE on users | Blocks privilege escalation |

### 7.5 The 16 stored procedures (server-side business logic)
`register_donor_profile`, `register_staff_profile`, `respond_to_request`,
`update_donor_response_status`, `approve_donor_response`, `decline_donor_response`,
`record_notified`, `fulfil_request`, `record_donation`, `notify_donors_of_request`,
`verify_user`, `count_donations_this_month`, `generate_access_code`, `is_access_code_valid`,
`is_phone_registered` / `is_email_registered`, `notify_request_owner`.

---

## 8. THE INTERFACES
*(You asked for 8–10; here are **14** — pick the ones you have good screenshots of. Each entry
tells you exactly what to point at in your screenshot and what to write underneath it.)*

---

### INTERFACE 1 — Onboarding & Splash Screen
**Files:** `lib/views/auth/splash_screen.dart`, `lib/views/auth/onboarding_screen.dart`

**Purpose:** first-launch introduction and session routing.

**What is on the screen:**
- Full-bleed primary-red background with an animated logo loop (splash)
- A **3-page swipeable feature walkthrough** highlighting the system's capabilities
- Page-indicator dots and a Skip / Next / Get Started control

**Behaviour to describe:**
- Onboarding completion is persisted with `SharedPreferences`, so it is shown **once only**
- The splash then routes to **onboarding**, **login**, or straight into the app if a session
  is cached

---

### INTERFACE 2 — Login Screen
**File:** `lib/views/auth/login_screen.dart` (plus `admin_login_screen.dart` for web,
`forgot_password_screen.dart`)

**Purpose:** authenticate the user and route them to the correct workspace by role.

**What is on the screen:**
- Email address field (format-validated)
- Password field with a show/hide visibility toggle
- "Forgot password?" link
- Sign In button with an inline loading state
- "Create Account" link to registration
- Inline error banner for failed authentication

**Behaviour to describe:**
- Connects to `AuthProvider`, which calls `AuthService` → Supabase Auth
- On success, **`AuthGate` inspects the user's `role` and `isActive` flag** and routes to one
  of three destinations: `DonorShell`, `NurseShell`, or `AdminShell`. A deactivated account is
  routed to a blocking splash instead.
- **Forgot Password** collects an email, sends a Supabase reset link, and swaps the whole
  screen to a success confirmation panel.
- The **web admin login** is a separate premium split-panel screen: the left panel cycles
  background images with a Ken Burns effect, the right panel is a glassmorphism login card.

---

### INTERFACE 3 — Registration Screen (dual-mode)
**File:** `lib/views/auth/register_screen.dart`

**Purpose:** self-registration for **two** different user types, switched by a pill toggle at
the top: **Donor** or **Hospital Staff**.

**Mode A — Donor: a 4-step stepper**

| Step | Fields |
|---|---|
| **1. About** | Full Name, Email Address, Phone Number, Gender, Date of Birth (date picker), Password, Confirm Password |
| **2. Blood Profile** | Blood Group selector (8 groups), Weight (validated ≥ 50 kg) |
| **3. Verification** | *"Do you have your official blood test result?"* → either upload a blood-test result photo, or choose **"No, schedule later"** |
| **4. Location** | GPS auto-capture (*"Detecting current location…"* → *"Current location detected successfully"*), Residential Address, reverse-geocoded via OpenStreetMap Nominatim |

**Mode B — Hospital Staff: a single-page form gated by an access code**
- **Access Code** field (validated server-side against `blood_access_codes`)
- Full Name, Email, Phone, Gender, Date of Birth, Password
- **Hospital Name** and **Hospital Location** (GPS pin, later reused as the request location)

**Behaviour to describe:**
- Validation is progressive — a step will not advance until its fields pass
- The whole registration is written **atomically**: the `blood_users` row and the
  `blood_donors` row are created inside **one PostgreSQL transaction**
  (`register_donor_profile`). A signed-in account with no profile is therefore impossible.
- The role is forced server-side. The client cannot request `staff` or `admin`.
- Phone and email uniqueness are checked via dedicated RPCs before submission.

---

### INTERFACE 4 — Donor Home Dashboard
**File:** `lib/views/donor/donor_home_screen.dart` (+ `eligibility_card.dart`, `request_card.dart`)

**Purpose:** the donor's landing screen — status at a glance plus requests needing action.

**What is on the screen:**
- Header: *"Welcome back, [name]"* with profile avatar and a notification bell carrying an
  unread badge
- **The Eligibility Card** — dynamic HSL-coloured panel showing either
  *"Eligible to donate"* or a **cooldown progress ring** counting down to the next eligible
  date, with the plain-English reason underneath
- **Availability toggle** — *"Active & Available"* / *"You are currently hidden from matching
  lists"*, with the explanatory line *"Hospitals can contact you in emergencies."*
- **Verification prompt** (if unverified) — *"Upload Blood Test Result"* with an upload
  progress state, or the scheduled-test details (centre, date, cost — *"Cost: Free"* / paid)
- **`CRITICAL ALERTS PENDING`** banner for emergency-urgency requests
- **Matching Requests** list — compatible request cards, or the *"No Active Requests"* empty
  state

**What each request card contains:** target blood-group badge, urgency chip
(Routine / Urgent / Emergency, colour-coded), hospital name, and **distance from the donor**.

---

### INTERFACE 5 — Blood Request Detail & Response
**File:** `lib/views/donor/request_detail_screen.dart`

**Purpose:** where a donor actually commits to saving a life — the heart of the donor journey.

**What is on the screen:**
- `Target Blood Group`, `UNITS REQUIRED`, `URGENCY LEVEL`, `TRANSFUSION REASON`
- **Compatibility Check** panel confirming the donor's group can serve this patient
- **Location & Map** panel — an interactive OpenStreetMap view with the hospital pin;
  *"Tap map to navigate using Google Maps"* opens turn-by-turn directions
- **Respond to Request** action area, which is a **3-stage progressive commitment**:

| Stage | Button shown | Status written |
|---|---|---|
| 1 | **`I Commit`** (opens a *Confirm Commitment* dialog) | `committed` |
| 2 | **`Donor On The Way 🚗`** | `onMyWay` |
| 3 | **`I Have Arrived`** → *"You have arrived — the staff can see you"* | `arrived` |

- State messages for edge cases: *"You are temporarily deferred from donating"*,
  *"Your application was declined by the hospital"*

**Behaviour to describe:** every stage change runs through a `SECURITY DEFINER` stored
procedure that verifies the caller may only respond **as themselves** (staff/admin may act on
a donor's behalf). Committing atomically appends the donor to `matchedDonorIds`, sets the
request status to `matched`, and records a timestamped entry in the `donorResponses` map.

---

### INTERFACE 6 — Nurse / Staff Home Dashboard
**File:** `lib/views/nurse/nurse_home_screen.dart`

**Purpose:** the clinical staff operational overview.

**What is on the screen:**
- Header: *"Welcome back"* / *"BloodLink Staff"*
- **Four live KPI stat cards:** `Usable Units`, `Used Units`, `Expired Units`, `Open Requests`
- **Quick Actions** row — three shortcut buttons: **`Raise Request`**, **`Record Donor`**,
  **`Add Unit`**
- **Open Requests list** — each row showing `Patient: [name]`, blood group, urgency and
  fulfilment progress; empty state *"No Pending Requests"*

**Behaviour:** all counts stream live from Supabase Realtime — no refresh button needed.

---

### INTERFACE 7 — Raise Blood Request Form
**File:** `lib/views/nurse/create_request_screen.dart`

**Purpose:** create a patient blood request that will drive the matching engine.

**What is on the screen:**
- `Patient Full Name (Optional)` — defaults to **"Anonymous"** for privacy
- **Blood Group** selector (required — *"Please select a blood group."*)
- `Required Blood Units` — numeric, validated > 0
- **`Urgency level`** selector — Routine / Urgent / Emergency
- `Clinical Reason` — required free text (placeholder example:
  *"Post-surgical anaemia management"*)
- `Hospital Name` — required
- **Location block:** *"Retrieving GPS Coordinates…"* → an interactive OpenStreetMap pin with
  *"Tap the map to fine-tune the pin"*, a *"Reload current location"* action, and the note
  *"Loaded from your saved hospital location"* when pre-filled from the staff profile
- **`Submit Request`**

**Behaviour to describe:** the captured GPS coordinate becomes the hospital location used by
the proximity component of the matching algorithm — so the accuracy of this pin directly
affects ranking quality.

---

### INTERFACE 8 — ⭐ Manage Request / Donor Match Analyzer
**File:** `lib/views/nurse/request_manage_screen.dart`

> **This is the most important screenshot in your entire project.** It is the visible output
> of the matching engine. Give it the most space in the chapter.

**Purpose:** run the matching pipeline, review ranked donors, notify them, and manage each
donor through to a recorded donation.

**What is on the screen:**
- **Request summary header:** `Patient: …`, `Required Group: …`, `Status: …`,
  `Transfusion Reason: …`
- **`Donor Match Analyzer`** panel — the ranked candidate list, preceded during computation by
  the loading state ***"Analyzing candidate matches…"***
- Each candidate row shows: donor name, blood group badge, **`Score`** (the 0–100 normalised
  match score), the **explainability string** (e.g. *"Exact O− match, 3.2 km away, rested
  154d, 4 prior donations"*), and a **`Call donor`** action
- Empty state: **`No Compatible Candidates`**
- **`Notify Matched Candidates`** / **`Notify Now`** — with **`Re-notify Candidates`** once
  notifications have already been sent; feedback: *"Notifications sent to matched candidates"*
  or *"Notification dispatch failed."*
- **`Clinical Controls`** section, per responding donor:
  - **`Approve`** → *Approve Donor Application* dialog (screens the donor **in** — it
    deliberately does **not** touch inventory)
  - **`Decline`** → *Decline Donor Application* dialog
  - **`Mark as No-Show`** / **`Release Donor`** → *"Donor released as a no-show."*
- **Donation capture:** `Collected Volume (mL)` (validated 200–600 mL), `Storage Location`,
  then **`Confirm Donation & Save to Inventory`** — this is what fires the 5-way atomic
  transaction
- **`Update Status`** control with **`Mark Fulfilled`** / **`Cancel Request`** and a
  *Confirm Change* dialog

**The key design decision to explain:** approving a donor's *application* and *recording a
donation* are **two separate events**. Approval only screens the donor in; `unitsFulfilled`
and inventory are touched only when blood is physically collected. Conflating them previously
allowed staff to mark a request "fulfilled" before a single donor had shown up.

---

### INTERFACE 9 — Record Donation
**File:** `lib/views/nurse/record_donation_screen.dart`

**Purpose:** record a completed donation — the transaction with the widest blast radius in the
whole system.

**What is on the screen:**
- **`Search Donor (Name/Email)`** — live type-ahead (*"Type donor name…"*), required
- `Collected Volume (mL)` — required, validated 200–600 mL
- `Collection Location Site` — required (e.g. *"City Central Blood Bank"*)
- `Clinical Notes` — optional (e.g. *"Donor tolerated whole blood collection well."*)
- **`Mark as Reserved`** toggle → reveals a required **`Reservation Reason`** field
- **`Record Donation`** submit button

**Behaviour to describe:** confirms *"Donation recorded and blood unit catalogued."* and
triggers the **5-way atomic transaction** documented in §6.2 — donation record + blood unit
+ donor counters + eligibility recomputation + request fulfilment, all or nothing.

*(Companion screen: `add_blood_unit_screen.dart` adds an anonymous or external unit directly
to inventory with **no donor link** — used for walk-in donors and external blood-bank
transfers. It creates no donation record and triggers no cooldown.)*

---

### INTERFACE 10 — Inventory / Fridge Stock Registry
**Files:** `lib/views/nurse/nurse_inventory_screen.dart`, `lib/views/admin/admin_inventory_screen.dart`

**Purpose:** manage every physical bag of blood and its lifecycle.

**What is on the screen:**
- **Filters:** `Search Inventory` (by `Enter Bag ID…`), `All Blood Groups` dropdown,
  `All Statuses` dropdown
- **`Inventory Registry by Creator`** — units grouped by the staff member who catalogued them
  (`Staff: [name]`)
- **The unit table:** `Bag ID`, blood group, `Collection Date`, `Expiry Date`,
  `Location Shelf`, `Status`
- **`Blood Unit Details` drawer:** `Donor Details` (Name / Email / Phone, or
  *"Unknown Donor"* for anonymous units), `Reservation Reason`, `Donation Notes`
- **Lifecycle actions**, each behind a confirmation dialog:
  `Mark Used` · `Discard` · `Release` · `Make Available` · `Remove` (expired)
- **`Run Maintenance Sweep`** — batch-flags every expired unit so it can no longer appear as
  usable stock
- Empty state: *"No Available Blood Units"*

**Behaviour to describe:** expiry is auto-computed at creation as **collection date + 42 days**
(AABB standard). Reservation follows **FIFO by expiry date** — soonest-expiring units are
always issued first, which is what minimises wastage.

---

### INTERFACE 11 — Admin Dashboard (Web Analytics Panel)
**File:** `lib/views/admin/admin_dashboard_screen.dart` (inside `admin_shell.dart`)

**Purpose:** the system administrator's whole-system analytics overview.

**What is on the screen:**
- Title: **`Dashboard Overview`**, with a `Refresh` action
- **KPI stat cards:** `Total Donors`, `Fridge Stock`, `Pending Requests`, `Pending Approvals`,
  `Scheduled Tests`, `Fulfilment Rate`, `Used Units`, `Expired Units`, `Discarded Units`
- **`Monthly Donation Trends`** — line chart (`fl_chart`)
- **`Inventory Levels by Blood Group`** — bar chart across all 8 groups
- **`Real-Time Audit Logs`** — a live-streaming activity feed rendering each raw log row into
  plain English: *"New donor registered"*, *"Blood request raised"*, *"Blood donation
  recorded"*, *"Donor approved & verified"*, *"Blood unit marked …"*, *"User account
  deactivated"*, *"Blood test scheduled"*, each with *"Performed by: [name]"*
- Error/empty states: `Dashboard Loading Failed` + `Try Again`, `Registry Clean`,
  `No historical data.`

**Behaviour to describe:** `AnalyticsService` runs all independent queries **in parallel** via
`Future.wait()`, reducing total load time from *the sum* of every query to *the slowest single
query*. Every statistic is then computed **in memory** from those result sets, so adding a new
KPI costs **zero** extra round trips. Live updates are **debounced** so a burst of database
changes collapses into a single stats refresh.

**Shell layout note:** the admin panel uses a responsive shell — a `NavigationRail` on desktop
viewports, collapsing to a `Drawer` on tablet and mobile.

---

### INTERFACE 12 — Staff Management & Access Codes
**File:** `lib/views/admin/admin_staff_screen.dart`

**Purpose:** control who is allowed to become hospital staff, and administer existing staff.

**What is on the screen — two stacked panels:**

**Panel A — `Staff Registration Code` banner (top)**
- Displays the single active code, or the **`No Active Access Code`** state
- **`Generate Code`** · **`Copy Code`** (*"Access code copied to clipboard."*) ·
  **`Revoke & Generate New`**
- A confirmation dialog: *Revoke & Generate New Code*

**Panel B — `Clinical & Administrative Staff` directory**
- `Staff Directory (n)` table with `Refresh Staff`; empty state *"No Available Staff"*
- Per staff member: name, `Role` (Administrator / Staff), `Hospital Name` (or
  *"No Hospital Set"*), `Account Status Active` toggle
- **`Edit Staff Record`** dialog — Full Name, Phone Number, Gender, Date of Birth
  (`Select Date`), Hospital Name, Role — with `Save Changes`
- **`Delete Staff Account`** — a `Delete Permanently` destructive confirmation

**Behaviour to describe:** the code itself is **minted server-side** by the
`generate_access_code` stored procedure, so randomness and uniqueness are guaranteed
atomically rather than guessed at on the client. A code grants **only** the `staff` role and
remains valid for unlimited registrations until revoked. The `usesCount` ticks up **live** via
Realtime as people register with it.

---

### INTERFACE 13 — Notification Centre
**File:** `lib/views/shared/notification_screen.dart` — shared by all three roles

**What is on the screen:**
- Title **`Notification Center`** with a *"Real-time Tracking"* subtitle
- **`FILTER INBOX`** tabs: `All Notifications` · `Request Alerts 🩸` · `Transit Reminders ⏰` ·
  `Eligibility Updates ✅` · `System Messages ⚙️`, plus an **`Unread Only`** filter
- Bulk actions: **`Mark all read`** and **`Clear All`** (with a *Clear All Notifications*
  confirmation)
- Per-notification: `Mark as Read`, and **`View Request`** which deep-links straight to the
  request detail screen (*"Opening request details…"*, or *"This blood request is no longer
  available."* if it has since closed)
- Empty states: *"Inbox is clear"*, *"No notifications found"*

**Behaviour:** responsive — a desktop split-pane grid that collapses to a touch-optimised
tabbed inbox on mobile. Backed by a live Realtime stream.

---

### INTERFACE 14 — Donor History & Reward Tiers
**File:** `lib/views/donor/donor_history_screen.dart`

**What is on the screen:**
- `Donation History` / `Your Timeline` — a chronological list of past donations, each showing
  date, `Volume: … mL`, and `Notes: …`
- `DONOR STATUS` / `Total Donations` counter
- **Gamified reward badges:** `Bronze Tier` → `Silver Tier` → `Gold Tier` → `Platinum Tier`,
  culminating in *"Ultimate Savior status achieved!"*
- Empty state: *"No Donations Yet"*

**Why it exists (a design justification worth one paragraph):** donor **retention** is the
hardest problem in blood banking. The tier system applies gamification to convert one-time
donors into repeat donors — and repeat donations feed directly back into the *reliability*
component of the matching score, so proven donors surface higher in future emergencies. It is
a deliberate feedback loop, not decoration.

---

## 9. DIAGRAMS TO PRODUCE FOR CHAPTER 3

| # | Diagram | Content to draw (all derivable from this document) |
|---|---|---|
| 1 | **Use Case Diagram** | 3 actors — Donor, Hospital Staff, Administrator. Donor: register, upload test result, view eligibility, toggle availability, view matching requests, commit/on-my-way/arrive, view history. Staff: raise request, run donor match, notify donors, approve/decline/no-show, record donation, add blood unit, manage inventory. Admin: view analytics, manage staff, generate/revoke access codes, verify donors, view audit logs, manage inventory. |
| 2 | **System Architecture Diagram** | The 4-layer stack in §3.1 |
| 3 | **Entity Relationship Diagram (ERD)** | 9 entities, attributes from §5.3, relationships from §5.4 |
| 4 | **Context Diagram (DFD Level 0)** | BloodLink as one process; external entities: Donor, Staff, Admin, FCM, EbulkSMS gateway, OpenStreetMap/Nominatim, device GPS |
| 5 | **DFD Level 1** | Processes: 1.0 Authentication & Registration, 2.0 Donor Management, 3.0 Request Management, 4.0 Donor Matching, 5.0 Inventory Management, 6.0 Notification Dispatch, 7.0 Analytics & Reporting. Data stores D1–D9 = the nine tables. |
| 6 | **Flowchart — Eligibility Engine** | The 6 ordered rules from §4.2, each with a Yes/No branch, first failure returns |
| 7 | **Flowchart — Matching Algorithm** | Hard filters → score 4 criteria → normalise (earned/possible × 100) → sort with 3-level tie-break → top-N |
| 8 | **Sequence Diagram — Emergency Request** | Staff → CreateRequest → MatchingProvider → DonorService (2 queries) → LocationService → MatchingService.rank() → NotificationService → DB insert → trigger → pg_net → Edge Function → FCM → Donor device → Donor commits → RPC → request status = matched |
| 9 | **Sequence Diagram — Record Donation** | The 5-step atomic transaction |
| 10 | **Activity Diagram — Donor Response Lifecycle** | `notified → committed → onMyWay → arrived → approved/declined/no-show → donation recorded` |
| 11 | **State Diagram — Blood Unit Lifecycle** | `available → reserved → used` / `available → expired → discarded` |
| 12 | **Class Diagram** | The 8 model classes + 13 service classes + 10 providers with their relationships |

---

## 10. SYSTEM REQUIREMENTS (for the "System Requirements" section)

### 10.1 Software requirements — development
Flutter SDK (Dart ^3.11.5) · Android Studio / VS Code · Supabase account & CLI · Firebase
account (Messaging + Hosting only) · Git · Chrome (for Flutter Web debugging) · Deno runtime
(for Edge Functions)

### 10.2 Software requirements — deployment
| Component | Requirement |
|---|---|
| Donor & Staff app | Android 5.0 (API 21) or higher |
| Admin panel | Any modern web browser (Chrome, Edge, Firefox, Safari) |
| Backend | Supabase project (PostgreSQL with `pgcrypto` and `pg_net` extensions enabled) |
| Push | Firebase project on the free Spark plan (Cloud Messaging only) |
| Hosting | Firebase Hosting, SPA rewrite `** → /index.html`, serving the `admin-bloodlink` build |
| SMS | EbulkSMS account (email + API key) |

### 10.3 Hardware requirements
- **Development:** ≥ 8 GB RAM (16 GB recommended for the Android emulator), ≥ 20 GB free disk
- **Donor/Staff device:** Android smartphone with **GPS**, camera (test-result and profile
  photo upload), and internet connectivity
- **Admin:** any desktop/laptop with a browser
- **Network:** internet required — the system is realtime and cloud-backed. *(Note the one
  offline capability honestly: the matching **algorithm** runs locally on-device once
  candidate data is loaded; data retrieval itself requires connectivity.)*

### 10.4 Non-functional requirements evidenced in the code
| NFR | Evidence |
|---|---|
| **Security** | 5-layer defence (§6), RLS on all 9 tables, privilege-escalation guard trigger, server-forced roles |
| **Reliability / Integrity** | ACID transactions, `SELECT … FOR UPDATE` row locking, FK constraints, `CHECK` constraints |
| **Performance** | 14+ purpose-built indexes, parallel queries via `Future.wait()`, debounced refreshes, cached OAuth tokens, in-memory KPI computation |
| **Usability** | Progressive disclosure in registration, non-judgemental error messages, explicit empty/loading/error states on every screen, responsive layouts |
| **Maintainability** | Single-source-of-truth constants, strict layering, extensive in-code documentation |
| **Scalability** | Documented PostGIS migration path for geo-queries at scale |
| **Availability** | Async push via `pg_net` — a failing FCM call cannot block or roll back a database write |
| **Affordability** | Entire stack assembled from free tiers; no paid map or ML API anywhere |
| **Auditability** | Append-only `blood_logs`, streamed live to the admin panel |

---

## 11. FILE-BY-FILE REFERENCE (cite these for any claim)

| Concern | File |
|---|---|
| Business rules & thresholds | `lib/core/constants/app_constants.dart` |
| Table / RPC / bucket names | `lib/core/constants/db_tables.dart` |
| All state enumerations | `lib/core/enums/app_enums.dart` |
| ABO/Rh compatibility matrix | `lib/core/utils/blood_compatibility.dart` |
| **Matching algorithm** | `lib/services/matching_service.dart` |
| **Eligibility rule engine** | `lib/services/eligibility_service.dart` |
| Matching pipeline orchestration | `lib/providers/matching_provider.dart` |
| Atomic donation transaction | `lib/services/donation_service.dart` |
| FIFO inventory rules | `lib/services/inventory_service.dart` |
| Candidate search (2-query join) | `lib/services/donor_service.dart` |
| Distance calculation | `lib/services/location_service.dart` |
| Push pipeline (client side) | `lib/services/notification_service.dart` |
| Analytics & forecasting | `lib/services/analytics_service.dart`, `lib/providers/analytics_provider.dart` |
| Dependency injection wiring | `lib/main.dart` |
| Routing registry | `lib/core/routing/app_routes.dart` |
| **Complete database schema (1,712 lines)** | `supabase/schema.sql` |
| Edge Functions | `supabase/functions/send-push/`, `send-sms-alert/`, `send-sms/` |
| Deployment & setup steps | `SUPABASE_SETUP.md` |
| Hosting / FCM configuration | `firebase.json` |
| Dependency manifest | `pubspec.yaml` |

---

## 12. HOW TO USE THIS DOCUMENT

Feed this file to your AI writing assistant with an instruction like:

> *"Using ONLY the factual content in this document, write Chapter 3 (System Methodology and
> System Design) of a final-year project report on BloodLink, an Intelligent Blood Bank
> Management System. Use formal academic third-person past tense ('the system was designed…').
> Structure it as: 3.1 Introduction, 3.2 Research/Development Methodology, 3.3 Method of Data
> Collection, 3.4 Analysis of the Existing System, 3.5 Analysis of the Proposed System,
> 3.6 System Architecture, 3.7 System Design (algorithms), 3.8 Database Design,
> 3.9 Security Design, 3.10 Input/Output Interface Design, 3.11 System Requirements,
> 3.12 Justification of the Methodology. Do NOT invent any technology, algorithm, or feature
> that is not in this document — in particular, do NOT claim machine learning, neural networks,
> Python, or any AI model, because the system uses a deterministic rule-based weighted-scoring
> algorithm."*

**Then insert your screenshots** under the corresponding headings in §8. Each interface entry
above already tells you what to point out in the screenshot and what to write beneath it.

---

*Generated from a direct reading of the BloodLink codebase at `C:\Users\Admin\Desktop\bloodlink`.*
