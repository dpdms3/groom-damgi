# 구름담기

오늘의 하늘을 촬영하고 구름 도감을 채우는 모바일 앱 콘셉트 프로토타입입니다.

## 이번 산출물

- Flutter 앱: `flutter_app/`
- Flutter 홈 화면: `flutter_app/lib/main.dart`
- 로컬 랜딩페이지: `homepage/index.html`
- 관리자/권한자 영역: `admin/`
- 공용 디자인 에셋: `shared_assets/design/`
- 디자인 방향 정리: `docs/design-direction.md`
- 기능 구현 계획: `docs/product-plan.md`
- 뱃지/업적 이름 정리: `docs/badges.md`
- 사용 프롬프트 기록: `docs/prompts.md`

## 로컬에서 보기

랜딩페이지는 브라우저에서 `homepage/index.html`을 열면 됩니다.

Flutter 앱은 `flutter_app` 폴더에서 실행합니다.

```bash
cd flutter_app
flutter pub get
flutter run
```

검증 완료:

```bash
cd flutter_app
flutter analyze
flutter build web
```
