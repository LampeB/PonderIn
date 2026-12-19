"""Check that the packaged V1 app declares no custom link and no store billing
(V1-05, docs/decisions/2026-12-19-v1-native-boundary.md).

V1 has no account server, so it opens no custom link (ponderin://auth,
ponderin://import) and sells nothing. The packaged Android manifests and the
iOS Info.plist must therefore:

- declare no browsable or custom-scheme intent filter, on any component, and
  no custom URL scheme;
- keep Flutter's own deep linking off, so a platform URI never replaces the
  GoRouter location;
- request no store billing permission (RevenueCat is not part of V1).
"""
import argparse
from pathlib import Path
import plistlib
import xml.etree.ElementTree as ET


ANDROID = '{http://schemas.android.com/apk/res/android}'
BROWSABLE = 'android.intent.category.BROWSABLE'
BILLING = 'com.android.vending.BILLING'
PERMISSION_TAGS = ('uses-permission', 'uses-permission-sdk-23', 'uses-permission-sdk-m')


def check_android(path):
    root = ET.parse(path).getroot()
    application = root.find('application')
    if application is None:
        raise ValueError(f'{path}: application missing')
    for element in root.iter():
        if element.tag in PERMISSION_TAGS and element.get(ANDROID + 'name') == BILLING:
            raise ValueError(f'{path}: V1 must not request {BILLING}')
    for component in application:
        for intent in component.iter('intent-filter'):
            categories = {entry.get(ANDROID + 'name') for entry in intent.iter('category')}
            schemes = {entry.get(ANDROID + 'scheme') for entry in intent.iter('data')} - {None}
            if BROWSABLE in categories or schemes:
                name = component.get(ANDROID + 'name')
                raise ValueError(f'{path}: {name} must not declare a link handler in V1')
    main = [component for component in application
            if component.tag in ('activity', 'activity-alias')
            and component.get(ANDROID + 'name', '').endswith('.MainActivity')]
    if not main:
        raise ValueError(f'{path}: MainActivity missing')
    for activity in main:
        flags = [entry.get(ANDROID + 'value') for entry in activity.findall('meta-data')
                 if entry.get(ANDROID + 'name') == 'flutter_deeplinking_enabled']
        if flags != ['false']:
            raise ValueError(f'{path}: MainActivity must disable embedding deep links')


def check_ios(path):
    with path.open('rb') as stream:
        info = plistlib.load(stream)
    if info.get('FlutterDeepLinkingEnabled') is not False:
        raise ValueError(f'{path}: embedding deep links must be disabled')
    if info.get('CFBundleURLTypes'):
        raise ValueError(f'{path}: V1 must not declare a custom URL scheme')


def merged_manifests(build_dir, required=('debug', 'profile')):
    """The merged Android manifests under a Gradle intermediates folder, by
    variant. The [required] variants must be there (the PR build makes debug
    and profile, the release build release); release is also checked
    whenever it was built."""
    candidates = [path for path in build_dir.rglob('AndroidManifest.xml')
                  if any(part in ('merged_manifest', 'merged_manifests', 'packaged_manifests')
                         for part in path.parts)]
    found = {}
    for variant in dict.fromkeys((*required, 'release')):
        manifests = [path for path in candidates if variant in path.parts]
        if not manifests and variant in required:
            raise ValueError(f'No merged {variant} manifest under {build_dir}')
        found[variant] = manifests
    return found


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument('--android-manifest', type=Path)
    parser.add_argument('--android-build-dir', type=Path)
    parser.add_argument('--android-variants', default='debug,profile',
                        help='comma-separated variants that must have a merged manifest')
    parser.add_argument('--ios-plist', type=Path)
    args = parser.parse_args()
    if not any((args.android_manifest, args.android_build_dir, args.ios_plist)):
        parser.error('provide an Android manifest/build directory or iOS plist')
    try:
        if args.android_manifest:
            check_android(args.android_manifest)
        if args.android_build_dir:
            required = tuple(v for v in args.android_variants.split(',') if v)
            for manifests in merged_manifests(args.android_build_dir, required).values():
                for manifest in manifests:
                    check_android(manifest)
        if args.ios_plist:
            check_ios(args.ios_plist)
    except (OSError, ValueError, ET.ParseError, plistlib.InvalidFileException) as error:
        parser.error(str(error))
    print('The V1 app declares no custom link and no store billing.')


if __name__ == '__main__':
    main()
