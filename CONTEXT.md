# 구름담기 CURRENT CONTEXT

새 대화에서 이 문서를 먼저 읽고 현재 상태부터 확인한다.

## 프로젝트

- 루트: `C:\Users\gaebal-winwin\Desktop\etrancnc\groom-damgi`
- Flutter 사용자 앱: `flutter_app/`
- React + Vite 랜딩페이지: `homepage/`
- 현재 Git 브랜치: `main`
- 마지막 커밋: `89ad6d5 feat: add shared feed foundation`
- Flutter 앱은 모바일 프레임 기반 UI이며 Web과 Android를 지원한다.

## 반드시 지킬 요청 기준

- 기능을 임의로 추가하지 않는다.
- 기존 폴더 구조와 디자인을 크게 바꾸지 않는다.
- 외부 패키지는 사용자 승인 없이 추가하지 않는다.
- 오류나 애매한 요구는 크게 판단해서 수정하기 전에 사용자에게 확인한다.
- 모바일/데스크톱에서 레이아웃이 깨지지 않아야 한다.
- Flutter 코드 수정 후 `flutter analyze`, `flutter build web`을 실행한다.
- Android 관련 수정은 Android 빌드 또는 에뮬레이터 실행도 확인한다.
- 구름담기의 조용하고 감성적인 파스텔 분위기를 유지한다.

## 현재 데이터 구조

- 개인 촬영 기록: `SkyCapture`
- AI 결과: `AiAnalysisResult`
- 앱 상태: `AppState`
- 도감: 중복 없는 `cloudType` 기준
- 담은 하늘: 성공적으로 저장된 촬영 횟수 기준
- 피드: 개인 촬영 기록과 분리된 `FeedPost`/`RemoteFeedPost`
- 로컬 저장: `storage/local_app_storage.dart`
- AI 분석 교체 구조: `CloudAnalysisService` + `MockCloudAnalysisService`
- 도감/배지 고정 데이터: `data/cloud_dex_catalog.dart`, `data/badge_catalog.dart`
- 출시 기본 상태는 빈 데이터이며 seed/demo 데이터는 별도로 유지한다.

## Supabase 공용 피드 상태

- `supabase_flutter` 연결 구조가 있다.
- 설정은 코드 하드코딩이 아니라 다음 `--dart-define`을 사용한다.
  - `SUPABASE_URL`
  - `SUPABASE_ANON_KEY`
- 사용자 앱은 anonymous auth의 `auth.uid()`를 사용자 ID로 사용한다.
- 공용 피드 Repository:
  - `data/feed/feed_repository.dart`
  - `data/feed/supabase_feed_repository.dart`
- 테이블: `feed_posts`
- Storage 버킷: `feed-images`
- 한 사용자당 피드 글 하나를 upsert하는 방향이다.
- 도감, 달력, 마이페이지, 전체 `SkyCapture`는 아직 로컬 상태다.
- Supabase 실제 업로드 검증에는 콘솔 테이블, 버킷, Auth, RLS 설정과 환경값이 필요하다.

## Android 카메라 최신 작업

- `flutter_app/android/` 플랫폼 파일을 생성했다.
- Manifest에 인터넷, 카메라, coarse/fine location 권한이 있다.
- Android 실제 카메라를 위해 `camera: ^0.12.0+2`를 추가했다.
- 플랫폼별 카메라 구현:
  - Web: `lib/camera_preview_pane_web.dart`
  - Android/모바일: `lib/camera_preview_pane_mobile.dart`
  - fallback: `lib/camera_preview_pane_stub.dart`
- Android 촬영 결과는 JPG를 data URL로 바꿔 기존 Mock AI 흐름에 전달한다.
- 비하늘 사진은 `isSkyPhoto == false`로 저장을 막는 구조다.
- 촬영 성공 시에만 `SkyCapture`와 도감/달력/마이페이지 상태가 변경된다.
- 에뮬레이터 ID: `emulator-5554`
- Android 앱 ID는 아직 `com.example.groom_damgi`다.

## 최근 검증 결과

- `flutter analyze`: 통과
- `flutter build web`: 통과
- `flutter build apk --debug`: 통과
- `flutter run -d emulator-5554 --no-resident`: 설치 및 실행 성공
- Android 네이티브 카메라 프리뷰와 카메라 사용 표시 확인
- 상세 기록: `docs/daily-report-2026-07-16.md`

## 현재 커밋되지 않은 변경

- Android 플랫폼 파일
- `camera` 패키지 및 lockfile
- 모바일 카메라 프리뷰/촬영 구현
- 카메라 export와 셔터 터치 영역 조정
- `docs/daily-report-2026-07-16.md`

작업 시작 전 반드시 `git status --short`로 실제 변경 상태를 다시 확인한다. 사용자 변경을 되돌리지 않는다.

## 다음 작업 후보

1. 실제 Android 기기에서 하늘 사진 촬영과 저장 흐름 확인
2. 저장된 촬영 사진을 Supabase 피드에 공유해 Storage/DB 업로드 검증
3. Android 위치 권한 요청과 실제 위치 저장 확인
4. 배포 전 패키지명, 앱 이름, 앱 아이콘 정리
5. 최신 Android 카메라 작업을 사용자 승인 후 커밋/푸시

## 실행 명령

```powershell
cd C:\Users\gaebal-winwin\Desktop\etrancnc\groom-damgi\flutter_app
flutter run -d chrome
flutter run -d emulator-5554
```

Supabase 연결 실행:

```powershell
flutter run -d emulator-5554 --dart-define=SUPABASE_URL="..." --dart-define=SUPABASE_ANON_KEY="..."
```

## 새 대화 시작 문구

`루트의 CONTEXT.md를 읽고 git status를 확인한 다음, 현재 상태를 짧게 요약해줘. 아직 코드는 수정하지 마.`
