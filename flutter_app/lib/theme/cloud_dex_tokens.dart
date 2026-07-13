// 구름담기 (Cloud Dex) — 디자인 토큰
// HTML 프로토타입에서 1:1로 추출. Flutter 이식용.
//
// 사용: import 'cloud_dex_tokens.dart';  ->  CloudColors.accent, CloudRadius.card ...

import 'package:flutter/material.dart';

/// 색상 토큰 -----------------------------------------------------------------
class CloudColors {
  // 브랜드
  static const Color accent = Color(0xFFEF9D74); // Primary / CTA / 활성
  static const Color accentSoft = Color(0xFFF6C39C); // accent 그라데이션 끝

  // 표면
  static const Color background = Color(0xFFFBF5F1); // 앱 배경
  static const Color surface = Color(0xFFFFFFFF); // 카드 · 시트
  static const Color surfaceWarm = Color(0xFFFFFAF7); // 구름 카드

  // 텍스트
  static const Color textPrimary = Color(0xFF4A3F48); // 제목 · 강조
  static const Color textSecondary = Color(0xFF8A8090); // 본문 · 설명
  static const Color textMuted = Color(0xFFB0A6AE); // 비활성 · 캡션
  static const Color textFaint = Color(0xFFA99FA8); // 카드 캡션

  // 상태
  static const Color lockSurface = Color(0xFFF1ECEF); // 미발견 카드
  static const Color lockBorder = Color(0xFFDACFD6); // dashed 테두리
  static const Color track = Color(0xFFF1E9EC); // 점수/진행 바 트랙
  static const Color ringTrack = Color(0xFFEEE3EA); // 진행률 링 트랙

  // 테마 accent 변형 (dawn 기본)
  static const Color accentDawn = Color(0xFFEF9D74);
  static const Color accentDay = Color(0xFF5E9FD6);
  static const Color accentDusk = Color(0xFFC07FA6);
}

/// 그라데이션 -----------------------------------------------------------------
class CloudGradients {
  // 하늘 헤더 (dawn): 위→아래
  static const LinearGradient skyHeader = LinearGradient(
    begin: Alignment.topCenter,
    end: Alignment.bottomCenter,
    colors: [Color(0xFFFCE8DC), Color(0xFFF0E5F0), Color(0xFFDCEBF6)],
    stops: [0.0, 0.58, 1.0],
  );

  // 노을 하늘
  static const LinearGradient sunset = LinearGradient(
    begin: Alignment.topLeft,
    end: Alignment.bottomRight,
    colors: [Color(0xFFFFC79A), Color(0xFFF2A3A0), Color(0xFFC98FB0)],
  );

  // accent (버튼 · 링 · 지역 버블)
  static const LinearGradient accent = LinearGradient(
    begin: Alignment.topLeft,
    end: Alignment.bottomRight,
    colors: [Color(0xFFEF9D74), Color(0xFFF6C39C)],
  );

  // 밤하늘
  static const LinearGradient night = LinearGradient(
    begin: Alignment.topCenter,
    end: Alignment.bottomCenter,
    colors: [Color(0xFF232C54), Color(0xFF3A4674)],
  );
}

/// 간격 · 8pt 그리드 ----------------------------------------------------------
class CloudSpace {
  static const double xs = 4;
  static const double sm = 8;
  static const double md = 12;
  static const double lg = 16;
  static const double screen = 22; // 화면 좌우 패딩(18~22)
  static const double section = 26; // 섹션 간격
}

/// 화면 레이아웃 기준 ---------------------------------------------------------
class CloudLayout {
  static const double maxContentWidth = 560;
  static const double detailContentWidth = 520;
  static const double screenPadding = 20;
  static const double headerTopPadding = 18;
  static const double pageTopGap = 16;
  static const double sectionGap = 16;
  static const double bottomNavClearance = 116;
}

/// 모서리 radius -------------------------------------------------------------
class CloudRadius {
  static const double tile = 8; // 달력/작은 타일
  static const double chipTrack = 12;
  static const double card = 18; // 카드 기본
  static const double sheetBtn = 16; // 버튼 · 인풋
  static const double headerSheet = 28; // 헤더 · 바텀시트 상단
  static const double pill = 999; // 칩 · 원형
}

/// 그림자 elevation ----------------------------------------------------------
class CloudShadow {
  static const List<BoxShadow> card = [
    BoxShadow(color: Color(0x1FA08C96), blurRadius: 16, offset: Offset(0, 6)),
  ];
  static const List<BoxShadow> raised = [
    BoxShadow(color: Color(0x29A08C96), blurRadius: 24, offset: Offset(0, 10)),
  ];
  static const List<BoxShadow> accent = [
    BoxShadow(color: Color(0x6BDC966E), blurRadius: 18, offset: Offset(0, 8)),
  ];
}

/// 모션 ----------------------------------------------------------------------
class CloudMotion {
  static const Duration screenTransition = Duration(milliseconds: 380);
  static const Duration sheetIn = Duration(milliseconds: 500);
  static const Duration aiAnalyze = Duration(milliseconds: 1600);
  static const Curve ease = Curves.easeOut;
}
