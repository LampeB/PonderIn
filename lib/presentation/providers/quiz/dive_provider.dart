import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/errors/failure.dart';
import '../../../data/datasources/local/app_database.dart';
import '../../../domain/entities/dive_word.dart';
import '../../../domain/entities/variant_progress.dart';
import '../lists/vocabulary_provider.dart';
import '../notifications/notification_provider.dart'
    show notificationClockProvider;
import '../profile/local_profile_provider.dart';
import 'quiz_provider.dart';
import 'session_assembly.dart';
import 'session_choices_provider.dart' show SessionSource;

/// Which words to dive into, in a language pair: the other language, then the
/// studied one. Compared by identity: each opening reads the words afresh.
class DiveArgs {
  const DiveArgs.words(List<String> this.conceptIds, {required this.pair})
    : source = null,
      cards = 0;

  /// The words that a session of [cards] on [source] would ask in both
  /// directions.
  const DiveArgs.session(
    SessionSource this.source, {
    required this.cards,
    required this.pair,
  }) : conceptIds = null;

  final List<String>? conceptIds;
  final SessionSource? source;
  final int cards;
  final (String, String) pair;
}

/// How far back the mistakes of a word are counted.
const diveTrail = Duration(days: 7);

/// Reads only: a dive changes neither the grades nor the review dates.
final diveProvider = FutureProvider.autoDispose
    .family<List<DiveWord>, DiveArgs>((ref, args) async {
      final userId = ref.watch(localOwnerIdProvider) ?? '';
      final conceptDao = ref.watch(conceptDaoProvider);
      final declared = ref.watch(declaredAnswersProvider);
      final getDueCards = ref.watch(getDueCardsUseCaseProvider);
      final reviewEvents = ref.watch(appDatabaseProvider).reviewEventDao;
      final since = ref.watch(notificationClockProvider)().subtract(diveTrail);
      final (langA, langB) = args.pair;

      // One entry per card, or per word when they are named.
      final List<String> conceptIds;
      if (args.source case final source?) {
        Future<List<VariantProgress>> cards(QuizDirection direction) async {
          final result = await getDueCards(
            userId: userId,
            listId: source.listId,
            source: source.source,
            direction: direction,
            langA: langA,
            langB: langB,
            limit: args.cards,
            includeScheduled: true,
          );
          if (result.exceptionOrNull case final error?) throw error;
          return result.valueOrNull!;
        }

        final forward = QuizDirection(questionLang: langA, answerLang: langB);
        final asked = interleaveAndCap(
          await cards(forward),
          await cards(forward.reversed),
          args.cards * 2,
        );
        final conceptOf = {
          for (final variant in await conceptDao.getVariantsByIds([
            for (final card in asked) card.variantId,
          ]))
            variant.id: variant.conceptId,
        };
        conceptIds = [
          for (final id in {for (final card in asked) card.variantId})
            ?conceptOf[id],
        ];
      } else {
        conceptIds = args.conceptIds!;
      }

      final ids = conceptIds.toSet().toList();
      final concepts = {
        for (final concept in await conceptDao.getConceptsByIds(ids))
          concept.id: concept,
      };
      Future<Map<String, List<WordVariantsTableData>>> variants(
        String lang,
      ) async {
        final byConcept = <String, List<WordVariantsTableData>>{};
        for (final row in await conceptDao.getVariantsByConceptIds(ids, lang)) {
          if (row.word.trim().isEmpty) continue;
          final words = byConcept[row.conceptId] ??= [];
          row.isPrimary ? words.insert(0, row) : words.add(row);
        }
        return byConcept;
      }

      final bases = await variants(langA);
      final targets = await variants(langB);
      // As in a session, a word without one of its sides is left out.
      bool whole(String id) =>
          concepts.containsKey(id) &&
          bases.containsKey(id) &&
          targets.containsKey(id);
      final playable = conceptIds.where(whole);
      final shown = (args.source == null ? playable : playable.take(args.cards))
          .toSet();

      final conceptOf = {
        for (final id in shown)
          for (final variant in [...bases[id]!, ...targets[id]!])
            variant.id: id,
      };
      final asked = <String, int>{};
      final missed = <String, int>{};
      for (final event in await reviewEvents.getSince(
        since,
        userId: userId,
        variantIds: conceptOf.keys,
      )) {
        final id = conceptOf[event.variantId]!;
        asked[id] = (asked[id] ?? 0) + 1;
        if (!event.correct) missed[id] = (missed[id] ?? 0) + 1;
      }

      String? text(String? value) =>
          value == null || value.trim().isEmpty ? null : value.trim();
      return [
        for (final id in shown)
          DiveWord(
            id: id,
            target: targets[id]!.map((variant) => variant.word).join(' / '),
            base: bases[id]!.map((variant) => variant.word).join(' / '),
            acceptedAnswers: [
              for (final variant in targets[id]!) variant.word,
              for (final variant in targets[id]!)
                ...await declared.forWord(
                  seedId: concepts[id]!.seedId,
                  lang: langB,
                  word: variant.word,
                ),
            ],
            audioPath: targets[id]!.first.audioPath,
            note: text(concepts[id]!.notes),
            example: text(targets[id]!.first.example),
            exampleTranslation: text(bases[id]!.first.example),
            asked: asked[id] ?? 0,
            missed: missed[id] ?? 0,
          ),
      ];
    });
