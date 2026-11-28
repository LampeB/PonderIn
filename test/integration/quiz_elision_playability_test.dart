import 'package:audioplayers/audioplayers.dart' show PlayerState;
import 'package:drift/native.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:vocab_kr/core/errors/failure.dart';
import 'package:vocab_kr/data/datasources/local/app_database.dart';
import 'package:vocab_kr/domain/entities/app_user.dart';
import 'package:vocab_kr/domain/usecases/quiz/get_due_cards_usecase.dart';
import 'package:vocab_kr/presentation/providers/audio/audio_provider.dart';
import 'package:vocab_kr/presentation/providers/auth/auth_provider.dart';
import 'package:vocab_kr/presentation/providers/lists/vocabulary_provider.dart';
import 'package:vocab_kr/presentation/providers/quiz/quiz_availability_provider.dart';
import 'package:vocab_kr/presentation/providers/quiz/quiz_provider.dart';
import 'package:vocab_kr/services/audio/audio_player_service.dart';

import '../helpers/fake_remote.dart';
import '../helpers/pump_screen.dart';

class _SilentAudio implements AudioPlayerService {
  @override
  Future<void> warmUp(String langCode) async {}
  @override
  Future<void> prefetch(
    String text,
    String langCode, {
    String? audioPath,
  }) async {}
  @override
  Future<void> speak(
    String text,
    String langCode, {
    String? audioPath,
    bool requirePlayback = false,
    bool Function()? keepGoing,
  }) async {}
  @override
  Future<void> stop() async {}
  @override
  Future<void> retryDisposal() async {}
  @override
  Future<PlayerState> get state async => PlayerState.stopped;
  @override
  bool get isSpeaking => false;
  @override
  void dispose() {}
}

void main() {
  setUpAll(initTestLocalization);

  for (final voice in [false, true]) {
    test(
      'literal French elision counts, loads and grades distinctly, voice=$voice',
      () async {
        SharedPreferences.setMockInitialValues({});
        final db = AppDatabase.forTesting(NativeDatabase.memory());
        final container = ProviderContainer(
          overrides: [
            appDatabaseProvider.overrideWithValue(db),
            vocabularyRemoteProvider.overrideWithValue(FakeRemote()),
            currentUserProvider.overrideWithValue(
              AppUser(
                id: 'u',
                email: '',
                username: 'u',
                createdAt: DateTime(2026),
              ),
            ),
            audioPlayerServiceProvider.overrideWithValue(_SilentAudio()),
          ],
        );
        try {
          final repo = container.read(vocabularyRepositoryProvider);
          final list = (await repo.createList(
            name: 'Élisions',
            langA: 'ko',
            langB: 'fr',
          )).valueOrNull!;
          await repo.addConceptWithVariants(
            listId: list.id,
            wordA: '관사',
            wordB: 'l’',
            langA: 'ko',
            langB: 'fr',
          );
          final count = quizAvailabilityProvider((
            pair: ('ko', 'fr'),
            source: QuizSource.list,
            direction: QuizDirectionChoice.frToKo,
            listId: list.id,
          ));
          final counter = container.listen(count, (_, _) {});
          final quiz = quizProvider(Object());
          final session = container.listen(quiz, (_, _) {});
          final notifier = container.read(quiz.notifier);
          final args = QuizArgs(
            source: QuizSource.list,
            distinctCardsOnly: true,
            listId: list.id,
            langA: 'ko',
            langB: 'fr',
            cardLimit: 20,
            mode: voice ? QuizMode.voice : QuizMode.typing,
            direction: QuizDirectionChoice.frToKo,
          );
          expect(await container.read(count.future), 1);
          await notifier.loadCards(args);
          expect(session.read().cards, hasLength(1));
          expect(session.read().currentCard!.answerWords, contains('l’'));
          if (voice) {
            notifier.submitVoiceAnswer('d’', isDrivingMode: true);
          } else {
            notifier.submitTextAnswer('d’');
          }
          expect(session.read().answerState, QuizAnswerState.incorrect);
          final wrong = await db
              .select(db.reviewEventsTable)
              .watch()
              .firstWhere((rows) => rows.length == 1);
          expect(wrong.single.correct, isFalse);
          final progress = await db
              .select(db.variantProgressTable)
              .watch()
              .firstWhere((rows) => rows.isNotEmpty);
          expect(progress.single.timesCorrect, 0);
          await notifier.loadCards(args);
          if (voice) {
            notifier.submitVoiceAnswer("l'", isDrivingMode: true);
          } else {
            notifier.submitTextAnswer("l'");
          }
          expect(session.read().answerState, QuizAnswerState.correct);
          final events = await db
              .select(db.reviewEventsTable)
              .watch()
              .firstWhere((rows) => rows.length == 2);
          expect(events.where((row) => row.correct), hasLength(1));
          await db
              .select(db.variantProgressTable)
              .watch()
              .firstWhere((rows) => rows.single.timesCorrect == 1);
          session.close();
          counter.close();
        } finally {
          container.dispose();
          await db.close();
        }
      },
    );
  }
}
