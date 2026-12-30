"""Tests of tool/inspect_apk.py, on small APKs built here: a compiled
manifest, DEX files and, for a shrunk build, the R8 mapping."""
import contextlib
import io
import struct
import tempfile
import unittest
import zipfile
from pathlib import Path

import inspect_apk

ANDROID = 'http://schemas.android.com/apk/res/android'
R8_MARKER = '~~R8{"compilation-mode":"release","pg-map-id":"1a2b3c4"}'
INTERNET = 'android.permission.INTERNET'


def compiled_manifest(elements, utf8=False):
    """A binary AndroidManifest.xml holding [elements]: (tag, {attribute: str or int})."""
    strings = [ANDROID]

    def index(text):
        if text not in strings:
            strings.append(text)
        return strings.index(text)

    body = b''
    for tag, attributes in elements:
        values = b''
        for name, value in attributes.items():
            namespace = 0xFFFFFFFF if name in ('package', 'split') else 0
            if isinstance(value, str):
                values += struct.pack('<IIIHBBI', namespace, index(name), index(value),
                                      8, 0, 0x03, index(value))
            else:
                values += struct.pack('<IIIHBBI', namespace, index(name), 0xFFFFFFFF,
                                      8, 0, 0x10, value)
        node = struct.pack('<IIIIHHHHHH', 1, 0xFFFFFFFF, 0xFFFFFFFF, index(tag),
                           20, 20, len(attributes), 0, 0, 0) + values
        body += struct.pack('<HHI', 0x0102, 16, 8 + len(node)) + node

    offsets, data = b'', b''
    for text in strings:
        offsets += struct.pack('<I', len(data))
        if utf8:
            raw = text.encode()
            data += bytes([len(text), len(raw)]) + raw + b'\0'
        else:
            data += struct.pack('<H', len(text)) + text.encode('utf-16-le') + b'\0\0'
    data += b'\0' * (-len(data) % 4)
    pool = struct.pack('<IIIII', len(strings), 0, 0x100 if utf8 else 0,
                       28 + len(offsets), 0) + offsets + data
    pool = struct.pack('<HHI', 0x0001, 28, 8 + len(pool)) + pool
    return struct.pack('<HHI', 0x0003, 8, 8 + len(pool) + len(body)) + pool + body


def dex(defined, referenced=(), marker=''):
    """A DEX file that defines the classes [defined] and only names [referenced]."""
    types = [f'L{name.replace(".", "/")};' for name in (*defined, *referenced)]
    strings = types + ([marker] if marker else [])
    string_ids = 0x70
    type_ids = string_ids + 4 * len(strings)
    class_defs = type_ids + 4 * len(types)
    data_start = class_defs + 32 * len(defined)
    offsets, data = b'', b''
    for text in strings:
        offsets += struct.pack('<I', data_start + len(data))
        # A length above 127 takes two bytes (ULEB128).
        size = len(text)
        length = bytes([size]) if size < 128 else bytes([size & 0x7F | 0x80, size >> 7])
        data += length + text.encode() + b'\0'
    header = bytearray(b'dex\n035\0'.ljust(0x70, b'\0'))
    struct.pack_into('<II', header, 0x38, len(strings), string_ids)
    struct.pack_into('<II', header, 0x40, len(types), type_ids)
    struct.pack_into('<II', header, 0x60, len(defined), class_defs)
    return (bytes(header) + offsets
            + b''.join(struct.pack('<I', i) for i in range(len(types)))
            + b''.join(struct.pack('<I', i) + b'\0' * 28 for i in range(len(defined)))
            + data)


class InspectApkTest(unittest.TestCase):
    def setUp(self):
        folder = tempfile.TemporaryDirectory()
        self.addCleanup(folder.cleanup)
        self.folder = Path(folder.name)

    def apk(self, permissions=(INTERNET,), dexes=None, extra=(), utf8=False,
            package='com.lampeb.ponderin', drawable=('vector', {'name': 'ic_notification'}),
            resources=b'ic_notification'):
        elements = [
            ('manifest', {'package': package, 'versionName': '1.2.0', 'versionCode': 4}),
            ('uses-sdk', {'minSdkVersion': 24, 'targetSdkVersion': 36}),
            *(('uses-permission', {'name': name}) for name in permissions),
            *extra,
        ]
        path = self.folder / 'app.apk'
        with zipfile.ZipFile(path, 'w') as archive:
            archive.writestr('AndroidManifest.xml', compiled_manifest(elements, utf8))
            for number, content in enumerate(dexes or [dex(['com.lampeb.ponderin.MainActivity'])]):
                archive.writestr(f'classes{number + 1 if number else ""}.dex', content)
            archive.writestr('lib/arm64-v8a/libflutter.so', b'')
            archive.writestr('resources.arsc', resources)
            archive.writestr('res/a1.xml', compiled_manifest([drawable], utf8))
            archive.writestr('res/raw/keep.xml', '<?xml version="1.0"?><resources/>')
        return path

    def run_tool(self, *arguments):
        output, errors = io.StringIO(), io.StringIO()
        with contextlib.redirect_stdout(output), contextlib.redirect_stderr(errors):
            code = inspect_apk.main([str(argument) for argument in arguments])
        return code, output.getvalue(), errors.getvalue()

    def test_the_report_lists_identity_permissions_sdks_and_libraries(self):
        for utf8 in (False, True):
            with self.subTest(utf8=utf8):
                apk = self.apk(utf8=utf8, dexes=[
                    dex(['com.lampeb.ponderin.MainActivity']),
                    dex(['androidx.core.app.A', 'androidx.core.app.B',
                         'com.google.android.play.core.review.C'])])
                code, output, errors = self.run_tool(apk)
                self.assertEqual((code, errors), (0, ''))
                for line in ('com.lampeb.ponderin 1.2.0 (build 4)', 'minSdk 24, targetSdk 36',
                             INTERNET, 'com.lampeb.ponderin (1)', 'androidx.core.app (2)',
                             'com.google.android.play (1)',
                             'arm64-v8a/libflutter.so'):
                    self.assertIn(line, output)

    def test_an_unexpected_permission_fails(self):
        code, _, errors = self.run_tool(self.apk([INTERNET, 'android.permission.CAMERA']))
        self.assertEqual(code, 1)
        self.assertIn('android.permission.CAMERA', errors)
        self.assertNotIn(INTERNET, errors)

    def test_a_permission_limited_to_recent_android_versions_is_read_too(self):
        code, _, errors = self.run_tool(self.apk(
            extra=[('uses-permission-sdk-23', {'name': 'android.permission.CAMERA'})]))
        self.assertEqual(code, 1)
        self.assertIn('android.permission.CAMERA', errors)

    def test_the_apps_own_receiver_permission_passes_for_its_package_only(self):
        suffix = '.DYNAMIC_RECEIVER_NOT_EXPORTED_PERMISSION'
        package = 'com.lampeb.ponderin.debug'
        self.assertEqual(self.run_tool(self.apk([package + suffix], package=package))[0], 0)
        self.assertEqual(self.run_tool(self.apk(['com.other' + suffix], package=package))[0], 1)

    def test_a_remote_sdk_in_any_dex_file_fails(self):
        apk = self.apk(dexes=[dex(['com.lampeb.ponderin.MainActivity']),
                              dex(['com.google.firebase.FirebaseApp'])])
        code, _, errors = self.run_tool(apk)
        self.assertEqual(code, 1)
        self.assertIn('com.google.firebase', errors)

    def test_a_remote_sdk_that_is_only_named_passes(self):
        apk = self.apk(dexes=[dex(['com.lampeb.ponderin.MainActivity'],
                                  referenced=['com.google.firebase.FirebaseApp'])])
        self.assertEqual(self.run_tool(apk)[0], 0)

    def test_a_package_that_only_starts_like_a_remote_sdk_passes(self):
        apk = self.apk(dexes=[dex(['com.facebookish.Thing'])])
        self.assertEqual(self.run_tool(apk)[0], 0)

    def test_a_drawing_named_only_from_dart_and_removed_fails(self):
        # The shrinker replaces a removed drawing by an empty one.
        for change in ({'drawable': ('x', {})},
                       {'drawable': ('vector', {'name': 'other'})},
                       {'resources': b'ic_launcher'}):
            with self.subTest(change=change):
                code, _, errors = self.run_tool(self.apk(**change))
                self.assertEqual(code, 1)
                self.assertIn('ic_notification', errors)

    def test_the_drawing_is_found_in_either_text_encoding(self):
        for name in ('ic_notification'.encode(), 'ic_notification'.encode('utf-16-le')):
            self.assertEqual(self.run_tool(self.apk(resources=name))[0], 0)

    def test_a_shrunk_app_needs_its_mapping(self):
        apk = self.apk(dexes=[dex(['a.b'], marker=R8_MARKER)])
        code, _, errors = self.run_tool(apk)
        self.assertEqual(code, 1)
        self.assertIn('--mapping', errors)

    def test_the_mapping_gives_the_real_names_of_a_shrunk_app(self):
        apk = self.apk(dexes=[dex(['a.b'], marker=R8_MARKER)])
        mapping = self.folder / 'mapping.txt'
        mapping.write_text('# compiler: R8\n# pg_map_id: 1a2b3c4\n'
                           'com.revenuecat.purchases.Purchases -> a.b:\n'
                           '# {"id":"sourceFile","fileName":"Purchases.kt"}\n'
                           '    int count -> a\n', encoding='utf-8')
        code, output, errors = self.run_tool(apk, '--mapping', mapping)
        self.assertEqual(code, 1)
        self.assertIn('com.revenuecat', errors)
        self.assertIn('com.revenuecat.purchases (1)', output)

    def test_a_class_that_the_mapping_leaves_out_keeps_its_name(self):
        apk = self.apk(dexes=[dex(['com.google.firebase.FirebaseApp'], marker=R8_MARKER)])
        mapping = self.folder / 'mapping.txt'
        mapping.write_text('# pg_map_id: 1a2b3c4\n', encoding='utf-8')
        code, _, errors = self.run_tool(apk, '--mapping', mapping)
        self.assertEqual(code, 1)
        self.assertIn('com.google.firebase', errors)

    def test_a_mapping_of_another_build_fails(self):
        apk = self.apk(dexes=[dex(['a.b'], marker=R8_MARKER)])
        mapping = self.folder / 'mapping.txt'
        mapping.write_text('# pg_map_id: 9999999\n', encoding='utf-8')
        code, _, errors = self.run_tool(apk, '--mapping', mapping)
        self.assertEqual(code, 1)
        self.assertIn('another build', errors)

    def test_an_apk_without_classes_fails(self):
        path = self.folder / 'app.apk'
        with zipfile.ZipFile(path, 'w') as archive:
            archive.writestr('AndroidManifest.xml',
                             compiled_manifest([('manifest', {'package': 'com.lampeb.ponderin'})]))
        code, _, errors = self.run_tool(path)
        self.assertEqual(code, 1)
        self.assertIn('no classes.dex', errors)

    def test_a_file_that_is_not_an_apk_fails_with_a_message(self):
        path = self.folder / 'app.apk'
        path.write_bytes(b'not a zip')
        code, _, errors = self.run_tool(path)
        self.assertEqual(code, 1)
        self.assertIn('app.apk', errors)
        code, _, errors = self.run_tool(self.folder / 'missing.apk')
        self.assertEqual(code, 1)
        self.assertIn('missing.apk', errors)


if __name__ == '__main__':
    unittest.main()
