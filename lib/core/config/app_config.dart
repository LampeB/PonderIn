class AppConfig {
  /// Accounts, sync, subscriptions and server audio. Off in V1, which opens
  /// with no account and no network (decision of 28 November 2026): the app
  /// neither initialises Supabase nor configures RevenueCat, and every owner
  /// of local data is the local profile (docs/plans/2026-12-18-local-identity.md).
  /// V2 turns accounts back on.
  static const accountsEnabled = false;

  static const supabaseUrl = String.fromEnvironment(
    'SUPABASE_URL',
    defaultValue: 'https://YOUR_PROJECT.supabase.co',
  );
  static const supabaseAnonKey = String.fromEnvironment(
    'SUPABASE_ANON_KEY',
    defaultValue: 'YOUR_SUPABASE_ANON_KEY',
  );
  static const revenueCatApiKey = String.fromEnvironment(
    'REVENUECAT_API_KEY',
    defaultValue: 'YOUR_REVENUECAT_KEY',
  );

  static const whisperEdgeFunctionUrl =
      '$supabaseUrl/functions/v1/whisper-proxy';
  static const audioProvisionEdgeFunctionUrl =
      '$supabaseUrl/functions/v1/audio-provision';

  static const enableWhisperSTT = true;
  static const enableElevenLabsTTS = true;
  static const maxFreeVocabLists = 3;
  static const maxFreeWordsPerList = 50;
  static const maxFreeCardsPerDay = 10;
}
