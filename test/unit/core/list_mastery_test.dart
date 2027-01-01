// Layer U — The words a prerequisite list still needs, as the unlock counts.
import 'package:flutter_test/flutter_test.dart';
import 'package:ponderin/core/utils/list_mastery.dart';

void main() {
  test('the words needed are the fewest that open the lesson', () {
    for (var total = 1; total <= 300; total++) {
      PrerequisiteProgress known(int words) =>
          PrerequisiteProgress(known: words, total: total);
      final needed = known(0).needed(kPrerequisiteUnlockThreshold);
      expect(arePrerequisitesKnown([known(needed)]), isTrue);
      expect(arePrerequisitesKnown([known(needed - 1)]), isFalse);
      final inEach = known(0).needed(kPrerequisiteListMinimum);
      expect(inEach / total, greaterThanOrEqualTo(kPrerequisiteListMinimum));
      expect((inEach - 1) / total, lessThan(kPrerequisiteListMinimum));
    }
    expect(const PrerequisiteProgress(known: 0, total: 0).needed(.8), 0);
  });
}
