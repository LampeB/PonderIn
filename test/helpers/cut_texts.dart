import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter_test/flutter_test.dart';

/// The texts under [screen] with a word wider than their room.
Iterable<String> cutTexts(Finder screen) sync* {
  final texts = find.descendant(of: screen, matching: find.byType(RichText));
  for (final element in texts.evaluate()) {
    final text = element.renderObject! as RenderParagraph;
    // The narrowest width that keeps every word whole.
    if (text.getMinIntrinsicWidth(double.infinity) > text.size.width + 1) {
      yield text.text.toPlainText();
    }
  }
}
