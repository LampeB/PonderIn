// Publishing rule of the bundled starter vocabulary (LIFE-14): an install
// already seeded only receives new starter content when the registry
// `version` goes up (`StarterSeeder.contentVersionKeyFor`). This test keeps
// a fingerprint of the content each version was published with, so a change
// to the registry or a language layer without a version bump fails here.
import 'dart:convert';
import 'dart:io';

import 'package:crypto/crypto.dart';
import 'package:flutter_test/flutter_test.dart';

const _registry = 'assets/seed/vocab/registry.json';
const _layers = 'assets/seed/vocab/lang';
const _record = 'test/seed/seed_content_version.json';

void main() {
  test('starter content changes come with a higher registry version', () {
    final registry =
        jsonDecode(File(_registry).readAsStringSync()) as Map<String, dynamic>;
    final version = registry.remove('version') as int;
    final layers =
        Directory(_layers)
            .listSync()
            .whereType<File>()
            .where((file) => file.path.endsWith('.json'))
            .toList()
          ..sort((a, b) => a.path.compareTo(b.path));
    final content = StringBuffer(jsonEncode(registry));
    for (final layer in layers) {
      final name = layer.uri.pathSegments.last;
      content
        ..write('\n$name\n')
        ..write(jsonEncode(jsonDecode(layer.readAsStringSync())));
    }
    final fingerprint = sha256.convert(utf8.encode(content.toString()));

    final record =
        jsonDecode(File(_record).readAsStringSync()) as Map<String, dynamic>;
    final recordedVersion = record['version'] as int;
    final recordedFingerprint = record['sha256'] as String;
    final howTo =
        'Starter content changed: raise "version" in $_registry to '
        '${recordedVersion + 1}, then set $_record to '
        '{"version": ${recordedVersion + 1}, "sha256": "$fingerprint"} '
        '(docs/seed-content-authoring.md, "Content version").';

    if ('$fingerprint' == recordedFingerprint) {
      expect(
        version,
        recordedVersion,
        reason: 'The content is unchanged: keep version $recordedVersion.',
      );
    } else {
      fail(howTo);
    }
  });
}
