#!/usr/bin/env python3
"""Fail on Dart tests that cannot fail: no check at all, or a check that is
always true.

Scope: every `*.dart` file under `test/` and `patrol_test/`. A test is a
call of `test`, `testWidgets`, `patrolTest` or `isolatedPatrolTest` (the E2E
wrapper of patrol_test/helpers/test_helpers.dart), also through an import
prefix (`ft.test` after `import '…' as ft;`). Its body must contain a check:
a call of `expect`, `expectLater`, `verify…`, `fail`, `expectAsync…`, a
Patrol wait (`waitUntilVisible`, `waitUntilExists`), or of a function
declared in the scanned files whose own body contains a check, directly or
through another such function (helpers like `expectVerdict` or the Patrol
steps `app.then.…`).

No file of these folders, in a test or a helper, may hold a check that is
always true: `expect(true, …)`, `expect(false, …)`, `expect(null, …)`, and
`expect(x, x)` when `x` calls nothing (`expect(f(), f())` compares two runs
of `f`: a real check). Brackets around a value do not change it.

An empty test (`() {}`) has no check, so it fails too.

The helper rule matches functions by name only, whatever their class or
file: a test that calls a name some other function uses for a check passes.
The script reads Dart with patterns and bracket matching, not with the Dart
analyzer: a rare form it cannot read gives a false alarm (rewrite the test
in a common form) or goes unseen (left to review).

A check inside an anonymous closure passed to another function
(`tester.runAsync(() async { expect(…); })`) counts, whether or not that
function runs it. This errs toward no false alarm; the census of 9 December
2026 found the cases it misses (a test that only checks a fake object) need
a human read.

A check inside a function or closure variable that a test or a helper
declares counts only if that test or helper calls it. A body given by name
(`test('x', helper)`) is checked as a call of `helper`, and so is a function
passed by name to another call (`cases.forEach(checkCase)`, `run(onDone:
checkCase)`, `forEach(checkCase<Map<String, int>>)`). Only these count: a
call, or the name given as an argument of a call. A bare reference
(`(checkCase)`, a record, a variable) does not. A matcher alone
(`throwsA(…)` outside `expect`) is not a check.

A test inside a wrapper whose body is a function parameter (`test(name,
body)`, or a closure that uses a parameter of the wrapper that can hold a
function: untyped, typed `Function` or a function type, a `typedef` of one,
or written `void body()`; `{` or `=>` wrapper) is not checked here: the
wrapper's callers are. There is no allow list; a test that cannot pass this
check should get a real check or be removed.

Usage: python3 tool/check_empty_tests.py [paths...]
Exit 1 and one line per test found; exit 0 otherwise. Tests:
tool/test_check_empty_tests.py.
"""
import re
import sys
from pathlib import Path

ROOT = Path(__file__).resolve().parent.parent
DEFAULT_DIRS = ('test', 'patrol_test')

TEST_FUNCTIONS = ('test', 'testWidgets', 'patrolTest', 'isolatedPatrolTest')
# Calls that are themselves a check.
CHECK_CALL = re.compile(
    r'(?<![\w$])(expect|expectLater|expectAsync\d*|expectAsyncUntil\d*'
    r'|verify\w*|fail|waitUntilVisible|waitUntilExists)\s*(?:<(?:[^<>;{}]|<(?:[^<>;{}]|<[^<>;{}]*>)*>)*>)?\s*\(')
# Keywords followed by `(` that are not function declarations.
KEYWORDS = {'if', 'for', 'while', 'switch', 'catch', 'return', 'assert',
            'await', 'super', 'this', 'new', 'on', 'yield'}
ALWAYS_TRUE_LITERAL = {'true', 'false', 'null'}


def clean(source, strings=None):
    """Return the source with comments blanked and each string literal
    replaced by an opaque token (`__S<n>__`, the same n for the same text),
    followed by the code of its `${…}` interpolations (`__S1__+(f())`), so a
    call there still counts. Newlines are kept, so offsets map to the same
    line numbers."""
    out = []
    strings = {} if strings is None else strings
    i, n = 0, len(source)

    def string_token(text):
        key = strings.setdefault(text, len(strings))
        return f'__S{key}__'

    def skip_string(start, interpolations=None):
        """Index just past the string literal starting at `start`; the code
        of its interpolations goes to `interpolations`."""
        j = start
        raw = source[j] == 'r'
        if raw:
            j += 1
        quote = source[j:j + 3] if source[j:j + 3] in ("'''", '"""') else source[j]
        j += len(quote)
        while j < n:
            if source.startswith(quote, j):
                return j + len(quote)
            c = source[j]
            if c == '\\' and not raw:
                j += 2
                continue
            if c == '$' and not raw and j + 1 < n and source[j + 1] == '{':
                end = skip_interpolation(j + 2)
                if interpolations is not None:
                    interpolations.append(source[j + 2:end - 1])
                j = end
                continue
            if c == '\n' and len(quote) == 1:
                return j  # unterminated single-line string: stop at the line end
            j += 1
        return n

    def skip_interpolation(j):
        depth = 1
        while j < n and depth:
            c = source[j]
            if c in '\'"' or (c == 'r' and j + 1 < n and source[j + 1] in '\'"'
                              and not (source[j - 1].isalnum() or source[j - 1] in '_$')):
                j = skip_string(j)
                continue
            if c == '{':
                depth += 1
            elif c == '}':
                depth -= 1
            j += 1
        return j

    while i < n:
        c = source[i]
        if source.startswith('//', i):
            end = source.find('\n', i)
            end = n if end < 0 else end
            out.append(' ' * (end - i))
            i = end
        elif source.startswith('/*', i):
            depth, j = 1, i + 2
            while j < n and depth:  # Dart block comments nest
                if source.startswith('/*', j):
                    depth, j = depth + 1, j + 2
                elif source.startswith('*/', j):
                    depth, j = depth - 1, j + 2
                else:
                    j += 1
            out.append(re.sub(r'[^\n]', ' ', source[i:j]))
            i = j
        elif c in '\'"' or (c == 'r' and i + 1 < n and source[i + 1] in '\'"'
                            and not (i and (source[i - 1].isalnum() or source[i - 1] in '_$'))):
            interpolations = []
            j = skip_string(i, interpolations)
            text = source[i:j]
            code = ''.join('+(' + ' '.join(clean(e, strings).split()) + ')'
                           for e in interpolations)
            out.append(string_token(text) + code + '\n' * text.count('\n'))
            i = j
        else:
            out.append(c)
            i += 1
    return ''.join(out)


def matching(text, open_index):
    """Index of the bracket closing the one at `open_index`, or -1."""
    pairs = {'(': ')', '[': ']', '{': '}'}
    stack = []
    for j in range(open_index, len(text)):
        c = text[j]
        if c in pairs:
            stack.append(pairs[c])
        elif c in ')]}':
            if not stack or stack.pop() != c:
                return -1
            if not stack:
                return j
    return -1


def split_arguments(text):
    """Top-level arguments of an argument list (without its parentheses)."""
    args, depth, angles, start = [], 0, 0, 0
    for j, c in enumerate(text):
        if c in '([{':
            depth += 1
        elif c in ')]}':
            depth -= 1
        # Type arguments (`Map<String, int>`): `<` right after a name and not
        # followed by a blank, as a comparison usually is.
        elif c == '<' and j and (text[j - 1].isalnum() or text[j - 1] in '_$>') \
                and text[j + 1:j + 2] not in ('', ' ', '=', '<'):
            angles += 1
        elif c == '>' and angles and text[j - 1] != '=':
            angles -= 1
        elif c == ',' and depth == 0 and angles == 0:
            args.append(text[start:j])
            start = j + 1
    if text[start:].strip():
        args.append(text[start:])
    return [a.strip() for a in args]


DECLARATION = re.compile(r'(?<![\w$.])([A-Za-z_$][\w$]*)\s*(?:<(?:[^<>;{}]|<(?:[^<>;{}]|<[^<>;{}]*>)*>)*>)?\s*\(')
BODY_START = re.compile(r'\s*(?:async\s*\*?|sync\s*\*)?\s*(\{|=>)')


# `name = (params) {` or `=>`: a closure kept in a variable.
CLOSURE_VARIABLE = re.compile(r'(?<![\w$.])([A-Za-z_$][\w$]*)\s*=\s*(?:<(?:[^<>;{}]|<(?:[^<>;{}]|<[^<>;{}]*>)*>)*>\s*)?(?=\()')


def expression_end(text, start):
    """Index of the `;` (or closing bracket) that ends the expression
    starting at `start`, such as the body of an `=>` function."""
    depth = 0
    for j in range(start, len(text)):
        c = text[j]
        if c in '([{':
            depth += 1
        elif c in ')]}':
            if depth == 0:
                return j
            depth -= 1
        elif c in ';,' and depth == 0:
            return j
    return -1


def function_spans(text):
    """(name, start, parameters, body start, end) of each named function,
    method or closure variable declared in `text`."""
    candidates = [(m.group(1), m.start(), m.end() - 1) for m in DECLARATION.finditer(text)]
    candidates += [(m.group(1), m.start(), m.end()) for m in CLOSURE_VARIABLE.finditer(text)]
    for name, start, open_paren in sorted(candidates, key=lambda c: c[1]):
        if name in KEYWORDS:
            continue
        close = matching(text, open_paren)
        if close < 0:
            continue
        body = BODY_START.match(text, close + 1)
        if not body:
            continue
        if body.group(1) == '{':
            end = matching(text, body.end() - 1)
        else:
            end = expression_end(text, body.end())
        if end < 0:
            continue
        yield name, start, text[open_paren + 1:close], body.end(), end


def declared_functions(text):
    """Map of function or method name to the bodies declared with it."""
    functions = {}
    for name, _, _, body_start, end in function_spans(text):
        functions.setdefault(name, []).append(without_declarations(text[body_start:end]))
    return functions


def without_declarations(body):
    """`body` without the functions it declares: a check inside one counts
    only where the function is called (that call names a checking function)."""
    kept, position = [], 0
    for _, start, _, _, end in function_spans(body):
        if start < position:
            continue  # nested in a declaration already removed
        kept.append(body[position:start])
        position = end + 1
    kept.append(body[position:])
    return ''.join(kept)


def checking_functions(functions):
    """Names whose body has a check, directly or through another of them."""
    checking = {name for name, bodies in functions.items()
                if any(CHECK_CALL.search(b) for b in bodies)}
    changed = True
    while changed:
        changed = False
        for name, bodies in functions.items():
            if name in checking:
                continue
            if any(calls_any(b, checking) for b in bodies):
                checking.add(name)
                changed = True
    return checking


CALL = re.compile(r'(?<![\w$])([A-Za-z_$][\w$]*)\s*(?:<(?:[^<>;{}]|<(?:[^<>;{}]|<[^<>;{}]*>)*>)*>)?\s*\(')


IDENTIFIER = re.compile(r'(?<![\w$])[A-Za-z_$][\w$]*(?![\w$])')
QUALIFIED_NAME = re.compile(
    r'(?:[A-Za-z_$][\w$]*\s*\.\s*)*([A-Za-z_$][\w$]*)\s*(?:<(?:[^<>;{}]|<(?:[^<>;{}]|<[^<>;{}]*>)*>)*>)?')


def passed_names(body):
    """Names of the functions passed by name as an argument of a call, named
    or not, with or without type arguments: `forEach(aide)`,
    `run(onDone: aide)`, `map(aide<String>)`. The receiving call runs them."""
    names = set()
    for call in CALL.finditer(body):
        close = matching(body, call.end() - 1)
        if close < 0:
            continue
        for arg in split_arguments(body[call.end():close]):
            arg = re.sub(r'^[A-Za-z_$][\w$]*\s*:(?!:)\s*', '', arg)
            name = QUALIFIED_NAME.fullmatch(arg)
            if name:
                names.add(name.group(1))
    return names


def calls_any(body, names):
    """True when `body` calls one of `names` (`aide()`) or passes one by
    name to a call, which runs it."""
    return (any(m.group(1) in names for m in CALL.finditer(body))
            or not names.isdisjoint(passed_names(body)))


def unwrap(expression):
    """`expression` without blanks and the brackets around it: `( x )` is `x`."""
    expression = ' '.join(expression.split())
    while expression.startswith('(') and matching(expression, 0) == len(expression) - 1:
        expression = expression[1:-1].strip()
    return expression


def always_true_checks(body):
    """(offset, text) of each `expect(...)` in `body` that cannot fail."""
    found = []
    for match in re.finditer(r'(?<![\w$])expect\s*\(', body):
        close = matching(body, match.end() - 1)
        if close < 0:
            continue
        args = split_arguments(body[match.end():close])
        if len(args) < 2:
            continue
        actual, matcher = unwrap(args[0]), unwrap(args[1])
        # A call: a name, `)` or `]` before `(`, as in `f()` or `(f)()`.
        calls = re.search(r'[\w$)\]>]\s*\(', actual)
        if actual in ALWAYS_TRUE_LITERAL or (actual == matcher and not calls):
            found.append((match.start(), f'expect({args[0]}, {args[1]})'))
    return found


def test_calls(text):
    """(offset, name, arguments text) of each test declaration call."""
    # `ft.test(` too, when the file imports a library `as ft`.
    prefixes = set(re.findall(r'\bimport\s+__S\d+__\s+(?:deferred\s+)?as\s+([A-Za-z_$][\w$]*)', text))
    pattern = re.compile(
        r'(?<![\w$.])(?:([A-Za-z_$][\w$]*)\s*\.\s*)?(' + '|'.join(TEST_FUNCTIONS)
        + r')\s*(?:<(?:[^<>;{}]|<(?:[^<>;{}]|<[^<>;{}]*>)*>)*>)?\s*\(')
    for match in pattern.finditer(text):
        if match.group(1) and match.group(1) not in prefixes:
            continue  # a method named test (`pattern.test(…)`)
        close = matching(text, match.end() - 1)
        if close < 0:
            continue
        before = text[:match.start()].rstrip()
        # `void test(...) {` is a declaration of a wrapper, not a test.
        if re.search(r'[\w>?]$', before) and not before.endswith(('return', 'await')):
            if BODY_START.match(text, close + 1):
                continue
        yield match.start(), match.group(2), text[match.end():close]


def test_body(arguments):
    """The test body: a closure, or a call of the function it names
    (`test('x', helper)` runs `helper()`). '' when there is none."""
    for arg in split_arguments(arguments)[1:]:
        if re.match(r'[A-Za-z_$][\w$]*\s*:(?!:)', arg):
            continue  # named argument (skip:, timeout:, scenarioId:…)
        named = re.fullmatch(r'(?:[A-Za-z_$][\w$]*\s*\.\s*)*([A-Za-z_$][\w$]*)\s*(?:<(?:[^<>;{}]|<(?:[^<>;{}]|<[^<>;{}]*>)*>)*>)?', arg)
        return f'{named.group(1)}()' if named else arg
    return ''


def function_typedefs(text):
    """Names of the function types declared with `typedef` in `text`."""
    return set(re.findall(r'\btypedef\s+([A-Za-z_$][\w$]*)\s*(?:<[^=;]*>)?\s*=[^;]*\bFunction\b', text)
               + re.findall(r'\btypedef\s+[^=;]*?([A-Za-z_$][\w$]*)\s*(?:<(?:[^<>;{}]|<(?:[^<>;{}]|<[^<>;{}]*>)*>)*>)?\s*\(', text))


def enclosing_parameters(spans, offset, function_types):
    """Names of the parameters that may hold a function, of the functions
    declared around `offset`: untyped, typed `Function`, a function type or
    a typedef of one (`function_types`), or written `void body()`."""
    names = set()
    for _, _, params, body_start, end in spans:
        if not body_start <= offset < end:
            continue
        for param in split_arguments(params.replace('{', ',').replace('}', ',')
                                     .replace('[', ',').replace(']', ',')):
            declaration = re.sub(r'=.*', '', param, flags=re.S).strip()
            formal = re.search(r'([A-Za-z_$][\w$]*)\s*(?:<(?:[^<>;{}]|<(?:[^<>;{}]|<[^<>;{}]*>)*>)*>)?\s*\([^()]*\)\s*\??$', declaration)
            if formal and formal.group(1) != 'Function':
                names.add(formal.group(1))  # `void body()`: a function
                continue
            words = IDENTIFIER.findall(declaration)
            if not words:
                continue
            kind = declaration[:declaration.rfind(words[-1])]
            kind = re.sub(r'\b(?:required|final|covariant|this\s*\.)\s*', '', kind).strip()
            if (not kind or 'Function' in kind
                    or not function_types.isdisjoint(IDENTIFIER.findall(kind))):
                names.add(words[-1])
    return names


def dart_files(paths):
    for path in paths:
        path = Path(path)
        if path.is_file():
            yield path
        else:
            yield from sorted(path.rglob('*.dart'))


def check(paths):
    strings = {}
    files = {path: clean(path.read_text(encoding='utf-8'), strings)
             for path in dart_files(paths)}
    literal = {f'__S{key}__': text for text, key in strings.items()}

    def source_text(expression):
        """`expression` with its string tokens turned back into source."""
        out, position = [], 0
        for token in re.finditer(r'__S\d+__', expression):
            out.append(expression[position:token.start()] + literal[token.group()])
            position = token.end()
            while expression.startswith('+(', position):  # interpolation code
                position = matching(expression, position + 1) + 1
        return ''.join(out) + expression[position:]

    functions = {}
    for text in files.values():
        for name, bodies in declared_functions(text).items():
            functions.setdefault(name, []).extend(bodies)
    checking = checking_functions(functions)
    function_types = set()
    for text in files.values():
        function_types |= function_typedefs(text)
    problems = []
    for path, text in files.items():
        name = path.relative_to(ROOT) if path.is_relative_to(ROOT) else path
        found = []
        spans = list(function_spans(text))
        for offset, _, arguments in test_calls(text):
            body = test_body(arguments)
            if calls_any(body, enclosing_parameters(spans, offset, function_types)):
                continue
            runs = without_declarations(body)
            if not (CHECK_CALL.search(runs) or calls_any(runs, checking)):
                found.append((offset, 'test without any check'))
        # Anywhere in the file, in a test or in a helper: never always true.
        found += [(offset, f'check always true: {source_text(expression)}')
                  for offset, expression in always_true_checks(text)]
        problems += [f'{name}:{text.count(chr(10), 0, offset) + 1}: {message}'
                     for offset, message in sorted(found)]
    return problems


def main(argv):
    paths = argv or [ROOT / d for d in DEFAULT_DIRS]
    problems = check(paths)
    for problem in problems:
        print(problem)
    if problems:
        print(f'{len(problems)} test(s) that cannot fail. Add a real check or '
              'remove the test (docs/tests/writing-tests.md).', file=sys.stderr)
        return 1
    return 0


if __name__ == '__main__':
    sys.exit(main(sys.argv[1:]))
