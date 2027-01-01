// Layer U — how loud the voice is, from 0 (nothing but the room) to 1.
import 'package:flutter_test/flutter_test.dart';
import 'package:ponderin/core/utils/voice_level.dart';

void main() {
  test('recorded sound: the noise of the room is 0, whatever the room', () {
    for (final floor in [0.0, 40.0, 300.0, 2000.0]) {
      expect(recordedVoiceLevel(rms: floor, noiseFloor: floor), 0);
      expect(recordedVoiceLevel(rms: floor * 1.5, noiseFloor: floor), 0);
    }
    expect(recordedVoiceLevel(rms: 0, noiseFloor: 0), 0);
  });

  test('recorded sound: a louder voice gives a higher level, up to 1', () {
    final levels = [
      for (final rms in [900.0, 2000.0, 5000.0, 32767.0])
        recordedVoiceLevel(rms: rms, noiseFloor: 100),
    ];
    expect(levels.first, greaterThan(0));
    expect(levels, orderedEquals([...levels]..sort()));
    expect(levels.toSet(), hasLength(4));
    expect(levels.last, 1);
  });

  test('phone recognizer: a room is 0, even noisy or measured late, and a '
      'voice is not', () {
    expect(phoneVoiceLevel(decibels: -2, quietest: -2), 0);
    expect(phoneVoiceLevel(decibels: 0, quietest: -2), 0);
    expect(phoneVoiceLevel(decibels: 5, quietest: -2), greaterThan(0));
    expect(phoneVoiceLevel(decibels: 10, quietest: -2), 1);
    expect(phoneVoiceLevel(decibels: 30, quietest: -2), 1);
    // The learner spoke before the first measure: the voice still counts.
    expect(phoneVoiceLevel(decibels: 9, quietest: 9), greaterThan(0));
  });
}
