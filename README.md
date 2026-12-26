# BloodLink

A role-based blood bank management app for donors, nurses, and hospital administrators.

## Features

- **Donors:** View urgent blood requests, track donation history, check eligibility, and manage profiles.
- **Nurses & Staff:** Record donations, manage blood unit inventory, and create or fulfill blood requests.
- **Admins:** Monitor inventory levels, manage staff and donor accounts, and review reports.
- **Real-time Updates & Push Notifications:** Powered by Supabase Realtime and Firebase Cloud Messaging (via a Supabase Edge Function).

## Tech Stack

- **Frontend:** Flutter, Dart, Provider
- **Backend & Auth:** Supabase (PostgreSQL, Row Level Security, Storage, Edge Functions)
- **Push Notifications:** Firebase Cloud Messaging (FCM)

## Setup

1. Clone the repository and install dependencies:
   ```bash
   flutter pub get
   ```

2. Configure environment variables:
   ```bash
   cp .env.example .env
   ```
   Fill in your Supabase project URL, publishable key, and Firebase API keys in `.env`.

3. For Android builds, copy the Firebase config template and add your own `google-services.json`:
   ```bash
   cp android/app/google-services.json.example android/app/google-services.json
   ```

4. Apply the database schema and Edge Functions in `supabase/` to your Supabase project (see `SUPABASE_SETUP.md`).

5. Run the app:
   ```bash
   flutter run --dart-define-from-file=.env
   ```
