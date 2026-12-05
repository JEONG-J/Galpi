# 앱개선 — AI · 공유 확장 · 디자인 2차 개선 구현계획

작성일: 2026-12-04
작성자: 제옹(euijjang97)
브랜치: `bug/102` (후속 작업은 작업 묶음별로 새 이슈·브랜치)
배포 타깃: iOS 26.0 **유지** (올리지 않는다)

## 0. 요청과 범위

사용자 요청 3건을 4개 작업 묶음(WP)으로 나눈다.

| 요청 | WP | 성격 | 게이트 |
|---|---|---|---|
| ③ 공유 시 흰 시트 | WP-1 | 버그 수정 | 구현 → 리뷰 |
| ② 공유 뷰에서 폴더 생성 | WP-2 | **신규 기능** | `plan-eng-review` 필수 |
| ② 앱 내부 디자인 전체 개선 | WP-3 | 디자인 개선 | `plan-design-review` 필수 |
| ① iOS 27 시리·AI 개선 | WP-4 | 수정 + **신규 기능** | `plan-eng-review` 필수 |

### 요청 ①의 결론 먼저

- **시리에게 자유 발화로 "이거 갈피에 저장해"를 맡기는 길은 지금 출시할 수 없다.** 그 형태가
  `@AppIntent(.tool)` + app skills 인데 **iOS 27.3 베타**이고, 외부 TestFlight·App Store 제출이 막혀 있다.
  게다가 tool intent 를 하나라도 추가하면 그 앱의 **App Shortcuts 가 시리에서 사라진다.**
- 그래서 **출시 가능한 대체 경로**를 택한다: 요약 파이프라인을 고치고(WP-4-A),
  저장한 링크를 `AppEntity` + `IndexedEntity` 로 Spotlight·Apple Intelligence 에 노출한다(WP-4-B).
  `AppEntity` iOS 16 / `IndexedEntity` iOS 18 / `@ComputedProperty` iOS 26 이라 **배포 타깃을 올릴 필요가 없다.**
- 확인 불가로 남은 항목(조사 단계에서 검증하지 못함 — 단정하지 않는다):
  iOS 27 온디바이스 컨텍스트 창이 4,096 토큰을 넘었는지 / `supportedLanguages` 에 한국어가 들어 있는지 /
  PCC(`PrivateCloudComputeLanguageModel`) 엔타이틀먼트 심사 통과 가능성 /
  `@AppIntent(schema: .system.searchInApp)` 가 Developer Preview 밖에서 동작하는지.

## 1. WP-1 — 공유 확장 흰 시트 (요청 ③, 버그 확정)

**원인.** 확장이 **첫 프레임에 아무것도 그리지 않는다.**
`ShareViewController.viewDidLoad` 는 `view.backgroundColor = .clear` 만 하고(`:28`),
모든 UI 를 `Task {}` 안의 **직렬 await 2개** 뒤로 밀어 둔다 —
ⓐ `await extractURLString()`(`:31`, 호스트와 `NSItemProvider` IPC)
ⓑ `try GalpiModelContainer.make()`(`:42`, SwiftData + CloudKit 미러링 스토어 오픈).
`UIViewController` 는 SDK 에서 `@MainActor` 이고 unstructured `Task {}` 가 그 격리를 물려받으므로
ⓑ 가 **확장의 메인 스레드를 동기로 점유**한다. 그 구간에 보이는 픽셀은 **호스트가 그리는 확장 컨테이너
배경**이고, 두 타깃 모두 `UIUserInterfaceStyle = Light` 고정(`Project.swift:46`, `:104`)이라 흰색으로 읽힌다.
`embed` 뒤에도 저장 카드가 바로 안 뜬다 — `SaveLinkSheetHost`(`:151-169`) 의 루트는
`Color.black.opacity(0.35)` 뿐이고 실제 카드는 **중첩 `.sheet`**(`:163`, `isPresented = true`)로
두 번째 presentation 애니메이션(≈0.35–0.5초)을 또 탄다.
→ 사용자가 보는 순서: `[흰 컨테이너] → [딤] → [카드가 두 번째 시트로 올라옴]`.

**수정 (파일 1개: `Galpi/Galpi/ShareExtension/Sources/ShareViewController.swift`)**

- **0단계(임시 계측, 커밋 전 제거).** `Logger(subsystem: "com.app.galpi.share", category: "launch")` 를
  viewDidLoad 진입 / extractURLString 종료 / make() 종료 / embed 종료 4곳에 넣고 Console.app 에서 읽는다.
  이 수치가 없으면 3단계 필요 여부를 판단할 수 없다.
- **1단계 — 첫 프레임부터 의도한 딤을 칠한다.**
  `view.backgroundColor = UIColor.black.withAlphaComponent(0.35)`
  (`embed` 이후의 `Color.black.opacity(0.35)` 와 같은 값이라 톤이 바뀌지 않는다. 호스트 컨테이너가
  불투명 흰색이든 투명이든 유효하다.)
- **2단계 — 스토어를 메인 스레드 밖에서 병렬로 연다.**
  프로퍼티로 `private let store = Task.detached(priority: .userInitiated) { try GalpiModelContainer.make() }`,
  `present(urlString:)` 를 `async` 로 바꿔 `GalpiUseCases(container: try await store.value)`.
  `import SwiftData` 추가. `ModelContainer` 는 `@unchecked Sendable` 이고 `ModelContext` 는
  여전히 MainActor 에서 만들어지므로(`LinkRepository.swift:68-83` 가 `@MainActor`) 안전하다.
  효과: 흰/딤 구간이 `ⓐ + ⓑ` 에서 `max(ⓐ, ⓑ)` 로 줄고 메인 스레드가 애니메이션을 그릴 수 있다.
- **3단계(0단계 수치가 여전히 눈에 보이는 공백을 가리킬 때만) — 중첩 시트의 빈 박자 제거.**
  `SaveLinkSheetHost` 를 첫 프레임에 embed 하고 시트 **내용만** 단계화
  (`enum Phase { case loading, ready(String, GalpiUseCases), failed(String) }`, 뷰 로컬 `@State`).
  조건부로 두는 이유: ㉠ 스켈레톤과 실제 카드의 detent 높이가 달라 리사이즈가 한 번 더 생긴다
  ㉡ 실패 경로(현재 별도 루트 `ShareFailureView`, `:63-65`)를 시트 안으로 접어야 한다 ㉢ 주입 경로가 하나 늘어난다.
  **중첩 시트를 완전히 없애는 선택은 하지 않는다** — `SaveLinkSheet` 의 종료가
  `@Environment(\.dismiss)`(`SaveLinkSheet.swift:129`, `:160`, `:170`)와 시트 `onDismiss`(`:163`)에
  묶여 있어, 지우면 확장을 닫을 길이 사라진다.

**검증.** `cd Galpi && make build SCHEME=GalpiShare` · `make build SCHEME=Galpi` · `make test`.
증상 최종 확인은 **실기기 + 60fps 화면 녹화**로 "흰 프레임 0" 전후 비교 — 시뮬레이터는 CloudKit·IPC 타이밍이 달라 대체 불가.

## 2. WP-2 — 공유 뷰에서 폴더 생성 (요청 ②, 신규 기능)

현재 `SaveLinkSheet` 는 기존 폴더만 고를 수 있다(`:270-290`). 공유 시트 안에서 새 폴더를 만들 길이 없다.

**방향(엔지니어링 리뷰 대상).**
- 폴더 편집기를 **두 번째로 만들지 않는다.** 앱에 이미 `FolderEditorView` 가 있고
  `ManageFolderUseCase.create` 도 있다. 공유 확장이 이미 `LinkBoxPresentation` 전체를 의존하므로
  (`Project.swift:131-134`) 추가 의존성 없이 재사용 가능하다.
- 띄우는 방식: 저장 카드가 이미 중첩 시트라 **3중 시트**가 된다. 확장에서 3중 시트가 뜨는지 확인 필요 →
  `ios-architect` 판단 사항. 대안은 저장 카드 안에서 인라인 전환(폴더 선택 목록 → 생성 폼) 1장.
- 저장 실패 처리: `ManageFolderUseCase.create` 는 throw 하는데 현재 `FolderEditorView:297-309` 가
  `try?` 로 삼킨다(디자인 감사 H10). 공유 확장은 프로세스가 짧아 실패가 더 치명적 — 여기서 같이 고친다.
- 중복 이름: `DefaultManageFolderUseCase.create`(`LibraryUseCases.swift:54-69`)에 유일성 검사가 없다.
  같은 이름·색·아이콘 폴더가 둘 생길 수 있다 → 제품 결정 필요(`junho-pm`).

## 3. WP-3 — 앱 내부 디자인 전체 개선 (요청 ②)

디자인 감사 결과: 절대 규칙 위반 **0건**(GeometryReader·`@StateObject`·`.font(.system)` on Text 모두 0).
남은 것은 ① 형태·명암 ② 리듬 불일치 ③ 컴포넌트 재사용 ④ 상태 커버리지.

### 3.1 바로 고칠 수 있는 것 (토큰·컴포넌트 결정 불필요)

High: H1 미열람 카드 상단 모서리 사각(`LinkBoxShared.swift:92-98,123-124`) · H2 리터럴 색 → 토큰(`:116,119`) ·
H4 저장 시트 고정 52pt → `minHeight`(`SaveLinkSheet.swift:286`) · H5 상세 세 번째 칩 구현 → `GalpiChip` 흡수(`LinkDetailView.swift:200-211`) ·
H6 `GalpiSectionHeader` 손수 재구현(`ProfileView.swift:330-340`) · H7 헤더 `listRowInsets` 통일(검색 16 · 내 정보 16 · 홈 0) ·
H9 커스텀 색 스와치 44pt 히트 타깃(`FolderEditorView.swift:242`) · H10 저장 실패 침묵(`FolderEditorView.swift:297-309`, `SaveLinkSheet.swift:167-171`).

Medium: M2 주간 리포트 타이포 불일치 · M4 아이콘 9곳 `galpiFont` 로 스케일 · M5 `.plain` → `.galpiPressable` ·
M6 메모 본문/플레이스홀더 구분 · M7 `statColumn` VoiceOver 결합 · M8 스마트 카드 `.top` 정렬 + `lineLimit(2, reservesSpace:)` ·
M9 미열람 카드 168pt `@ScaledMetric` · M10 읽기 실패를 빈 상태로 위장(4화면) · M13 전역 tint 우회 4곳 1개 모디파이어로 ·
M14 공유 컴포넌트 고정 높이 → `minHeight`.

Low: L1 `SaveLinkSheet` `Constants` 도입 · L2 `lineSpacing` 스케일 · L4 시스템 `.orange`/`.red` → `GalpiPastel` ·
L6 99자 초과 2줄(`ShareViewController.swift:98`, `GalpiFlowLayout.swift:99`) · L7 MARK 누락.

### 3.2 디자이너 결정이 먼저 필요한 것 (`haeun-designer` 게이트)

1. **코너 반경 체계** — 16/18/20/22 혼용, 반경 토큰이 없다. 특히 내 정보 카드 22 ↔ 같은 화면 `GalpiEmptyState` 20
   (데이터 유무로 모서리가 바뀐다). 홈은 20↔20 로 일관.
2. **파스텔 12색 전경 명암 (H3)** — 디자인 시스템 자신의 3:1 규칙(`GalpiPastelDerivation.minimumContrast`)이
   **커스텀 hex 에만** 적용돼, 하드코딩된 12색 중 7색이 3:1 미달(orange 2.00 · yellow 1.48 · green 2.00 ·
   mint 1.89 · teal 2.25 · cyan 1.70 · gray 2.87). H2 의 배지는 **텍스트**가 1.98:1 로 사실상 안 읽힌다.
   → 지금은 **사용자가 고른 커스텀 색이 기본 12색보다 더 잘 읽힌다.**
3. **텍스트 팔레트·최소 크기 (M12)** — `textSecondary` 3.44:1 · `textTertiary` 2.14:1.
   `textTertiary` 주석은 "보조·셰브론"인데 실제로는 **읽어야 하는 값**(리마인드 시각·동기화 상태·기본 폴더)에 쓰인다.
   "모든 데이터 삭제" 3.55:1 는 14pt 본문 AA(4.5) 미달. 라이트 고정이라 다크 부담은 없다.
4. **홈 저장 진입점의 위상 (④)** — 앱의 유일한 인앱 저장 경로가 섹션 헤더 오른쪽 13pt 텍스트 버튼
   (`HomeView.swift:201-204`)으로, '전체 보기'·'모두 지우기'와 시각적으로 동급이다. 플로팅/탭바 중앙/툴바?
5. **Dynamic Type 상한 (⑤)** — 루트가 `accessibility2` 로 클램프(`GalpiApp.swift:38`)하는데 그 이유가
   고정 높이(54·44·34·30·26pt)다. MVP 디자인 명세 §9 는 전 구간 지원을 요구. 고정 높이를 걷어내고
   클램프를 풀 것인가, 클램프를 정책으로 문서화할 것인가.
6. **마스코트 토큰 (L5)** — `ProfileView.swift:541-595` 리터럴. **신규 토큰이 진짜 필요한 유일한 지점.**

### 3.3 기준 문서 문제 (별건 — 문서 작업)

- `docs/claude/design-system.md` 는 **전혀 다른 프로젝트 문서**다(Pretendard, `ConcentricRectangle`,
  `Core/Common/UIComponents/` 13 컴포넌트 — 코드에 하나도 없다).
- `docs/specs/MVP_갈피 1.0 디자인 명세_설계.md` 는 `#5B5BD6` 인디고 · 시스템 시맨틱 컬러 · 자동 다크모드 ·
  `.glassProminent` · `ContentUnavailableView` 를 규정하는데, 출시 코드는 Galpi.pen 시안을 따른다
  (`#2E5AE5` · 라이트 고정 · 불투명 흰 카드 · `GalpiEmptyState`).
- → **둘 중 하나를 실제 기준으로 정하고 다시 쓴다.** 어느 쪽인지는 사용자 결정.

## 4. WP-4 — AI 파이프라인 + Spotlight 색인 (요청 ①)

### 4.1 WP-4-A — 요약 파이프라인 수정 (iOS 26, 저위험, 선행 조건)

- **결함 A — 저장 1회에 모델·네트워크가 2번 돈다.** `SaveLinkSheet.swift:84` 가 태그 추천용으로 요약하고,
  `:106` 이 `enrichLink` 를 띄우면 `EnrichLinkUseCase.swift:52` 가 **또** 요약한다.
  `:50` 가드가 `link.summary == nil` 만 보는데 시트의 결과가 `link` 에 기록되지 않기 때문.
- **결함 B — 한국어 문서가 조용히 컨텍스트 창을 넘긴다.** 온디바이스는 **세션당 4,096 토큰**이고
  (instructions + prompt + Generable 스키마 + 응답 전부 포함) 한국어는 **글자당 ≈1 토큰**.
  `maxBodyLength = 4_000`(**글자**)이 창을 통째로 먹어 `exceededContextWindowSize` 가 던져지는데
  `catch { return nil }`(`:82-85`)이 전부 삼킨다. 영어 페이지(3–4자/토큰)는 통과 → 간헐적으로 보인다.
- 수정: `tokenCount(for:)`/`contextSize` 로 토큰 예산 산정 · 중복 호출 제거(시트 결과를 `link` 에 기록) ·
  긴 문서 청크 분할 · `catch` 에서 에러 구분(컨텍스트 초과 / 모델 미가용 / 네트워크) · `supportsLocale(_:)` 선검사.
  대상: `LinkSummaryService.swift:43,52-86,89-105` · `EnrichLinkUseCase.swift:40-64` ·
  `SaveLinkSheet.swift:80-107` · `LinkDetailView.swift:50-52`.

### 4.2 WP-4-B — Link 를 `AppEntity` + `IndexedEntity` 로 노출 (신규 기능)

현재 저장소에 `import AppIntents` · `import CoreSpotlight` · `AppShortcut` 이 **0회**다 —
갈피에는 시리·단축어·Spotlight 표면이 아예 없다. 검색도 `localizedCaseInsensitiveContains`
단순 부분일치(`SearchView.swift:83-89`)다.

- `Link` → `AppEntity`(iOS 16) + `IndexedEntity`(iOS 18), `@ComputedProperty`/`@DeferredProperty(indexingKey:)`(iOS 26).
- `@AppIntent(schema: .system.open / .searchInApp)` 만 iOS 27 이라 `#available` 게이트 또는 생략.
- 덧붙여 커스텀 `SaveLinkIntent` + `AppShortcut`(iOS 16+) 고정 문구. 문구에 `\(.applicationName)` 이
  없으면 조용히 무시되는 점 주의.
- **WP-4-A 가 선행 조건**이다 — 요약이 비면 색인에 아무것도 안 올라간다.

### 4.3 채택하지 않는 것

- `PrivateCloudComputeLanguageModel`(iOS 27, 32K) — 관리형 엔타이틀먼트 신청·승인 필요, 사용자별 일일 쿼터를
  앱이 `quotaUsage` 로 노출해야 하고, 네트워크 필수에 기기·지역 제한. **고위험으로 보류.**
- 멀티모달 `Attachment(imageURL:)` + Vision OCR(iOS 27) — 이미지만 있는 링크용. 이번 범위 밖.

## 5. 실행 순서

1. 게이트: `haeun-designer`(§3.2 6건) · `ios-architect`(WP-2 · WP-4-B) **병렬**.
2. 구현: `jeong-ios-dev` 에 **파일이 겹치지 않는 묶음**으로 위임.
   - 묶음 A: WP-1 (`ShareViewController.swift` 단독)
   - 묶음 B: WP-3 §3.1 중 DesignSystem·LinkBoxShared·LibraryView·SearchView·ProfileView
   - 묶음 C: WP-4-A (`LinkSummaryService`·`EnrichLinkUseCase`·`SaveLinkSheet`·`LinkDetailView`)
   - 묶음 D: WP-2 (게이트 결과 반영 후, `SaveLinkSheet`·`FolderEditorView` — 묶음 B·C 와 파일 충돌하므로 **순차**)
3. 리뷰: Swift 는 **`jihoon-reviewer` 하나만**. 메인이 diff·빌드 출력 직접 확인.
4. QA: 시뮬레이터 수동 검증 — 보류분(메인 플로우 · Dynamic Type `accessibility2` · VoiceOver) +
   디자인 감사 추가분(H1 모서리 · M8 스마트 카드 정렬 · H4·H5·M14 큰 글씨 잘림).

## 6. 별건으로 분리 (이번 범위 밖, 사용자 확인 필요)

- iCloud 없는 기기에서 공유 확장이 통째로 죽는다(`ShareViewController.swift:41-48`). 앱은 **인메모리** 폴백
  (`GalpiApp.swift:46-53`)인데 재실행에 데이터가 날아가고 앱/확장/위젯 스토어가 갈라진다.
  `GalpiModelContainer.make(cloudKitEnabled:)` 에 로컬 전용 경로가 이미 있는데(`:38`) **`false` 를 넘기는 호출부가 없다.**
  폴백을 `cloudKitDatabase: .none` 디스크 스토어로 바꿔야 한다.
- 확장에서 `extensionContext?.open(_:)`(`:113`)은 공식 지원 경로가 아니고 `false` 를 반환하며 아무 일도 안 할 수 있다.
  `b67fb42` 가 "'기존 갈피 열기'가 앱을 열지 않던 문제" 를 고쳤다고 하지만 **실기기 검증 기록이 없다 — 미확인.**
- 저장 시트 높이가 뜬 직후 2–3회 다시 잡힌다(`:128` 430 → `:178` `onGeometryChange` → `prepare()` → `:184` detent 재애니메이션).
- IA 명세 §6 은 공유 확장이 GalpiKit + DesignSystem 만 의존한다고 적었는데
  (`docs/specs/MVP_갈피 1.0 범위와 화면 IA_설계.md:113`) 실제로는 `LinkBoxPresentation` 전체를 의존한다
  (6,436줄 `SFSymbolNames.swift` 포함).
- `NSExtensionActivationSupportsWebPageWithMaxCount: 1`(`Project.swift:112`) 선언에
  `NSExtensionJavaScriptPreprocessingFile` 이 없다. 웹페이지 규칙은 JS 전처리 파일과 짝이고 property list 를
  전달하는데 `extractURLString` 은 `UTType.url`/`plainText` 만 본다(`:84-103`) → 떨어지면 "링크를 찾지 못했어요".
  **실제로 어떤 타입이 오는지 미확인.**
- `viewDidLoad` 의 `Task {}` 가 취소되지 않는다(`:30`).
- 확장 안에서 취소할 길이 중첩 시트 드래그뿐 — `SaveLinkSheet` 에 취소 버튼이 없다(`:148-189`).
- 폴더 편집 모드가 `.contextMenu` 와 100% 중복이고(M11) `ManageFolderUseCase.reorder` 는 UI 가 없다.
- 상세 화면에 폴더 변경·태그 편집 수단이 없는데 `FilteredLinkListView:180-182` 빈 상태는
  "갈피 상세에서 폴더를 옮기면" 이라고 안내한다(H8).
