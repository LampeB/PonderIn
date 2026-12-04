import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:unorm_dart/unorm_dart.dart' as unorm;
import 'package:vocab_kr/core/script/hangul_syllables.dart';
import 'package:vocab_kr/domain/entities/script_course.dart';

/// Content gate of the Niveau 0 hangul course (assets/seed/script/ko.json).
void main() {
  final course = ScriptCourse.fromJson(
    jsonDecode(File('assets/seed/script/ko.json').readAsStringSync())
        as Map<String, dynamic>,
  );

  test('clusters are unique and readable in fr and en', () {
    expect(course.clusters, isNotEmpty);
    final ids = {for (final c in course.clusters) c.id};
    expect(ids, hasLength(course.clusters.length));
    for (final c in course.clusters) {
      for (final locale in ['fr', 'en']) {
        expect(c.titles[locale]?.trim(), isNotEmpty, reason: c.id);
        expect(c.intros[locale]?.trim(), isNotEmpty, reason: c.id);
      }
      expect(c.letters, isNotEmpty, reason: c.id);
      for (final w in c.words) {
        for (final locale in ['fr', 'en']) {
          expect(w.meanings[locale]?.trim(), isNotEmpty, reason: w.glyph);
        }
      }
    }
  });

  test('syllables romanise as the Revised Romanization says', () {
    for (final c in course.clusters) {
      for (final s in c.syllables) {
        expect(HangulSyllables.isSyllable(s.glyph), isTrue, reason: s.glyph);
        expect(
          s.romanization,
          HangulSyllables.romanize(s.glyph),
          reason: s.glyph,
        );
      }
    }
  });

  test('a cluster only uses letters taught so far (ㅇ is silent at first)', () {
    final known = <String>{'ㅇ'};
    for (final c in course.clusters) {
      known.addAll(c.letters.map((l) => l.glyph));
      for (final item in [...c.syllables, ...c.words]) {
        for (final syllable in item.glyph.split('')) {
          expect(
            HangulSyllables.isSyllable(syllable),
            isTrue,
            reason: item.glyph,
          );
          for (final letter in HangulSyllables.letters(syllable)) {
            expect(known, contains(letter), reason: '${c.id} ${item.glyph}');
          }
        }
      }
    }
  });

  test('glyphs and romanizations are unique and NFC within a cluster', () {
    for (final c in course.clusters) {
      for (final items in [c.letters, c.syllables, c.words]) {
        final glyphs = items.map((i) => i.glyph).toList();
        expect(glyphs.toSet(), hasLength(glyphs.length), reason: c.id);
        final rr = items.map((i) => i.romanization).toList();
        expect(rr.toSet(), hasLength(rr.length), reason: c.id);
        for (final i in items) {
          expect(unorm.nfc(i.glyph), i.glyph);
          expect(i.romanization.trim(), isNotEmpty);
        }
      }
    }
  });
}
