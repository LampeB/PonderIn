import 'package:vocab_kr/core/config/test_tools.dart';

/// Compiled in product mode by CI (pr-validation.yml) with EXPECT_TEST_TOOLS
/// set to what the build's defines must give: off without TEST_TOOLS, off
/// with it but a server other than the staging relay, on with both.
void main() {
  if (!const bool.fromEnvironment('dart.vm.product')) {
    throw StateError('Compile this probe in product mode.');
  }
  const expected = bool.fromEnvironment('EXPECT_TEST_TOOLS');
  if (testToolsEnabled != expected) {
    throw StateError(
      'Test tools enabled=$testToolsEnabled, expected $expected.',
    );
  }
  if (!const bool.fromEnvironment('TEST_TOOLS') && testToolsCompiled) {
    throw StateError('Test tools were compiled into a production build.');
  }
}
