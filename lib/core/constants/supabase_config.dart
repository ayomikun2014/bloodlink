// ============================================================================
// lib/core/constants/supabase_config.dart
//
// Supabase project connection details.
//
// ── IS IT SAFE THAT THIS KEY IS IN THE APP? ─────────────────────────────────
// Yes. The publishable (anon) key is designed to ship inside clients — it
// identifies the project, it does not grant access. Every table has Row Level
// Security enabled (see supabase/schema.sql SECTION 3), so what a request can
// actually read or write is decided by the signed-in user's JWT, not by this
// key. A stranger holding it can do nothing an anonymous visitor could not.
//
// ⚠️  The SERVICE ROLE key is the opposite: it bypasses RLS entirely. It must
//     never appear in this file or anywhere else in lib/. It belongs only in
//     Edge Function secrets, where Supabase injects it automatically.
// ============================================================================

/// Connection details for the BloodLink Supabase project.
abstract final class SupabaseConfig {
  /// Project API URL.
  static const String url = 'https://your-project-ref.supabase.co';

  /// Publishable key — safe to ship in the client.
  ///
  /// This is the newer `sb_publishable_...` format, which supersedes the legacy
  /// JWT-style anon key. Pass it to `Supabase.initialize(publishableKey: ...)`;
  /// the older `anonKey:` parameter still accepts it but is deprecated.
  static const String publishableKey =
      'your-supabase-publishable-key';
}
