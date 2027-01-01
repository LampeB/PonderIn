import 'dart:async';
import 'dart:math' as math;
import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:ponderin/core/utils/pcm_segmenter.dart';
import 'package:ponderin/services/speech/pcm_microphone.dart';
import 'package:ponderin/services/speech/shared_pcm_capture.dart';

class _FakeMicrophone implements PcmMicrophone {
  bool permissionGranted = true;
  Completer<bool>? pendingPermission;
  Completer<void>? pendingStart;
  Completer<void>? pendingStop;
  Object? startError;
  Object? stopError;
  var stream = StreamController<Uint8List>.broadcast(sync: true);
  int starts = 0;
  int stops = 0;
  int disposals = 0;

  @override
  Future<bool> hasPermission() async => pendingPermission != null
      ? await pendingPermission!.future
      : permissionGranted;

  @override
  Future<Stream<Uint8List>> startVoiceStream() async {
    starts++;
    await pendingStart?.future;
    if (startError != null) throw startError!;
    return stream.stream;
  }

  @override
  Future<void> stop() async {
    stops++;
    await pendingStop?.future;
    if (stopError != null) throw stopError!;
  }

  @override
  void dispose() => disposals++;
}

Uint8List _tone(int ms, double amplitude) {
  final n = 16000 * ms ~/ 1000;
  final out = Int16List(n);
  for (var i = 0; i < n; i++) {
    out[i] = (math.sin(2 * math.pi * 300 * i / 16000) * amplitude * 32767)
        .round();
  }
  return out.buffer.asUint8List();
}

Uint8List _silence(int ms) => Uint8List(16000 * ms ~/ 1000 * 2);

void unexpectedInterruption(Object error) =>
    fail('Unexpected interruption: $error');

void main() {
  group('SharedPcmCapture', () {
    for (final hangs in [false, true]) {
      test('unconfirmed release blocks new capture (hangs: $hangs)', () async {
        final mic = _FakeMicrophone();
        final capture = SharedPcmCapture(
          microphone: mic,
          releaseTimeout: const Duration(milliseconds: 40),
        );
        Future<PcmCaptureSession?> open() => capture.open(
          onSpeechChange: (_) {},
          onSegment: (_) {},
          onInterruption: unexpectedInterruption,
        );
        final first = (await open())!;
        if (hangs) {
          mic.pendingStop = Completer<void>();
        } else {
          mic.stopError = StateError('recorder still active');
        }

        await expectLater(first.close(), throwsA(isA<PcmReleaseException>()));
        await expectLater(open(), throwsA(isA<PcmReleaseException>()));
        expect(mic.starts, 1);
        expect(mic.stops, hangs ? 1 : 2);

        mic.pendingStop?.complete();
        mic.stopError = null;
        await capture.stop();
        expect(await open(), isNotNull);
        expect(mic.starts, 2);
        await capture.stop();
        capture.dispose();
        await mic.stream.close();
      });
    }

    test('reports speech onset/end and delivers the whole utterance', () async {
      final mic = _FakeMicrophone();
      final capture = SharedPcmCapture(microphone: mic);
      final changes = <bool>[];
      final segments = <PcmSegment>[];
      final session = await capture.open(
        onSpeechChange: changes.add,
        onSegment: segments.add,
        onInterruption: unexpectedInterruption,
      );
      expect(session, isNotNull);

      mic.stream.add(_silence(300));
      mic.stream.add(_tone(400, .4));
      expect(session!.inSpeech, isTrue);
      mic.stream.add(_silence(700));

      expect(changes, [true, false]);
      expect(segments.length, 1);
      expect(segments.single.durationMs, greaterThanOrEqualTo(400));
      await session.close();
      expect(mic.stops, 1);
    });

    test('gives the level of the voice, nothing for a quiet room', () async {
      final mic = _FakeMicrophone();
      final capture = SharedPcmCapture(microphone: mic);
      final levels = <double>[];
      final session = await capture.open(
        onSpeechChange: (_) {},
        onSegment: (_) {},
        onInterruption: unexpectedInterruption,
        onLevel: levels.add,
      );
      mic.stream.add(_tone(300, .005));
      expect(levels, [0]);
      mic.stream.add(_tone(90, .1));
      mic.stream.add(_tone(90, .4));
      expect(levels[1], greaterThan(0));
      expect(levels[2], greaterThan(levels[1]));
      // Too short to hold a frame: nothing new to say.
      mic.stream.add(_tone(5, .4));
      expect(levels, hasLength(3));
      await session!.close();
      mic.stream.add(_tone(90, .4));
      expect(levels, hasLength(3));
    });

    test('closing mid-answer with flush keeps the answer', () async {
      final mic = _FakeMicrophone();
      final capture = SharedPcmCapture(microphone: mic);
      final session = await capture.open(
        onSpeechChange: (_) {},
        onSegment: (_) => fail('not ended yet'),
        onInterruption: unexpectedInterruption,
      );
      mic.stream.add(_silence(300));
      mic.stream.add(_tone(500, .4));

      final tail = await session!.close(flush: true);
      expect(tail, isNotNull);
      expect(tail!.durationMs, greaterThanOrEqualTo(500));
      expect(await session.close(flush: true), isNull, reason: 'idempotent');
    });

    test('closing without flush drops a half-spoken answer', () async {
      final mic = _FakeMicrophone();
      final session = await SharedPcmCapture(microphone: mic).open(
        onSpeechChange: (_) {},
        onSegment: (_) {},
        onInterruption: unexpectedInterruption,
      );
      mic.stream.add(_silence(300));
      mic.stream.add(_tone(500, .4));
      expect(await session!.close(), isNull);
    });

    test(
      'a stale window closing late never stops the newer window\'s mic',
      () async {
        final mic = _FakeMicrophone();
        final capture = SharedPcmCapture(microphone: mic);
        final first = await capture.open(
          onSpeechChange: (_) {},
          onSegment: (_) {},
          onInterruption: unexpectedInterruption,
        );
        final heard = <PcmSegment>[];
        final second = await capture.open(
          onSpeechChange: (_) {},
          onSegment: heard.add,
          onInterruption: unexpectedInterruption,
        );
        final stopsAfterSecondOpen = mic.stops;
        await first!.close();
        expect(
          mic.stops,
          stopsAfterSecondOpen,
          reason: 'the first window was already closed by the second open',
        );

        mic.stream.add(_silence(300));
        mic.stream.add(_tone(400, .4));
        mic.stream.add(_silence(700));
        expect(heard.length, 1, reason: 'only the live window hears audio');
        await second!.close();
      },
    );

    test('permission denied or a busy mic opens nothing', () async {
      final denied = _FakeMicrophone()..permissionGranted = false;
      expect(
        await SharedPcmCapture(microphone: denied).open(
          onSpeechChange: (_) {},
          onSegment: (_) {},
          onInterruption: unexpectedInterruption,
        ),
        isNull,
      );
      expect(denied.starts, 0);
      final busy = _FakeMicrophone()..startError = StateError('busy');
      expect(
        await SharedPcmCapture(microphone: busy).open(
          onSpeechChange: (_) {},
          onSegment: (_) {},
          onInterruption: unexpectedInterruption,
        ),
        isNull,
      );
    });

    test('dispose releases the recorder', () async {
      final mic = _FakeMicrophone();
      final capture = SharedPcmCapture(microphone: mic);
      await capture.open(
        onSpeechChange: (_) {},
        onSegment: (_) {},
        onInterruption: unexpectedInterruption,
      );
      capture.dispose();
      await Future<void>.delayed(Duration.zero);
      expect(mic.disposals, 1);
      expect(mic.stops, 1);
    });

    test(
      'stopping invalidates an open awaiting microphone permission',
      () async {
        final permission = Completer<bool>();
        final mic = _FakeMicrophone()..pendingPermission = permission;
        final capture = SharedPcmCapture(microphone: mic);
        final opening = capture.open(
          onSpeechChange: (_) {},
          onSegment: (_) {},
          onInterruption: unexpectedInterruption,
        );
        await Future<void>.delayed(Duration.zero);

        await capture.stop();
        permission.complete(true);

        expect(await opening, isNull);
        expect(mic.starts, 0);
      },
    );

    test(
      'stopping during native startup waits for the recorder to release',
      () async {
        final startup = Completer<void>();
        final mic = _FakeMicrophone()..pendingStart = startup;
        final capture = SharedPcmCapture(microphone: mic);
        final opening = capture.open(
          onSpeechChange: (_) {},
          onSegment: (_) {},
          onInterruption: unexpectedInterruption,
        );
        await Future<void>.delayed(Duration.zero);
        expect(mic.starts, 1);

        var released = false;
        final stopping = capture.stop().then((_) => released = true);
        await Future<void>.delayed(Duration.zero);
        expect(released, isFalse);
        startup.complete();

        expect(await opening, isNull);
        await stopping;
        expect(mic.stops, 1);
      },
    );
  });
}
