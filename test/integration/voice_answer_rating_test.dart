// Layer D — The rating stored for a spoken answer. The voice and hands-free
// quizzes grade a heard transcript through QuizNotifier.submitVoiceAnswer;
// this proves, against a real in-memory database, which FSRS rating it
// records. Catalogue: VOICE-02, VOICE-03, HF-08 (docs/tests/behaviours.md).
import 'package:audioplayers/audioplayers.dart' show PlayerState;
import 'package:drift/native.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:vocab_kr/core/errors/failure.dart';
import 'package:vocab_kr/data/datasources/local/app_database.dart';
import 'package:vocab_kr/data/repositories/vocabulary_repository_impl.dart';
import 'package:vocab_kr/domain/entities/app_user.dart';
import 'package:vocab_kr/domain/entities/subscription_type.dart';
import 'package:vocab_kr/domain/repositories/auth_repository.dart';
import 'package:vocab_kr/presentation/providers/audio/audio_provider.dart';
import 'package:vocab_kr/presentation/providers/auth/auth_provider.dart';
import 'package:vocab_kr/presentation/providers/lists/vocabulary_provider.dart';
import 'package:vocab_kr/presentation/providers/notifications/notification_provider.dart';
import 'package:vocab_kr/presentation/providers/quiz/quiz_provider.dart';
import 'package:vocab_kr/services/audio/audio_player_service.dart';
import 'package:vocab_kr/services/notifications/notification_service.dart';

import '../helpers/fake_remote.dart';
import '../helpers/pump_screen.dart' show initTestLocalization;

final _quiz = quizProvider(Object());

class _NoopAudio implements AudioPlayerService {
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
  Future<void> retryDisposal() => stop();
  @override
  Future<void> stop() async {}
  @override
  Future<PlayerState> get state async => PlayerState.stopped;
  @override
  bool get isSpeaking => false;
  @override
  void dispose() {}
}

class _FakeAuthRepo implements AuthRepository {
  @override
  AppUser? get currentUser => null;
  @override
  Future<Result<void>> updateStreak({
    required String userId,
    required DateTime studyDate,
  }) async => const Success(null);
  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

class _FakeAuthNotifier extends AuthNotifier {
  @override
  Future<AppUser?> build() async => null;
  @override
  Future<void> reloadProfile() async {}
}

class _FakeNotifService implements NotificationService {
  @override
  Future<void> cancelStreakWarning() async {}
  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

void main() {
  setUpAll(initTestLocalization);

  late AppDatabase db;
  late ProviderContainer container;
  late String listId;

  setUp(() async {
    SharedPreferences.setMockInitialValues({});
    db = AppDatabase.forTesting(NativeDatabase.memory());
    addTearDown(db.close);
    container = ProviderContainer(
      overrides: [
        appDatabaseProvider.overrideWithValue(db),
        vocabularyRemoteProvider.overrideWithValue(FakeRemote()),
        currentUserProvider.overrideWithValue(
          AppUser(
            id: 'u',
            email: 't@t.fr',
            username: 't',
            subscriptionType: SubscriptionType.free,
            createdAt: DateTime(2026),
          ),
        ),
        audioPlayerServiceProvider.overrideWithValue(_NoopAudio()),
        authRepositoryProvider.overrideWithValue(_FakeAuthRepo()),
        authStateProvider.overrideWith(_FakeAuthNotifier.new),
        notificationServiceProvider.overrideWithValue(_FakeNotifService()),
      ],
    );
    addTearDown(container.dispose);
    final repo = VocabularyRepositoryImpl(
      db.vocabularyListDao,
      db.conceptDao,
      FakeRemote(),
      'u',
      db,
    );
    listId = (await repo.createList(name: 'Animaux')).valueOrNull!.id;
    await repo.addConceptWithVariants(
      listId: listId,
      wordA: 'chat',
      wordB: '고양이',
    );
  });

  for (final mode in [QuizMode.voice, QuizMode.handsFree]) {
    for (final (heard, correct, rating) in [
      ('고양이', true, 'good'),
      ('강아지', false, 'again'),
    ]) {
      test('a ${correct ? 'right' : 'wrong'} spoken answer in ${mode.name} '
          'is stored with the "$rating" rating', () async {
        final sub = container.listen(_quiz, (_, _) {});
        addTearDown(sub.close);
        final notifier = container.read(_quiz.notifier);
        await notifier.loadCards(
          QuizArgs(
            listId: listId,
            mode: mode,
            direction: QuizDirectionChoice.frToKo,
            cardLimit: 1,
          ),
        );
        expect(container.read(_quiz).cards, hasLength(1));

        notifier.submitVoiceAnswer(heard, isDrivingMode: true);
        await pumpEventQueue();

        expect(
          container.read(_quiz).answerState,
          correct ? QuizAnswerState.correct : QuizAnswerState.incorrect,
        );
        final events = await db.reviewEventDao.getByUser('u');
        expect(events.single.mode, mode.name);
        expect(events.single.correct, correct);
        expect(events.single.rating, rating);
      });
    }
  }
}
