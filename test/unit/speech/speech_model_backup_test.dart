import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:ponderin_whisper/ponderin_whisper.dart';

/// The model alone passes the 25 MB of the Google backup, above which Android
/// saves nothing: lists and progress would be lost with the phone.
void main() {
  const sources = 'android/app/src';
  const exclusion =
      '<exclude domain="file" path="${PonderInWhisperModel.folder}" />';

  // The debug build replaces the rules of main with its own.
  for (final build in ['main', 'debug']) {
    test('the speech model stays out of the Google backup ($build)', () {
      final rules = File('$sources/$build/res/xml/backup_rules.xml');
      expect(rules.readAsStringSync(), contains(exclusion));

      final extraction = File(
        '$sources/$build/res/xml/data_extraction_rules.xml',
      ).readAsStringSync();
      final cloud = RegExp(
        '<cloud-backup>(.*?)</cloud-backup>',
        dotAll: true,
      ).firstMatch(extraction)!.group(1);
      expect(cloud, contains(exclusion));
    });
  }

  test('every build uses the backup rules', () {
    String manifest(String build) =>
        File('$sources/$build/AndroidManifest.xml').readAsStringSync();
    expect(
      manifest('main'),
      allOf(
        contains('android:fullBackupContent="@xml/backup_rules"'),
        contains('android:dataExtractionRules="@xml/data_extraction_rules"'),
      ),
    );
    for (final build in ['debug', 'profile']) {
      expect(
        manifest(build),
        isNot(anyOf(contains('BackupContent'), contains('ExtractionRules'))),
      );
    }
  });
}
