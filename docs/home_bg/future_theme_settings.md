# 출시 후 추가 기능: 홈 배경 테마 변경

현재 앱에서는 기본 홈 배경을 `dawn`으로 고정한다. 테마 변경은 출시 후 마이페이지 설정 화면에서 추가할 기능으로 분리한다.

## 적용할 때 필요한 자산

```yaml
flutter:
  assets:
    - assets/home_bg/cloudmark_bg_dawn.png
    - assets/home_bg/cloudmark_bg_day.png
    - assets/home_bg/cloudmark_bg_dusk.png
    - assets/home_bg/cloudmark_bg_night.png
```

## 상태 코드 예시

```dart
final ValueNotifier<HomeBackgroundTheme> homeBackgroundTheme =
    ValueNotifier<HomeBackgroundTheme>(HomeBackgroundTheme.dawn);

enum HomeBackgroundTheme {
  dawn,
  day,
  dusk,
  night;

  String get koreanLabel {
    return switch (this) {
      HomeBackgroundTheme.dawn => '새벽',
      HomeBackgroundTheme.day => '낮',
      HomeBackgroundTheme.dusk => '노을',
      HomeBackgroundTheme.night => '밤',
    };
  }

  String get assetPath {
    return switch (this) {
      HomeBackgroundTheme.dawn => 'assets/home_bg/cloudmark_bg_dawn.png',
      HomeBackgroundTheme.day => 'assets/home_bg/cloudmark_bg_day.png',
      HomeBackgroundTheme.dusk => 'assets/home_bg/cloudmark_bg_dusk.png',
      HomeBackgroundTheme.night => 'assets/home_bg/cloudmark_bg_night.png',
    };
  }
}
```

## 배경 위젯 예시

```dart
class CloudHomeBackground extends StatelessWidget {
  const CloudHomeBackground({super.key, required this.child});

  final Widget child;

  @override
  Widget build(BuildContext context) {
    return ValueListenableBuilder<HomeBackgroundTheme>(
      valueListenable: homeBackgroundTheme,
      builder: (context, theme, _) {
        return Stack(
          fit: StackFit.expand,
          children: [
            Image.asset(
              theme.assetPath,
              fit: BoxFit.cover,
              alignment: Alignment.topCenter,
            ),
            child,
          ],
        );
      },
    );
  }
}
```

## 마이페이지 설정 UI 예시

```dart
class ThemeSettingTile extends StatelessWidget {
  const ThemeSettingTile({super.key});

  @override
  Widget build(BuildContext context) {
    return ValueListenableBuilder<HomeBackgroundTheme>(
      valueListenable: homeBackgroundTheme,
      builder: (context, selectedTheme, _) {
        return Wrap(
          spacing: 8,
          runSpacing: 8,
          children: [
            for (final theme in HomeBackgroundTheme.values)
              ChoiceChip(
                label: Text(theme.koreanLabel),
                selected: selectedTheme == theme,
                onSelected: (_) => homeBackgroundTheme.value = theme,
              ),
          ],
        );
      },
    );
  }
}
```

## 연결 위치

- 마이페이지에 `설정` 섹션을 만든 뒤 `ThemeSettingTile`을 배치한다.
- 앱 시작 시 저장된 테마를 불러오려면 로컬 저장소가 필요하다.
- 현재 정책상 외부 패키지 추가 전에는 먼저 확인을 받고 진행한다.
