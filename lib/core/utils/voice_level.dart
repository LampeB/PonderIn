import 'dart:math' as math;

/// How loud the learner speaks, from 0 (nothing but the room) to 1, for the
/// microphone and the waves that follow the voice. It never decides whether an
/// answer was given: that is the job of the recognizers.

/// From a recorded sound: [rms] is its strength, [noiseFloor] that of the room.
/// Nothing under 6 dB above the room, 1 from 26 dB.
double recordedVoiceLevel({required double rms, required double noiseFloor}) {
  if (rms <= 0) return 0;
  final decibels =
      20 * math.log(rms / math.max(noiseFloor, _quietRoom)) / math.ln10;
  return ((decibels - 6) / 20).clamp(0, 1).toDouble();
}

/// Under this strength, every room counts as equally quiet.
const _quietRoom = 300.0;

/// From Android's recognizer, which measures from about -2 (silence) to 10.
/// [quietest] is the lowest measure of this listening; the learner may have
/// spoken before the first one, so a high one is not taken for the room.
double phoneVoiceLevel({required double decibels, required double quietest}) =>
    ((decibels - math.min(quietest, 2) - 3) / 9).clamp(0, 1).toDouble();
