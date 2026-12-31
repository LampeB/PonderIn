import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../quiz/session_choices_provider.dart' show defaultSessionCount;

const _keyRipples = 'settings_ripples';
const _keyStackSize = 'settings_stack_size';

/// Whether the water answers a touch with rings.
final ripplesProvider = NotifierProvider<SavedSetting<bool>, bool>(
  () => SavedSetting(_keyRipples, true),
);

/// Cards at most in a session that starts in one tap: Today and the button of a
/// list. A prepared session has its own number.
final stackSizeProvider = NotifierProvider<SavedSetting<int>, int>(
  () => SavedSetting(
    _keyStackSize,
    defaultSessionCount,
    accepts: (size) => size > 0,
  ),
);

/// A setting kept on the phone: [_first] until the learner changes it, or when
/// what was saved cannot be used.
class SavedSetting<T extends Object> extends Notifier<T> {
  SavedSetting(this._key, this._first, {this.accepts});

  final String _key;
  final T _first;
  final bool Function(T value)? accepts;

  bool _chosen = false;

  @override
  T build() {
    _load();
    return _first;
  }

  Future<void> _load() async {
    final saved = (await SharedPreferences.getInstance()).get(_key);
    // A choice made while the saved one was being read wins.
    if (_chosen || saved is! T || !(accepts?.call(saved) ?? true)) return;
    state = saved;
  }

  Future<void> set(T value) async {
    _chosen = true;
    state = value;
    final prefs = await SharedPreferences.getInstance();
    await switch (value) {
      final bool value => prefs.setBool(_key, value),
      final int value => prefs.setInt(_key, value),
      _ => throw UnsupportedError('A setting of type $T'),
    };
  }
}
