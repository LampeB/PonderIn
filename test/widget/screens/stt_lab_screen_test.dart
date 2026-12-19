import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:ponderin/domain/entities/vocabulary_list.dart';
import 'package:ponderin/presentation/providers/auth/auth_provider.dart';
import 'package:ponderin/presentation/providers/lists/vocabulary_provider.dart';
import 'package:ponderin/presentation/screens/settings/stt_lab_screen.dart';

void main() {
  final list = VocabularyList(
    id: 'list-1',
    ownerId: 'user-1',
    name: 'Nourriture',
    createdAt: DateTime(2026),
    updatedAt: DateTime(2026),
  );

  Future<void> pump(WidgetTester tester, {required bool accounts}) async {
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          accountsEnabledProvider.overrideWithValue(accounts),
          myListsProvider.overrideWith((ref) => Stream.value([list])),
          listWordsProvider.overrideWith((ref, _) => Stream.value(const [])),
        ],
        child: const MaterialApp(home: SttLabScreen()),
      ),
    );
    await tester.pumpAndSettle();
  }

  testWidgets('a V1 diagnostic build offers no cloud benchmark (V1-05)', (
    tester,
  ) async {
    await pump(tester, accounts: false);
    expect(find.textContaining('Analyser Whisper'), findsOneWidget);
    expect(find.textContaining('Analyser OpenAI'), findsNothing);
    expect(find.textContaining('Analyser ElevenLabs'), findsNothing);
  });

  testWidgets('cloud benchmarks come back with accounts', (tester) async {
    await pump(tester, accounts: true);
    expect(find.textContaining('Analyser OpenAI'), findsOneWidget);
    expect(find.textContaining('Analyser ElevenLabs'), findsOneWidget);
  });
}
