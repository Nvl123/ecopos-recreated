import 'package:flutter/material.dart';

/// Color palette sampled from the ECO POS reference screens.
class EcoColors {
  EcoColors._();

  static const bg = Color(0xFFF8F8F8);
  static const white = Color(0xFFFFFFFF);
  static const navBg = Color(0xFFFEFEFE);
  static const statusGray = Color(0xFFE8E8E8);

  // Greens
  static const header = Color(0xFF93DE89);
  static const headerDeep = Color(0xFF89CF81);
  static const green = Color(0xFF93DE89);
  static const greenActive = Color(0xFF94DD8B);
  static const greenPale = Color(0xFFE2F9DD);
  static const greenDeep = Color(0xFF1F6718);
  static const greenSection = Color(0xFFE2F9DD);
  static const greenHeading = Color(0xFF4A7F40);
  static const logoGreen = Color(0xFF8EDF86);

  // Blues
  static const blue = Color(0xFF99B0EA);
  static const blueLight = Color(0xFFDDE6F8);
  static const blueChip = Color(0xFFD0DAF2);
  static const blueDark = Color(0xFF24375C);
  static const blueGray = Color(0xFF646E84);
  static const blueGraySoft = Color(0xFF5C6C88);

  // Accents
  static const beige = Color(0xFFF4E2D3);
  static const beigeBorder = Color(0xFFE5D0C0);
  static const brown = Color(0xFF573D31);
  static const red = Color(0xFFF77576);
  static const redText = Color(0xFF4C1E1E);
  static const cyan = Color(0xFF46BDCB);
  static const teal = Color(0xFF00B893);
  static const chipBlue = Color(0xFF556CE8);

  // Neutrals
  static const text = Color(0xFF757575);
  static const textDark = Color(0xFF666666);
  static const textSoft = Color(0xFF8A8A8A);
  static const textFaint = Color(0xFFA1A1A1);
  static const textDisabled = Color(0xFFB5B5B5);
  static const border = Color(0xFFDDDDDD);
  static const borderDark = Color(0xFFBDBDBD);
  static const borderField = Color(0xFFC9C9C9);
  static const divider = Color(0xFFE5E5E5);
  static const cover = Color(0xFFDEE4D9);
  static const chipGray = Color(0xFFA1A1A1);

  // Misc
  static const successCircle = Color(0xFF4C5847);
  static const driveBlue = Color(0xFF2684FC);
}

/// Roboto helpers so font sizes stay consistent across the app.
TextStyle ecoText({
  double size = 14,
  FontWeight weight = FontWeight.w400,
  Color color = EcoColors.text,
  double? height,
  double? letterSpacing,
  FontStyle? fontStyle,
  TextDecoration? decoration,
}) {
  return TextStyle(
    fontFamily: 'Roboto',
    fontSize: size,
    fontWeight: weight,
    color: color,
    height: height,
    letterSpacing: letterSpacing,
    fontStyle: fontStyle,
    decoration: decoration,
  );
}

ThemeData buildEcoTheme() {
  final base = ThemeData(
    useMaterial3: true,
    brightness: Brightness.light,
    fontFamily: 'Roboto',
    scaffoldBackgroundColor: EcoColors.bg,
    colorScheme: ColorScheme.fromSeed(
      seedColor: EcoColors.green,
      brightness: Brightness.light,
      primary: EcoColors.greenDeep,
      surface: EcoColors.bg,
    ),
  );

  return base.copyWith(
    splashFactory: InkRipple.splashFactory,
    highlightColor: Colors.transparent,
    hoverColor: const Color(0x0A000000),
    splashColor: const Color(0x14000000),
    textSelectionTheme: const TextSelectionThemeData(
      cursorColor: EcoColors.greenDeep,
      selectionColor: Color(0x5599B0EA),
      selectionHandleColor: EcoColors.greenDeep,
    ),
    dividerColor: EcoColors.divider,
    snackBarTheme: SnackBarThemeData(
      backgroundColor: const Color(0xFF323232),
      contentTextStyle: ecoText(size: 13, color: Colors.white),
      behavior: SnackBarBehavior.floating,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
      elevation: 3,
    ),
    dialogTheme: DialogThemeData(
      backgroundColor: Colors.white,
      surfaceTintColor: Colors.transparent,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(18)),
      titleTextStyle: ecoText(
        size: 17,
        weight: FontWeight.w700,
        color: const Color(0xFF333333),
      ),
      contentTextStyle: ecoText(size: 14, color: EcoColors.text, height: 1.4),
    ),
    bottomSheetTheme: const BottomSheetThemeData(
      backgroundColor: Colors.white,
      surfaceTintColor: Colors.transparent,
    ),
  );
}
