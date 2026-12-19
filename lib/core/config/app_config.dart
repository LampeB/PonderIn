class AppConfig {
  /// Accounts, sync, subscriptions and server audio. Off in V1, which opens
  /// with no account and no network (decision of 28 November 2026): the app
  /// neither initialises Supabase nor has a store SDK (V1-05), and every owner
  /// of local data is the local profile (docs/plans/2026-12-18-local-identity.md).
  /// V2 turns accounts back on.
  static const accountsEnabled = false;

  /// Subscriptions, their offer screen (`/paywall`) and the free-plan caps.
  /// Off in V1 and V2, which have none; V3 brings them back with the store
  /// SDK (docs/decisions/2026-12-19-v1-native-boundary.md).
  static const subscriptionsEnabled = false;

  static const supabaseUrl = String.fromEnvironment(
    'SUPABASE_URL',
    defaultValue: 'https://YOUR_PROJECT.supabase.co',
  );
  static const supabaseAnonKey = String.fromEnvironment(
    'SUPABASE_ANON_KEY',
    defaultValue: 'YOUR_SUPABASE_ANON_KEY',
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
