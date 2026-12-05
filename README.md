<div align="center">

# 갈피 (Galpi)

**"저장만 하고 안 읽은 링크, 갈피가 꺼내 줘요"**

공유 한 번으로 링크를 모아 두고, 잊기 전에 다시 꺼내 읽게 돕는 iOS 링크 보관 앱

![iOS](https://img.shields.io/badge/iOS-26.0+-black.svg)
![Xcode](https://img.shields.io/badge/Xcode-26.4+-1575F9.svg)
![Tuist](https://img.shields.io/badge/Tuist-4.155.0-6236FF.svg)
![Architecture](https://img.shields.io/badge/Architecture-Clean%20%2B%20Modular-2ea44f.svg)

</div>

---

## 📖 소개

읽으려고 저장한 링크는 쌓이기만 하고 다시 열리지 않습니다.
갈피는 저장을 공유 시트 한 번으로 끝내고, 안 읽은 링크를 홈과 알림으로 다시 보여 줍니다.
서버 없이 기기 안(SwiftData)에 저장하고, iCloud로 내 기기끼리 동기화합니다.

**Killer Features**

- 📤 **공유 한 번이면 저장** — 공유 시트의 "갈피에 저장"에서 폴더·태그·메모를 골라 바로 저장
- ✨ **온디바이스 AI 요약** — 기기 안 언어 모델로 본문을 2~3문장 요약하고 태그 3개 추천
- 🗂️ **폴더·태그 정리** — 폴더와 태그로 분류하고, 같은 링크를 다시 저장하면 기존 갈피로 안내
- 🔍 **검색** — 제목·URL·메모·AI 요약·태그에서 찾고, 최근 검색어를 남김
- 🔔 **미열람 리마인드 · 주간 리포트** — 안 읽은 링크를 매일/3일/매주 알림으로 알리고,
  이번 주 저장·읽음 수와 연속 기록을 보여 줌

## 📸 스크린샷

<div align="center">

| 홈 | 저장 | 메모·요약 |
|:---:|:---:|:---:|
| <img src="design/AppStore/01-home.png" width="250" alt="홈 화면 — 아직 안 읽은 갈피 목록"> | <img src="design/AppStore/02-save.png" width="250" alt="공유 시트에서 링크 저장"> | <img src="design/AppStore/03-note.png" width="250" alt="링크 상세 — AI 요약과 메모"> |
| **보관함** | **검색** | **내 정보** |
| <img src="design/AppStore/04-library.png" width="250" alt="보관함 — 폴더와 태그 정리"> | <img src="design/AppStore/05-search.png" width="250" alt="제목·메모·태그 검색"> | <img src="design/AppStore/06-profile.png" width="250" alt="내 정보 — 주간 리포트"> |

</div>

## 🛠️ 기술 스택

| 영역 | 사용 기술 |
|------|----------|
| UI | SwiftUI, Observation(`@Observable`) |
| 저장 · 동기화 | SwiftData + CloudKit 비공개 DB, App Group 공유 스토어 |
| AI 요약 | FoundationModels (`SystemLanguageModel`, 온디바이스) |
| 링크 미리보기 | LinkPresentation (`LPMetadataProvider`) |
| 알림 | UserNotifications(로컬 알림), Background Fetch |
| 확장 | Share Extension (`GalpiShare`) |
| 빌드 | Tuist(mise 고정), Makefile, 외부 패키지 의존성 없음 |

## 🏗️ 아키텍처 한눈에

**Feature-Based Modular + Clean Architecture + Observation**

```
View ←→ ViewModel(@Observable) → UseCase(Protocol) → LinkRepository → SwiftData(+CloudKit)
                                    ↑  GalpiUseCases 가 구현체를 묶어 주입
```

| 모듈 | 위치 | 역할 |
|------|------|------|
| `Galpi` | `Galpi/Galpi/` | 앱 타깃(진입점·탭·딥링크), 공유 확장 `GalpiShare` |
| `LinkBoxPresentation` | `Galpi/Features/LinkBox/` | 홈·저장·상세·보관함·검색 화면 |
| `SettingsPresentation` | `Galpi/Features/Settings/` | 내 정보(주간 리포트·리마인드·AI 설정) |
| `GalpiKit` | `Galpi/Core/GalpiKit/` | 모델·UseCase·Repository·서비스 |
| `GalpiDesignSystem` | `Galpi/Core/DesignSystem/` | 색·폰트 토큰, 공용 컴포넌트 |

상세: [architecture.md](docs/claude/architecture.md)

## 🚀 시작하기

```bash
cd Galpi
make bootstrap   # 최초 1회: mise 로 tuist 설치
make open        # 워크스페이스가 없으면 generate 후 Xcode 열기
make test        # 전체 테스트 (기본 스킴 Galpi-Workspace)
make doctor      # 환경 진단
```

- Tuist 버전은 `Galpi/mise.toml` 로 고정합니다. mise 가 없으면 `brew install mise`.
- 전체 타깃 목록은 `make help`, 상세는 [MAKEFILE_GUIDE.md](Galpi/MAKEFILE_GUIDE.md).

## 📚 개발 문서

| 주제 | 문서 |
|------|------|
| 🏗️ 아키텍처 · 에러 처리 | [architecture.md](docs/claude/architecture.md) |
| 📐 절대 규칙 & 코딩 컨벤션 | [CLAUDE.md](CLAUDE.md) · [coding-style.md](docs/claude/coding-style.md) |
| 🎨 디자인 시스템 | [design-system.md](docs/claude/design-system.md) |
| 🧱 모듈 구조 (Tuist) | [build-and-modules.md](docs/claude/build-and-modules.md) |
| ⚙️ 빌드 & 실행 | [Galpi/MAKEFILE_GUIDE.md](Galpi/MAKEFILE_GUIDE.md) |
| 🔀 Git 워크플로우 | [git-workflow.md](docs/claude/git-workflow.md) |
| 🔍 PR 리뷰 | [pr-review.md](docs/claude/pr-review.md) |
| 🍎 Apple 프레임워크 · 스킬팩 | [apple-frameworks/INDEX.md](docs/claude/apple-frameworks/INDEX.md) |
| 📝 기획·설계 문서 | [docs/specs/](docs/specs/) (설계) · [docs/plans/](docs/plans/) (구현 계획) |
| 🔒 개인정보 처리방침 | [privacy.md](docs/privacy.md) |

---

<div align="center">

**Made with ❤️ by 제옹(euijjang97)**

</div>
