# Build & Run + Tuist 모듈 구조

> 빌드 명령, Tuist 모듈화 구조, 의존성 방향에 대한 상세 레퍼런스.
> 핵심 요약은 `CLAUDE.md` 참고.

- 작성자: 제옹(euijjang97)

## Build & Run

빌드 축은 `Galpi/`(Tuist) 하나입니다. 레거시 xcodeproj 를 함께 굴리는 프로젝트라면
`### Galpi (xcodeproj)` 절을 아래에 추가하고, 어느 쪽이 신규 작업 기준인지 명시합니다.

### Galpi (Tuist)

Tuist 버전은 `Galpi/mise.toml` 로 팀 전원 고정됩니다. Makefile이 `mise exec --` 래퍼를 제공하므로 **로컬 tuist 버전 차이가 발생하지 않습니다**.

```bash
cd Galpi

# 최초 1회 (신규 팀원)
brew install mise      # mise가 없다면
make bootstrap         # mise.toml 기반 tuist 설치
make install           # tuist install (외부 패키지는 현재 없음)

# 일상 작업
make generate          # .xcworkspace 생성
make open              # Xcode 열기 (없으면 자동 generate)
make test              # xcodebuild 테스트 (기본 스킴 Galpi-Workspace = 전 모듈)
make doctor            # 환경 진단 (mise/tuist/xcode 버전)
make reset             # 꼬였을 때 전체 초기화
make help              # 전체 타겟 목록
```

> `make build`·`make test` 의 기본 `DESTINATION` 은 `platform=iOS Simulator,name=iPhone 17 Pro`
> 입니다(`Galpi/Makefile:19`). 그 이름의 시뮬레이터가 없는 머신에서는 xcodebuild 가 destination 을
> 찾지 못하므로, 설치된 시뮬레이터 이름으로 직접 넘깁니다.
> 예: `make test DESTINATION='platform=iOS Simulator,name=iPhone 17'`
> (설치된 이름은 `xcrun simctl list devices available` 로 확인)

- 단일 모듈만 볼 때는 `SCHEME=GalpiKit` 처럼 스킴을 넘깁니다(`Galpi/Makefile:15-17`).
- 빌드 번호는 `TUIST_BUILD_NUMBER=42 make generate` 로 올립니다. 기본값 `1` 은 로컬용입니다
  (`Galpi/Tuist/ProjectDescriptionHelpers/Settings+Recommended.swift:3-11`).
  Xcode Cloud 는 `Galpi/ci_scripts/ci_post_clone.sh` 가 `CI_BUILD_NUMBER` 를 넘겨 generate 까지 마칩니다.

자세한 사용법은 `Galpi/MAKEFILE_GUIDE.md` 참고.

## Tuist 모듈 구조 (Galpi)

`Galpi/` 폴더가 Tuist 기반 모듈화 프로젝트의 루트입니다.

### 버전 관리 & 빌드 래퍼

| 파일 | 역할 |
|------|------|
| `mise.toml` | Tuist 버전 고정 (현재 `4.155.0`) — 팀 전원 동일 버전 보장 |
| `Makefile` | `mise exec -- tuist …` 래퍼. 모든 Tuist/xcodebuild 명령의 **표준 진입점** |
| `MAKEFILE_GUIDE.md` | 팀원용 사용 가이드 |

> Tuist 버전을 올릴 때는 **`mise.toml` 만** 수정하고 PR 본문에 릴리스 노트를 첨부합니다.
> Makefile / 로컬 tuist 설치는 손대지 않습니다.

### 전체 구조

```
Galpi/
├── Makefile                       # 빌드/생성 래퍼 (mise exec 기반)
├── MAKEFILE_GUIDE.md              # 팀원용 사용 가이드
├── mise.toml                      # tuist 버전 고정
├── Project.swift                  # 앱(Galpi) + 공유 확장(GalpiShare) 타겟 정의
├── Workspace.swift                # 워크스페이스 — ".", "Core/*", "Features/*"
├── Tuist.swift                    # Tuist 시스템 설정
├── Galpi.entitlements             # 앱: iCloud(CloudKit) · App Group · aps-environment
├── GalpiShare.entitlements        # 공유 확장: iCloud(CloudKit) · App Group
├── ci_scripts/ci_post_clone.sh    # Xcode Cloud: mise 설치 → bootstrap → install → generate
├── Tuist/
│   ├── Package.swift              # SPM 외부 의존성 — 비어 있음
│   └── ProjectDescriptionHelpers/
│       ├── Project+Core.swift     # coreProject — Core 모듈 헬퍼
│       ├── Project+Feature.swift  # featureProject — Feature 모듈 헬퍼
│       ├── Project+WidgetExtension.swift  # widgetExtensionProject — 현재 쓰는 곳 없음
│       └── Settings+Recommended.swift     # 공통 빌드 설정 · MARKETING_VERSION · 빌드 번호
├── Galpi/                         # 앱·확장 소스
│   ├── Sources/                   # 앱 타겟 (GalpiApp · RootView · 딥링크 라우터 등)
│   ├── Resources/                 # Galpi.icon(Icon Composer) · SplashRibbon.png
│   │                              #   · LaunchScreen.storyboard(런치 스크린 색 — `.xcassets` 두지 않는다)
│   └── ShareExtension/Sources/    # 공유 확장 타겟 (ShareViewController)
├── Core/                          # 공유 인프라 모듈
│   ├── GalpiKit/                  # 모델·UseCase·Repository·SwiftData·App Intents
│   └── DesignSystem/              # 타겟명 GalpiDesignSystem — 토큰·공용 컴포넌트
└── Features/                      # 기능 모듈 (Presentation 전용)
    ├── LinkBox/                   # 타겟명 LinkBoxPresentation — 홈·보관함·검색·상세·저장 시트
    └── Settings/                  # 타겟명 SettingsPresentation — 내 정보(ProfileView)
```

> Core 는 "여러 Feature 가 공유하는 인프라"만 둡니다. 특정 Feature 전용 인프라를 Core 로 올리면
> 전 모듈이 그 의존성을 떠안습니다.

### 모듈 의존성 방향

```
App Target (Galpi)            GalpiShare (Share Extension)
    ↓                             ↓
LinkBoxPresentation · SettingsPresentation   (Galpi 는 둘 다, GalpiShare 는 LinkBox 만)
    ↓
GalpiKit · GalpiDesignSystem   (Core — 서로 의존하지 않음)
    ↓
External Packages              (없음)
```

- 앱 타겟은 `GalpiShare`·`GalpiKit`·`GalpiDesignSystem`·`LinkBoxPresentation`·`SettingsPresentation`
  에 의존합니다(`Galpi/Project.swift:64-79`).
- 공유 확장은 `GalpiKit`·`GalpiDesignSystem`·`LinkBoxPresentation` 에 의존합니다 — 저장 시트를
  LinkBox 에서 재사용합니다(`Galpi/Project.swift:124-134`).
- Feature 는 `featureProject` 가 `GalpiKit`·`GalpiDesignSystem` 을 자동으로 붙입니다
  (`Galpi/Tuist/ProjectDescriptionHelpers/Project+Feature.swift:33-36`).

### 모듈 경계 정책 (프로젝트별로 채운다)

여러 Feature 가 같은 도메인을 건드리기 시작하면 **소유자를 여기에 명시**합니다.
Feature 를 새로 팔지, 기존 Feature 에서 재사용할지는 그때그때 판단하면 반드시 갈라지므로,
확정된 경계를 문서에 박아 두고 이후 작업이 그것을 따르게 합니다.

한 항목당 아래 세 가지를 적습니다.

- **단일 소유자** — 모델·Repository/UseCase Protocol 을 어느 타겟이 갖는가
- **재사용 규칙** — 다른 Feature 는 무엇을 링크해 쓰고, 무엇을 자체 구현하지 않는가
- **예외** — 그럼에도 각 Feature 에 두는 것

> **경계 정책 — Domain·Data 전체**: Feature 마다 Domain/Data 타겟을 두지 않는다.
> 단일 소유자는 `GalpiKit` 이다(모델·UseCase Protocol·`LinkRepository`·SwiftData 컨테이너).
> 앱·공유 확장·Feature 가 같은 GalpiKit 을 공유하므로 Feature 는 자체 모델·Repository 를 만들지 않는다
> (`Galpi/Tuist/ProjectDescriptionHelpers/Project+Feature.swift:7-9`).

경계를 바꾼 결정은 **이력째** 남깁니다 — 뒤집힌 결정(한 번 폐기했다가 되살린 방식 등)을 지우면
같은 논의가 반복됩니다.

### Feature 모듈 구조

각 Feature 는 **Presentation 전용 단일 타겟**입니다(`Project+Feature.swift:22-38`).
`includesTests: true` 면 테스트 타겟이 함께 생성되며, 현재 LinkBox·Settings 모두 켜져 있습니다.

| 타겟 | Product Type | Bundle ID 패턴 | Sources |
|------|-------------|----------------|---------|
| `{Name}Presentation` | `.staticFramework` | `com.app.galpi.feature.{name}` | `Sources/**` |
| `{Name}PresentationTests` | `.unitTests` | `com.app.galpi.feature.{name}.tests` | `Tests/**` |

Core 모듈(`coreProject`)도 단일 타겟 + 선택적 테스트 타겟입니다 — `{name}` / `{name}Tests`,
Bundle ID `com.app.galpi.core.{suffix}` / `com.app.galpi.core.{suffix}.tests`
(`Project+Core.swift:31-58`). GalpiKit 은 `kit`, GalpiDesignSystem 은 `designsystem` 이며 둘 다
테스트 타겟을 켭니다.

### 플랫폼(destination) 정책

전 타겟이 **iPhone 전용 · iOS 26.0** 입니다.

- 앱·공유 확장: `destinations: [.iPhone]`, `.iOS("26.0")` (`Galpi/Project.swift:13,18,93,97`)
- Core: `coreProject` 기본값 `[.iPhone]` · `.iOS("26.0")` — 인자로 바꿀 수 있으나 현재 바꾼 모듈은 없다
  (`Project+Core.swift:22-23`)
- Feature: `featureProject` 안에 `[.iPhone]` · `.iOS("26.0")` 고정, 인자 없음
  (`Project+Feature.swift:28,31`)

### ProjectDescriptionHelpers

보일러플레이트 제거를 위해 두 개의 헬퍼 함수를 사용합니다.

```swift
// Galpi/Core/GalpiKit/Project.swift
let project = coreProject(
    name: "GalpiKit",
    bundleIdSuffix: "kit",
    includesTests: true
)

// Galpi/Features/LinkBox/Project.swift
let project = featureProject(name: "LinkBox", includesTests: true)
```

- `coreProject` 는 `resources`·`additionalSettings`·`testEntitlements` 인자를 선택적으로 받습니다
  (`Project+Core.swift:19-30`). `featureProject` 에는 리소스 인자가 없습니다
  (`Project+Feature.swift:16-21`) — Feature 에 리소스가 필요해지면 헬퍼부터 넓혀야 합니다.
- `staticFramework` 는 Compile Sources 산출물이 소비 타겟까지 전파되지 않으므로, 런타임에 필요한
  자산(CoreML 모델, USDZ, JSON 시드 등)은 **별도 리소스 번들로 명시**해야 합니다. 소스만 넣고
  리소스를 빼면 빌드는 통과하고 런타임에 `nil` 로 터집니다.
- `widgetExtensionProject` 헬퍼는 정의만 있고 이를 호출하는 매니페스트는 없습니다(위젯 타겟 없음).

### 외부 의존성

없습니다. `Galpi/Tuist/Package.swift:12-18` 의 `dependencies: []` — 서버가 없고 원격 호출은
LinkPresentation 하나, 저장은 SwiftData + CloudKit 이 전부라 외부 패키지를 두지 않는 상태를 유지합니다
(같은 파일 주석).

### 주요 설정

- **Tuist 버전**: `Galpi/mise.toml` 고정 (`4.155.0`)
- **Deployment Target**: iOS 26.0 (전 타겟 공통)
- **Product Type**: Core·Feature 모듈 `.staticFramework`, 앱 `.app`, 공유 확장 `.appExtension`
- **Bundle ID**: 앱 `com.app.galpi` / 공유 확장 `com.app.galpi.share` / Core `com.app.galpi.core.*` /
  Feature `com.app.galpi.feature.*`
- **버전**: `MARKETING_VERSION` `1.0.1`, `CURRENT_PROJECT_VERSION` 은 `TUIST_BUILD_NUMBER`(기본 `1`)
  — 모든 프로젝트가 `recommendedProjectSettings` 로 공유한다
  (`Settings+Recommended.swift:29-44`)
- **개발 언어**: `developmentRegion: "ko"` + `CFBundleDevelopmentRegion` `ko` (`Galpi/Project.swift:8,22`)
- **Workspace**: `"."`, `Core/*`, `Features/*` (`Galpi/Workspace.swift:5-9`)

### 공유 App Group · iCloud

앱과 공유 확장은 **같은 App Group 의 같은 스토어 파일**을 열어야 확장에서 저장한 링크가 앱에 바로
보입니다(`GalpiModelContainer` 타입 doc 주석, `Galpi/Core/GalpiKit/Sources/Data/GalpiModelContainer.swift`).

- App Group: `group.com.app.galpi` / CloudKit 컨테이너: `iCloud.com.app.galpi`
  (`GalpiConstants.appGroupIdentifier` · `GalpiConstants.cloudKitContainerIdentifier`).
  두 entitlements 파일에 같은 값이 들어 있습니다.
- entitlements 파일은 만드는 것으로 끝이 아니라 **매니페스트에 배선**해야 합니다
  (`entitlements: .file(path: "...")`, `Galpi/Project.swift:63,123`) — 파일만 두고 인자를 안 넘기면
  조용히 무효입니다.
- App Group 을 못 열면 `GalpiModelContainer.storeURL` 이 `GalpiStoreError.appGroupUnavailable` 을
  던지고, 앱은 인메모리 컨테이너로 폴백해 뜹니다(`GalpiApp.openContainer()`). 공유 확장은 폴백 없이
  실패 안내를 띄웁니다(`ShareViewController.present(urlString:)` → `presentFailure(message:)`).
- `keychain-access-groups` entitlement 는 쓰지 않습니다(로그인·토큰이 없음).
