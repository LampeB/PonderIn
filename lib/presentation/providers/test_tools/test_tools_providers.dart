import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../services/test_tools/mark_list_known.dart';
import '../lists/vocabulary_provider.dart';
import '../quiz/quiz_provider.dart';

/// Test tools only (docs/test-tools.md).
final markListKnownProvider = Provider<MarkListKnown>(
  (ref) => MarkListKnown(
    ref.watch(vocabularyRepositoryProvider),
    ref.watch(progressRepositoryProvider),
  ),
);
