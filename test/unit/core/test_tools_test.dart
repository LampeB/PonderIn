import 'package:flutter_test/flutter_test.dart';
import 'package:vocab_kr/core/config/test_tools.dart';

void main() {
  test('the staging relay rule matches tool/recette_env.py', () {
    for (final url in [
      'https://staging.acme.workers.dev',
      'https://ponderin-staging.acme.workers.dev/',
      'https://recette.acme.workers.dev',
      ' https://test.acme.workers.dev ',
    ]) {
      expect(isStagingRelayUrl(url), isTrue, reason: url);
    }
    for (final url in [
      'https://example-ref.supabase.co',
      'http://staging.acme.workers.dev',
      'https://prod.acme.workers.dev',
      'https://staging-prod.acme.workers.dev',
      'https://mystaging.acme.workers.dev',
      'https://staging.acme.workers.dev/rest/v1',
      'staging.acme.workers.dev',
      'https://YOUR_PROJECT.supabase.co',
    ]) {
      expect(isStagingRelayUrl(url), isFalse, reason: url);
    }
  });

  test('a release build needs the staging relay, a debug build does not', () {
    const prod = 'https://example-ref.supabase.co';
    const relay = 'https://ponderin-staging.acme.workers.dev';
    expect(testToolsAllowed(debug: false, supabaseUrl: prod), isFalse);
    expect(testToolsAllowed(debug: false, supabaseUrl: relay), isTrue);
    expect(testToolsAllowed(debug: true, supabaseUrl: prod), isTrue);
  });
}
