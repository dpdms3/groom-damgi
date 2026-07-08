# 구름담기 작업 CONTEXT

이 문서는 다음 작업자가 지금까지의 작업을 바로 이어서 진행할 수 있도록 정리한 문서입니다.

## 프로젝트 개요

- 프로젝트명: 구름담기
- 목적: 사용자가 오늘의 하늘을 촬영하면 AI가 구름을 분석하고, 도감/배지/지도/공유 기능으로 확장되는 모바일 앱 콘셉트 프로토타입
- 현재 상태: Flutter 홈 화면 프로토타입, 로컬 랜딩페이지, 디자인 에셋, 기획 문서 초안 생성 완료

## 현재 주요 산출물

- Flutter 앱 폴더: `flutter_app/`
- Flutter 앱 홈 화면: `flutter_app/lib/main.dart`
- Flutter 웹 진입 파일: `flutter_app/web/index.html`
- 홈페이지 폴더: `homepage/`
- 랜딩페이지: `homepage/index.html`
- 랜딩페이지 스타일: `homepage/styles.css`
- 관리자/권한자 폴더: `admin/`
- 공용 디자인 에셋: `shared_assets/design/`
- 제품 계획 문서: `docs/product-plan.md`
- 뱃지/업적 문서: `docs/badges.md`
- 디자인 방향 문서: `docs/design-direction.md`
- 사용 프롬프트 기록: `docs/prompts.md`
- 프로젝트 README: `README.md`

## 구현된 Flutter 홈 화면

현재 `flutter_app/lib/main.dart`에 외부 패키지 없이 Material 3와 `CustomPainter` 기반으로 홈 화면을 구현했다.

포함된 영역:

- 상단 브랜드 영역
  - 앱명: 구름담기
  - 설명: AI가 구름을 판별하고 도감을 채워요
- 오늘의 하늘카드
  - 찍은 사진 영역
  - 구름 종류
  - 날짜
  - 위치
  - 하늘 특징
  - 오늘 촬영 사진이 없을 경우 촬영하기 버튼을 보여줄 수 있도록 구조 반영
- 촬영 버튼
  - 문구: 오늘의 구름 촬영하기
- 오늘의 희귀 하늘 알림
  - 예: 핑크 노을 가능성 높음, 서울 84명 발견
- 기능 바로가기
  - 하늘 지도
  - 사진 점수: 전체 점수와 구도/색감/선명도 세부 점수 표시
  - 타임랩스
  - AI 설명: 구름 명칭이 아니라 해당 종류의 특징/생성 원리 설명 표시
- 도감 진행률
  - 기본 구름 도감
  - 희귀 구름 도감
  - 특별한 구름 도감
  - 하늘 현상 도감
  - 기본/희귀/특별/현상 칩을 누르면 선택한 도감만 표시
  - 막대 그래프 대신 그림 카드형 도감으로 표시
  - 수집한 항목은 그림과 이름 표시
  - 미수집 항목은 회색 잠금 상태이며 자물쇠만 표시
  - 상단에 실제 클릭 가능한 기본/희귀/특별/현상 선택 칩 UI 배치
- 최근 뱃지 영역
  - 획득한 뱃지: 색과 아이콘 표시
  - 미획득 뱃지: 회색 잠금 상태로 자물쇠만 표시
- 오늘의 하늘 피드 진입 버튼
  - 버튼을 누르면 `SkyFeedScreen`으로 이동
  - 여러 사람이 찍은 구름 사진 카드와 공감 버튼 표시

## 랜딩페이지 구성

`homepage/index.html`은 브라우저에서 바로 열 수 있는 로컬 HTML 페이지다.

섹션 구성:

- 히어로
  - 브랜드명 구름담기
  - AI 구름 판별, 도감, 배지, 지도, 하이라이트 영상 방향 소개
  - 앱 미리보기 형태의 휴대폰 목업
- 핵심기능소개
  - AI 구름 분석
  - 닮은 모양 찾기
  - 나만의 구름 도감
  - 나만의 하늘 지도
  - 오늘의 하늘 공유
  - 배지와 업적
- 앱 미리보기
  - 하늘을 촬영
  - AI가 구름 종류와 닮은 모양 분석
  - 기본/희귀/특별한 구름/하늘 현상 도감에 저장
  - 촬영 날짜와 위치로 나만의 하늘 지도 완성
  - 오늘의 하늘을 함께 공유
- 뱃지와 업적
  - 뱃지 이름과 획득 조건 카드 목록
- 출시예정 CTA
  - 이메일 입력 UI

## 제품 기능 방향

핵심 기능:

- 오늘 만난 하늘을 촬영하면 AI가 권운, 적운, 층운 등 구름 종류를 분석
- 구름 이름, 특징, 생성 원리 등 간단 정보 제공
- AI가 동물/사물/캐릭터처럼 보이는 구름 모양도 분석
- 닮은 모양은 특별한 구름 도감에 기록
- 촬영한 구름은 자동으로 도감에 등록
- 촬영 날짜와 위치를 저장해 나만의 하늘 지도 생성
- 다른 사람이 오늘 촬영한 하늘을 둘러보고 공감 가능
- 구름 발견, 도감 완성, 연속 촬영 등으로 뱃지와 업적 획득

도감 구조:

- 기본 구름 도감
- 희귀 구름 도감
- 특별한 구름 도감
- 하늘 현상 도감

## 뱃지/업적 이름

`docs/badges.md`에 정리되어 있다.

현재 대표 뱃지:

- 첫 구름 분석: 첫 분석의 하늘
- 무지개 촬영: 무지개 포착자
- 특별한 모양 구름 발견: 상상 구름 발견
- 계절 컬렉션 완성: 계절 수집가
- 7일 연속 촬영: 7일의 하늘
- 5개 지역 촬영: 하늘 여행자
- 희귀 구름 발견: 희귀 하늘 탐험가
- 좋아요 목표 달성: 공감받은 하늘
- 기본 구름 도감 완성: 기본 구름 마스터

## 디자인 에셋

`shared_assets/design/`에 SVG 기반 에셋을 생성했다.

- 앱 아이콘 후보 3개
  - `shared_assets/design/app-icon-01.svg`
  - `shared_assets/design/app-icon-02.svg`
  - `shared_assets/design/app-icon-03.svg`
- 로고/워드마크
  - `shared_assets/design/logo-wordmark.svg`
- 컬러 팔레트
  - `shared_assets/design/palette.svg`
- 하늘/구름 배경
  - `shared_assets/design/sky-background.svg`
- 앱 미리보기용 스크린샷 5장
  - `shared_assets/design/screenshots/screen-01-home.svg`
  - `shared_assets/design/screenshots/screen-02-camera.svg`
  - `shared_assets/design/screenshots/screen-03-atlas.svg`
  - `shared_assets/design/screenshots/screen-04-badge.svg`
  - `shared_assets/design/screenshots/screen-05-feed.svg`

## 확인 방법

랜딩페이지 확인:

```bash
explorer.exe homepage\index.html
```

Flutter 코드 검증:

```bash
cd flutter_app
flutter analyze
flutter build web
```

Flutter 웹 서버로 확인:

```bash
cd flutter_app
flutter run -d web-server --web-hostname 127.0.0.1 --web-port 8081
```

브라우저에서:

```text
http://127.0.0.1:8081
```

참고:

- `flutter run -d chrome`은 실행은 되지만 이 환경에서는 로그상 `Application finished.`로 바로 종료되는 경우가 있었다.
- 그래서 화면 확인은 `web-server` 방식이 더 안정적이었다.
- Windows 데스크톱 실행은 아직 `windows/` 폴더가 없어 실패했다. 필요하면 `flutter create --platforms=windows .` 후 `flutter run -d windows`를 사용한다.

## 검증 이력

아래 명령은 여러 차례 정상 통과했다.

```bash
cd flutter_app
flutter analyze
flutter build web
```

최근 검증 결과:

- `flutter analyze`: No issues found
- `flutter build web`: Built `build\web`

## 현재 Git 상태

저장소는 초기 커밋 이후 작업 파일들이 아직 커밋되지 않은 상태다.

현재 주요 변경:

- 수정됨
  - `.gitignore`
  - `README.md`
- 새 파일/폴더
  - `analysis_options.yaml`
  - `admin/`
  - `docs/`
  - `flutter_app/`
  - `homepage/`
  - `shared_assets/`

## 다음 작업 후보

1. 실제 화면 전환 구조 추가
   - 홈
   - 촬영
   - AI 분석 결과
   - 도감
   - 지도
   - 피드

2. 도감 화면 구현
   - 기본/희귀/특별한 구름/하늘 현상 탭
   - 수집 완료/미수집 카드 구분

3. 뱃지 화면 구현
   - 획득/미획득 필터
   - 뱃지 상세 조건

4. 촬영 후 결과 화면 구현
   - 구름 종류
   - 닮은 모양
   - AI 설명
   - 사진 점수
   - 도감 등록 완료 UI

5. 랜딩페이지 추가 개선
   - 실제 Flutter 홈 화면과 더 비슷한 미리보기 이미지 갱신
   - CTA 문구 정리
   - 모바일 반응형 확인

6. 커밋 준비
   - `cd flutter_app`
   - `flutter analyze`
   - `flutter build web`
   - `git status`
   - 커밋 메시지 예: `feat: add groom damgi prototype`

## 주의사항

- 현재 앱은 실제 AI 분석, 카메라, 위치, 서버 연동 없이 UI/기획 프로토타입 단계다.
- 한글 파일은 UTF-8 기준으로 정상 작성되어 있다. PowerShell 출력에서 한글이 깨져 보일 때는 `Get-Content -Encoding UTF8`을 사용한다.
- 디자인 에셋은 SVG 기반이며, 실제 생성형 이미지나 PNG 에셋은 아직 사용하지 않았다.
