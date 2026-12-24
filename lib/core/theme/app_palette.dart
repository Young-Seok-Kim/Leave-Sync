import 'package:flutter/material.dart';

/// 앱 전체 색상. 앱 아이콘(바다·모래사장·파라솔)에서 가져왔다.
/// 색을 바꾸고 싶으면 이 파일의 값만 수정하면 된다.
class AppPalette {
  const AppPalette._();

  /// 바다. 홈 상단 면, 버튼, 선택 표시
  static const Color brand = Color(0xFF0B6FAE);

  /// 깊은 바다. 이미 쓴 연차가 뜯겨 나간 자리
  static const Color deep = Color(0xFF07507F);

  /// 모래. 아직 남아 있는 연차 쿠폰
  static const Color sand = Color(0xFFFFDFA6);

  /// 산호. 다른 주기 연차 표시, 오류, 로그아웃 (흰 바탕 글자로 읽히는 진하기)
  static const Color accent = Color(0xFFC2333F);

  /// 글자
  static const Color ink = Color(0xFF12314A);

  /// 보조 글자
  static const Color sub = Color(0xFF4E6678);

  /// 지난 휴가의 글자와 바탕
  static const Color past = Color(0xFF6A7075);
  static const Color pastBackground = Color(0xFFF3F4F5);
  static const Color pastHeading = Color(0xFFE1E4E6);
  static const Color pastHeadingText = Color(0xFF565C61);

  /// 구분선, 테두리
  static const Color line = Color(0xFFD5E1E8);

  /// 화면 배경
  static const Color background = Colors.white;

  /// 선택된 칩·기간 띠 배경용 연한 물빛
  static const Color brandLight = Color(0xFFDDF1F7);

  /// 테두리용 연한 물빛
  static const Color brandLighter = Color(0xFFA9D6E8);

  /// 산호 연한 배경
  static const Color accentLight = Color(0xFFFFE9E4);

  /// 달력의 토요일
  static const Color saturday = Color(0xFF2A6FD6);

  /// 큰 숫자와 제목 글꼴 (도현체, OFL 1.1). 본문은 시스템 글꼴
  static const String display = 'DoHyeon';

  static ThemeData theme() {
    final base = ThemeData(
      useMaterial3: true,
      colorScheme: ColorScheme.fromSeed(
        seedColor: brand,
        primary: brand,
        secondary: accent,
        surface: Colors.white,
        onSurface: ink,
        onSurfaceVariant: sub,
        outline: sub,
        outlineVariant: line,
        error: accent,
      ),
      scaffoldBackgroundColor: background,
    );
    final field = OutlineInputBorder(
      borderRadius: BorderRadius.circular(10),
      borderSide: const BorderSide(color: line, width: 1.5),
    );
    return base.copyWith(
      textTheme: base.textTheme.apply(bodyColor: ink, displayColor: ink),
      appBarTheme: const AppBarTheme(
        backgroundColor: background,
        foregroundColor: ink,
        surfaceTintColor: Colors.transparent,
        scrolledUnderElevation: 0,
        titleTextStyle: TextStyle(fontFamily: display, fontSize: 24, color: ink),
      ),
      dividerTheme: const DividerThemeData(color: line, space: 1, thickness: 1),
      inputDecorationTheme: InputDecorationTheme(
        border: field,
        enabledBorder: field,
        labelStyle: const TextStyle(color: sub),
        helperStyle: const TextStyle(color: sub),
        hintStyle: const TextStyle(color: sub),
      ),
      elevatedButtonTheme: ElevatedButtonThemeData(style: ElevatedButton.styleFrom(elevation: 0)),
    );
  }
}
