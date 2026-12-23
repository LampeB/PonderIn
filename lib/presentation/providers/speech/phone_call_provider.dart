import 'dart:async';

import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

/// Whether the phone rings or is in a call, while someone listens.
///
/// A call often rings in a banner: the app stays in front, so its lifecycle
/// does not change. Android only (PhoneCallMonitor.kt); elsewhere no value
/// ever comes.
final phoneCallProvider = StreamProvider.autoDispose<bool>((ref) {
  const channel = MethodChannel('ponderin/phone_call');
  final calls = StreamController<bool>();
  Future<void> ask(String method) async {
    try {
      await channel.invokeMethod<void>(method);
    } on MissingPluginException {
      // iOS and host tests: no native side.
    }
  }

  channel.setMethodCallHandler((call) async {
    if (call.method == 'changed') calls.add(call.arguments as bool);
  });
  unawaited(ask('watch'));
  ref.onDispose(() {
    channel.setMethodCallHandler(null);
    unawaited(ask('unwatch'));
    unawaited(calls.close());
  });
  return calls.stream;
});
