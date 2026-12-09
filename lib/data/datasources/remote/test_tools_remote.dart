import 'package:supabase_flutter/supabase_flutter.dart';

/// Test tools only (docs/test-tools.md). Server writes that no learner path
/// makes, done with the signed-in account's own session: the
/// `variant_progress` RLS policy (`user_id = auth.uid()`) limits them to that
/// account. The app holds no admin key.
class TestToolsRemote {
  TestToolsRemote(this._client);

  final SupabaseClient _client;

  /// Deletes every server progress row of [userId]. Sync never propagates a
  /// deletion, so without this the next pull would bring the progress back.
  Future<void> deleteAllProgress(String userId) => _client
      .from('variant_progress')
      .delete()
      .eq('user_id', userId)
      .timeout(const Duration(seconds: 15));
}
