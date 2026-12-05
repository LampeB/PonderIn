import 'package:easy_localization/easy_localization.dart';

/// Both lesson entry points display user names before catalog translations.
///
/// A list name is written in its source language: a Korean → French list is
/// named in Korean. When the matched list was studied from another source
/// language than the [source] of the current pair, the catalog translation
/// (interface language) is shown instead (recette V1, A5).
String grammarPrerequisiteLabel(
  String token,
  Map<String, String> names,
  Map<String, String> catalogKeys, {
  Map<String, String> sources = const {},
  String? source,
}) {
  final foreign =
      source != null && sources[token] != null && sources[token] != source;
  final catalogKey = catalogKeys[token];
  if (foreign && catalogKey != null) return catalogKey.tr();
  return names[token] ?? (catalogKey ?? 'list_detail.appbar_fallback').tr();
}
