# CLAUDE.md

This file provides guidance to Claude Code (claude.ai/code) when working with code in this repository.

> **구조 안내**: 이 파일은 **핵심 요약 + 절대 규칙 + 레퍼런스 인덱스**만 담는 허브입니다.
> 주제별 상세 내용은 `docs/claude/` 로 분리되어 있으며, **필요할 때 해당 파일을 `Read` 로 열어** 참고합니다.
> (컨텍스트 절약을 위해 `@import` 로 전체를 인라인하지 않습니다.)

## Project Overview

**갈피 (Galpi)** — SwiftUI + iOS 26.0+

- **App Statement**: "저장한 건 다시 돌아온다."
- **목적**: 저장은 1초면 끝나지만, 저장한 것을 다시 펼쳐 보는 일은 어느 앱도 책임지지 않는다 — 그 일을 갈피가 맡는다
- **주요 모듈**: Features `LinkBox` · `Settings` / 앱·확장 `Galpi` · `GalpiShare`(ShareExtension) /
  Core `GalpiKit` · `GalpiDesignSystem`
- **현재 버전**: 1.0.1 (`Galpi/Tuist/ProjectDescriptionHelpers/Settings+Recommended.swift` 의 `MARKETING_VERSION`)

## 아키텍처 한눈에

**Feature-Based Modular + Clean Architecture + Observation**

```
View ←→ ViewModel(@Observable) → UseCase(Protocol) → Repository → DataSource
                                    ↑  GalpiUseCases(@MainActor)가 구현체를 직접 조립해 주입
```

- **Presentation → Domain → Data** 단방향. 상위는 하위의 Protocol에만 의존 (DIP)
- **내비게이션**: Router 타입 없음. `RootView` 의 `TabView` + 탭별 독립 `NavigationStack(path: [LinkRoute])`.
  딥링크(`GalpiDeepLink`)는 `RootView` 가 받아 홈 탭의 `path` 로 넘긴다
- 상세: `docs/claude/architecture.md`

## 절대 규칙 (항상 적용)

이 항목들은 위반 시 컴파일 에러·런타임 크래시·리뷰 반려로 이어지므로 **예외 없이 지킵니다.**

1. **상태 관리는 `@Observable` 매크로만** — `@StateObject`/`@ObservedObject`/`@Published` 금지.
   예외: 앱 생명주기 전역 관리자(`AppFlowViewModel`). View는 `@State private var viewModel` 패턴.
2. **서버 응답 정수는 전 레이어 `String` 통일** — 서버가 모든 정수를 String으로 직렬화하는 경우.
   Response DTO·Domain Model·Repository Protocol 파라미터까지 `String`. Int 변환은 연산 시점에만.
   (서버가 정수를 정수로 내려주는 프로젝트라면 이 규칙은 삭제한다.)
3. **Response DTO는 synthesized Codable 금지** — custom `init(from:)` + `encode(to:)` 필수.
   정수 필드는 `decode(Int.self)` 직접 호출 금지 → `decodeIntFlexibleIfPresent` 헬퍼 사용.
   (Request/Encodable DTO는 제외 — Int 그대로 OK)
4. **모듈 간 노출 타입은 `public`** — Domain Model의 프로퍼티/이니셜라이저에 `public` 필수.
5. **Mock 데이터는 `#if DEBUG` 가드** — 릴리스 빌드 미포함.
6. **Network Router에 인라인 딕셔너리 금지** — 파라미터는 Query/Body DTO로 캡슐화.
7. **식별자에 의미 없는 숫자 접미사 금지** — `text1`/`btn2Color` 등 금지, 역할이 드러나는 이름 부여.
8. **커밋·PR·이슈에 AI 작성 흔적(attribution) 절대 금지** — 커밋 메시지의 `Co-Authored-By` 라인,
   PR·이슈 제목/본문의 `🤖 Generated with [Claude Code](...)` 푸터 등 AI가 작성했음을 드러내는 문구 일체 추가 금지.
9. **작업 브랜치명은 `{타입}/{이슈번호}` — 이슈를 먼저 만들고 그 번호를 쓴다.**
   타입은 이슈 템플릿과 1:1로 맞춘다: `feat` · `bug` · `design` · `refac` · `docs` · `chore`.
   (예: `docs/1203`, `feat/1195`) 설명형 브랜치명(`docs/repo-rename-links` 등) 금지.
   - 대응 이슈가 없으면 **브랜치를 만들기 전에 이슈부터 생성**한다 (제목 접두사·라벨·Type·Priority/Effort까지 채워서 — 상세: `docs/claude/git-workflow.md`).
   - **PR 제목은 `{이모지} [Type] {작업 내용} (#이슈번호)`** — 분류는 반드시 `[대괄호]`, 끝에 이슈번호.
     (예: `✨ [Feat] 명함 도메인 계층 — MyCard · 명함첩 · 교환 세션 UseCase (#1194)`)
     **이슈 제목 형식(`📄 Docs: …` — 콜론)을 PR 제목에 쓰지 않는다.** `[Docs]:`처럼 대괄호 뒤 콜론도 금지.
     (이모지·Type 매핑표: `docs/claude/git-workflow.md`)
   - **PR 생성 시 Assignee 와 라벨을 반드시 지정한다** — `gh pr create` 에 `--assignee "@me"` 와
     `[Type]` 대응 라벨(`--label ":page_facing_up: Docs"` 등)을 같이 넘긴다. 나중에 붙이지 않는다.
     (라벨명은 `gh label list` 출력과 정확히 일치해야 하며, 누락 시 `gh pr edit <번호> --add-assignee --add-label` 로 보정)
   - **PR 본문은 `.github/pull_request_template.md` 섹션 구조를 그대로 따른다.**
     임의 목차(`## 무엇을`·`## 검증` 등) 금지. `Closes #이슈번호`는 `## 🔗 관련 이슈` 섹션에 넣는다.
     ⚠️ `gh pr create --body "..."`는 템플릿을 불러오지 않는다 — 템플릿을 복사해 채운 뒤
     `--body-file`로 넘길 것. (섹션 표·예시: `docs/claude/git-workflow.md` "PR 본문 형식")
   - 이미 푸시한 브랜치명을 고쳐야 하면 GitHub 브랜치 rename API는 **열려 있던 PR을 닫아버리므로**, rename 후 새 PR을 만들고 닫힌 PR에 후속 PR 번호를 코멘트로 남긴다.
   - 배포 브랜치는 예외: `testFlight/{번호}`(순차 번호) · `release/{semver}`(앱 버전, 예 `release/1.0.0`).
     `release/*` 푸시는 Xcode Cloud 아카이브·TestFlight 업로드를 트리거한다 — `docs/claude/git-workflow.md` 참고.

## 코딩 스타일 (요약)

- 들여쓰기 4 spaces(탭 금지) · 줄 길이 최대 99자 · 외부 불필요 상태는 `private`
- View 내부 전용 상수는 `fileprivate enum Constants`
- 약어 금지(`id`/`URL`/`API` 등 도메인 표준만 허용) · 타입명을 이름에 박지 않기
- MARK: `// MARK: - Property` / `// MARK: - Body` / `// MARK: - Function`
- 작성자 표기는 `euijjang97` 로 통일 — 소스 파일 헤더는 `//  Created by euijjang97 on {날짜}.`,
  스크립트(`.sh`/`.py`/`Makefile`/워크플로 `.yml`)는 같은 블록을 `#` 주석으로,
  문서(`.md`)·위키의 작성자 필드는 `제옹(euijjang97)`
- 상세 + 안티패턴 예시: `docs/claude/coding-style.md`

## 에러 처리 (요약)

- 공용 에러 타입(Loadable·ErrorHandler 등)은 없다 — 화면마다 SwiftUI 기본 모디파이어로 처리
- **조회 실패**: `try?` + 기본값(빈 목록·0)으로 폴백
- **쓰기 실패**: ViewModel 의 `String?` 에 사유(`FolderFailureMessage.text(for:)`)를 남겨 저장 시트는 인라인
  `FolderFailureNotice`, 그 외는 `.alert` 로 표시
- **확인 다이얼로그**: 파괴적 작업은 `.confirmationDialog` + `role: .destructive`
- 상세: `docs/claude/architecture.md`

## 빌드 명령 (요약)

```bash
# Tuist — 표준 진입점은 Makefile
cd Galpi && make bootstrap  # 최초 1회: mise + tuist 설치
cd Galpi && make open       # generate + Xcode 열기
cd Galpi && make test       # 테스트
cd Galpi && make doctor     # 환경 진단
```

- Tuist 버전은 `Galpi/mise.toml` 로 고정
- 상세: `docs/claude/build-and-modules.md`, `Galpi/MAKEFILE_GUIDE.md`

## 상세 레퍼런스 (필요 시 Read)

프로젝트 규약 — 해당 작업을 할 때 먼저 열어본다:

| 주제 | 문서 | 언제 읽나 |
|------|------|----------|
| 빌드 & Tuist 모듈 구조 | `docs/claude/build-and-modules.md` | 모듈 추가, 빌드 설정, 의존성 |
| 아키텍처 / Observation / 에러 | `docs/claude/architecture.md` | ViewModel·UseCase·내비게이션·에러 처리 작업 |
| Network Router (Moya) | `docs/claude/network-router.md` | 서버 없음 — 현재 미사용(서버 연동 도입 시) |
| Response DTO 디코딩 | `docs/claude/response-dto-decoding.md` | 서버 없음 — 현재 미사용(서버 연동 도입 시) |
| 디자인 시스템 & 성능 | `docs/claude/design-system.md` | UI/토큰/Glass/렌더링 최적화 |
| 코딩 스타일 & 네이밍 | `docs/claude/coding-style.md` | 네이밍 판단이 필요할 때 |
| Git Workflow | `docs/claude/git-workflow.md` | 브랜치/커밋/PR/이슈(템플릿·Type·Priority)/배포 |
| PR 리뷰 규칙 & 체크리스트 | `docs/claude/pr-review.md` | PR 리뷰 작성 시 |

Apple 프레임워크 API — 신규 Apple API를 다룰 때:

| 모음 | 인덱스 | 언제 읽나 |
|------|--------|----------|
| Apple 프레임워크 가이드(20종) | `docs/claude/apple-frameworks/INDEX.md` | `glassEffect`·`GlassEffectContainer`(Liquid Glass) · 툴바 신규 API · `AttributedString`/리치 텍스트 · FoundationModels(온디바이스 LLM) · SwiftData 상속 · `@MainActor`/actor/async 동시성 · Swift Charts 3D · WebKit·AlarmKit·MapKit·StoreKit 연동 |
| Apple 스킬팩(9종 · reference 66종, Apple 원문) | `docs/claude/apple-frameworks/INDEX.md` §3 | **SwiftUI·App Intents 코드를 새로 쓰거나 리뷰할 때.** `@Observable`/`@State`/`@Binding` 소유권 · `@Environment`/`@Entry` 무효화 경고 · `ForEach`/`List` identity(`id: \.self` 안티패턴) · soft-deprecated API 확인(`NavigationView`, 구 `onChange`) · 조건부 `.if` 모디파이어 · 뷰 분해/init 비용 · `Animatable` · App Intents 스키마/`AppEnum` · UIKit 현대화 · Xcode 보안 빌드 설정 |

기획·설계 문서 — **이 레포 `docs/` 안에 함께 보관한다**:

| 대상 | 위치 | 언제 참고하나 |
|------|------|--------------|
| 기획·설계 문서 | `docs/specs/` · `docs/plans/` · `docs/server/` | 기능 설계 스펙·구현 계획·서버 전달용 명세를 읽거나 **새로 쓸 때** |

- 폴더: `docs/server/`(서버팀 전달용 API·푸시 명세) · `docs/specs/`(기능 설계 스펙, PRD) · `docs/plans/`(구현 계획)
- 파일명: `{기능}_{제목}_{종류}.md` — 밑줄 3분할. (예: `푸시_푸시 딥링크_서버명세.md`)
  맨 앞 기능 이름으로 정렬되므로 같은 기능의 문서가 한자리에 모인다.
  종류는 `설계` · `PRD` · `구현계획` · `설계리뷰` · `서버명세` · `서버갭`.
  **작성일은 파일명에 넣지 않는다** — 문서 본문 상단 `작성일:` 줄에 적는다.
  고유명사·API 이름(`macOS`, `Command API`, `NavigationTitle`)은 원문 표기를 유지한다.
- **문서 레포를 따로 두지 않는다** — 코드와 기획을 한 레포에서 관리한다.
  대신 **`.gitignore` 에 `docs/` 를 넣지 않는다** — 문서가 버전 관리 밖으로 새는 걸 막는 유일한 가드다.
- superpowers 스킬은 산출물을 `docs/superpowers/` 에 만든다 — 거기 두지 말고
  `docs/specs/`·`docs/plans/` 로 옮기면서 위 명명 규칙에 맞게 개명한다.
- 코드 레벨 규약(아키텍처·코딩 스타일·빌드)은 `docs/claude/` 에 그대로 있다.

데이터 저장 — 서버가 없다:

- 저장은 SwiftData + CloudKit(private DB `iCloud.com.app.galpi`) 미러링이 전부다. 외부 패키지 의존성도 없다
  (`Galpi/Tuist/Package.swift`).
- 앱·공유 확장이 같은 App Group(`group.com.app.galpi`) 스토어 파일을 연다 — 컨테이너 팩토리는
  `Galpi/Core/GalpiKit/Sources/Data/GalpiModelContainer.swift`.
