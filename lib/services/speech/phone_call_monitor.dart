import 'dart:async';

import 'package:flutter/services.dart';

/// Whether the phone rings or is in a call, at each change, while someone
/// listens.
///
/// A call often rings in a banner: the app stays in front, so its lifecycle
/// does not change. Android only (PhoneCallMonitor.kt); elsewhere no value
/// ever comes. One listener at a time: the native side has one watch.
Stream<bool> watchPhoneCalls() {
  const channel = MethodChannel('ponderin/phone_call');
  Future<void> ask(String method) async {
    try {
      await channel.invokeMethod<void>(method);
    } on MissingPluginException {
      // iOS and host tests: no native side.
    }
  }

  late final StreamController<bool> calls;
  calls = StreamController<bool>(
    onListen: () {
      channel.setMethodCallHandler((call) async {
        if (call.method == 'changed') calls.add(call.arguments as bool);
      });
      unawaited(ask('watch'));
    },
    onCancel: () {
      channel.setMethodCallHandler(null);
      unawaited(ask('unwatch'));
    },
  );
  return calls.stream;
}
