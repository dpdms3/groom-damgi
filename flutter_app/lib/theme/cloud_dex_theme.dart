// 구름담기 (Cloud Dex) — ThemeData
// 사용: MaterialApp(theme: buildCloudTheme(), ...)

import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';

import 'cloud_dex_tokens.dart';

TextStyle _wordmark({
  double? fontSize,
  Color? color,
  double? height,
  double? letterSpacing,
}) {
  return GoogleFonts.dongle(
    fontSize: fontSize,
    fontWeight: FontWeight.w700,
    height: height,
    letterSpacing: letterSpacing,
    color: color,
  );
}

TextStyle _serif({
  double? fontSize,
  FontWeight fontWeight = FontWeight.w500,
  double? height,
  double? letterSpacing,
  Color? color,
}) {
  return GoogleFonts.notoSerifKr(
    fontSize: fontSize,
    fontWeight: fontWeight,
    height: height,
    letterSpacing: letterSpacing,
    color: color,
  );
}

TextStyle _body({
  double? fontSize,
  FontWeight fontWeight = FontWeight.w400,
  double? height,
  double? letterSpacing,
  Color? color,
}) {
  return GoogleFonts.gowunDodum(
    fontSize: fontSize,
    fontWeight: fontWeight,
    height: height,
    letterSpacing: letterSpacing,
    color: color,
  );
}

ThemeData buildCloudTheme() {
  final base = ThemeData(useMaterial3: true, brightness: Brightness.light);

  final textTheme = TextTheme(
    // 로고/워드마크 전용
    displayLarge: _wordmark(
      fontSize: 56,
      height: 0.9,
      color: CloudColors.textPrimary,
    ),

    // 헤드라인, 발견 문구, 카드 제목
    headlineMedium: _serif(
      fontSize: 25,
      fontWeight: FontWeight.w500,
      height: 1.75,
      color: const Color(0xFF443F4A),
    ),
    titleLarge: _serif(
      fontSize: 23,
      fontWeight: FontWeight.w500,
      color: CloudColors.textPrimary,
    ),
    titleMedium: _serif(
      fontSize: 18,
      fontWeight: FontWeight.w300,
      color: CloudColors.textPrimary,
    ),
    displaySmall: _serif(
      fontSize: 27,
      fontWeight: FontWeight.w500,
      color: CloudColors.textPrimary,
    ),

    // 본문, 라벨, 숫자, 버튼
    bodyLarge: _body(fontSize: 15, color: CloudColors.textPrimary),
    bodyMedium: _body(fontSize: 13, color: CloudColors.textSecondary),
    bodySmall: _body(fontSize: 11, color: CloudColors.textFaint),
    labelLarge: _body(fontSize: 14, color: CloudColors.textPrimary),
    labelMedium: _body(fontSize: 12, color: CloudColors.textSecondary),
    labelSmall: _body(
      fontSize: 11,
      letterSpacing: 2,
      color: const Color(0xFF7C7382),
    ),
  );

  return base.copyWith(
    scaffoldBackgroundColor: CloudColors.background,
    colorScheme: base.colorScheme.copyWith(
      primary: CloudColors.accent,
      secondary: CloudColors.accentSoft,
      surface: CloudColors.surface,
      onPrimary: Colors.white,
      onSurface: CloudColors.textPrimary,
    ),
    textTheme: textTheme,
    floatingActionButtonTheme: const FloatingActionButtonThemeData(
      backgroundColor: CloudColors.accent,
      foregroundColor: Colors.white,
      shape: CircleBorder(),
      elevation: 0,
    ),
    chipTheme: ChipThemeData(
      backgroundColor: CloudColors.surface,
      selectedColor: CloudColors.accent,
      labelStyle: _body(fontSize: 12.5, color: CloudColors.textSecondary),
      secondaryLabelStyle: _body(fontSize: 12.5, color: Colors.white),
      shape: const StadiumBorder(),
      side: BorderSide.none,
      showCheckmark: false,
      padding: const EdgeInsets.symmetric(horizontal: 15, vertical: 8),
    ),
    cardTheme: CardThemeData(
      color: CloudColors.surface,
      elevation: 0,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(CloudRadius.card),
      ),
    ),
    progressIndicatorTheme: const ProgressIndicatorThemeData(
      color: CloudColors.accent,
      linearTrackColor: CloudColors.track,
      circularTrackColor: CloudColors.ringTrack,
    ),
    snackBarTheme: SnackBarThemeData(
      behavior: SnackBarBehavior.floating,
      backgroundColor: const Color(0xED3A3440),
      contentTextStyle: _body(fontSize: 13, color: Colors.white),
      shape: const StadiumBorder(),
    ),
  );
}

class CloudPrimaryButton extends StatelessWidget {
  const CloudPrimaryButton(this.label, {super.key, this.onTap});

  final String label;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      onTap: onTap,
      child: Container(
        width: double.infinity,
        padding: const EdgeInsets.all(16),
        alignment: Alignment.center,
        decoration: BoxDecoration(
          color: CloudColors.accent,
          borderRadius: BorderRadius.circular(CloudRadius.sheetBtn),
          boxShadow: CloudShadow.accent,
        ),
        child: Text(
          label,
          style: Theme.of(context).textTheme.labelLarge?.copyWith(
                color: Colors.white,
                fontWeight: FontWeight.w400,
              ),
        ),
      ),
    );
  }
}
