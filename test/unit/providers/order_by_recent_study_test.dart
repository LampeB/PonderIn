// HOME-07: « Reprendre » takes the list studied last; lists never studied
// keep the repository order (last edited first) after them.
import 'package:flutter_test/flutter_test.dart';
import 'package:vocab_kr/presentation/providers/quiz/quiz_history_provider.dart';

void main() {
  List<String> order(List<String>? recent) =>
      orderByRecentStudy(['a', 'b', 'c'], (id) => id, recent);

  test('studied lists come first, in the order of their latest session', () {
    expect(order(['c']), ['c', 'a', 'b']);
    expect(order(['b', 'c']), ['b', 'c', 'a']);
  });

  test('without study of these lists the repository order is kept', () {
    expect(order(null), ['a', 'b', 'c']);
    expect(order(const []), ['a', 'b', 'c']);
    // Only lists of another pair were studied.
    expect(order(['x', 'y']), ['a', 'b', 'c']);
  });
}
