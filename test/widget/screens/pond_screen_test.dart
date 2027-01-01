// The Pond (docs/design/charte-etang.md): a leaf per word of the pair or per
// grammar rule, its state told without its colour, and the card that names the
// leaf touched last.
import 'dart:async';
import 'dart:ui' show PictureRecorder;

import 'package:easy_localization/easy_localization.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:ponderin/core/theme/pond_palette.dart';
import 'package:ponderin/core/widget_keys.dart';
import 'package:ponderin/data/datasources/local/daos/progress_dao.dart';
import 'package:ponderin/domain/entities/grammar_rule.dart';
import 'package:ponderin/presentation/providers/grammar/grammar_provider.dart';
import 'package:ponderin/presentation/providers/lists/vocabulary_provider.dart';
import 'package:ponderin/presentation/screens/pond/pond_pads.dart';
import 'package:ponderin/presentation/screens/pond/pond_screen.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../../helpers/cut_texts.dart';
import '../../helpers/interface_language.dart';
import '../../helpers/pump_screen.dart';

PondWord _word(
  String base,
  String target, {
  bool known = false,
  DateTime? next,
  String listId = 'animals',
  String listName = 'Animaux',
}) => (
  id: base,
  listId: listId,
  listName: listName,
  base: base,
  target: target,
  known: known,
  nextReview: next,
);

RuleStatus _rule(String title, RuleAvailability availability) => RuleStatus(
  rule: GrammarRule(
    id: title,
    titles: {'fr': title},
    descriptions: const {'fr': ''},
    explanations: const {'fr': ''},
    workedExamples: const [],
    prerequisiteLists: const [],
    appliesToCategories: const [],
    minKnownWords: const {},
    mechanics: const ParticleMechanics(variants: []),
    testVectors: const [],
  ),
  availability: availability,
  missingLists: const [],
  enoughWords: true,
  correct: 0,
);

void main() {
  setUpAll(initTestLocalization);
  setUp(() => SharedPreferences.setMockInitialValues({}));

  Finder byKey(String key) => find.byKey(ValueKey(key));
  Finder pad(String id) => byKey(WidgetKeys.pondPad(id));
  Finder onCard(String text) => find.descendant(
    of: byKey(WidgetKeys.pondInfo),
    matching: find.text(text, findRichText: true),
  );

  final now = DateTime.now();
  DateTime inDays(int days) => DateTime(now.year, now.month, now.day + days);
  late final words = [
    _word('chat', '고양이', known: true, next: inDays(9)),
    _word('chien', '개'),
    _word('oiseau', '새', known: true, next: inDays(1)),
    _word('cheval', '말', known: true, next: inDays(-2)),
  ];
  final rules = [
    _rule('La particule de thème', RuleAvailability.mastered),
    _rule('Le présent poli', RuleAvailability.unlocked),
    _rule('Les particules de lieu', RuleAvailability.locked),
  ];

  Future<void> open(
    WidgetTester tester, {
    Stream<List<PondWord>> Function()? read,
    Future<List<RuleStatus>> Function()? readRules,
    Override? ruleStatuses,
    ThemeMode themeMode = ThemeMode.light,
  }) => pumpScreen(
    tester,
    screen: const PondScreen(),
    themeMode: themeMode,
    overrides: [
      pondWordsProvider.overrideWith(
        (ref, pair) => read?.call() ?? Stream.value(words),
      ),
      ruleStatuses ??
          ruleStatusesProvider.overrideWith(
            (ref, lang) => readRules?.call() ?? Future.value(rules),
          ),
    ],
    routes: [
      GoRoute(
        path: '/lists',
        builder: (_, _) =>
            const Scaffold(key: ValueKey(WidgetKeys.screenLists)),
      ),
    ],
  );

  testWidgets('one leaf per word, with the figures of both states', (
    tester,
  ) async {
    await open(tester);
    expect(find.byType(PondPad), findsNWidgets(4));
    expect(find.text('Connus : 3'), findsOneWidget);
    expect(find.text('À étudier : 1'), findsOneWidget);
    expect(find.text('FR → KO'), findsOneWidget);
  });

  testWidgets(
    'the leaves of each list lie under its name and its known words',
    (tester) async {
      final semantics = tester.ensureSemantics();
      // Two lists can have the same name.
      await open(
        tester,
        read: () => Stream.value([
          ...words,
          _word('pain', '빵', listId: 'a', listName: 'Au marché', known: true),
          _word('eau', '물', listId: 'a', listName: 'Au marché'),
          _word('lait', '우유', listId: 'b', listName: 'Au marché'),
        ]),
      );
      final names = find.textContaining(RegExp(r'^(Animaux|Au marché)$'));
      expect(
        [for (final text in tester.widgetList<Text>(names)) text.data],
        ['Animaux', 'Au marché', 'Au marché'],
      );
      for (final (i, (said, leaves)) in [
        ('Animaux\n3 connus sur 4', ['chat', 'chien', 'oiseau', 'cheval']),
        ('Au marché\n1 connu sur 2', ['pain', 'eau']),
        ('Au marché\n0 connus sur 1', ['lait']),
      ].indexed) {
        expect(
          tester.getSemantics(names.at(i)),
          isSemantics(label: said, isHeader: true),
        );
        final next = i == 2
            ? double.infinity
            : tester.getRect(names.at(i + 1)).top;
        for (final leaf in leaves) {
          final rect = tester.getRect(pad(leaf));
          expect(rect.top, greaterThan(tester.getRect(names.at(i)).bottom));
          expect(rect.bottom, lessThan(next), reason: leaf);
        }
      }
      semantics.dispose();
    },
  );

  testWidgets('each pond says what a leaf is and when it turns green', (
    tester,
  ) async {
    await open(tester);
    expect(
      find.text(
        'Une feuille = un mot. Elle devient verte quand tu le connais.',
      ),
      findsOneWidget,
    );
    await tester.tap(byKey(WidgetKeys.pondRules));
    await tester.pumpAndSettle();
    expect(
      find.text(
        'Une feuille = une règle. Elle devient verte quand tu as appris sa '
        'leçon.',
      ),
      findsOneWidget,
    );
  });

  testWidgets('touching a leaf names its word, its state, its next review and '
      'its list', (tester) async {
    await open(tester);
    expect(onCard('pond.touch_word'.tr()), findsOneWidget);
    for (final (id, texts) in [
      ('chat', ['고양이', 'chat', 'Connu, prochaine révision dans 9 jours']),
      ('chien', ['개', 'chien', 'À étudier']),
      ('oiseau', ['새', 'Connu, prochaine révision demain']),
      ('cheval', ['말', 'Connu, à revoir aujourd’hui']),
    ]) {
      await tester.tap(pad(id));
      await tester.pumpAndSettle();
      for (final text in [...texts, 'Animaux']) {
        expect(onCard(text), findsOneWidget, reason: '$id: $text');
      }
    }
    expect(onCard('chat'), findsNothing);
  });

  testWidgets('the grammar pond has one leaf per rule and names it', (
    tester,
  ) async {
    await open(tester);
    await tester.tap(byKey(WidgetKeys.pondRules));
    await tester.pumpAndSettle();
    expect(find.text('L’étang de la grammaire'), findsOneWidget);
    expect(find.byType(PondPad), findsNWidgets(3));
    expect(find.text('Connues : 1'), findsOneWidget);
    expect(find.text('À étudier : 2'), findsOneWidget);

    await tester.tap(pad('Le présent poli'));
    await tester.pumpAndSettle();
    expect(onCard('Le présent poli'), findsOneWidget);
    expect(onCard('Leçon 2 du niveau 1'), findsOneWidget);
    expect(onCard('À étudier'), findsOneWidget);

    // Each pond keeps the leaf touched last.
    await tester.tap(byKey(WidgetKeys.pondWords));
    await tester.pumpAndSettle();
    expect(onCard('pond.touch_word'.tr()), findsOneWidget);
    await tester.tap(byKey(WidgetKeys.pondRules));
    await tester.pumpAndSettle();
    expect(onCard('Le présent poli'), findsOneWidget);
  });

  testWidgets('in Korean, a rule to study is not called a word', (
    tester,
  ) async {
    final korean = interfaceTranslations('ko');
    loadTestLocalization('ko', korean);
    addTearDown(initTestLocalization);
    await open(tester);
    await tester.tap(byKey(WidgetKeys.pondRules));
    await tester.pumpAndSettle();
    await tester.tap(pad('Le présent poli'));
    await tester.pumpAndSettle();
    expect(onCard('공부할 문법'), findsOneWidget);
    expect(find.textContaining(korean['pond.words']!), findsOneWidget);
  });

  testWidgets('the leaves stay in place while the rules are read again', (
    tester,
  ) async {
    final progress = StateProvider((ref) => 0);
    final again = Completer<List<RuleStatus>>();
    await open(
      tester,
      ruleStatuses: ruleStatusesProvider.overrideWith(
        (ref, lang) =>
            ref.watch(progress) == 0 ? Future.value(rules) : again.future,
      ),
    );
    await tester.tap(byKey(WidgetKeys.pondRules));
    await tester.pumpAndSettle();
    ProviderScope.containerOf(
      tester.element(find.byType(PondScreen)),
    ).read(progress.notifier).state++;
    await tester.pump();
    await tester.pump();
    expect(find.byType(PondPad), findsNWidgets(3));
    again.complete(rules.sublist(0, 2));
    await tester.pumpAndSettle();
    expect(find.byType(PondPad), findsNWidgets(2));
  });

  testWidgets('the state of a leaf is told by a screen reader', (tester) async {
    final semantics = tester.ensureSemantics();
    await open(tester);
    // The card says its text itself: a screen reader announces a live region
    // when its own label changes.
    for (final (id, said) in [
      (null, 'pond.touch_word'.tr()),
      ('chat', '고양이, chat. Connu, prochaine révision dans 9 jours. Animaux'),
      ('chien', '개, chien. À étudier. Animaux'),
    ]) {
      if (id != null) await tester.tap(pad(id));
      await tester.pumpAndSettle();
      expect(
        tester.getSemantics(
          find
              .descendant(
                of: byKey(WidgetKeys.pondInfo),
                matching: find.byType(Semantics),
              )
              .first,
        ),
        isSemantics(isLiveRegion: true, label: said),
      );
    }
    for (final (id, label) in [
      ('chat', '고양이, chat. Connu, prochaine révision dans 9 jours'),
      ('chien', '개, chien. À étudier'),
    ]) {
      expect(
        tester.getSemantics(pad(id)),
        isSemantics(
          label: label,
          isButton: true,
          hasTapAction: true,
          isFocusable: true,
          isSelected: id == 'chien',
        ),
      );
    }

    // On the screen, the painter is given the state of the word.
    for (final (id, known) in [('chat', true), ('chien', false)]) {
      expect(
        find.descendant(
          of: pad(id),
          matching: find.byWidgetPredicate(
            (w) =>
                w is CustomPaint &&
                w.painter is PadPainter &&
                (w.painter! as PadPainter).known == known,
          ),
        ),
        findsOneWidget,
      );
    }
    semantics.dispose();
  });

  /// The colours in the middle of a leaf drawn alone, [reach] pixels around.
  Future<Set<int>> middle(
    PadKind kind,
    bool known, {
    required int reach,
  }) async {
    const size = 100;
    final recorder = PictureRecorder();
    PadPainter(
      kind: kind,
      known: known,
      palette: PondPalette.light,
    ).paint(Canvas(recorder), const Size(size + .0, size + .0));
    final image = await recorder.endRecording().toImage(size, size);
    final bytes = (await image.toByteData())!;
    image.dispose();
    return {
      for (var y = size ~/ 2 - reach; y < size ~/ 2 + reach; y++)
        for (var x = size ~/ 2 - reach; x < size ~/ 2 + reach; x++)
          bytes.getUint32((y * size + x) * 4) >> 8,
    };
  }

  final ink = PondPalette.ink.toARGB32() & 0xFFFFFF;

  testWidgets('without its colour, a known word still has its tick', (
    tester,
  ) async {
    await tester.runAsync(() async {
      expect(await middle(PadKind.word, true, reach: 20), contains(ink));
      expect(await middle(PadKind.word, false, reach: 20), hasLength(1));
    });
  });

  testWidgets('without its colour, a known rule still has its open lotus', (
    tester,
  ) async {
    await tester.runAsync(() async {
      // The dark heart of the flower, or the plain petal of the bud.
      final lotus = PondPalette.lotus.toARGB32() & 0xFFFFFF;
      expect(await middle(PadKind.rule, true, reach: 2), {ink});
      expect(await middle(PadKind.rule, false, reach: 2), {lotus});
    });
  });

  testWidgets('every leaf is reached and touched with the keyboard', (
    tester,
  ) async {
    await open(tester);
    Future<void> press(LogicalKeyboardKey key) async {
      await tester.sendKeyEvent(key);
      await tester.pumpAndSettle();
    }

    // The two ponds, then the leaves.
    for (var i = 0; i < 2; i++) {
      await press(LogicalKeyboardKey.tab);
    }
    for (final word in words) {
      await press(LogicalKeyboardKey.tab);
      await press(LogicalKeyboardKey.enter);
      expect(onCard(word.base!), findsOneWidget);
    }
  });

  testWidgets('while it is read for the first time, the pond says so', (
    tester,
  ) async {
    final reading = StreamController<List<PondWord>>();
    addTearDown(reading.close);
    await open(tester, read: () => reading.stream);
    expect(find.text('pond.loading'.tr()), findsOneWidget);
    expect(byKey(WidgetKeys.pondRetry), findsNothing);
    reading.add(words);
    await tester.pumpAndSettle();
    expect(find.byType(PondPad), findsNWidgets(4));
  });

  testWidgets('without a word, the pond says so and opens the lists', (
    tester,
  ) async {
    await open(tester, read: () => Stream.value(const []));
    expect(find.text('pond.empty'.tr()), findsOneWidget);
    expect(byKey(WidgetKeys.pondInfo), findsNothing);
    await tester.tap(byKey(WidgetKeys.pondLists));
    await tester.pumpAndSettle();
    expect(byKey(WidgetKeys.screenLists), findsOneWidget);
  });

  testWidgets('a language without lessons says so in the grammar pond', (
    tester,
  ) async {
    await open(tester, readRules: () async => const []);
    await tester.tap(byKey(WidgetKeys.pondRules));
    await tester.pumpAndSettle();
    expect(find.text('grammar.no_curriculum'.tr()), findsOneWidget);
    expect(byKey(WidgetKeys.pondLists), findsNothing);
  });

  testWidgets('a pond that cannot be read says so and is read again', (
    tester,
  ) async {
    var failing = true;
    await open(
      tester,
      read: () => failing ? Stream.error('disk') : Stream.value(words),
      readRules: () async => failing ? throw StateError('disk') : rules,
    );
    for (final (kind, leaves) in [
      (WidgetKeys.pondWords, 4),
      (WidgetKeys.pondRules, 3),
    ]) {
      failing = true;
      await tester.tap(byKey(kind));
      await tester.pumpAndSettle();
      expect(find.text('pond.error'.tr()), findsOneWidget);
      failing = false;
      await tester.tap(byKey(WidgetKeys.pondRetry));
      await tester.pumpAndSettle();
      expect(find.byType(PondPad), findsNWidgets(leaves));
    }
  });

  testWidgets('on a small phone with text twice as large, nothing is cut and '
      'the leaf touched stays in view', (tester) async {
    final many = [
      for (var i = 0; i < 40; i++)
        _word('anniversaire $i', '생일 축하합니다', known: true, next: inDays(12)),
    ];
    tester.platformDispatcher.textScaleFactorTestValue = 2;
    addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
    await open(tester, read: () => Stream.value(many));
    tester.view.physicalSize = const Size(320, 496);
    tester.view.devicePixelRatio = 1;
    await tester.pumpAndSettle();
    final screen = byKey(WidgetKeys.screenPond);
    for (final kind in [WidgetKeys.pondWords, WidgetKeys.pondRules]) {
      await tester.ensureVisible(byKey(kind));
      await tester.pumpAndSettle();
      await tester.tap(byKey(kind));
      await tester.pumpAndSettle();
      expect(cutTexts(screen), isEmpty);
      // Down to the leaves, under the title and the figures.
      await tester.drag(find.byType(CustomScrollView), const Offset(0, -500));
      await tester.pumpAndSettle();
      final page = tester.getRect(find.byType(CustomScrollView));
      // The last leaf in view, where the card grows.
      final last = find.byType(PondPad).hitTestable().last;
      final id = tester.widget<PondPad>(last).key!;
      expect(tester.getSize(last).shortestSide, greaterThanOrEqualTo(48));
      await tester.tap(last);
      await tester.pumpAndSettle();
      expect(cutTexts(screen), isEmpty);
      final shown = tester.getRect(find.byType(CustomScrollView));
      expect(shown.height, lessThan(page.height));
      expect(
        tester.getRect(find.byKey(id)).bottom,
        lessThanOrEqualTo(shown.bottom + .1),
      );
      await tester.drag(find.byType(CustomScrollView), const Offset(0, 2000));
      await tester.pumpAndSettle();
    }
    expect(tester.takeException(), isNull);
  });
}
