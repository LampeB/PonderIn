import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:ponderin/domain/usecases/quiz/get_due_cards_usecase.dart'
    show QuizSource;
import 'package:ponderin/presentation/providers/quiz/quiz_provider.dart';
import 'package:ponderin/presentation/providers/quiz/session_choices_provider.dart';

/// The last choices made for a vocabulary session, kept on the phone
/// (HOME-19, SET-12).
void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  const pair = ('fr', 'ko');
  const other = ('en', 'ko');

  /// A new container reads the phone again, as a relaunch does.
  ProviderContainer launch() {
    final container = ProviderContainer();
    addTearDown(container.dispose);
    return container;
  }

  Future<SessionChoices> read(ProviderContainer container) =>
      container.read(sessionChoicesProvider.future);

  test('the first launch proposes cards, both directions and the short '
      'session', () async {
    SharedPreferences.setMockInitialValues({});
    final choices = await read(launch());
    expect(choices.mode, QuizMode.flashcard);
    expect(choices.direction, QuizDirectionChoice.both);
    expect(choices.count, 20);
    expect(choices.sourceFor(pair), isNull);
  });

  test('the last mode is still there after a relaunch', () async {
    SharedPreferences.setMockInitialValues({});
    final first = launch();
    await first
        .read(sessionChoicesProvider.notifier)
        .rememberMode(QuizMode.handsFree);
    expect((await read(first)).mode, QuizMode.handsFree);
    expect((await read(launch())).mode, QuizMode.handsFree);
  });

  test('every choice of a prepared session is still there after a relaunch, '
      'the list for its own languages only', () async {
    SharedPreferences.setMockInitialValues({});
    await launch()
        .read(sessionChoicesProvider.notifier)
        .remember(
          const QuizArgs(
            listId: 'animals',
            mode: QuizMode.typing,
            direction: QuizDirectionChoice.koToFr,
            cardLimit: 50,
          ),
          count: 50,
        );
    final choices = await read(launch());
    expect(choices.mode, QuizMode.typing);
    expect(choices.direction, QuizDirectionChoice.koToFr);
    expect(choices.count, 50);
    expect(choices.sourceFor(pair), (
      source: QuizSource.list,
      listId: 'animals',
    ));
    expect(choices.sourceFor(other), isNull);
  });

  test('a new mode keeps the other choices', () async {
    SharedPreferences.setMockInitialValues({});
    final notifier = launch().read(sessionChoicesProvider.notifier);
    await notifier.remember(
      const QuizArgs(
        source: QuizSource.inProgress,
        mode: QuizMode.typing,
        direction: QuizDirectionChoice.frToKo,
        cardLimit: 3,
      ),
      count: 100,
    );
    await notifier.rememberMode(QuizMode.voice);
    final choices = await read(launch());
    expect(choices.mode, QuizMode.voice);
    expect(choices.direction, QuizDirectionChoice.frToKo);
    expect(choices.count, 100);
    expect(choices.sourceFor(pair), (
      source: QuizSource.inProgress,
      listId: null,
    ));
  });

  for (final (name, saved) in [
    ('text that is not JSON', 'broken'),
    ('JSON of another shape', '[1, 2]'),
    (
      'values this version does not know',
      '{"mode":"telepathy","direction":"up","count":-4,"sources":[]}',
    ),
  ]) {
    test('$name gives the first choices back', () async {
      SharedPreferences.setMockInitialValues({'session_choices': saved});
      final choices = await read(launch());
      expect(choices.mode, QuizMode.flashcard);
      expect(choices.direction, QuizDirectionChoice.both);
      expect(choices.count, 20);
      expect(choices.sourceFor(pair), isNull);
    });
  }
}
