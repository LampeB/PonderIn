import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../services/speech/phone_call_monitor.dart';

/// Whether the phone rings or is in a call (see [watchPhoneCalls]). The phone
/// is watched only while a hands-free session listens.
final phoneCallProvider = StreamProvider.autoDispose<bool>(
  (_) => watchPhoneCalls(),
);
