# 구름담기 작업 정리 - 2026-07-16

## 작업 목표

구름담기 Flutter 앱을 Chrome Web이 아니라 Android 에뮬레이터에서 실제 Android 앱으로 실행하고, 실제 카메라 프리뷰와 촬영 흐름을 확인할 수 있도록 정리했다.

## 오늘 진행한 내용

### 1. Android 앱 실행 환경 정리

- `flutter_app` 프로젝트에 Android 플랫폼 폴더가 있는지 확인했다.
- Android 플랫폼 파일이 부족해 `flutter create --platforms=android .` 방식으로 Android 실행에 필요한 기본 파일을 추가했다.
- 기존 `lib/`, `assets/`, `pubspec.yaml`의 앱 로직과 디자인은 유지했다.
- Android 에뮬레이터 기기 ID를 확인했다.

확인된 에뮬레이터:

```powershell
emulator-5554
```

실행 명령어:

```powershell
cd C:\Users\gaebal-winwin\Desktop\etrancnc\groom-damgi\flutter_app
flutter run -d emulator-5554
```

Supabase 환경값이 필요한 경우:

```powershell
flutter run -d emulator-5554 --dart-define=SUPABASE_URL="..." --dart-define=SUPABASE_ANON_KEY="..."
```

### 2. Android 권한 설정

`AndroidManifest.xml`에 Android 앱 실행에 필요한 권한을 확인하고 추가했다.

파일:

```text
flutter_app/android/app/src/main/AndroidManifest.xml
```

추가/확인한 권한:

- `android.permission.INTERNET`
- `android.permission.CAMERA`
- `android.permission.ACCESS_COARSE_LOCATION`
- `android.permission.ACCESS_FINE_LOCATION`

카메라 권한 팝업이 보이지 않았던 이유도 확인했다. Manifest에 권한을 추가하는 것만으로 팝업이 뜨는 것이 아니라, 앱이 실제 카메라를 열 때 Android가 권한을 요청한다. 테스트 시점에는 이미 `CAMERA: granted=true` 상태라 권한 팝업이 다시 뜨지 않았다.

### 3. `camera` 패키지 도입

Android에서 실제 카메라 프리뷰와 촬영을 구현하기 위해 `camera` 패키지를 추가했다.

추가된 의존성:

```yaml
camera: ^0.12.0+2
```

변경 파일:

```text
flutter_app/pubspec.yaml
flutter_app/pubspec.lock
```

### 4. Android 실제 카메라 프리뷰/촬영 구현

기존에는 Web 카메라와 Android stub이 분리되어 있었다.

기존 구조:

- Web: `camera_preview_pane_web.dart`
- Android/기타: `camera_preview_pane_stub.dart`

오늘 추가한 구조:

- Android/모바일: `camera_preview_pane_mobile.dart`

변경 내용:

- `camera_preview_pane.dart`에서 플랫폼별 export를 분리했다.
- Web에서는 기존 Web 카메라 구현을 유지한다.
- Android에서는 `CameraController`를 사용해 실제 카메라 프리뷰를 띄운다.
- 촬영 시 JPG 파일을 읽어 base64 data URL로 변환한다.
- 기존 Mock AI 분석 함수가 이미 `photoDataUrl`을 받는 구조라, Android 촬영 결과도 같은 흐름으로 연결했다.

관련 파일:

```text
flutter_app/lib/camera_preview_pane.dart
flutter_app/lib/camera_preview_pane_mobile.dart
flutter_app/lib/camera_preview_pane_stub.dart
flutter_app/lib/main.dart
```

### 5. 카메라 화면 문구 정리

Android 앱에서 카메라 화면에 “Chrome에서 카메라를 사용할 수 있어요”라고 보여 혼동이 있었다.

수정 내용:

- Android/기타 stub 문구를 Chrome 기준 문구에서 Android 앱 기준 문구로 변경했다.
- 실제 Android에서는 새 모바일 카메라 구현을 사용하므로 Chrome 문구가 나오지 않는다.

### 6. 셔터 버튼 터치 영역 조정

에뮬레이터에서 adb 좌표로 셔터 버튼을 누를 때 반응이 애매한 문제가 있었다.

수정 내용:

- 셔터 버튼의 시각적 크기와 디자인은 유지했다.
- 실제 터치 가능한 영역만 조금 넓혔다.
- 기존 UI 무드는 유지했다.

관련 파일:

```text
flutter_app/lib/main.dart
```

### 7. Mock AI 분석 흐름 연결 확인

촬영 결과는 기존 흐름 그대로 아래 순서로 이어진다.

```text
Android camera 촬영
→ JPG 파일 생성
→ base64 data URL 변환
→ MockCloudAnalysisService.analyze()
→ isSkyPhoto 확인
→ SkyCapture 저장 여부 결정
→ 도감/달력/마이페이지 반영
```

현재 Mock AI에는 하늘 사진 여부를 판정하는 로직이 있다.

- 하늘 사진이면 저장 가능
- 하늘/구름이 충분히 보이지 않으면 저장하지 않음

에뮬레이터 기본 카메라 장면은 체크무늬/실내 장면이라 하늘 사진으로 판정되지 않을 수 있다. 이 경우 저장되지 않는 것이 현재 정책상 맞다.

### 8. Supabase 업로드 흐름 확인

Supabase 업로드는 촬영 직후 자동으로 실행되는 것이 아니라, 사용자가 피드 작성 화면에서 공유할 때 실행되는 구조다.

현재 흐름:

```text
사진 촬영
→ SkyCapture로 개인 기록 저장
→ 피드 화면에서 공유하기
→ Supabase Storage에 이미지 업로드
→ feed_posts 테이블 upsert
```

오늘은 Android 실제 카메라 촬영 결과가 기존 `photoDataUrl` 기반 흐름에 들어갈 수 있도록 연결했다. 다만 에뮬레이터 장면이 하늘 사진으로 판정되지 않으면 SkyCapture가 생성되지 않아 Supabase 업로드 단계까지는 진행되지 않는다.

## 검증 결과

아래 검증을 실행했다.

```powershell
flutter analyze
```

결과:

```text
No issues found!
```

```powershell
flutter build apk --debug
```

결과:

```text
Built build\app\outputs\flutter-apk\app-debug.apk
```

```powershell
flutter build web
```

결과:

```text
Built build\web
```

```powershell
flutter run -d emulator-5554 --no-resident
```

결과:

- Android 에뮬레이터에 앱 설치 성공
- Chrome Web이 아니라 `com.example.groom_damgi/.MainActivity` Android 앱으로 실행됨
- Android 카메라 프리뷰가 실제로 열림
- Android 상태 표시줄에 카메라 사용 표시가 뜨는 것 확인
- 앱 권한 상태에서 `CAMERA: granted=true` 확인

## 현재 남은 이슈 / 참고 사항

- 실제 Android 카메라 프리뷰는 연결되었지만, 에뮬레이터 기본 카메라 장면은 하늘 사진이 아니라 Mock AI에서 저장을 막을 수 있다.
- 실제 기기에서 하늘을 촬영하면 더 자연스럽게 검증할 수 있다.
- 현재 앱 ID는 Flutter 기본값인 `com.example.groom_damgi` 상태다. 배포 전에는 실제 패키지명으로 변경이 필요하다.
- Supabase 업로드 검증은 “하늘 사진으로 저장된 SkyCapture”가 있어야 피드 공유 단계에서 확인 가능하다.
- 현재 작업 내용은 문서 작성 시점 기준 커밋 전 변경 사항이다.

## 다음 작업 제안

1. 실제 Android 기기에서 하늘 사진 촬영 테스트
2. Mock AI의 하늘 사진 판정 기준을 테스트용/운영용으로 분리할지 검토
3. Android 위치 권한 요청과 실제 위치 저장도 네이티브 기준으로 연결
4. 저장된 촬영 기록을 피드 작성 화면에서 Supabase에 업로드하는 흐름 실기기 검증
5. 배포 전 Android 패키지명, 앱 이름, 아이콘 정리

