import 'app_config.dart';

// Pure Dart (no Flutter import) so test/helpers/check_release_test_tools.dart
// can check the gate in an AOT product build, like the STT diagnostics gate.
const _debugBuild =
    !bool.fromEnvironment('dart.vm.product') &&
    !bool.fromEnvironment('dart.vm.profile');

/// Test tools (the hidden admin screen, docs/test-tools.md) exist in debug
/// builds and in the recette release build, which `tool/recette_env.py`
/// compiles with `TEST_TOOLS=true`. Constant, so a production build drops
/// their code.
const testToolsCompiled = _debugBuild || bool.fromEnvironment('TEST_TOOLS');

/// The commit the build was made from, written by `tool/recette_env.py`.
const buildCommit = String.fromEnvironment('GIT_SHA');

/// Test tools are on in debug builds, and in a release build only when it
/// also talks to the staging relay: a flagged build pointed at another server
/// keeps them off.
final bool testToolsEnabled =
    testToolsCompiled &&
    testToolsAllowed(debug: _debugBuild, supabaseUrl: AppConfig.supabaseUrl);

bool testToolsAllowed({required bool debug, required String supabaseUrl}) =>
    debug || isStagingRelayUrl(supabaseUrl);

const _testLabels = {'staging', 'test', 'recette'};

/// The same rule as `tool/recette_env.py`: https, no path, and a first label
/// that is `staging`, `test` or `recette`, alone or as a `-` suffix.
bool isStagingRelayUrl(String url) {
  final uri = Uri.tryParse(url.trim());
  if (uri == null || uri.scheme != 'https' || uri.host.isEmpty) return false;
  if (uri.path.isNotEmpty && uri.path != '/') return false;
  if (uri.hasQuery || uri.hasFragment || uri.userInfo.isNotEmpty) return false;
  final label = uri.host.split('.').first;
  return _testLabels.contains(label) ||
      _testLabels.contains(label.split('-').last);
}
