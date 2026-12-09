"""Tests of tool/check_empty_tests.py, on small Dart files written for each
case, and on the repository itself."""
import importlib.util
import tempfile
import textwrap
import unittest
from pathlib import Path

TOOL = Path(__file__).resolve().parent / 'check_empty_tests.py'
spec = importlib.util.spec_from_file_location('check_empty_tests', TOOL)
checker = importlib.util.module_from_spec(spec)
spec.loader.exec_module(checker)


class CheckEmptyTestsTest(unittest.TestCase):
    def problems(self, *sources):
        with tempfile.TemporaryDirectory() as folder:
            for index, source in enumerate(sources):
                Path(folder, f'case{index}_test.dart').write_text(
                    textwrap.dedent(source), encoding='utf-8')
            return [p.split(': ', 1)[1] for p in checker.check([Path(folder)])]

    def test_an_empty_test_fails(self):
        self.assertEqual(self.problems("""
            void main() {
              test('nothing', () {});
              test('nothing async', () async {});
            }
        """), ['test without any check'] * 2)

    def test_a_test_that_only_runs_code_fails(self):
        self.assertEqual(self.problems("""
            void main() {
              testWidgets('renders', (tester) async {
                await tester.pumpWidget(const App());
              });
            }
        """), ['test without any check'])

    def test_direct_checks_pass(self):
        self.assertEqual(self.problems("""
            void main() {
              test('a', () => expect(add(1, 2), 3));
              test('b', () async { await expectLater(stream, emits(1)); });
              test('c', () { verify(() => repo.save()).called(1); });
              test('d', () { verifyNever(() => repo.save()); });
              test('e', () { if (bad) fail('bad'); });
              test('f', () { expect(() => run(), throwsA(isA<StateError>())); });
              patrolTest('g', ($) async { await $(#ok).waitUntilVisible(); });
            }
        """), [])

    def test_always_true_checks_fail(self):
        self.assertEqual(self.problems("""
            void main() {
              test('a', () => expect(true, true));
              test('b', () { expect(false, isFalse); });
              test('c', () { expect(null, isNull); });
              test('d', () { final x = load(); expect(x, x); });
              test('e', () { expect(user.name, user.name); });
            }
        """), [
            'check always true: expect(true, true)',
            'check always true: expect(false, isFalse)',
            'check always true: expect(null, isNull)',
            'check always true: expect(x, x)',
            'check always true: expect(user.name, user.name)',
        ])

    def test_comparing_two_runs_of_a_call_passes(self):
        self.assertEqual(self.problems("""
            void main() {
              test('stable', () => expect(build('a'), build('a')));
            }
        """), [])

    def test_an_always_true_check_beside_a_real_one_still_fails(self):
        self.assertEqual(self.problems("""
            void main() {
              test('mixed', () { expect(add(1, 1), 2); expect(true, isTrue); });
            }
        """), ['check always true: expect(true, isTrue)'])

    def test_checks_in_strings_and_comments_do_not_count(self):
        self.assertEqual(self.problems("""
            void main() {
              test('expect(1, 1)', () {
                // expect(a, b);
                /* expect(a, /* nested */ b); */
                final s = 'expect(a, b) ${"verify(x)"}';
                final t = r'fail(x)';
                final u = '''
                expect(a, b)
                ''';
              });
            }
        """), ['test without any check'])

    def test_a_helper_that_checks_counts_even_through_other_helpers(self):
        self.assertEqual(self.problems("""
            void main() {
              test('direct', () => expectVerdict(1));
              test('through two', () async { await app.then.scoreIs(3); });
              test('helper without check', () => setUpData());
            }
        """, """
            void expectVerdict(int v) { expect(verdict(), v); }
            class Then {
              Future<void> scoreIs(int s) async => _score(s);
              Future<void> _score(int s) async { await expectLater(score, completion(s)); }
            }
            void setUpData() { db.insert(1); }
        """), ['test without any check'])

    def test_a_wrapper_whose_body_is_a_parameter_is_not_a_test(self):
        self.assertEqual(self.problems("""
            void rule(String name, void Function() body) {
              test(name, body);
              test('$name again', () => body());
            }
            void isolated(String d, Future<void> Function(T) body) {
              patrolTest(d, ($) async { prepare(); await body($); });
            }
            void main() {
              rule('a', () => expect(1, 1 + 0));
              isolatedPatrolTest('b', scenarioId: 'x', ($) async {});
            }
        """), ['test without any check'])

    def test_a_body_given_by_name_is_checked_as_a_call(self):
        self.assertEqual(self.problems("""
            void onlyRunsCode() { seed(); }
            void checks() { expect(load(), 1); }
            void genericChecks<T>() => expect(load(), 1);
            void main() {
              test('seed', onlyRunsCode);
              test('checked', checks);
              test('tear-off', Helpers.checks);
              test('unknown', notDeclaredAnywhere);
              test('generic', genericChecks<int>);
              test('generic tear-off', Helpers.genericChecks<int>);
            }
        """), ['test without any check'] * 2)

    def test_a_check_in_a_local_function_counts_only_when_called(self):
        self.assertEqual(self.problems("""
            void main() {
              test('inert', () { void later() { expect(1, 2); } });
              test('inert closure', () { final later = () { expect(1, 2); }; });
              test('inert arrow', () { final later = () => expect(1, 2); });
              test('called', () { void now() { expect(load(), 2); } now(); });
              test('called closure', () { final now = () => expect(load(), 2); now(); });
            }
        """), ['test without any check'] * 3)

    def test_brackets_do_not_hide_an_always_true_check(self):
        self.assertEqual(self.problems("""
            void main() {
              test('a', () { const x = 1; expect((x), (x)); });
              test('b', () { expect((true), isTrue); });
              test('c', () { expect((load()), (load())); });
            }
        """), ['check always true: expect((x), (x))',
               'check always true: expect((true), isTrue)'])

    def test_helpers_are_read_like_tests(self):
        self.assertEqual(self.problems("""
            void inert() { void never() { expect(load(), 1); } }
            void alwaysTrue() => expect(true, isTrue);
            void main() {
              test('inert helper', inert);
              test('always true helper', alwaysTrue);
            }
        """), ['check always true: expect(true, isTrue)',
               'test without any check'])

    def test_an_always_true_check_fails_even_where_it_never_runs(self):
        self.assertEqual(self.problems("""
            void main() {
              test('x', () { expect(load(), 1); void never() { expect(true, isTrue); } });
            }
        """), ['check always true: expect(true, isTrue)'])

    def test_an_arrow_wrapper_is_not_a_test(self):
        self.assertEqual(self.problems("""
            void rule(String name, void Function() body) => test(name, body);
            void pair(void Function() body) =>
                group('g', () { setUp(init); test('a', () { body(); }); });
            void main() { rule('x', () => expect(load(), 1)); }
        """), [])

    def test_a_function_passed_by_name_counts_as_called(self):
        self.assertEqual(self.problems("""
            void checkCase(int c) { expect(load(c), 1); }
            void seed(int c) { db.insert(c); }
            void main() {
              test('forEach', () { cases.forEach(checkCase); });
              test('local', () { void one(int x) { expect(load(x), 1); } [1].forEach(one); });
              test('tear-down', () { addTearDown(Checks.checkCase); });
              test('no check passed', () { cases.forEach(seed); });
              test('named', () => run(onDone: checkCase));
              test('generic', () { cases.forEach(checkCase<String>); });
            }
        """), ['test without any check'])

    def test_every_way_to_declare_a_function_parameter_makes_a_wrapper(self):
        self.assertEqual(self.problems("""
            typedef Body = void Function();
            typedef void OldBody(int x);
            void a(String name, void body()) { test(name, body); }
            void b(Future<void> body()) => test('b', () => body());
            void c(Body body) { test('c', body); }
            void d(OldBody body) => test('d', () { body(1); });
            void e({required void Function() body}) { test('e', body); }
            void main() { a('x', () => expect(load(), 1)); }
        """), [])

    def test_a_generic_closure_variable_counts_only_when_called(self):
        self.assertEqual(self.problems("""
            void main() {
              test('a', () { final later = <T>(T v) => expect(v, load()); });
              test('b', () { final later = <T>(T v) { expect(v, load()); }; });
              test('c', () { final now = <T>(T v) => expect(v, load()); now(1); });
            }
        """), ['test without any check'] * 2)

    def test_code_in_a_string_interpolation_is_read(self):
        self.assertEqual(self.problems("""
            void checkValue() { expect(load(), 1); }
            void main() {
              test('a', () { print('${checkValue()}'); });
              test('b', () { expect('${next()}', '${next()}'); });
              test('c', () { expect('$x', '$x'); });
            }
        """), ["check always true: expect('$x', '$x')"])

    def test_a_reference_counts_only_as_an_argument_of_a_call(self):
        self.assertEqual(self.problems("""
            void checked<T>() => expect(load(), 1);
            void main() {
              test('function type argument', checked<void Function()>);
              test('bracketed callee', () { expect((f)(), (f)()); });
              test('bracketed, never called', () { final cb = (checked); print(cb); });
              test('record, never called', () { final r = (1, checked); print(r); });
            }
        """), ['test without any check'] * 2)

    def test_a_comma_inside_type_arguments_does_not_split_an_argument(self):
        self.assertEqual(self.problems("""
            void checks<T>() => expect(load(), 1);
            void checkOne<T>(T v) => expect(v, load());
            void main() {
              test('body', checks<Map<String, int>>);
              test('passed', () { cases.forEach(checkOne<Map<String, int>>); });
              test('comparison', () { run(a < b, c > d, checkOne); });
            }
        """), [])

    def test_a_variable_named_like_a_checking_function_is_not_a_check(self):
        self.assertEqual(self.problems("""
            void future() { expect(load(), 1); }
            void main() {
              test('waits', () async {
                final future = director.quiet();
                await future;
                print(future.hashCode);
              });
            }
        """), ['test without any check'])

    def test_a_wrapper_parameter_used_as_data_does_not_hide_the_test(self):
        self.assertEqual(self.problems("""
            void runCase(Input input) { test('x', () { process(input); }); }
            void forward(void Function() body) {
              test('y', () { run(onDone: body); });
            }
            void main() {}
        """), ['test without any check'])

    def test_a_matcher_alone_is_not_a_check(self):
        self.assertEqual(self.problems("""
            void main() {
              test('matcher only', () { throwsA(isA<StateError>()); });
              test('matcher in expect', () => expect(run, throwsA(isA<StateError>())));
            }
        """), ['test without any check'])

    def test_named_arguments_before_the_body_are_skipped(self):
        self.assertEqual(self.problems("""
            void main() {
              isolatedPatrolTest(
                'flow',
                scenarioId: 'a.b',
                timeout: const Timeout(Duration(minutes: 3)),
                ($) async { await $(#x).waitUntilExists(); },
              );
              test('skipped', skip: true, () {});
            }
        """), ['test without any check'])

    def test_a_test_called_through_an_import_prefix_is_checked(self):
        self.assertEqual(self.problems("""
            import 'package:flutter_test/flutter_test.dart' as ft;
            import 'package:patrol/patrol.dart' as p;
            void main() {
              ft.test('empty', () {});
              ft.testWidgets('no check', (tester) async { await tester.pump(); });
              p.patrolTest('no wait', ($) async {});
              ft.test('checked', () => ft.expect(load(), 1));
            }
        """), ['test without any check'] * 3)

    def test_a_method_named_test_is_not_a_test(self):
        self.assertEqual(self.problems("""
            void main() {
              test('regex', () => expect(RegExp('a').hasMatch('a'), isTrue));
              final ok = pattern.test('x');
            }
        """), [])

    def test_line_numbers_point_at_the_test(self):
        with tempfile.TemporaryDirectory() as folder:
            Path(folder, 'a_test.dart').write_text(
                "void main() {\n  final s = '''\n\n''';\n  test('x', () {});\n}\n",
                encoding='utf-8')
            [problem] = checker.check([Path(folder)])
            self.assertTrue(problem.endswith('a_test.dart:5: test without any check'), problem)

    def test_main_exits_1_on_a_problem_and_0_otherwise(self):
        with tempfile.TemporaryDirectory() as folder:
            bad = Path(folder, 'bad_test.dart')
            bad.write_text("void main() { test('x', () {}); }", encoding='utf-8')
            good = Path(folder, 'good_test.dart')
            good.write_text("void main() { test('x', () => expect(f(), 1)); }",
                            encoding='utf-8')
            self.assertEqual(checker.main([str(bad)]), 1)
            self.assertEqual(checker.main([str(good)]), 0)

    def test_the_repository_has_no_test_that_cannot_fail(self):
        roots = [checker.ROOT / d for d in checker.DEFAULT_DIRS]
        self.assertEqual(checker.check(roots), [])


if __name__ == '__main__':
    unittest.main()
