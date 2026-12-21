// Moves this test process to another time zone, as a traveller's phone does:
// `DateTime` then reads the new local time. Dart has no call for it, so the
// C library is asked directly (setenv, then tzset).
import 'dart:convert';
import 'dart:ffi';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

typedef _SetEnv = int Function(Pointer<Uint8>, Pointer<Uint8>, int);
typedef _SetEnvC = Int32 Function(Pointer<Uint8>, Pointer<Uint8>, Int32);

/// False on Windows, where Dart ignores the TZ variable: a test that needs a
/// zone says it did not run there, rather than passing.
final bool canChangeTimeZone = Platform.isLinux || Platform.isMacOS;

/// The process is in [zone] (an IANA name) from now on. A test file runs in
/// its own process, but its tests share it: each one starts by its zone.
void travelTo(String zone) {
  final c = DynamicLibrary.process();
  final setEnv = c.lookupFunction<_SetEnvC, _SetEnv>('setenv');
  final tzSet = c.lookupFunction<Void Function(), void Function()>('tzset');
  final free = c.lookupFunction<Void Function(Pointer), void Function(Pointer)>(
    'free',
  );
  final name = _cString(c, 'TZ');
  final value = _cString(c, zone);
  expect(setEnv(name, value, 1), 0, reason: 'TZ=$zone was refused');
  tzSet();
  free(name);
  free(value);
  // An unknown zone silently means UTC: check the offsets of the zones used.
  final winter = DateTime.utc(2026, 12, 21).toLocal().timeZoneOffset.inHours;
  expect(winter, _winterOffsets[zone], reason: 'the zone is not $zone');
}

const _winterOffsets = {
  'Europe/Paris': 1,
  'Asia/Tokyo': 9,
  'America/New_York': -5,
};

Pointer<Uint8> _cString(DynamicLibrary c, String text) {
  final malloc = c
      .lookupFunction<
        Pointer<Uint8> Function(Size),
        Pointer<Uint8> Function(int)
      >('malloc');
  final bytes = utf8.encode(text);
  final pointer = malloc(bytes.length + 1);
  pointer.asTypedList(bytes.length + 1)
    ..setAll(0, bytes)
    ..[bytes.length] = 0;
  return pointer;
}
