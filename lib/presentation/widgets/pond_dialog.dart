import 'package:flutter/material.dart';

import '../../core/theme/pond_palette.dart';
import '../../core/theme/pond_radii.dart';
import '../../core/theme/pond_text.dart';

/// The colours of a dialog, a menu or a field laid on paper. The paper is light
/// in both themes, and so is all that is written on it.
ThemeData pondPaperTheme(BuildContext context) {
  final theme = Theme.of(context);
  final paper = PondPalette.of(context).paper;
  const colors = ColorScheme.light(
    primary: PondPalette.action,
    onPrimary: PondPalette.onAction,
    onSurface: PondPalette.ink,
    onSurfaceVariant: PondPalette.inkSecondary,
    outline: PondPalette.inkSecondary,
    error: PondPalette.link,
  );
  final body = PondText.body.copyWith(color: PondPalette.ink);
  final secondary = PondText.body.copyWith(color: PondPalette.inkSecondary);
  OutlineInputBorder border(Color color, [double width = 1]) =>
      OutlineInputBorder(
        borderRadius: const BorderRadius.all(PondRadii.button),
        borderSide: BorderSide(color: color, width: width),
      );
  const buttonShape = RoundedRectangleBorder(
    borderRadius: BorderRadius.all(PondRadii.button),
  );
  return theme.copyWith(
    colorScheme: colors.copyWith(surface: paper),
    canvasColor: paper,
    iconTheme: const IconThemeData(color: PondPalette.ink),
    textTheme: theme.textTheme
        .apply(bodyColor: PondPalette.ink, displayColor: PondPalette.ink)
        .copyWith(
          headlineSmall: PondText.title.copyWith(color: PondPalette.ink),
          titleMedium: body,
          bodyLarge: body,
        ),
    dialogTheme: DialogThemeData(
      backgroundColor: paper,
      surfaceTintColor: Colors.transparent,
      elevation: 0,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.all(PondRadii.card),
      ),
      titleTextStyle: PondText.title.copyWith(color: PondPalette.ink),
      contentTextStyle: body,
    ),
    popupMenuTheme: PopupMenuThemeData(
      color: paper,
      surfaceTintColor: Colors.transparent,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.all(PondRadii.card),
      ),
      labelTextStyle: WidgetStateProperty.resolveWith(
        (states) => states.contains(WidgetState.disabled) ? secondary : body,
      ),
    ),
    inputDecorationTheme: InputDecorationTheme(
      labelStyle: secondary,
      floatingLabelStyle: secondary,
      prefixStyle: body,
      errorStyle: PondText.caption.copyWith(color: PondPalette.link),
      errorMaxLines: 5,
      border: border(PondPalette.inkSecondary),
      enabledBorder: border(PondPalette.inkSecondary),
      focusedBorder: border(PondPalette.action, 2),
      errorBorder: border(PondPalette.link),
      focusedErrorBorder: border(PondPalette.link, 2),
    ),
    textSelectionTheme: TextSelectionThemeData(
      cursorColor: PondPalette.action,
      selectionHandleColor: PondPalette.action,
      selectionColor: PondPalette.action.withValues(alpha: .25),
    ),
    textButtonTheme: TextButtonThemeData(
      style: TextButton.styleFrom(
        foregroundColor: PondPalette.link,
        minimumSize: const Size(48, 48),
        textStyle: PondText.button,
        shape: buttonShape,
      ),
    ),
    filledButtonTheme: FilledButtonThemeData(
      style: FilledButton.styleFrom(
        backgroundColor: PondPalette.action,
        foregroundColor: PondPalette.onAction,
        disabledBackgroundColor: PondPalette.innerPaper,
        disabledForegroundColor: PondPalette.inkSecondary,
        minimumSize: const Size(48, 48),
        textStyle: PondText.button,
        shape: buttonShape,
      ),
    ),
  );
}

/// Opens a dialog of paper over the pond.
Future<T?> showPondDialog<T>({
  required BuildContext context,
  required WidgetBuilder builder,
  bool barrierDismissible = true,
}) => showDialog<T>(
  context: context,
  barrierDismissible: barrierDismissible,
  builder: (context) => Theme(
    data: pondPaperTheme(context),
    child: Builder(builder: builder),
  ),
);
