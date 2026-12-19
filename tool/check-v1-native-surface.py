"""Check that the packaged V1 app declares no native surface of V2 (V1-05).

V1 has no account server, so it opens no custom link (ponderin://auth,
ponderin://import) and sells nothing. The packaged Android manifests and the
iOS Info.plist must therefore:

- declare no browsable link handler and no custom URL scheme;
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


def check_android(path):
    root = ET.parse(path).getroot()
    application = root.find('application')
    if application is None:
        raise ValueError(f'{path}: application missing')
    for permission in root.findall('uses-permission'):
        if permission.get(ANDROID + 'name') == BILLING:
            raise ValueError(f'{path}: V1 must not request {BILLING}')
    components = (list(application.findall('activity'))
                  + list(application.findall('activity-alias')))
    for component in components:
        name = component.get(ANDROID + 'name')
        for intent in component.findall('intent-filter'):
            categories = {entry.get(ANDROID + 'name') for entry in intent.findall('category')}
            schemes = {entry.get(ANDROID + 'scheme') for entry in intent.findall('data')} - {None}
            if BROWSABLE in categories or schemes:
                raise ValueError(f'{path}: {name} must not declare a link handler in V1')
    main = [component for component in components
            if component.get(ANDROID + 'name', '').endswith('.MainActivity')]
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


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument('--android-manifest', type=Path)
    parser.add_argument('--android-build-dir', type=Path)
    parser.add_argument('--ios-plist', type=Path)
    args = parser.parse_args()
    if not any((args.android_manifest, args.android_build_dir, args.ios_plist)):
        parser.error('provide an Android manifest/build directory or iOS plist')
    try:
        if args.android_manifest:
            check_android(args.android_manifest)
        if args.android_build_dir:
            candidates = [path for path in args.android_build_dir.rglob('AndroidManifest.xml')
                          if any(part in ('merged_manifest', 'merged_manifests', 'packaged_manifests')
                                 for part in path.parts)]
            for variant in ('debug', 'profile'):
                manifests = [path for path in candidates if variant in path.parts]
                if not manifests:
                    raise ValueError(f'No merged {variant} manifest under {args.android_build_dir}')
                for manifest in manifests:
                    check_android(manifest)
        if args.ios_plist:
            check_ios(args.ios_plist)
    except (OSError, ValueError, ET.ParseError, plistlib.InvalidFileException) as error:
        parser.error(str(error))
    print('The V1 app declares no custom link and no store billing.')


if __name__ == '__main__':
    main()
