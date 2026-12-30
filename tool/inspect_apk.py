"""List what an Android APK really holds, and refuse what V1 must not ship (V1-19).

    python3 tool/inspect_apk.py app-release.apk --mapping mapping.txt

Reads the APK itself, with Python alone (no Android SDK): the identity, the
SHA-256, the permissions, the native libraries, and the packages of the
Java/Kotlin classes, which show the native SDKs. The release build renames its
classes: its R8 mapping (build/app/outputs/mapping/release/mapping.txt) gives
the real names back, and is required.

Exits with 1 when the APK requests a permission that EXPECTED_PERMISSIONS does
not list, or holds a class of a remote service SDK (REMOTE_SDKS), or has lost a
drawing that only Dart names (DART_DRAWINGS). Dart packages are compiled into
libapp.so and do not show here: pubspec.lock lists them.
"""
import argparse
from collections import Counter
import hashlib
from pathlib import Path
import re
import struct
import sys
import zipfile


# Each permission V1 needs, and why. A new one is a product decision.
EXPECTED_PERMISSIONS = {
    'android.permission.INTERNET': 'Whisper model download, with consent',
    'android.permission.POST_NOTIFICATIONS': 'reminders',
    'android.permission.SCHEDULE_EXACT_ALARM': 'reminders',
    'android.permission.RECEIVE_BOOT_COMPLETED': 'reminders after a restart',
    'android.permission.RECORD_AUDIO': 'voice answers and hands-free quiz',
    'android.permission.VIBRATE': 'reminders (flutter_local_notifications)',
    'android.permission.ACCESS_NETWORK_STATE': 'online or not (connectivity_plus)',
}
# AndroidX declares this one for the app alone, under the app's own package.
OWN_RECEIVER_PERMISSION = '.DYNAMIC_RECEIVER_NOT_EXPORTED_PERMISSION'

# SDKs that send data to a remote service or sell something: none in V1.
REMOTE_SDKS = (
    'com.adjust.sdk', 'com.amplitude', 'com.android.billingclient', 'com.appsflyer',
    'com.facebook', 'com.google.android.gms.ads', 'com.google.android.gms.analytics',
    'com.google.android.gms.measurement', 'com.google.firebase', 'com.mixpanel',
    'com.onesignal', 'com.revenuecat', 'com.segment.analytics', 'io.sentry',
)

# Vector drawings that only Dart names: the release build takes them for unused
# unless android/app/src/main/res/raw/keep.xml keeps them. Each one carries its
# own name in `android:name`, since the build renames the files.
DART_DRAWINGS = {
    'ic_notification': 'the reminders cannot start without it, nor can the app',
}

PERMISSION_TAGS = ('uses-permission', 'uses-permission-sdk-23', 'uses-permission-sdk-m')
R8_MARKER = re.compile(rb'~~R8\{[^}]*\}')
MAPPING_CLASS = re.compile(r'^(\S+) -> (\S+):$', re.MULTILINE)


def string_pool(data, start):
    """The strings of the Android resource string pool chunk at [start]."""
    count, _, flags, strings_start, _ = struct.unpack_from('<IIIII', data, start + 8)
    header_size, = struct.unpack_from('<H', data, start + 2)
    utf8 = flags & 0x100
    strings = []
    for index in range(count):
        offset, = struct.unpack_from('<I', data, start + header_size + 4 * index)
        at = start + strings_start + offset
        if utf8:
            at += 2 if data[at] & 0x80 else 1  # length in UTF-16 units, unused
            size = data[at]
            at += 1
            if size & 0x80:
                size = (size & 0x7F) << 8 | data[at]
                at += 1
            strings.append(data[at:at + size].decode('utf-8', 'replace'))
        else:
            size, = struct.unpack_from('<H', data, at)
            at += 2
            if size & 0x8000:
                low, = struct.unpack_from('<H', data, at)
                size = (size & 0x7FFF) << 16 | low
                at += 2
            strings.append(data[at:at + 2 * size].decode('utf-16-le', 'replace'))
    return strings


def manifest_elements(data):
    """The (tag, attributes) of each element of a compiled AndroidManifest.xml."""
    kind, at, _ = struct.unpack_from('<HHI', data)
    if kind != 0x0003:
        raise ValueError('AndroidManifest.xml is not in the compiled Android format')
    strings, elements = [], []
    while at < len(data):
        kind, header_size, size = struct.unpack_from('<HHI', data, at)
        if size < 8:
            raise ValueError('AndroidManifest.xml is damaged')
        if kind == 0x0001:
            strings = string_pool(data, at)
        elif kind == 0x0102:  # start of an element
            body = at + header_size
            _, name, first, step, count = struct.unpack_from('<IIHHH', data, body)
            attributes = {}
            for index in range(count):
                _, key, _, _, _, value_type, value = struct.unpack_from(
                    '<IIIHBBI', data, body + first + index * step)
                attributes[strings[key]] = strings[value] if value_type == 0x03 else value
            elements.append((strings[name], attributes))
        at += size
    return elements


def missing_drawings(archive):
    """The DART_DRAWINGS that the APK no longer holds, by name or by content."""
    resources = archive.read('resources.arsc')
    drawn = set()
    for path in archive.namelist():
        if not (path.startswith('res/') and path.endswith('.xml')):
            continue
        data = archive.read(path)
        if data[:2] != b'\x03\0':  # res/raw keeps its files as text
            continue
        tag, attributes = next(iter(manifest_elements(data)), (None, {}))
        if tag == 'vector':
            drawn.add(attributes.get('name'))
    return [name for name in DART_DRAWINGS
            if name not in drawn
            or not (name.encode() in resources or name.encode('utf-16-le') in resources)]


def dex_classes(data):
    """The names of the classes a DEX file defines, not those it only names."""
    if data[:4] != b'dex\n':
        raise ValueError('a classes.dex file is not in the DEX format')
    string_ids, = struct.unpack_from('<I', data, 0x3C)
    type_ids, = struct.unpack_from('<I', data, 0x44)
    count, class_defs = struct.unpack_from('<II', data, 0x60)
    names = set()
    for index in range(count):
        type_index, = struct.unpack_from('<I', data, class_defs + 32 * index)
        string_index, = struct.unpack_from('<I', data, type_ids + 4 * type_index)
        at, = struct.unpack_from('<I', data, string_ids + 4 * string_index)
        while data[at] & 0x80:  # length, unused: the text ends with a zero
            at += 1
        text = data[at + 1:data.index(b'\0', at + 1)].decode('utf-8', 'replace')
        names.add(text[1:-1].replace('/', '.'))
    return names


def real_names(classes, dex_files, mapping):
    """[classes] under the names they had before R8 renamed them."""
    markers = {marker for data in dex_files for marker in R8_MARKER.findall(data)}
    if not markers:
        return classes
    if mapping is None:
        raise ValueError('R8 renamed the classes of this APK: give its mapping with --mapping')
    text = mapping.read_text(encoding='utf-8')
    map_id = re.search(r'^# pg_map_id: (\S+)$', text, re.MULTILINE)
    if not map_id or not any(f'"{map_id[1]}"'.encode() in marker for marker in markers):
        raise ValueError(f'{mapping} is the mapping of another build')
    originals = {short: original for original, short in MAPPING_CLASS.findall(text)}
    return {originals.get(name, name) for name in classes}


def package_group(name):
    """The start of the package of the class [name], long enough to tell SDKs apart."""
    depth = 4 if name.startswith('com.google.android.') else 3
    return '.'.join(name.split('.')[:-1][:depth]) or '(no package)'


def inspect(path, mapping=None):
    """Print the report of the APK at [path]; return what V1 must not ship."""
    with zipfile.ZipFile(path) as archive:
        names = archive.namelist()
        elements = manifest_elements(archive.read('AndroidManifest.xml'))
        dex_files = [archive.read(name) for name in names
                     if re.fullmatch(r'classes\d*\.dex', name)]
        lost = missing_drawings(archive) if dex_files else []
    if not dex_files:
        raise ValueError('no classes.dex file')
    manifest = next(attributes for tag, attributes in elements if tag == 'manifest')
    sdk = next((attributes for tag, attributes in elements if tag == 'uses-sdk'), {})
    package = manifest['package']
    permissions = sorted({attributes['name'] for tag, attributes in elements
                          if tag in PERMISSION_TAGS})
    classes = real_names(set().union(*map(dex_classes, dex_files)), dex_files, mapping)
    packages = Counter(map(package_group, classes))
    libraries = sorted(name.removeprefix('lib/') for name in names if name.startswith('lib/'))

    print(f'{package} {manifest.get("versionName")} (build {manifest.get("versionCode")})')
    print(f'minSdk {sdk.get("minSdkVersion")}, targetSdk {sdk.get("targetSdkVersion")}')
    print(f'{path.stat().st_size} bytes, SHA-256 {hashlib.sha256(path.read_bytes()).hexdigest()}')
    for title, lines in (
        ('Permissions', permissions),
        ('Native libraries', libraries),
        ('Class packages', [f'{name} ({count})' for name, count in sorted(packages.items())]),
    ):
        print(f'\n{title}: {len(lines)}')
        for line in lines:
            print(f'  {line}')

    allowed = {*EXPECTED_PERMISSIONS, package + OWN_RECEIVER_PERMISSION}
    refused = [f'unexpected permission {name}' for name in permissions if name not in allowed]
    refused += [f'remote service SDK {sdk}' for sdk in REMOTE_SDKS
                if any(name.startswith(sdk + '.') for name in classes)]
    refused += [f'missing drawing {name}: {DART_DRAWINGS[name]}' for name in lost]
    return refused


def main(arguments=None):
    parser = argparse.ArgumentParser(
        description=__doc__, formatter_class=argparse.RawDescriptionHelpFormatter)
    parser.add_argument('apk', type=Path)
    parser.add_argument('--mapping', type=Path,
                        help='R8 mapping of the same build, required for a release APK')
    options = parser.parse_args(arguments)
    try:
        refused = inspect(options.apk, options.mapping)
    except (OSError, ValueError, KeyError, StopIteration, IndexError,
            struct.error, zipfile.BadZipFile) as error:
        print(f'{options.apk}: cannot be inspected: {error!r}', file=sys.stderr)
        return 1
    for reason in refused:
        print(f'{options.apk}: {reason}', file=sys.stderr)
    if not refused:
        print('\nNo unexpected permission, no remote service SDK and no missing drawing.')
    return 1 if refused else 0


if __name__ == '__main__':
    sys.exit(main())
