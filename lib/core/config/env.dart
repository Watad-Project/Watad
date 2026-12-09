import 'package:flutter_dotenv/flutter_dotenv.dart';

/// The app's configuration, read from `.env` once `main()` has loaded it.
///
/// `.env` is bundled into the app, so it holds only public values: the
/// Supabase URL and the publishable (anon) key. Copy it from `.env.example`
/// and ask a maintainer for the values (AGENTS.md §3). A missing value
/// throws at startup, naming the variable.
abstract final class Env {
  /// The Supabase project URL, without a trailing `/`: the client appends
  /// `/rest/v1`, `/storage/v1` and `/functions/v1` to it, and a `.env` value
  /// ending in `/` made every request go to `…supabase.co//rest/v1/…`.
  static String get supabaseUrl =>
      dotenv.get('SUPABASE_URL').trim().replaceFirst(RegExp(r'/+$'), '');

  /// The publishable (anon) key. Never the secret key.
  static String get supabasePublishableKey =>
      dotenv.get('SUPABASE_PUBLISHABLE_KEY');

  /// The OneSignal App ID, for push notifications. Public, like the URL;
  /// the REST API key is a server secret and never here. Without it the
  /// app runs without push (ARCHITECTURE.md §13).
  static String? get oneSignalAppId {
    final appId = dotenv.maybeGet('ONESIGNAL_APP_ID')?.trim();
    return appId == null || appId.isEmpty ? null : appId;
  }
}
