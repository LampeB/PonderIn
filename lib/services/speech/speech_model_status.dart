import 'dart:async';
import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:ponderin_whisper/ponderin_whisper.dart';

/// Where the installation of the on-device speech model stands.
enum SpeechModelPhase {
  /// Nothing to tell: no installation was attempted since the app started, or
  /// an installed model simply loads.
  idle,
  downloading,

  /// Downloaded and checked; the engine loads it for the first time.
  preparing,
  installed,
  failed,
}

/// Why the installation failed, as far as the learner can act on it.
enum SpeechModelFailure {
  /// The download did not finish.
  network,

  /// The downloaded file is not the expected one and was deleted.
  rejected,

  /// The phone could not store or load the model.
  device;

  static SpeechModelFailure of(Object error) => switch (error) {
    ModelRejectedException() => rejected,
    FileSystemException() => device,
    IOException() || TimeoutException() => network,
    _ => device,
  };
}

@immutable
class SpeechModelStatus {
  const SpeechModelStatus._(this.phase, {this.percent = 0, this.failure});

  static const idle = SpeechModelStatus._(SpeechModelPhase.idle);
  static const preparing = SpeechModelStatus._(SpeechModelPhase.preparing);
  static const installed = SpeechModelStatus._(SpeechModelPhase.installed);

  const SpeechModelStatus.downloading(int percent)
    : this._(SpeechModelPhase.downloading, percent: percent);

  const SpeechModelStatus.failed(SpeechModelFailure failure)
    : this._(SpeechModelPhase.failed, failure: failure);

  final SpeechModelPhase phase;

  /// 0 to 100, while [SpeechModelPhase.downloading].
  final int percent;

  /// Set when [SpeechModelPhase.failed].
  final SpeechModelFailure? failure;

  @override
  bool operator ==(Object other) =>
      other is SpeechModelStatus &&
      other.phase == phase &&
      other.percent == percent &&
      other.failure == failure;

  @override
  int get hashCode => Object.hash(phase, percent, failure);

  @override
  String toString() => 'SpeechModelStatus($phase, $percent%, $failure)';
}
