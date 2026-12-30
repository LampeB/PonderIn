// The phone shows the lily pad of PonderIn, never Flutter's logo, at every
// size Android and iOS ask for (docs/design/charte-etang.md, "App icon").
import 'dart:convert';
import 'dart:io';
import 'dart:ui' as ui;

import 'package:flutter/services.dart';
import 'package:flutter_local_notifications/flutter_local_notifications.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:ponderin/services/notifications/notification_service.dart';

const _res = 'android/app/src/main/res';
const _ios = 'ios/Runner/Assets.xcassets/AppIcon.appiconset';

/// Pixels per dp of each Android density.
const _densities = {
  'mdpi': 1.0,
  'hdpi': 1.5,
  'xhdpi': 2.0,
  'xxhdpi': 3.0,
  'xxxhdpi': 4.0,
};

class _Picture {
  _Picture(this.width, this.height, this._pixels);

  final int width, height;
  final ByteData _pixels;

  static Future<_Picture> read(String path) async {
    final codec = await ui.instantiateImageCodec(File(path).readAsBytesSync());
    final image = (await codec.getNextFrame()).image;
    final pixels = await image.toByteData(
      format: ui.ImageByteFormat.rawStraightRgba,
    );
    final picture = _Picture(image.width, image.height, pixels!);
    image.dispose();
    codec.dispose();
    return picture;
  }

  /// The colour at a place given as fractions of the picture.
  ({int r, int g, int b, int a}) at(double x, double y) {
    final offset = ((y * height).floor() * width + (x * width).floor()) * 4;
    int byte(int i) => _pixels.getUint8(offset + i);
    return (r: byte(0), g: byte(1), b: byte(2), a: byte(3));
  }

  bool get opaque {
    for (var i = 3; i < _pixels.lengthInBytes; i += 4) {
      if (_pixels.getUint8(i) != 255) return false;
    }
    return true;
  }
}

/// Lotus in the middle and green leaf at its left. [scale] is the size of the
/// lily pad compared with the whole icon.
void _expectLily(_Picture icon, String path, {double scale = 1}) {
  final lotus = icon.at(.5 - .03 * scale, .5 + .02 * scale);
  expect(lotus.r > lotus.g && lotus.g > lotus.b, isTrue, reason: path);
  final leaf = icon.at(.5 - .3 * scale, .5 + .02 * scale);
  expect(leaf.g > leaf.r && leaf.g > leaf.b, isTrue, reason: path);
}

/// Teal water in the corner.
void _expectWater(_Picture icon, String path) {
  final water = icon.at(.04, .04);
  expect(water.b > water.g && water.g > water.r, isTrue, reason: path);
}

void _expectLilyPad(_Picture icon, String path) {
  _expectLily(icon, path);
  _expectWater(icon, path);
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  test('Android shows the lily pad on every screen density', () async {
    expect(
      File('android/app/src/main/AndroidManifest.xml').readAsStringSync(),
      contains('android:icon="@mipmap/ic_launcher"'),
    );
    for (final MapEntry(key: density, value: scale) in _densities.entries) {
      final path = '$_res/mipmap-$density/ic_launcher.png';
      final icon = await _Picture.read(path);
      expect((icon.width, icon.height), (48 * scale, 48 * scale), reason: path);
      expect(icon.opaque, isTrue, reason: path);
      _expectLilyPad(icon, path);
    }
  });

  test('Android 8 and later crop water, never the lily pad', () async {
    final adaptive = File(
      '$_res/mipmap-anydpi-v26/ic_launcher.xml',
    ).readAsStringSync();
    for (final layer in ['background', 'foreground']) {
      expect(
        adaptive,
        contains('<$layer android:drawable="@mipmap/ic_launcher_$layer"'),
      );
    }
    for (final MapEntry(key: density, value: scale) in _densities.entries) {
      final size = 108 * scale;
      final folder = '$_res/mipmap-$density';
      final water = await _Picture.read('$folder/ic_launcher_background.png');
      final lily = await _Picture.read('$folder/ic_launcher_foreground.png');
      expect((water.width, water.height), (size, size), reason: folder);
      expect((lily.width, lily.height), (size, size), reason: folder);
      expect(water.opaque, isTrue, reason: folder);
      _expectWater(water, folder);
      expect(lily.at(.48, .51).a, 255, reason: folder);
      _expectLily(lily, folder, scale: .56 / .86);
      // Any mask keeps a circle of 66 dp out of 108.
      for (var y = 0; y < lily.height; y++) {
        for (var x = 0; x < lily.width; x++) {
          final dx = (x + .5) / size - .5, dy = (y + .5) / size - .5;
          if (dx * dx + dy * dy <= (33 / 108) * (33 / 108)) continue;
          expect(
            lily.at((x + .5) / size, (y + .5) / size).a,
            lessThan(16),
            reason: '$folder: ($x, $y) is outside the safe circle',
          );
        }
      }
    }
  });

  test('iOS shows the lily pad, opaque, at every size it lists', () async {
    final contents =
        jsonDecode(File('$_ios/Contents.json').readAsStringSync()) as Map;
    for (final image in (contents['images'] as List).cast<Map>()) {
      final path = '$_ios/${image['filename']}';
      final points = double.parse((image['size'] as String).split('x').first);
      final scale = int.parse((image['scale'] as String).replaceAll('x', ''));
      final icon = await _Picture.read(path);
      expect(
        (icon.width, icon.height),
        (points * scale, points * scale),
        reason: path,
      );
      // The App Store refuses an icon with an alpha channel: byte 25 of a PNG
      // is its colour type, 2 is RGB.
      expect(File(path).readAsBytesSync()[25], 2, reason: path);
      _expectLilyPad(icon, path);
    }
  });

  test('a reminder shows a flat lily pad in the status bar', () async {
    // Android draws only the shape of this icon: the launcher icon, opaque,
    // would be a plain square.
    const channel = MethodChannel('dexterous.com/flutter/local_notifications');
    final messenger =
        TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
    MethodCall? initialize;
    AndroidFlutterLocalNotificationsPlugin.registerWith();
    messenger.setMockMethodCallHandler(channel, (call) async {
      initialize = call;
      return true;
    });
    addTearDown(() => messenger.setMockMethodCallHandler(channel, null));

    await NotificationService.instance.init();

    final icon = (initialize!.arguments as Map)['defaultIcon'] as String;
    expect(icon, 'ic_notification');
    final drawing = File('$_res/drawable/$icon.xml').readAsStringSync();
    expect(drawing, startsWith('<vector'));
    expect(
      RegExp(
        'android:fillColor="([^"]*)"',
      ).allMatches(drawing).map((m) => m[1]).toSet(),
      {'#FFFFFFFF'},
    );
    // Only Dart names it, so the release build would drop it as unused.
    expect(
      File('$_res/raw/keep.xml').readAsStringSync(),
      contains('tools:keep="@drawable/$icon"'),
    );
  });
}
