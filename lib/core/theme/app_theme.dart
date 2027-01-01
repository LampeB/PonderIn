import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:google_fonts/google_fonts.dart';

import 'pond_palette.dart';
import 'pond_radii.dart';
import 'pond_text.dart';

/// The two themes of the app, on the water of the pond charter
/// (docs/design/charte-etang.md). A screen reads `PondPalette` and `PondText`
/// itself; what is here is for the widgets it does not style: messages, the
/// dialogs and pages kept for tests and for V2.
abstract final class AppTheme {
  static ThemeData get light => _build(Brightness.light, PondPalette.light);
  static ThemeData get dark => _build(Brightness.dark, PondPalette.dark);

  static ThemeData _build(Brightness brightness, PondPalette palette) {
    final isDark = brightness == Brightness.dark;
    final water = palette.water[1];
    final onWater = palette.onWater;
    final line = onWater.withValues(alpha: .4);
    const buttonShape = RoundedRectangleBorder(
      borderRadius: BorderRadius.all(PondRadii.button),
    );
    OutlineInputBorder border(Color color, [double width = 1]) =>
        OutlineInputBorder(
          borderRadius: const BorderRadius.all(PondRadii.button),
          borderSide: BorderSide(color: color, width: width),
        );
    final body = PondText.body.copyWith(color: onWater);

    return ThemeData(
      useMaterial3: true,
      colorScheme: ColorScheme(
        brightness: brightness,
        primary: palette.label,
        onPrimary: water,
        secondary: palette.label,
        onSecondary: water,
        error: palette.label,
        onError: water,
        surface: water,
        onSurface: onWater,
        onSurfaceVariant: onWater,
        outline: line,
        outlineVariant: line,
      ),
      scaffoldBackgroundColor: water,
      extensions: [palette],
      textTheme:
          GoogleFonts.spaceGroteskTextTheme(
                ThemeData(brightness: brightness).textTheme,
              )
              .copyWith(
                displayLarge: PondText.display,
                displayMedium: PondText.display,
                displaySmall: PondText.display,
                headlineLarge: PondText.headline,
                headlineMedium: PondText.headline,
                headlineSmall: PondText.title,
                titleLarge: PondText.title,
                titleMedium: PondText.button,
                titleSmall: PondText.button,
                bodyLarge: PondText.body,
                bodyMedium: PondText.body,
                bodySmall: PondText.caption,
                labelLarge: PondText.button,
                labelMedium: PondText.caption,
                labelSmall: PondText.caption,
              )
              .apply(bodyColor: onWater, displayColor: onWater),
      iconTheme: IconThemeData(color: onWater),
      appBarTheme: AppBarTheme(
        backgroundColor: Colors.transparent,
        // A transparent bar reads as dark to Flutter, which then draws white
        // status-bar icons over the light water (recette V1, A7).
        systemOverlayStyle: isDark
            ? SystemUiOverlayStyle.light
            : SystemUiOverlayStyle.dark,
        foregroundColor: onWater,
        elevation: 0,
        scrolledUnderElevation: 0,
        centerTitle: true,
        titleTextStyle: PondText.title.copyWith(color: onWater),
      ),
      inputDecorationTheme: InputDecorationTheme(
        labelStyle: body,
        floatingLabelStyle: body,
        hintStyle: body,
        prefixIconColor: onWater,
        suffixIconColor: onWater,
        errorStyle: PondText.caption.copyWith(color: palette.label),
        errorMaxLines: 5,
        border: border(line),
        enabledBorder: border(line),
        focusedBorder: border(palette.label, 2),
        errorBorder: border(palette.label),
        focusedErrorBorder: border(palette.label, 2),
      ),
      filledButtonTheme: FilledButtonThemeData(
        style: FilledButton.styleFrom(
          backgroundColor: PondPalette.action,
          foregroundColor: PondPalette.onAction,
          disabledBackgroundColor: PondPalette.innerPaper,
          disabledForegroundColor: PondPalette.inkSecondary,
          minimumSize: const Size.fromHeight(52),
          textStyle: PondText.button,
          shape: buttonShape,
        ),
      ),
      outlinedButtonTheme: OutlinedButtonThemeData(
        style: OutlinedButton.styleFrom(
          foregroundColor: onWater,
          side: BorderSide(color: onWater, width: 1.5),
          minimumSize: const Size.fromHeight(52),
          textStyle: PondText.button,
          shape: buttonShape,
        ),
      ),
      textButtonTheme: TextButtonThemeData(
        style: TextButton.styleFrom(
          foregroundColor: palette.label,
          minimumSize: const Size(48, 48),
          textStyle: PondText.button,
          shape: buttonShape,
        ),
      ),
      dividerTheme: DividerThemeData(color: line, thickness: 1, space: 1),
      // The other way round from the water, to be seen on it and on paper.
      snackBarTheme: SnackBarThemeData(
        backgroundColor: isDark ? palette.paper : PondPalette.ink,
        contentTextStyle: PondText.body.copyWith(
          color: isDark ? PondPalette.ink : palette.paper,
        ),
        behavior: SnackBarBehavior.floating,
        shape: const RoundedRectangleBorder(
          borderRadius: BorderRadius.all(PondRadii.block),
        ),
      ),
      dialogTheme: DialogThemeData(
        backgroundColor: water,
        surfaceTintColor: Colors.transparent,
        elevation: 0,
        shape: const RoundedRectangleBorder(
          borderRadius: BorderRadius.all(PondRadii.card),
        ),
        titleTextStyle: PondText.title.copyWith(color: onWater),
        contentTextStyle: body,
      ),
      bottomSheetTheme: BottomSheetThemeData(
        backgroundColor: palette.paper,
        surfaceTintColor: Colors.transparent,
        elevation: 0,
        shape: const RoundedRectangleBorder(
          borderRadius: BorderRadius.vertical(top: PondRadii.sheet),
        ),
      ),
    );
  }
}
