// UI-02 — Every text that a V1 screen shows comes from the translation files.
//
// The code under lib/ is read as Dart source (no app is run). A string
// written in the code is a hard-coded displayed text when it sits where the
// learner reads or hears it: the text of a Text, SelectableText or TextSpan,
// a tooltip, a field's label, hint, helper or error, a screen-reader label
// or hint, a Tooltip's message, a navigation label, a dialog's buttons, a
// share subject, an Android notification channel's description, or a
// string given to a widget of lib/presentation/ (`_SectionTitle('…')`,
// `_StatChip(value: '…')`; ids, paths and menu values are not shown).
// Such a string is allowed when it holds no letter once its `${…}` parts and
// the name PonderIn are taken out (a number, a separator,
// "${p.source} — ${p.target}"), or when it is a translation key read with
// `.tr()`. A raw error shown as is (`Text('$e')`, `e.toString()`,
// `result.exceptionOrNull?.message`) is a hard-coded text too: its words
// come from the code, never from the translation files.
//
// Limits (the analysis reads the source, without types): a text built
// elsewhere and shown through a variable or a lower-case helper, a `+`
// concatenation, or a method called on a literal (`'abc'.toUpperCase()`)
// is not looked into.
//
// Not read: the test tools (test and debug builds), the STT lab and its word
// reading session (debug builds), and the branches built only under
// `kDebugMode` or `sttDiagnosticsEnabled` (the settings' DEV section), which
// are for testers and developers and stay untranslated on purpose.
import 'dart:convert';
import 'dart:io';

import 'package:analyzer/dart/analysis/utilities.dart';
import 'package:analyzer/dart/ast/ast.dart';
import 'package:analyzer/dart/ast/visitor.dart';
import 'package:flutter_test/flutter_test.dart';

/// Files that V1 never shows to a learner, with the reason.
const _notV1 = <String, String>{
  'lib/presentation/screens/test_tools/test_tools_screen.dart':
      'test tools, test (recette) and debug builds only',
  'lib/presentation/screens/settings/stt_lab_screen.dart':
      'STT lab, debug builds only',
  'lib/presentation/screens/settings/near_miss_session_screen.dart':
      'word reading session of the STT lab, debug builds only',
};

/// Conditions under which only a developer build shows a branch.
const _debugOnly = {'kDebugMode', 'sttDiagnosticsEnabled'};

/// Display texts that are names, the same in every language.
const _names = {'PonderIn'};

/// The widgets that show their first string itself.
const _textWidgets = {'Text', 'SelectableText'};

/// A class name, public or private: its positional strings are displayed
/// (`Text('…')`, `_SectionTitle('…')`), unless it is one of [_notDisplayed].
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
  'PopupMenuItem', // its value is an id, its child the text
  'CheckedPopupMenuItem',
  'GoRoute',
  'XFile',
  'VariantProgress',
};

/// Android notification channels, wherever they are built: their name, the
/// second positional argument, is shown in the system settings.
const _channels = {'AndroidNotificationDetails', 'AndroidNotificationChannel'};

/// Named arguments of a widget that hold an id, a path or a type, never
/// shown: `id`, `path`, `mimeType`, and any `…Id`, `…Key`, `…Path`.
final _notDisplayedArgument = RegExp(r'^(id|path|mimeType)$|(Id|Key|Path)$');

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
  'helpText', // time picker
  'confirmText',
  'cancelText',
  'confirmLabel',
  'continueLabel',
  'subject', // share sheet
  'channelDescription', // Android notification settings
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
      // `tooltip: 'common.close'` shows the key itself.
      _checkDisplayed(node.expression, keys: false);
    } else if (path.startsWith('lib/presentation/') &&
        !_notDisplayedArgument.hasMatch(node.name.label.name) &&
        _isWidgetArgument(node)) {
      // A widget of the app may show any of its strings
      // (`_StatChip(value: …)`, `_SmallEntry(meta: …)`).
      _checkDisplayed(node.expression, errors: false);
    }
    super.visitNamedExpression(node);
  }

  bool _isWidgetArgument(NamedExpression node) {
    final call = node.parent?.parent;
    final name = switch (call) {
      InstanceCreationExpression(:final constructorName) =>
        constructorName.type.name2.lexeme,
      MethodInvocation(:final target, :final methodName) when target == null =>
        methodName.name,
      _ => null,
    };
    return name != null &&
        _widgetName.hasMatch(name) &&
        !_notDisplayed.contains(name) &&
        !name.endsWith('Error') &&
        !name.endsWith('Exception');
  }

  void _checkFirstPositional(String name, ArgumentList arguments) {
    if (_channels.contains(name)) {
      // (id, name, …): the name is shown in the Android settings.
      final positional = arguments.arguments
          .where((argument) => argument is! NamedExpression)
          .skip(1);
      for (final argument in positional) {
        _checkDisplayed(argument, keys: false);
      }
      return;
    }
    if (!path.startsWith('lib/presentation/')) return;
    if (!_widgetName.hasMatch(name) || _notDisplayed.contains(name)) return;
    if (name.endsWith('Error') || name.endsWith('Exception')) return;
    for (final argument in arguments.arguments) {
      if (argument is! NamedExpression) {
        // `Text('home.title')` shows the key itself.
        final text = _textWidgets.contains(name);
        _checkDisplayed(argument, keys: !text, errors: text);
      }
    }
  }

  /// [keys]: a translation key is let through (it is read with `.tr()`
  /// later). [errors]: an error object given as is counts, which holds where
  /// the value is surely shown (a text widget, a display argument), not in
  /// any call of lib/presentation/ (`Failure(exception)`).
  void _checkDisplayed(
    Expression expression, {
    bool keys = true,
    bool errors = true,
  }) {
    for (final shown in _displayedValues(expression)) {
      final hardCoded = shown is StringLiteral
          ? _isHardCoded(shown, keys: keys)
          : errors && _isError(shown);
      if (hardCoded) {
        findings.add(
          _Finding(
            path,
            unit.lineInfo.getLocation(shown.offset).lineNumber,
            shown.toSource(),
          ),
        );
      }
    }
  }

  /// The values that [expression] shows as they are: itself, or the
  /// branches of a condition, a `switch` or a `??`. A literal read through `.tr()` is a
  /// translation key, a call's result is not looked into.
  Iterable<Expression> _displayedValues(Expression expression) sync* {
    final inner = expression.unParenthesized;
    if (inner is ConditionalExpression) {
      yield* _displayedValues(inner.thenExpression);
      yield* _displayedValues(inner.elseExpression);
    } else if (inner is SwitchExpression) {
      for (final arm in inner.cases) {
        yield* _displayedValues(arm.expression);
      }
    } else if (inner is BinaryExpression && inner.operator.lexeme == '??') {
      yield* _displayedValues(inner.leftOperand);
      yield* _displayedValues(inner.rightOperand);
    } else {
      yield inner;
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
    if (keys &&
        !rawError &&
        literal is SimpleStringLiteral &&
        _translationKeys.contains(text)) {
      return false;
    }
    final withoutNames = _names.fold(text, (rest, name) {
      return rest.replaceAll(name, '');
    });
    return rawError || _letter.hasMatch(withoutNames);
  }

  /// Whether [expression] is an error object or its own text: `e`,
  /// `error.toString()`, `failure.message`, `result.exceptionOrNull!.message`.
  bool _isError(Expression expression) {
    if (_isErrorObject(expression)) return true;
    final (target, member) = switch (expression) {
      MethodInvocation(:final target, :final methodName)
          when expression.argumentList.arguments.isEmpty =>
        (target, methodName.name),
      PrefixedIdentifier(:final prefix, :final identifier) => (
        prefix,
        identifier.name,
      ),
      PropertyAccess(:final target, :final propertyName) => (
        target,
        propertyName.name,
      ),
      _ => (null, null),
    };
    return target != null &&
        (member == 'toString' || member == 'message') &&
        _isErrorObject(target);
  }

  /// An error object: `e`, `error!`, `result.exceptionOrNull`.
  bool _isErrorObject(Expression expression) => switch (expression) {
    SimpleIdentifier(:final name) => _errorNames.contains(name),
    PostfixExpression(:final operand) => _isErrorObject(operand),
    PrefixedIdentifier(:final identifier) =>
      identifier.name == 'exceptionOrNull',
    PropertyAccess(:final propertyName) =>
      propertyName.name == 'exceptionOrNull',
    _ => false,
  };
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
Widget k(String? name) => Text(name ?? 'Sans nom');
Widget l() => Text.rich(TextSpan(text: 'Bonjour ' 'à tous'));
void m() { if (kDebugMode) { show(Text('Debug')); } }
Widget n(Result r) => Text(r.exceptionOrNull?.message ?? 'x.y'.tr());
Widget o(Object e) => SnackBar(content: Text(e.toString()));
Widget p(String name) => Text('\$name — PonderIn');
Widget q() => Tooltip(message: 'common.close', child: x);
Widget r() => _StatChip(value: 'Séries');
void t() => showTimePicker(helpText: 'Choisir l’heure');
Widget u() => PopupMenuItem(value: 'edit', child: x);
Widget v() => _Tile(listId: 'abc', heroKey: 'tile');
Widget w(int n) => Text(switch (n) { 0 => 'Aucun', _ => 'x.y'.tr() });
''';
    const path = 'lib/presentation/sample.dart';
    final unit = parseString(content: source, path: path).unit;
    final visitor = _DisplayTextVisitor(path, unit);
    unit.accept(visitor);
    expect(visitor.findings.map((finding) => finding.line), [
      1,
      2,
      5,
      6,
      7,
      9,
      10,
      11,
      13,
      14,
      16,
      17,
      18,
      21,
    ]);

    // Outside lib/presentation/, an Android channel name is still read.
    const service = '''
final a = AndroidNotificationDetails('study', 'Rappels', channelDescription: d);
final b = AndroidNotificationDetails('study', text.channelName);
''';
    const servicePath = 'lib/services/sample.dart';
    final serviceUnit = parseString(content: service, path: servicePath).unit;
    final serviceVisitor = _DisplayTextVisitor(servicePath, serviceUnit);
    serviceUnit.accept(serviceVisitor);
    expect(serviceVisitor.findings.map((finding) => finding.line), [1]);
  });
}
