"""Tests of tool/check-v1-native-surface.py, on the repository's own native
declarations and on small manifests written for each forbidden case."""
import importlib.util
import plistlib
import tempfile
import unittest
from pathlib import Path

ROOT = Path(__file__).resolve().parent.parent
TOOL = ROOT / 'tool' / 'check-v1-native-surface.py'
spec = importlib.util.spec_from_file_location('check_v1_native_surface', TOOL)
checker = importlib.util.module_from_spec(spec)
spec.loader.exec_module(checker)

MANIFEST = """<manifest xmlns:android="http://schemas.android.com/apk/res/android">
  {permissions}
  <application>
    <activity android:name="com.example.MainActivity">
      <meta-data android:name="flutter_deeplinking_enabled" android:value="{deep}"/>
      <intent-filter>
        <action android:name="android.intent.action.MAIN"/>
        <category android:name="android.intent.category.LAUNCHER"/>
      </intent-filter>
      {filters}
    </activity>
  </application>
</manifest>"""

LINK = """<intent-filter>
  <action android:name="android.intent.action.VIEW"/>
  <category android:name="android.intent.category.BROWSABLE"/>
  <data android:scheme="ponderin"/>
</intent-filter>"""


class CheckV1NativeSurfaceTest(unittest.TestCase):
    def android(self, permissions='', filters='', deep='false'):
        with tempfile.TemporaryDirectory() as folder:
            path = Path(folder, 'AndroidManifest.xml')
            path.write_text(MANIFEST.format(
                permissions=permissions, filters=filters, deep=deep), encoding='utf-8')
            checker.check_android(path)

    def ios(self, info):
        with tempfile.TemporaryDirectory() as folder:
            path = Path(folder, 'Info.plist')
            with path.open('wb') as stream:
                plistlib.dump(info, stream)
            checker.check_ios(path)

    def test_the_repository_declarations_pass(self):
        checker.check_android(ROOT / 'android/app/src/main/AndroidManifest.xml')
        checker.check_ios(ROOT / 'ios/Runner/Info.plist')

    def test_a_plain_launcher_passes(self):
        self.android(permissions='<uses-permission android:name="android.permission.INTERNET"/>')

    def test_a_link_handler_fails(self):
        with self.assertRaisesRegex(ValueError, 'link handler'):
            self.android(filters=LINK)

    def test_a_link_handler_on_an_alias_or_a_receiver_fails(self):
        for tag in ('activity-alias', 'receiver'):
            with self.subTest(tag=tag), self.assertRaisesRegex(ValueError, 'link handler'):
                self.android(filters=f'</activity><{tag} android:name="X">{LINK}</{tag}><activity android:name="Y">')

    def test_billing_through_sdk23_permission_fails(self):
        with self.assertRaisesRegex(ValueError, 'BILLING'):
            self.android(permissions='<uses-permission-sdk-23 android:name="com.android.vending.BILLING"/>')

    def test_missing_application_fails(self):
        with tempfile.TemporaryDirectory() as folder:
            path = Path(folder, 'AndroidManifest.xml')
            path.write_text('<manifest/>', encoding='utf-8')
            with self.assertRaisesRegex(ValueError, 'application missing'):
                checker.check_android(path)

    def test_build_dir_finds_each_merged_variant(self):
        with tempfile.TemporaryDirectory() as folder:
            for variant in ('debug', 'profile'):
                path = Path(folder, 'merged_manifests', variant, 'AndroidManifest.xml')
                path.parent.mkdir(parents=True)
                path.write_text('<manifest/>', encoding='utf-8')
            found = checker.merged_manifests(Path(folder))
            self.assertEqual({k: len(v) for k, v in found.items()},
                             {'debug': 1, 'profile': 1, 'release': 0})
            Path(folder, 'merged_manifests', 'profile', 'AndroidManifest.xml').unlink()
            with self.assertRaisesRegex(ValueError, 'profile'):
                checker.merged_manifests(Path(folder))
            # The release build alone must bring its release manifest.
            with self.assertRaisesRegex(ValueError, 'release'):
                checker.merged_manifests(Path(folder), ('release',))
            path = Path(folder, 'merged_manifests', 'release', 'AndroidManifest.xml')
            path.parent.mkdir(parents=True)
            path.write_text('<manifest/>', encoding='utf-8')
            self.assertEqual(len(checker.merged_manifests(Path(folder), ('release',))['release']), 1)

    def test_store_billing_fails(self):
        with self.assertRaisesRegex(ValueError, 'BILLING'):
            self.android(permissions='<uses-permission android:name="com.android.vending.BILLING"/>')

    def test_embedding_deep_links_must_stay_off(self):
        with self.assertRaisesRegex(ValueError, 'embedding deep links'):
            self.android(deep='true')

    def test_an_ios_url_scheme_fails(self):
        with self.assertRaisesRegex(ValueError, 'URL scheme'):
            self.ios({'FlutterDeepLinkingEnabled': False,
                      'CFBundleURLTypes': [{'CFBundleURLSchemes': ['ponderin']}]})

    def test_ios_embedding_deep_links_must_stay_off(self):
        with self.assertRaisesRegex(ValueError, 'embedding deep links'):
            self.ios({})


if __name__ == '__main__':
    unittest.main()
