// UI-02 — Every text that a V1 screen shows comes from the translation files.
//
// The code under lib/ is read as Dart source (no app is run). A string
// written in the code is a hard-coded displayed text when it sits where the
// learner reads or hears it: the text of a Text, SelectableText or TextSpan,
// a tooltip, a field's label, hint, helper or error, a screen-reader label,
// value or hint, a Tooltip's message, or a navigation label. Such a string
// is allowed when it holds no letter once its `${…}` parts are taken out
// (a number, a separator, "${p.source} — ${p.target}"), or when it is a
// translation key read with `.tr()`, `tr()` or `plural()`. A raw error
// shown as is (`Text('$e')`) is a hard-coded text too: its words come from
// the code, never from the translation files.
//
// Not V1, so not read here: the developer tools of debug builds (test tools,
// STT lab, word reading session) and the settings' DEV section, built only
// under `kDebugMode` or `sttDiagnosticsEnabled`, which stay untranslated on
// purpose.
import 'dart:convert';
import 'dart:io';

import 'package:analyzer/dart/analysis/utilities.dart';
import 'package:analyzer/dart/ast/ast.dart';
import 'package:analyzer/dart/ast/visitor.dart';
import 'package:flutter_test/flutter_test.dart';

/// Files that V1 never shows to a learner, with the reason.
const _notV1 = <String, String>{
  'lib/presentation/screens/test_tools/test_tools_screen.dart':
      'developer tools, debug builds only',
  'lib/presentation/screens/settings/stt_lab_screen.dart':
      'STT lab, debug builds only',
  'lib/presentation/screens/settings/near_miss_session_screen.dart':
      'word reading session of the STT lab, debug builds only',
};

/// Conditions under which only a developer build shows a branch.
const _debugOnly = {'kDebugMode', 'sttDiagnosticsEnabled'};

/// Display texts that are names, the same in every language.
const _names = {'PonderIn'};

/// A class name, public or private: its positional strings are displayed
/// (`Text('…')`, `_SectionTitle('…')`), unless it is one of [_notDisplayed].
/// The widgets that show their first string itself.
const _textWidgets = {'Text', 'SelectableText'};

final _widgetName = RegExp(r'^_?[A-Z]');

/// Classes whose positional strings are never shown.
const _notDisplayed = {
  'Key',
  'ValueKey',
  'ObjectKey',
  'PageStorageKey',
  'Locale',
  'Uri',
  'RegExp',
  'AssetImage',
  'DateFormat',
  'NumberFormat',
  'Duration',
  'Color',
  'File',
  'Directory',
  'Exception',
  'StateError',
  'ArgumentError',
  'UnsupportedError',
  'FormatException',
};

/// Named arguments whose string is shown or read aloud.
const _displayArguments = {
  'text', // TextSpan
  'tooltip',
  'message', // Tooltip
  'label',
  'labelText',
  'hintText',
  'helperText',
  'errorText',
  'counterText',
  'prefixText',
  'suffixText',
  'semanticLabel',
  'semanticsLabel',
  'semanticsValue',
  'hint', // Semantics
  'subtitle',
  'title', // MaterialApp, a window title
};

/// Variables that hold an error object.
const _errorNames = {'e', 'err', 'error', 'exception', 'failure'};

/// The translation keys: a key held in a constant and read with `.tr()`
/// later is not a displayed text.
final _translationKeys =
    (jsonDecode(File('assets/translations/fr.json').readAsStringSync())
            as Map<String, dynamic>)
        .keys
        .toSet();

final _letter = RegExp(r'\p{L}', unicode: true);

class _Finding {
  _Finding(this.path, this.line, this.source);
  final String path;
  final int line;
  final String source;
  @override
  String toString() => '$path:$line  $source';
}

class _DisplayTextVisitor extends RecursiveAstVisitor<void> {
  _DisplayTextVisitor(this.path, this.unit);
  final String path;
  final CompilationUnit unit;
  final findings = <_Finding>[];

  @override
  void visitInstanceCreationExpression(InstanceCreationExpression node) {
    if (node.constructorName.name == null) {
      _checkFirstPositional(
        node.constructorName.type.name2.lexeme,
        node.argumentList,
      );
    }
    super.visitInstanceCreationExpression(node);
  }

  @override
  void visitMethodInvocation(MethodInvocation node) {
    // Without type resolution, `Text('…')` written without `const` is read as
    // a call.
    if (node.target == null) {
      _checkFirstPositional(node.methodName.name, node.argumentList);
    }
    super.visitMethodInvocation(node);
  }

  // The DEV parts of a screen, built only in debug or STT diagnostics builds,
  // are deliberately left untranslated: their branch is not read.
  @override
  void visitIfElement(IfElement node) {
    node.expression.accept(this);
    if (!_debugOnly.contains(node.expression.toSource())) {
      node.thenElement.accept(this);
    }
    node.elseElement?.accept(this);
  }

  @override
  void visitIfStatement(IfStatement node) {
    node.expression.accept(this);
    if (!_debugOnly.contains(node.expression.toSource())) {
      node.thenStatement.accept(this);
    }
    node.elseStatement?.accept(this);
  }

  @override
  void visitNamedExpression(NamedExpression node) {
    if (_displayArguments.contains(node.name.label.name)) {
      _checkDisplayed(node.expression);
    }
    super.visitNamedExpression(node);
  }

  void _checkFirstPositional(String name, ArgumentList arguments) {
    if (!path.startsWith('lib/presentation/')) return;
    if (!_widgetName.hasMatch(name) || _notDisplayed.contains(name)) return;
    if (name.endsWith('Error') || name.endsWith('Exception')) return;
    for (final argument in arguments.arguments) {
      if (argument is! NamedExpression) {
        // `Text('home.title')` shows the key itself.
        _checkDisplayed(argument, keys: !_textWidgets.contains(name));
      }
    }
  }

  void _checkDisplayed(Expression expression, {bool keys = true}) {
    for (final literal in _displayedStrings(expression)) {
      if (_isHardCoded(literal, keys: keys)) {
        findings.add(
          _Finding(
            path,
            unit.lineInfo.getLocation(literal.offset).lineNumber,
            literal.toSource(),
          ),
        );
      }
    }
  }

  /// The string literals that [expression] shows as they are: itself, or the
  /// branches of a condition or a `??`. A literal read through `.tr()` is a
  /// translation key, a call's result is not looked into.
  Iterable<StringLiteral> _displayedStrings(Expression expression) sync* {
    final inner = expression.unParenthesized;
    if (inner is StringLiteral) {
      yield inner;
    } else if (inner is ConditionalExpression) {
      yield* _displayedStrings(inner.thenExpression);
      yield* _displayedStrings(inner.elseExpression);
    } else if (inner is BinaryExpression && inner.operator.lexeme == '??') {
      yield* _displayedStrings(inner.leftOperand);
      yield* _displayedStrings(inner.rightOperand);
    }
  }

  bool _isHardCoded(StringLiteral literal, {required bool keys}) {
    final words = StringBuffer();
    var rawError = false;
    void read(StringLiteral part) {
      if (part is SimpleStringLiteral) {
        words.write(part.value);
      } else if (part is AdjacentStrings) {
        part.strings.forEach(read);
      } else if (part is StringInterpolation) {
        for (final element in part.elements) {
          if (element is InterpolationString) {
            words.write(element.value);
          } else if (element is InterpolationExpression &&
              _isError(element.expression)) {
            rawError = true;
          }
        }
      }
    }

    read(literal);
    final text = words.toString().trim();
    if (_names.contains(text)) return false;
    if (keys &&
        !rawError &&
        literal is SimpleStringLiteral &&
        _translationKeys.contains(text)) {
      return false;
    }
    return rawError || _letter.hasMatch(text);
  }

  bool _isError(Expression expression) {
    if (expression is SimpleIdentifier) {
      return _errorNames.contains(expression.name);
    }
    if (expression is MethodInvocation &&
        expression.methodName.name == 'toString') {
      final target = expression.target;
      return target != null && _isError(target);
    }
    if (expression is PrefixedIdentifier) {
      return _errorNames.contains(expression.prefix.name);
    }
    if (expression is PropertyAccess) {
      final target = expression.target;
      return target != null && _isError(target);
    }
    return false;
  }
}

/// The hard-coded displayed texts of the V1 code under lib/.
List<_Finding> _hardCodedTexts() {
  final findings = <_Finding>[];
  final files =
      Directory('lib')
          .listSync(recursive: true)
          .whereType<File>()
          .map((file) => file.path.replaceAll(r'\', '/'))
          .where(
            (path) =>
                path.endsWith('.dart') &&
                !path.endsWith('.g.dart') &&
                !path.endsWith('.freezed.dart') &&
                !_notV1.containsKey(path),
          )
          .toList()
        ..sort();
  for (final path in files) {
    final unit = parseString(
      content: File(path).readAsStringSync(),
      path: path,
      throwIfDiagnostics: false,
    ).unit;
    final visitor = _DisplayTextVisitor(path, unit);
    unit.accept(visitor);
    findings.addAll(visitor.findings);
  }
  return findings;
}

void main() {
  test('no V1 screen shows a text written in the code', () {
    final findings = _hardCodedTexts();
    expect(
      findings,
      isEmpty,
      reason:
          'Move these texts to assets/translations/*.json and read them '
          'with .tr():\n${findings.join('\n')}',
    );
  });

  test('the analysis sees a hard-coded text, a raw error and a '
      'translation key', () {
    // Guards the analysis itself: a file of the three cases.
    final folder = Directory.systemTemp.createTempSync('ui02-');
    addTearDown(() => folder.deleteSync(recursive: true));
    const source = '''
Widget a() => Text('Bonjour');
Widget b(Object e) => Center(child: Text('\$e'));
Widget c() => Text('home.title'.tr());
Widget d(int n) => Text('\$n / 10');
Widget f() => IconButton(tooltip: 'Fermer', onPressed: null, icon: x);
Widget g(bool on) => Semantics(label: on ? 'home.on'.tr() : 'Éteint');
Widget h() => _Section('Réglages');
List<Widget> i() => [if (sttDiagnosticsEnabled) Text('Laboratoire')];
Widget j() => Text('common.error');
''';
    const path = 'lib/presentation/sample.dart';
    final unit = parseString(content: source, path: path).unit;
    final visitor = _DisplayTextVisitor(path, unit);
    unit.accept(visitor);
    expect(visitor.findings.map((finding) => finding.line), [1, 2, 5, 6, 7, 9]);
  });
}
