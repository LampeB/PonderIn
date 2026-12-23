import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:ponderin/presentation/providers/speech/phone_call_provider.dart';

const _channel = MethodChannel('ponderin/phone_call');

void main() {
  final messenger =
      TestWidgetsFlutterBinding.ensureInitialized().defaultBinaryMessenger;

  Future<void> native(bool active) => messenger.handlePlatformMessage(
    _channel.name,
    _channel.codec.encodeMethodCall(MethodCall('changed', active)),
    null,
  );

  test('the phone is watched only while a session listens', () async {
    final asked = <String>[];
    messenger.setMockMethodCallHandler(_channel, (call) async {
      asked.add(call.method);
      return null;
    });
    addTearDown(() => messenger.setMockMethodCallHandler(_channel, null));
    final container = ProviderContainer();
    addTearDown(container.dispose);

    final seen = <bool>[];
    final session = container.listen(
      phoneCallProvider,
      (_, next) => seen.add(next.requireValue),
    );
    expect(asked, ['watch']);
    await native(true);
    await native(false);
    await pumpEventQueue();
    expect(seen, [true, false]);

    session.close();
    await pumpEventQueue();
    expect(asked, ['watch', 'unwatch']);
  });

  test('a platform that cannot tell a call never reports one', () async {
    final container = ProviderContainer();
    addTearDown(container.dispose);
    container.listen(phoneCallProvider, (_, _) {});
    await pumpEventQueue();
    expect(container.read(phoneCallProvider), const AsyncLoading<bool>());
  });
}
