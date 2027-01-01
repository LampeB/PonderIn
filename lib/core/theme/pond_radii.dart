import 'package:flutter/painting.dart';

/// Corner radii of the pond charter (docs/design/charte-etang.md).
abstract final class PondRadii {
  static const sheet = Radius.circular(20);
  static const card = Radius.circular(18);
  static const block = Radius.circular(14);
  static const button = Radius.circular(12);
}
