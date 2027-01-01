import 'dart:convert';

import 'package:flutter/services.dart' show rootBundle;
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../../../domain/entities/script_course.dart';

/// Languages with a writing course (Niveau 0). V1: Korean hangul.
const scriptCourseLangs = {'ko'};

/// The writing course of a language, from `assets/seed/script/<lang>.json`.
final scriptCourseProvider = FutureProvider.family<ScriptCourse?, String>((
  ref,
  lang,
) async {
  if (!scriptCourseLangs.contains(lang)) return null;
  final raw = await rootBundle.loadString('assets/seed/script/$lang.json');
  return ScriptCourse.fromJson(jsonDecode(raw) as Map<String, dynamic>);
});

/// Best score (0–100) per cluster of a writing course, kept on the device.
final scriptBestScoresProvider =
    AsyncNotifierProvider.family<ScriptBestScores, Map<String, int>, String>(
      ScriptBestScores.new,
    );

class ScriptBestScores extends FamilyAsyncNotifier<Map<String, int>, String> {
  static const _prefix = 'script.best.';

  static String _key(String lang, String clusterId) =>
      '$_prefix$lang.$clusterId';

  /// Whether an exercise was finished in any course.
  static bool anyIn(SharedPreferences prefs) =>
      prefs.getKeys().any((key) => key.startsWith(_prefix));

  @override
  Future<Map<String, int>> build(String lang) async {
    final prefs = await SharedPreferences.getInstance();
    final prefix = '$_prefix$lang.';
    return {
      for (final key in prefs.getKeys())
        if (key.startsWith(prefix))
          key.substring(prefix.length): prefs.getInt(key) ?? 0,
    };
  }

  /// Records a finished practice; keeps the best score.
  Future<void> record(String clusterId, int score) async {
    final current = state.valueOrNull ?? await future;
    if ((current[clusterId] ?? -1) >= score) return;
    final prefs = await SharedPreferences.getInstance();
    await prefs.setInt(_key(arg, clusterId), score);
    state = AsyncData({...current, clusterId: score});
  }
}

/// A cluster counts as read once its practice reaches this score.
const scriptPassScore = 80;
