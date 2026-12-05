# 앱개선 — 공유 확장 폴더 생성 · AppEntity 설계리뷰

작성일: 2026-12-04
작성자: 제옹(euijjang97)
대상 계획: `docs/plans/앱개선_AI·공유확장·디자인 2차 개선_구현계획.md` §1(WP-1) · §2(WP-2) · §4.2(WP-4-B)
브랜치: `bug/102` (후속 구현은 작업 묶음별 새 이슈·브랜치)

전제 (이 문서가 지킨 제약)

- 배포 타깃 iOS 26.0 **유지**. `Project.swift:18`·`:97`, `Project+Core.swift:23`, `Project+Feature.swift:31` 모두 `.iOS("26.0")`.
- 상태 관리 `@Observable` 전용 · `GeometryReader` 금지 · 라이트 모드 고정(`Project.swift:46`·`:104`).
- 레이어 `View ←→ ViewModel(@Observable) → UseCase(Protocol) → Repository → DataSource`.
- Swift 5 언어 모드 확정 — 생성된 `Galpi.xcodeproj/project.pbxproj` 전역에 `SWIFT_VERSION = 5.0`,
  `SWIFT_STRICT_CONCURRENCY`·`SWIFT_UPCOMING_FEATURE_*` 설정 **없음**(grep 0건).
- 모든 모듈 `product: .staticFramework`. 서드파티 프레임워크 추가 없음.

### 검증 현황 (이 문서를 쓰면서 실제로 돌린 것)

- **기준선 빌드 성공** — `GalpiShare` 스킴, `Debug`, iOS Simulator 27.2:
  `xcodebuild -workspace Galpi.xcworkspace -scheme GalpiShare -configuration Debug \
  -destination 'id=27B9C1B0-6A08-4B29-AAF9-FE2836F95472' build` → `** BUILD SUCCEEDED **` (exit 0).
  즉 아래 변경들은 **깨지지 않은 기준선** 위에서 시작한다.
- **`make build` 는 이 머신에서 그대로는 실패한다.** `Galpi/Makefile:19` 이
  `DESTINATION ?= platform=iOS Simulator,name=iPhone 17 Pro` 로 고정돼 있는데 그 시뮬레이터가 없어
  `xcodebuild: error: Unable to find a device matching the provided destination specifier` →
  `make: *** [build] Error 70` 으로 끝난다. 설치된 iOS 27.2 시뮬레이터는 `iPhone 16 Pro` 계열이다.
  → 구현 시 `make build SCHEME=GalpiShare DESTINATION='platform=iOS Simulator,name=Galpi 검증 · iPhone 16 Pro'`
  처럼 넘기거나, `Makefile:19` 의 기본값을 손본다(별건).
- **이 문서의 코드 스케치는 컴파일 미검증이다.** 기능 코드를 수정하지 않는 작업이라
  시그니처는 SDK `.swiftinterface` 로 대조했을 뿐 빌드로 확인하지 않았다.

---

## 0. 결정 요약

| 과제 | 결정 | 판정 |
|---|---|---|
| WP-2 표현 방식 | **저장 카드 안에서 인라인 전환**. 3중 시트 채택하지 않음 | 확정 |
| WP-2 재사용 | `ManageFolderUseCase.create` 재사용(시그니처 유지) · `FolderEditorView` **재사용 안 함**, 축약 폼 신규 | 확정 |
| WP-2 실패 처리 | 카드 안 인라인 에러 행. Alert·`try?` 둘 다 쓰지 않음 | 확정 |
| WP-2 이름 중복 | **UseCase 레이어**에서 거절(`ManageFolderError.duplicateName`). 비교 키는 `Folder.nameKey(_:)` | 확정 |
| WP-2 생성 직후 선택 | `SaveLinkViewModel` 이 `repository.folders()` 재조회 + `selectedFolderID` 대입 | 확정 |
| WP-4-B 배치 | 엔티티·질의·인텐트 → `GalpiKit` / `AppShortcutsProvider` → **앱 타깃 전용** | 조건부 확정(§2.1 검증 게이트) |
| WP-4-B DI | `@MainActor` 프로세스 공유 홀더 `GalpiStore` 하나. intent 안에서 `make()` 호출 **금지** | 확정 |
| WP-4-B 인덱싱 | 앱 프로세스에서 `reindexAll()` 전량 재색인. 호출부는 `RootView` 2곳. 확장은 색인 안 함 | 확정 |
| WP-4-B 노출 | `attributeSet` 직접 구현. `@ComputedProperty`·`@DeferredProperty` **v1 미채택** | 확정 |
| WP-4-B `SaveLinkIntent` | URL 파라미터만 · 폴더는 `settings.defaultFolderID` · `openAppWhenRun = false` | 확정 |
| WP-4-B `#available` | **없음** — 쓰는 API 전부 ≤ iOS 26.0 | 확정(SDK 인터페이스로 확인) |
| WP-1 stage 2 | **타당. 메인 스레드를 실제로 비운다.** 단 stage 0 계측을 쪼개야 효과를 확인할 수 있다 | 확정 |
| WP-1 중첩 시트 전제 | 계획서의 "지우면 닫을 길이 사라진다"는 **부정확**. 그래도 유지 권고(이유가 다름) | 반박 |

BLOCK 판정 없음. 세 과제 모두 성립한다.

---

## 1. 과제 1 — WP-2: 공유 확장에서 폴더 생성

### 1.1 표현 방식 — 인라인 전환 (3중 시트 미채택)

**결정.** 저장 카드(`SaveLinkSheet`) **안에서 콘텐츠를 폴더 생성 폼으로 갈아 끼운다.**
시트를 더 쌓지 않는다. 확장 컨테이너 → 저장 카드, 2단에서 멈춘다.

**근거**

1. **detent 재계산이 이미 구현돼 있다 — 추가 기계장치가 0이다.**
   `SaveLinkSheet.swift:178` 이 콘텐츠 `VStack` 에 `.onGeometryChange(for: CGFloat.self) { $0.size.height }` 를
   걸어 `sheetHeight` 를 갱신하고, `:184` 의 `.presentationDetents([.height(sheetHeight)])` 가 그 값을 읽는다.
   즉 **같은 `ScrollView` 안의 콘텐츠를 바꾸면 detent 는 자동으로 따라온다.** 중복 안내
   (`:156` `duplicateNotice`)와 추천 태그 섹션(`:293-320`)이 조건부로 나타날 때 이미 그렇게 동작한다 —
   검증된 경로다. 인라인 전환에 detent 코드를 한 줄도 새로 쓰지 않는다.
   (`GeometryReader` 금지 규칙과도 충돌하지 않는다 — `onGeometryChange` 다.)
2. **3중 시트는 확장에서 검증할 수단이 지금 없다 — 미확인 위험을 설계에 넣지 않는다.**
   저장 카드는 `.presentationDetents([.height(430 → 콘텐츠 높이)])` 의 **부분 높이 시트**다.
   그 위에 `FolderEditorView` 는 `NavigationStack`(`FolderEditorView.swift:64`) 전체 높이 시트로 올라간다.
   "부분 높이 시트 위의 전체 높이 시트" 가 **앱 확장 호스트 컨테이너 안에서** 어떻게 그려지는지는
   실기기 확인이 필요하고 이 작업에서 확인하지 못했다(**미확인**). 반대로 인라인 전환은
   이미 돌아가는 경로를 다시 쓴다.
3. **덮인 부모 시트가 계속 리사이즈된다.** 3중 시트를 올려도 `:178` 의 `onGeometryChange` 는
   계속 발화하므로, 폴더 편집기 뒤에서 저장 카드 detent 가 애니메이션할 수 있다. 계획서 §6 이
   이미 "저장 시트 높이가 뜬 직후 2–3회 다시 잡힌다" 를 미해결로 적어 둔 그 현상을 더 키운다.
4. **공유 저장의 계약이 "3초·2탭"이다**(`ShareViewController.swift:16` 주석, 설계 §7-①).
   `FolderEditorView` 는 미리보기 + 이름 + **SF Symbol 6,422종 검색**(`SFSymbolNames.swift:9`,
   `SFSymbolCatalog.swift:23` 이 첫 검색에 전량 split) + 12색 그리드 + `ColorPicker` 다.
   공유 시트에 올릴 무게가 아니다.

**`@Environment(\.dismiss)` 가 어느 시트를 가리키는가 — 이게 결정의 안전장치다**

- 인라인 전환이면 **시트가 하나뿐**이므로 `SaveLinkSheet.swift:129` 의 `dismiss` 는 계속
  "저장 카드 닫기 = 확장 종료"를 뜻한다. 의미가 흔들리지 않는다.
- 만약 `FolderEditorView` 를 **시트 없이** 카드 안에 그대로 끼워 넣으면, 그 안의
  `dismiss()`(`FolderEditorView.swift:98` 취소, `:308` 저장 후)가 **저장 카드를 닫아 확장 전체를
  종료**시킨다. 폴더 이름을 쓰다 '취소'를 누르면 저장이 통째로 날아가는 조용한 사고다.
  → **그래서 축약 폼은 `dismiss` 를 쓰지 않고 명시적 `onCancel` 클로저를 받는다**(§1.2).

**`interactiveDismissDisabled`**

- 현재 `ShareViewController.swift:165` 가 `.interactiveDismissDisabled(false)` — 이는 기본값이라
  **아무 효과가 없다.** 이 줄을 지운다(동작 변화 0).
- 폼이 열려 있는 동안만 끌어 닫기를 막는다. 호스트(`ShareViewController`)는 카드 내부 상태를
  볼 수 없으므로, 모디파이어를 **`SaveLinkSheet` 자기 `body` 안**에 둔다:
  `.interactiveDismissDisabled(viewModel.isCreatingFolder)` (`:184` 인근, 다른 presentation
  모디파이어와 같은 자리).
  두 군데에 같은 모디파이어를 겹치면 어느 쪽이 이기는지 **미확인**이므로, 호스트 쪽을 지워
  단일 소유자로 만든 뒤 적용한다.

**대안(채택 안 함).** 3중 시트. 유일한 장점은 `FolderEditorView` 를 손대지 않는 것인데, §1.2 에서
보듯 그대로 쓸 수도 없다(internal 접근 수준 + `dismiss` 의미 + 실패 침묵). 이점이 남지 않는다.

### 1.2 재사용 범위

**결정.** UseCase 는 재사용, **View 는 재사용하지 않는다.**

| 대상 | 결정 | 근거 |
|---|---|---|
| `ManageFolderUseCase.create(name:color:iconName:) throws -> UUID` | **그대로 재사용** (시그니처 변경 없음) | `LibraryUseCases.swift:34`. 이미 `UUID` 를 반환해 "생성 직후 선택"에 필요한 값을 준다 |
| `FolderEditorView` | **재사용 안 함** | 아래 3가지 |
| `FolderEditorTarget` | 손대지 않음 | `FolderEditorView.swift:13`, `LibraryView.swift:68`·`:136` 전용 |
| 아이콘 추천 12종 | **공유 상수로 추출** | 현재 `FolderEditorView.swift:53-57` 사유 `private let`. 두 폼이 갈라지면 안 된다 |

`FolderEditorView` 를 공유 저장 카드에서 쓸 수 없는 이유 세 가지:

1. **접근 수준.** `FolderEditorView` 는 `struct FolderEditorView: View`(`:26`) — `internal` 이다.
   `SaveLinkSheet` 는 같은 모듈(`LinkBoxPresentation`)이라 호출 자체는 되지만,
   확장 타깃에서 직접 쓰려면 `FolderEditorView`·`FolderEditorTarget`·`onFinish` 를 전부
   `public` 으로 열어야 한다. 확장이 `LinkBoxPresentation` 전체를 의존하긴 하지만
   (`Project.swift:131-134`), 공개 API 를 늘리는 건 계획서 §6 이 이미 과다 의존으로 지적한
   방향을 더 밀어붙이는 것이다. → **공유 확장은 `SaveLinkSheet` 만 알고, 폴더 생성은
   `LinkBoxPresentation` 안에서 끝낸다.** 확장 타깃 코드는 한 줄도 바뀌지 않는다.
2. **`dismiss` 의미 충돌.** §1.1 참고 — `:98`·`:308` 의 `dismiss()` 가 인라인에서는 흉기가 된다.
3. **실패를 삼킨다.** `:297-309` 의 `try?` → `onFinish(); dismiss()`. §1.3·§1.4 와 정면으로 어긋난다.

**신규 파일 하나로 끝난다.**

```swift
// Features/LinkBox/Sources/InlineFolderForm.swift

/// 저장 카드 안에서 폴더를 만드는 축약 폼.
///
/// `FolderEditorView` 를 쓰지 않는 이유는 그쪽이 `@Environment(\.dismiss)` 로 끝나기 때문이다 —
/// 시트가 아닌 자리에 끼우면 저장 카드(= 공유 확장)가 통째로 닫힌다. 종료는 클로저로만 받는다.
struct InlineFolderForm: View {
    @Binding var name: String
    @Binding var palette: FolderPalette
    @Binding var iconName: String
    /// `nil` 이 아니면 폼 아래에 붙는다. Alert 을 쓰지 않는 이유는 §1.3.
    let failureMessage: String?
    let onCancel: () -> Void
    let onCreate: () -> Void
}

/// 폴더 아이콘 추천 12종 — 축약 폼과 `FolderEditorView` 가 같은 목록을 본다.
enum FolderIconChoices {
    static let recommended: [String] = [ /* FolderEditorView.swift:53-57 에서 그대로 이동 */ ]
}
```

폼이 담는 것과 빼는 것:

- **담는다**: 이름 `TextField`(`@FocusState` 로 열릴 때 포커스) · 시스템 12색 그리드
  (`FolderPalette.allCases`, `Folder.swift:90-93`) · 아이콘 추천 12종 · [취소] [만들기] 두 버튼 ·
  실패 메시지 행.
- **뺀다**: `ColorPicker`(시스템 모달을 또 띄운다 — 3중 presentation 을 피하려는 결정과 정면 충돌하고,
  `Color.galpiHex(in: environment)` 가 `@Environment(\.self)` 를 요구한다 `FolderEditorView.swift:42`·`:251`) ·
  SF Symbol 전체 검색(`SFSymbolCatalog.search`) · 미리보기 카드.
  커스텀 색·전체 아이콘은 **앱의 `FolderEditorView` 에 그대로 남는다.** 두 폼의 역할이 다르다.

### 1.3 저장 실패 처리

**결정.** 공유 확장·앱 **양쪽 모두** 카드 안 **인라인 에러 행**으로 알린다. Alert 을 쓰지 않고,
`try?` 로 삼키지도 않는다. 실패하면 폼을 닫지 않고 입력을 보존한다.

**근거**

- 확장은 프로세스가 짧다. `ShareViewController.swift:120-122` 주석이 이미 같은 판단을 적어 뒀다 —
  "확장은 Alert 을 띄워도 곧 사라지는 프로세스라, 저장 카드가 서던 자리에 같은 모양의 빈 상태 카드를
  올리고 사용자가 직접 닫게 한다." 폴더 생성 실패도 같은 원칙을 따른다.
- 같은 레포의 성공 패턴은 `LibraryViewModel.folderDeleteFailure`(`LibraryView.swift:28`·`:46-58`) —
  **ViewModel 이 문자열을 들고, View 가 표시한다.** 다만 보관함은 흐름 중단형이라 Alert
  (`LibraryView.swift:138-140`)을 썼고, 저장 카드는 입력 중이라 인라인이 맞다
  (`docs/claude/architecture.md:177-179` 의 선택 기준: 화면 내 상태 표시 → 인라인).
- 메시지 조립은 `LibraryViewModel.delete` 와 **같은 방식**을 쓴다
  (`errorLocalizedDescription` + `recoverySuggestion` 을 `\n\n` 으로 이음, `LibraryView.swift:51-57`).
  `ManageFolderError` 가 이미 `errorDescription`·`recoverySuggestion` 을 둘 다 제공한다
  (`LibraryUseCases.swift:17-29`).

생김새는 `SaveLinkSheet.swift:229-241` 의 `duplicateNotice` 를 그대로 베낀다 — 같은 카드 안에서
안내 행이 두 가지 모양이 되지 않게. 색만 `GalpiColor.main`/`aiBox` → 경고 팔레트로 바꾼다
(정확한 토큰은 디자인 감사 H10 과 함께 `haeun-designer` 가 정한다 — **이 문서가 색을 확정하지 않는다**).

**`FolderEditorView:297-309` 도 같은 작업에서 고친다.** 선택이 아니라 **필수**다 — §1.4 로 유일성
검사를 넣는 순간, `try?` 로 삼키는 현재 코드는 "저장을 눌렀는데 아무 일도 안 일어나고 시트가
닫히는" 상태가 된다. 순서는 §1.4 보다 먼저다(§6 체크리스트 반영).

```swift
// FolderEditorView.swift — save() 수정 형태
@State private var failureMessage: String?

private func save() {
    do {
        switch target {
        case .create:
            _ = try useCases.manageFolder.create(name: name, color: palette, iconName: iconName)
        case .edit(let id):
            try useCases.manageFolder.rename(folderID: id, to: name)
            try useCases.manageFolder.update(folderID: id, color: palette, iconName: iconName)
        }
    } catch {
        failureMessage = Self.failureText(error)   // LibraryViewModel.delete 와 같은 조립
        return                                      // onFinish·dismiss 를 부르지 않는다
    }
    onFinish()
    dismiss()
}
```

### 1.4 폴더 이름 중복

**결정.** **UseCase 레이어**(`DefaultManageFolderUseCase`)에서 거절한다.
`create` 와 `rename` 둘 다. 저장소에는 제약을 걸지 않는다.

**근거**

- **레이어 선택.** 중복을 "조용히 재사용"하는 `Tag` 와 달리, 폴더는 **거절**이 맞다(사용자가
  이름을 보고 고르는 대상이므로 두 개가 같은 이름이면 구분이 불가능하다). 거절은 정책이고
  정책은 UseCase 몫이다(`docs/claude/architecture.md:41-42`).
  `Tag` 의 "있으면 재사용" 은 Repository 에 있는데(`LinkRepository.swift:207-217`), 그건
  `tag(named:)` 가 **조회+생성을 한 호출로 합친 계약**이라 그렇다 — 폴더는 그 계약이 아니다.
- **추가 비용이 0이다.** `DefaultManageFolderUseCase.create` 는 이미
  `try repository.folders()` 를 `nextOrder` 계산에 쓴다(`LibraryUseCases.swift:60`).
  유일성 검사는 그 결과를 한 번 더 훑는 것뿐 — 쿼리가 늘지 않는다.
- CloudKit 미러링에서 `@Attribute(.unique)` 를 못 쓰므로(`Link.swift:13-15`, `Tag.swift:13-14`)
  스키마 제약은 애초에 선택지가 아니다.

**정규화 규칙.** 표시 이름은 사용자가 쓴 대로 보존하고, **비교만** 정규화한다
(`Tag.normalized` 는 `lowercased()` 를 저장값에 박지만 — `Tag.swift:33`·`:40-45` — 폴더는
"개발 아티클" 이 "개발 아티클" 로 보여야 한다).

```swift
// Core/GalpiKit/Sources/Models/Folder.swift 에 추가
public extension Folder {
    /// 이름 중복 판정용 비교 키. 표시 이름은 사용자가 쓴 대로 두고 비교만 정규화한다.
    ///
    /// 앞뒤 공백을 털고, 안쪽 연속 공백을 하나로 줄이고, 한글 조합형(NFD)을 완성형(NFC)으로
    /// 맞춘 뒤 소문자화한다. NFD 보정이 필요한 이유는 macOS·iCloud 를 거친 입력이 같은 글자를
    /// 다르게 들고 올 수 있기 때문이다.
    static func nameKey(_ raw: String) -> String {
        raw.trimmingCharacters(in: .whitespacesAndNewlines)
            .replacingOccurrences(of: "\\s+", with: " ", options: .regularExpression)
            .precomposedStringWithCanonicalMapping
            .localizedLowercase
    }
}
```

- 대소문자: 구분 안 함 (`Dev` == `dev`).
- 공백: 앞뒤 제거 + 안쪽 연속 공백 1칸으로 축약 (`개발  글` == `개발 글`).
- 발음 구별 기호(`café` vs `cafe`)는 **구분한다** — `.folding(.diacriticInsensitive)` 를 쓰지 않는다.
  한국어 앱에서 얻는 이득이 없고, 서로 다른 이름을 못 만들게 막는 부작용이 더 크다.

**에러 케이스 추가** (`LibraryUseCases.swift:12-30` 의 `ManageFolderError` 확장):

```swift
case duplicateName(String)
// errorDescription:     "'\(name)' 폴더가 이미 있어요."
// recoverySuggestion:   "다른 이름을 쓰거나, 저장 폴더에서 기존 폴더를 골라 주세요."
```

**적용 지점**

```swift
// DefaultManageFolderUseCase
public func create(name: String, color: FolderPalette, iconName: String) throws -> UUID {
    let trimmed = name.trimmingCharacters(in: .whitespacesAndNewlines)
    let existing = try repository.folders()                     // :60 이 이미 부르는 조회
    let key = Folder.nameKey(trimmed)
    guard !existing.contains(where: { Folder.nameKey($0.name) == key }) else {
        throw ManageFolderError.duplicateName(trimmed)
    }
    ...
}

public func rename(folderID: UUID, to name: String) throws {
    // 자기 자신은 제외한다 — 대소문자만 바꾸는 개명을 막으면 안 된다.
    guard !existing.contains(where: { $0.id != folderID && Folder.nameKey($0.name) == key })
    else { throw ManageFolderError.duplicateName(trimmed) }
    ...
}
```

**빈 이름.** `create` 에 빈 이름 가드도 같이 넣는다 — 지금은 `FolderEditorView:102` 의
`.disabled(trimmedName.isEmpty)` **View 단 하나**가 막고 있어, 축약 폼이 두 번째 호출자가 되는
순간 같은 가드를 복제해야 한다. UseCase 로 내린다: `ManageFolderError.emptyName`.
(View 의 `.disabled` 는 그대로 둔다 — 두 겹이어도 손해가 없다.)

**영향 범위.** `manageFolder.create`/`rename` 호출부는 `FolderEditorView.swift:300`·`:304`
**두 곳뿐**이다(grep 확인). 둘 다 §1.3 에서 이미 `do/catch` 로 바꾼다.

### 1.5 생성 직후 선택 — 갱신 경로

**현재 경로 (확인).**
`SaveLinkSheet` 의 폴더 목록은 `SaveLinkViewModel.folders`(`SaveLinkSheet.swift:24`)이고,
`prepare()` 안에서 `folders = (try? useCases.repository.folders()) ?? []`
(`:63`) 로 **한 번만** 채운다. `prepare()` 는 `.task { await viewModel.prepare() }`(`:188`)에서
한 번 돈다. 폴더 메뉴(`:262-266`)·선택 표시(`:49-59`)는 모두 `viewModel.folders` 를 읽는다.
→ **`folders` 를 다시 채우고 `selectedFolderID` 를 대입하면 끝이다.** 외부에서 끌어올 것이 없다.

**결정.** `SaveLinkViewModel` 에 폼 상태와 커밋 함수를 둔다. 폼 초안을 View `@State` 가 아니라
ViewModel 에 두는 이유는 `isCreatingFolder` 가 **detent·`interactiveDismissDisabled`·커밋 함수**
세 곳의 단일 소스여야 하기 때문이다.

```swift
// SaveLinkSheet.swift — SaveLinkViewModel 추가분
/// 폴더 생성 폼이 카드 안에 열려 있는지. detent·끌어 닫기 차단이 같은 값을 본다.
private(set) var isCreatingFolder = false
/// 생성 실패 사유. `nil` 이 아니면 폼 아래 인라인으로 붙는다.
private(set) var folderCreateFailure: String?

var draftFolderName = ""
var draftFolderPalette: FolderPalette = .blue
var draftFolderIconName = "folder"

func beginFolderCreation()      // 초안 초기화 + isCreatingFolder = true
func cancelFolderCreation()     // 초안·실패 비우고 isCreatingFolder = false
/// 만들고 곧바로 그 폴더를 고른 상태로 둔다. 실패하면 폼을 닫지 않는다.
func commitFolderCreation()
```

```swift
func commitFolderCreation() {
    folderCreateFailure = nil
    do {
        let id = try useCases.manageFolder.create(
            name: draftFolderName,
            color: draftFolderPalette,
            iconName: draftFolderIconName
        )
        folders = (try? useCases.repository.folders()) ?? folders   // :63 과 같은 경로
        selectedFolderID = id                                       // 생성 직후 선택
        isCreatingFolder = false
    } catch {
        folderCreateFailure = Self.failureText(error)               // 폼 유지
    }
}
```

**진입점.** 폴더 메뉴(`:262-266`)에 항목을 하나 더 얹는다 — 미분류 / 기존 폴더들 / `Divider()` /
`Label("새 폴더", systemImage: "folder.badge.plus")`. 라벨·심볼은 `LibraryView.swift:113-115`
와 같은 것을 쓴다(앱에서 이미 쓰는 문구).

**앱 쪽도 같이 얻는다.** `SaveLinkSheet` 호출부는 `HomeView.swift:166`(클립보드 저장)과
`ShareViewController.swift:164`(공유 확장) 두 곳이다. 변경이 `SaveLinkSheet` 안에서 끝나므로
**두 경로가 같은 기능을 동시에 받는다** — 사용자 요청은 공유 뷰였지만 분기가 생기지 않는다.

**CloudKit 지연.** 새 폴더는 로컬에 즉시 들어가고(`repository.save()` → `context.save()`)
미러링은 뒤에서 돈다. 공유 확장이 만든 폴더가 앱에 바로 보이는 건 **같은 App Group 파일**을
열기 때문이다(`GalpiModelContainer.swift:12-14`·`:22-31`) — CloudKit 을 기다리지 않는다.

### 1.6 구현 단계 (파일 단위)

| # | 파일 | 작업 | 적용 규칙 |
|---|---|---|---|
| 1 | `Core/GalpiKit/Sources/Models/Folder.swift` | `public static func nameKey(_:) -> String` 추가 | 절대규칙 #4(`public`) · MARK 구획 |
| 2 | `Core/GalpiKit/Sources/Domain/LibraryUseCases.swift` | `ManageFolderError` 에 `duplicateName(String)`·`emptyName` 추가(+`errorDescription`/`recoverySuggestion`) · `create`·`rename` 에 검사 삽입 | 프로토콜 시그니처 **변경 없음**(`:34`·`:35`) |
| 3 | `Features/LinkBox/Sources/FolderEditorView.swift` | `save()` 를 `do/catch` 로 · `failureMessage` `@State` + 인라인 표시 · `iconChoices`(`:53-57`) → `FolderIconChoices.recommended` 로 이동 | 디자인 감사 H10 · 4 spaces · 99자 |
| 4 | `Features/LinkBox/Sources/InlineFolderForm.swift` **(신규)** | `InlineFolderForm` + `FolderIconChoices` · `dismiss` 미사용 · `fileprivate enum Constants`(44pt 히트 타깃은 `FolderEditorView.swift:342` 와 같은 값) | `@Observable` 외 상태 금지 · `GeometryReader` 금지 · 식별자 숫자 접미사 금지 |
| 5 | `Features/LinkBox/Sources/SaveLinkSheet.swift` | ViewModel 에 §1.5 상태·함수 추가 · `folderRow` 메뉴에 '새 폴더' 항목 · `body` 를 `isCreatingFolder` 로 분기 · `.interactiveDismissDisabled(viewModel.isCreatingFolder)` 추가 | 절대규칙 #1 · `:178` `onGeometryChange` **건드리지 않는다** |
| 6 | `Galpi/Galpi/ShareExtension/Sources/ShareViewController.swift` | `:165` `.interactiveDismissDisabled(false)` **삭제만** | 기본값이라 동작 변화 0 |
| 7 | `Features/LinkBox/Tests/` **(신규 `FolderNameUniquenessTests.swift`)** | `Folder.nameKey` 단위 테스트(대소문자·공백·NFD) + `create` 중복 거절. 스토어는 `GalpiModelContainer.makeInMemory()`(`:50-57`) | 기존 테스트 패턴(`LinkSearchMatchTests.swift`) |

검증: `cd Galpi && make build SCHEME=GalpiShare` · `make build SCHEME=Galpi` ·
`make test SCHEME=LinkBoxPresentation` · `make test`. 기대: 전부 성공.
수동 QA: 공유 시트 → 폴더 메뉴 → 새 폴더 → 같은 이름 입력 → **에러 행이 뜨고 폼이 닫히지 않음** →
다른 이름 → 저장 → 앱 보관함에 폴더 1개·링크 1건.

---

## 2. 과제 2 — WP-4-B: `Link` 를 `AppEntity` + `IndexedEntity` 로 노출

### 2.1 파일·모듈 배치

**결정.**

```
Core/GalpiKit/Sources/Intents/LinkEntity.swift        # AppEntity + IndexedEntity + URLRepresentableEntity
Core/GalpiKit/Sources/Intents/LinkEntityQuery.swift   # EntityQuery + EntityStringQuery + EnumerableEntityQuery
Core/GalpiKit/Sources/Intents/SaveLinkIntent.swift    # AppIntent
Core/GalpiKit/Sources/Data/GalpiStore.swift           # @MainActor 프로세스 공유 홀더 (§2.2)
Core/GalpiKit/Sources/Domain/SpotlightIndexUseCase.swift
Galpi/Sources/GalpiAppShortcuts.swift                 # AppShortcutsProvider — 앱 타깃 전용
```

**근거**

- 엔티티·질의·인텐트는 `Link`·`GalpiModelContainer`·`SaveLinkUseCase`·`GalpiSettings` 를 모두
  필요로 한다. 넷 다 `GalpiKit` 에 있다(`Models/Link.swift`, `Data/GalpiModelContainer.swift`,
  `Domain/LinkUseCases.swift`, `App/GalpiSettings.swift`). `LinkBoxPresentation` 에 두면
  인텐트가 UI 모듈에 의존하게 되고(역방향), 앱 타깃에 두면 재사용 경로가 막힌다.
- `AppShortcutsProvider` 는 **앱 타깃에만** 둔다. 앱당 하나여야 하고, 시스템이 **앱 번들의**
  `Metadata.appintents` 에서 shortcut 선언을 읽는다. `GalpiKit` 에 두면 `.staticFramework` 라
  앱과 확장 **두 바이너리**에 같은 conformance 가 들어간다 — 확장 번들까지 shortcut 을
  광고하게 되는 쓸모없는(그리고 중복 노출 위험이 있는) 상태다.

**검증 게이트 (조건부 확정 — 반드시 먼저 확인한다).**
`.staticFramework` 에서 선언한 `AppIntent`/`AppEntity` 가 **앱 타깃의 AppIntents 메타데이터
추출에 잡히는지 확인하지 못했다 (미확인).** Xcode 의 `appintentsmetadataprocessor` 는 타깃별로
도는데, 정적 프레임워크의 선언이 소비 타깃 메타데이터에 합쳐지는지는 이 작업에서 검증할 수 없었다.

> **1단계 확인 절차.** 파일 3개를 `GalpiKit` 에 넣고 `make build SCHEME=Galpi` 후
> `Galpi.app/Metadata.appintents/` 안에 `SaveLinkIntent`·`LinkEntity` 문자열이 들어 있는지 확인한다
> (`grep -r SaveLinkIntent <DerivedData>/.../Galpi.app/Metadata.appintents/`).
> **없으면** 선언을 `Galpi/Sources/Intents/` 로 옮기고 `GalpiKit` 에는 `GalpiStore` 와
> `SpotlightIndexUseCase` 만 남긴다. **이 폴백은 잃는 것이 없다** — 공유 확장은 색인하지 않기로
> 결정했으므로(§2.3) 확장이 `LinkEntity` 를 알 필요가 없다.
> `GalpiShare` 번들에도 `Metadata.appintents` 가 생기는지 함께 확인한다. 생기면 같은 폴백을 적용한다.

**확장이 받는 영향.** `GalpiKit` 이 `AppIntents`·`CoreSpotlight` 를 `import` 하면 확장도 두
프레임워크를 링크한다. 둘 다 OS 기본 제공이라 번들 크기 비용은 없고, 확장은 호출하지 않으므로
런타임 비용도 없다. 다만 위 게이트에서 확장 번들에 메타데이터가 생기면 폴백한다.

### 2.2 DI 문제 — 핵심

**결정.** **프로세스 안에 `ModelContainer` 를 하나만 둔다.** `@MainActor` 공유 홀더
`GalpiStore` 를 만들고, 앱 루트와 intent/query 가 **같은 인스턴스**를 쓴다.
intent 안에서 `GalpiModelContainer.make()` 를 **절대 부르지 않는다.**

**왜 "intent 전용 경량 경로"를 두지 않는가**

1. `GalpiModelContainer.make()`(`:38-47`)는 App Group 파일 + **CloudKit 미러링** 스토어를 연다.
   WP-1 이 이 호출을 메인 스레드에서 치우려는 이유가 바로 그 비용이다(§3). 질의마다 다시 열면
   Spotlight·단축어 응답이 그 비용을 그대로 떠안는다. **정확한 ms 는 미확인** — WP-1 0단계
   계측이 그 수치를 만든다(§3.3).
2. 한 프로세스에서 같은 스토어 파일에 `NSPersistentCloudKitContainer` 를 **두 벌** 띄우는 셈이다.
   앱·확장이 서로 다른 프로세스에서 여는 것과는 다른 상황이고, 미러링 스택 중복은 피한다.
3. 지금 컨테이너는 `GalpiApp.init`(`GalpiApp.swift:48`)에서 만들어 `@State private var useCases`
   (`:22`)에 들어간다 — **프로세스 어디서도 꺼낼 수 없다.** 공유 지점이 없는 게 문제의 본질이다.

```swift
// Core/GalpiKit/Sources/Data/GalpiStore.swift (신규)

/// 프로세스 안에서 `ModelContainer`·`GalpiUseCases` 를 **한 벌만** 들고 있는 자리.
///
/// App Intents·Spotlight 질의는 앱 프로세스 안에서(화면 없이도) 호출될 수 있는데, 그때
/// 컨테이너를 새로 열면 CloudKit 미러링 스택이 두 벌 돌고 질의마다 스토어 오픈 비용을 문다.
/// 앱 루트가 먼저 열었으면 그걸 그대로 쓰고, 아직 없으면(= intent 로 앱이 깨어난 경우)
/// 여기서 한 번 열어 캐시한다.
///
/// `@MainActor` 인 이유는 소비자가 전부 MainActor 이기 때문이다 —
/// `GalpiUseCases`(`GalpiUseCases.swift:15`) · `SwiftDataLinkRepository`(`LinkRepository.swift:68`).
@MainActor
public enum GalpiStore {

    // MARK: - Property

    private static var cached: GalpiUseCases?

    // MARK: - Function

    /// 앱 루트가 만든 묶음을 공유 지점에 등록한다. `GalpiApp.init` 에서 한 번 부른다.
    public static func adopt(_ useCases: GalpiUseCases) { cached = useCases }

    /// intent·query 의 유일한 진입점. 앱 루트보다 먼저 불릴 수 있다.
    public static func useCases() throws -> GalpiUseCases {
        if let cached { return cached }
        let made = GalpiUseCases(container: try GalpiModelContainer.make())
        cached = made
        return made
    }
}
```

**격리 경계가 어떻게 닫히는가**

- `EntityQuery.entities(for:)`·`AppIntent.perform()` 은 프로토콜 요구사항에 격리가 없다
  (`AppIntents.swiftinterface:8325`) → 호출은 **nonisolated async** 로 들어온다.
- 그 안에서 `await MainActor.run { }` 한 번으로 올라탄다. 넘어오는 값은 `UUID`·`String`·`Date`
  같은 `Sendable` 뿐이고, **`Link`(`@Model` 클래스)·`ModelContext` 는 경계를 넘지 않는다** —
  `LinkEntity` 라는 `Sendable` 값으로 바꿔서만 나간다. `ModelContext` 는 `Sendable` 이 아니다
  (`SwiftData.swiftinterface:508` — `SendableMetatype` 만 채택).
- `GalpiStore.cached` 는 `@MainActor` 가변 정적 상태 → Swift 5·6 양쪽에서 안전.
- intent 로만 앱이 깨어나는 경우에도 메인 스레드와 런루프는 있으므로 MainActor hop 이 성립한다.
  UI 는 건드리지 않는다.

```swift
// LinkEntityQuery 의 전형
public func entities(for identifiers: [UUID]) async throws -> [LinkEntity] {
    try await MainActor.run {
        let repository = try GalpiStore.useCases().repository
        return try identifiers.compactMap { try repository.link(id: $0) }.map(LinkEntity.init)
    }
}
```

**`GalpiApp.init` 수정.** 1줄. `GalpiApp.swift:59-64` 의 `let useCases = ...` 뒤에
`GalpiStore.adopt(useCases)`. `App.init` 은 `@MainActor` 라 바로 부를 수 있다.
인메모리 폴백 경로(`:52`)도 같은 인스턴스를 등록하므로, 폴백 상태에서 intent 가 별도 디스크
스토어를 열어 **데이터가 갈라지는 사고**를 이 한 줄이 막는다 (계획서 §6 의 폴백 문제와 맞물리는
부수 이득).

### 2.3 인덱싱 시점

**결정.**

1. **색인은 앱 프로세스에서만 한다.** 공유 확장은 색인하지 않는다.
2. 방식은 **전량 재색인(`reindexAll()`)** 하나. 단건 증분 색인은 v1 에 넣지 않는다.
3. 호출부는 **`RootView` 2곳**. 기능 코드로 퍼지지 않는다.

**왜 확장이 색인하지 않는가**

- 확장은 `completeRequest` 직후 **프로세스가 내려간다.** 같은 이유로 지금
  `SaveLinkSheet.swift:106` 의 `Task { await useCases.enrichLink.execute(...) }` 가
  **끝까지 돌지 못한다** — `save()` → `onFinish(outcome)`(`:169`) → 호스트 `onDismiss`
  (`ShareViewController.swift:163`) → `complete()`(`:107-116`) → `completeRequest` 로 이어지고,
  그 사이 제목·썸네일·요약을 채우는 작업이 잘린다.
  → **이건 이 검토에서 새로 찾은 결함이다.** 공유 확장으로 저장한 링크는 제목이 빈
  (`Link.swift:26` 주석: "메타데이터를 아직 못 받았으면 빈 문자열") 상태로 남는 경우가 많고,
  앱은 그걸 다시 채워 주는 경로가 없다(`EnrichLinkUseCase` 를 재호출하는 곳이 없다).
  죽어 가는 프로세스에 색인까지 맡기면 같은 방식으로 실패한다.
- CloudKit 으로 **다른 기기에서 들어온 변경·삭제**는 확장이 알 수 없다. 색인 책임을 두 프로세스로
  쪼개도 정합성을 못 맞춘다.
- `IndexedEntityQuery`(자동 재색인 프로토콜)는 **iOS 27.0** 이다
  (`AppIntents.swiftinterface:8367`) → 타깃 26.0 에서 못 쓴다. 수동 재색인은 선택이 아니라 필수다.

**왜 전량인가 (삭제 정합성)**

`CSSearchableIndex` 에서 사라져야 할 항목은 ⓐ 앱에서 지운 링크 ⓑ 다른 기기에서 지워 CloudKit 으로
넘어온 삭제 ⓒ '모든 데이터 삭제'(`GalpiUseCases.swift:69-73`) 세 가지다. ⓑ 를 증분으로 잡을
워터마크가 없다. `deleteAppEntities(ofType:)` + `indexAppEntities(_:)` 는 **멱등**이고
(`AppIntents.swiftinterface:6207`·`6209`, iOS 18.0), 링크 수천 건 규모 전제
(`LinkRepository.swift:138` 의 ponytail 주석과 같은 전제)에서 비용이 감당된다.

**호출부 (2곳, 둘 다 `RootView.swift`)**

```swift
// RootView.swift:61-64 — 이미 있는 .background 분기에 얹는다
.onChange(of: scenePhase) { _, phase in
    switch phase {
    case .background:
        // 세션 중 편집이 모두 끝난 지점이고, 여기엔 이미 백그라운드 작업이 돈다.
        Task {
            await useCases.refreshReminder()
            await useCases.spotlightIndex.reindexAll()
        }
    case .active:
        // 첫 실행·업데이트 직후 전량 백필, 그리고 공유 확장이 저장한 링크 따라잡기.
        Task { await useCases.catchUpAfterForeground() }
    default:
        break
    }
}
```

`catchUpAfterForeground()`(`GalpiUseCases` 신규, `refreshReminder()` 와 같은 자리)가 하는 일:

1. `settings.lastIndexedAt` 이 `nil` 이거나 10분 이상 지났으면 `spotlightIndex.reindexAll()`.
2. **보강 백필** — 제목이 비었거나 `summary == nil` 인 링크에 `enrichLink.execute` 를 다시 돌린다.
   `DefaultEnrichLinkUseCase` 는 이미 `link.title.isEmpty`(`:45`)·`link.summary == nil`(`:50`)
   가드를 들고 있어 **멱등**이다. 공유 확장·인텐트가 못 끝낸 보강이 여기서 마무리된다.
   한 번에 처리할 건수 상한을 둔다(예 20건) — 포그라운드 진입을 막지 않게.
3. 끝나면 `settings.lastIndexedAt = .now`.

`GalpiSettings` 추가 프로퍼티(`:48-50` lastSyncedAt 과 같은 패턴):

```swift
public var lastIndexedAt: Date? { didSet { defaults.set(lastIndexedAt, forKey: Key.lastIndexedAt) } }
// Key.lastIndexedAt = "galpi.spotlight.lastIndexedAt"   (:112-122 의 Key enum)
// reset() (:98-111) 에서도 nil 로 되돌린다 — 안 그러면 '모든 데이터 삭제' 뒤 재색인이 건너뛰어진다.
```

**'모든 데이터 삭제'.** `GalpiUseCases.eraseAllData()`(`:69-73`)에
`try? await CSSearchableIndex.default().deleteAppEntities(ofType: LinkEntity.self)` 를 넣는다.
단일 진입점이라 호출부가 하나다.

**UseCase**

```swift
// Core/GalpiKit/Sources/Domain/SpotlightIndexUseCase.swift (신규)

/// 저장한 갈피를 Spotlight 색인에 올린다.
///
/// 앱 프로세스에서만 부른다 — 공유 확장은 `completeRequest` 직후 내려가 비동기 작업이 잘린다.
@MainActor
public protocol SpotlightIndexUseCase {
    /// 전량 재색인. 멱등하다 — 삭제·다른 기기 변경까지 한 번에 맞춘다.
    func reindexAll() async
}

@MainActor
public struct DefaultSpotlightIndexUseCase: SpotlightIndexUseCase {
    private let repository: any LinkRepository
    public init(repository: any LinkRepository)
    public func reindexAll() async      // fetch → [LinkEntity] → delete → indexAppEntities
}
```

`GalpiUseCases` 에 `public let spotlightIndex: any SpotlightIndexUseCase` 를 추가하고
`init`(`:36-59`)에서 조립한다 — 다른 UseCase 와 같은 방식.

**아카이브된 링크.** `includeArchived: false` 로 가져온다 — 사용자가 치운 것을 Spotlight 가
되살리면 안 된다. `reindexAll` 이 전량이므로 보관 처리된 링크는 다음 재색인에 자동으로 빠진다.

### 2.4 노출 범위

**결정.** `attributeSet` 을 **직접 구현**한다. `@ComputedProperty`·`@DeferredProperty` 는
v1 에 쓰지 않는다. `@Property(indexingKey:)` 도 쓰지 않는다.

**근거**

- `IndexedEntity` 는 `var attributeSet: CSSearchableItemAttributeSet { get }` 요구사항에
  `defaultAttributeSet` 기본 구현을 준다(`AppIntents.swiftinterface:6722-6735`).
  직접 구현하면 **`indexingKey:` 의 `PartialKeyPath` 타입 맞춤 문제를 전부 피한다**
  (예: 프로퍼티는 `URL` 인데 `CSSearchableItemAttributeSet.contentURL` 은 `URL?` —
  `PartialKeyPath` 라 컴파일은 통과하고 런타임에 어긋날 수 있다). 코드량도 더 적다.
- **`@DeferredProperty(indexingKey:)` 는 iOS 26 에서 색인에 실제로 실릴지 확인할 수 없다 (미확인).**
  deferred 값을 해석하는 `CSSearchableItem(appEntity:) async` 가 **iOS 27.0**
  (`AppIntents.swiftinterface:6215-6222`)인데, 우리가 쓰는 `indexAppEntities(_:priority:)` 는
  iOS 18 동기 경로다. 매크로 자체는 iOS 26.0(`:8079`)이라 컴파일은 되지만, **26 에서 요약이
  색인에 안 올라가면 이 기능의 목적 자체가 무너진다.** 쓰지 않는 쪽이 옳다.
- `@ComputedProperty`(iOS 26.0, `:8071`)는 I/O 없는 파생값용인데, `LinkEntity` 는 이미
  조회로 올라온 `Link` 행에서 값을 통째로 복사해 만든다 — 연기할 것이 없다. 추상화가 늘기만 한다.

```swift
// Core/GalpiKit/Sources/Intents/LinkEntity.swift (신규)

/// 저장한 갈피 한 건을 단축어·Spotlight·Apple Intelligence 에 내보내는 값.
///
/// `Link`(`@Model`)를 그대로 넘기지 않는 이유는 `@Model` 이 `Sendable` 이 아니고 MainActor 에
/// 묶인 `ModelContext` 에 매여 있기 때문이다. 격리 경계는 이 값 타입에서 끊는다.
public struct LinkEntity: AppEntity, IndexedEntity, Sendable {

    public static var typeDisplayRepresentation: TypeDisplayRepresentation {
        TypeDisplayRepresentation(name: "갈피", numericFormat: "갈피 \(placeholder: .int)개")
    }
    public static var defaultQuery = LinkEntityQuery()

    public let id: UUID

    @Property(title: "제목") public var title: String
    @Property(title: "링크") public var urlString: String
    @Property(title: "저장한 날") public var createdAt: Date

    // 단축어 파라미터로 낼 필요가 없고 `attributeSet` 만 쓰는 값들.
    public let summary: String?
    public let memo: String?
    public let tagNames: [String]
    public let folderName: String?
    public let host: String

    public var displayRepresentation: DisplayRepresentation {
        DisplayRepresentation(
            title: "\(title.isEmpty ? host : title)",   // Link.displayTitle(:108-110) 과 같은 규칙
            subtitle: "\(folderName ?? Folder.unfiledName)"
        )
    }

    public var attributeSet: CSSearchableItemAttributeSet {
        let set = defaultAttributeSet                    // displayName·title 은 여기서 채워진다
        set.contentURL = URL(string: urlString)
        set.contentDescription = summary ?? memo         // 본문 검색의 핵심 — §2.7
        set.keywords = tagNames
        set.contentCreationDate = createdAt
        set.containerDisplayName = folderName
        set.domainIdentifier = folderName
        return set
    }

    /// MainActor 에서만 부른다 — `Link` 를 읽기 때문이다.
    @MainActor
    public init(_ link: Link)
}
```

**`thumbnailData` 는 v1 에서 색인하지 않는다.** `Link.thumbnailData` 는
`@Attribute(.externalStorage)`(`Link.swift:33-34`) — 별 파일이라 읽을 때마다 디스크를 탄다.
`reindexAll()` 이 1,000건을 돌면 1,000개 썸네일을 메모리에 올린다. Spotlight 결과는 앱 아이콘으로
떨어진다. **후속 경로**: 50건 단위 청크로 나눠 `set.thumbnailData` 를 채우는 2차 작업.
(지금 넣지 않는 이유를 코드 주석으로 남긴다 — 빠진 게 아니라 결정이라는 걸 알 수 있게.)

**Spotlight 결과 탭 → 앱 라우팅은 새 코드가 0이다.**

```swift
extension LinkEntity: URLRepresentableEntity {
    /// Spotlight 결과를 누르면 앱이 이미 들고 있는 딥링크 경로로 들어온다 —
    /// `RootView.onOpenURL`(`RootView.swift:51-54`) → `GalpiDeepLink`(`GalpiConstants.swift:56-63`).
    public static var urlRepresentation: URLRepresentation {
        "galpi://link/\(.id)"
    }
}
```
`EntityURLRepresentation` 은 `.id` 토큰을 받는 문자열 보간 DSL이고
(`AppIntents.swiftinterface:14590-14610`), `UUID` 는 `EntityIdentifierConvertible` 다(`:6525-6530`).
`GalpiDeepLink(url:)` 은 `UUID(uuidString:)` 으로 파싱해 대소문자를 가리지 않는다. `URLRepresentableEntity`
는 iOS 18.0(`:14576`) — 게이트 불필요.
**다만 `\(.id)` 가 실제로 `uuidString` 으로 치환되는지는 컴파일·실행으로 확인해야 한다 (미확인).**
어긋나면 `id` 를 `String`(= `uuidString`)으로 바꾸고 `LinkEntity.ID == String` 으로 둔다.

**질의**

```swift
// Core/GalpiKit/Sources/Intents/LinkEntityQuery.swift (신규)
public struct LinkEntityQuery: EntityQuery, EntityStringQuery, EnumerableEntityQuery {
    public init() {}
    public func entities(for identifiers: [UUID]) async throws -> [LinkEntity]
    /// 검색 탭과 **같은 규칙**으로 찾는다 — §2.8 3단계에서 규칙을 GalpiKit 으로 옮긴다.
    public func entities(matching string: String) async throws -> [LinkEntity]
    public func allEntities() async throws -> [LinkEntity]
    /// 단축어 제안에 뜨는 것 — 미열람 최신 10건.
    public func suggestedEntities() async throws -> [LinkEntity]
}
```
`EntityStringQuery` iOS 17.0(`:8346`) · `EnumerableEntityQuery` iOS 17.0(`:8350`) — 게이트 불필요.

**검색 규칙 중복 제거 (필수).** `linkMatches(_:keyword:)` 는 지금
`LinkBoxPresentation` 의 모듈 내부 자유 함수다(`SearchView.swift:84-90`).
질의가 같은 규칙을 봐야 하므로 **`GalpiKit` 으로 옮긴다**:
`public extension Link { func matches(keyword: String) -> Bool }`.
`SearchView.swift:78` 호출부와 `Features/LinkBox/Tests/LinkSearchMatchTests.swift:35` 등
테스트 호출부를 함께 고친다(테스트는 `@testable import LinkBoxPresentation` 을 유지하되
`import GalpiKit` 으로 함수를 찾는다).

### 2.5 `SaveLinkIntent` 범위

**결정.**

- 파라미터: **URL 하나.** 폴더 파라미터는 **넣지 않는다.**
- 저장 폴더: `settings.defaultFolderID`(`GalpiSettings.swift:40-42`)를 따른다.
- `openAppWhenRun = false` — 앱을 열지 않는다.
- 구문: `"갈피에 저장"` 계열 3개.

**근거**

- 폴더 파라미터는 `FolderEntity: AppEntity` + 전용 `EntityQuery` + 단축어 중의성 해소 UI 를
  새로 요구한다. 노출 면적이 두 배가 되는데 요청에 없다.
  `defaultFolderID` 는 **이미 "공유 시트에서 미리 선택되는 폴더"** 라는 뜻으로 존재하고
  (`GalpiSettings.swift:39`), `SaveLinkViewModel.init:38` 이 그 값을 쓴다. 인텐트가 같은 값을
  따르면 **새 API 없이** 폴더 지정이 된다. 바꾸고 싶으면 설정 화면에서 바꾼다.
- `openAppWhenRun = false` 는 공유 확장과 같은 계약(3초·2탭, 앱 안 열림)을 유지한다.
  결과는 `ProvidesDialog` 로 알린다.
- 보강(제목·요약)은 인텐트 안에서 기다리지 않는다 — §2.3 의 포그라운드 백필이 맡는다.
  인텐트 프로세스도 `perform()` 반환 직후 정지될 수 있어 확장과 같은 문제를 갖는다.

```swift
// Core/GalpiKit/Sources/Intents/SaveLinkIntent.swift (신규)
public struct SaveLinkIntent: AppIntent {
    public static let title: LocalizedStringResource = "갈피에 저장"
    public static let description = IntentDescription("링크를 갈피에 꽂아 둡니다.")
    /// 앱을 열지 않는다 — 공유 확장과 같은 "3초·2탭" 계약.
    public static let openAppWhenRun = false

    @Parameter(title: "링크") public var url: URL

    public static var parameterSummary: some ParameterSummary {
        Summary("\(\.$url) 을 갈피에 저장")
    }

    public init() {}

    public func perform() async throws -> some IntentResult & ProvidesDialog {
        try await MainActor.run {
            let useCases = try GalpiStore.useCases()
            let outcome = try useCases.saveLink.execute(
                urlString: url.absoluteString,
                folderID: useCases.settings.defaultFolderID,
                tagNames: [],
                memo: nil
            )
            switch outcome {
            case .saved:     return .result(dialog: "갈피에 꽂아 뒀어요.")
            case .duplicate: return .result(dialog: "이미 꽂아둔 갈피예요.")
            }
        }
    }
}
```
`SaveLinkError.invalidURL`(`LinkUseCases.swift:19-27`)은 `LocalizedError` 라 그대로 던진다.

```swift
// Galpi/Sources/GalpiAppShortcuts.swift (신규 — 앱 타깃)

/// 시리·단축어에 고정으로 뜨는 구문.
///
/// 구문에 `\(.applicationName)` 이 없으면 시스템이 **조용히 무시**한다. 세 구문 모두에 넣는다.
struct GalpiAppShortcuts: AppShortcutsProvider {
    static var appShortcuts: [AppShortcut] {
        AppShortcut(
            intent: SaveLinkIntent(),
            phrases: [
                "\(.applicationName)에 저장",
                "\(.applicationName)에 꽂아줘",
                "\(.applicationName) 저장",
            ],
            shortTitle: "갈피에 저장",
            systemImageName: "bookmark.fill"
        )
    }
}
```
**한국어 구문이 실제로 인식되는지는 실기기 시리 확인이 필요하다 (미확인).** 구문 등록 자체는
`AppShortcutsProvider`(iOS 16.0, `AppIntents.swiftinterface:213`)로 성립한다.

### 2.6 `#available` 게이트 지점

**없음.** 쓰는 API 전부 배포 타깃 iOS 26.0 이하다 (iPhoneOS27.2 SDK
`AppIntents.swiftinterface` 로 확인):

| API | 가용 버전 | 줄 |
|---|---|---|
| `AppEntity` · `AppShortcutsProvider` · `AppIntent` | iOS 16.0 | `:6255` · `:213` |
| `EntityStringQuery` · `EnumerableEntityQuery` | iOS 17.0 | `:8346` · `:8350` |
| `IndexedEntity` | iOS 18.0 | `:6722` |
| `CSSearchableIndex.indexAppEntities(_:priority:)` | iOS 18.0 | `:6207` |
| `CSSearchableIndex.deleteAppEntities(ofType:)` | iOS 18.0 | `:6209` |
| `URLRepresentableEntity` | iOS 18.0 | `:14576` |

**의도적으로 채택하지 않는 iOS 27 API** (그래서 게이트가 필요 없다):

- `IndexedEntityQuery`(iOS 27.0, `:8367`) — 자동 재색인. §2.3 이 수동 전량 재색인으로 대체.
- `CSSearchableItem(appEntity:) async`(iOS 27.0, `:6215`) — deferred 값 해석.
  §2.4 가 `@DeferredProperty` 를 안 쓰므로 불필요.
- `@AppIntent(.tool)` / `@AppIntent(schema:)` — 계획서 §0 의 결론대로 출시 불가.
- `ModelContainer.storeIdentifier(forConfigurationNamed:)`(iOS 27, `SwiftData.swiftinterface:176`).

### 2.7 WP-4-A 선행 조건 — **확인(강화)**

계획서 §4.2 의 "WP-4-A 가 선행 조건" 은 맞다. 근거를 두 개로 늘린다.

1. (계획서 그대로) `attributeSet.contentDescription` 에 들어갈 값이 `summary` 인데
   (`§2.4`), 한국어 문서는 `LinkSummaryService.swift:82-85` 의 `catch { return nil }` 이
   `exceededContextWindowSize` 를 삼켜 `summary` 가 대체로 `nil` 이다 → 색인에 **본문이 없다.**
   Spotlight 가 제목·URL 밖에 못 보면 지금 `SearchView` 의 부분일치보다 나아지는 게 없다.
2. **(새로 찾음, 더 치명적)** 공유 확장으로 저장한 링크는 **제목조차 비어 있다.**
   `SaveLinkSheet.swift:106` 의 `Task { await useCases.enrichLink.execute(...) }` 가 확장
   프로세스 종료(`ShareViewController.swift:107-116` → `completeRequest`)에 잘린다. 앱에는 그걸
   다시 채우는 경로가 없다(`enrichLink` 재호출 지점 없음, grep 확인).
   `defaultAttributeSet.displayName` 이 호스트 이름으로 떨어진다.
   → **WP-4-A 에 §2.3 의 "포그라운드 보강 백필" 을 포함시켜야 한다.** 요약 중복 호출 제거
   (계획서 §4.1 결함 A)와 같은 파일을 만지므로 같은 묶음에 넣는 것이 맞다.

### 2.8 구현 단계 (파일 단위)

| # | 파일 | 작업 |
|---|---|---|
| 1 | `Core/GalpiKit/Sources/Data/GalpiStore.swift` **(신규)** | §2.2 홀더 |
| 2 | `Galpi/Sources/GalpiApp.swift` | `:59-64` 뒤에 `GalpiStore.adopt(useCases)` 1줄 |
| 3 | `Core/GalpiKit/Sources/Domain/LinkSearchMatch.swift` **(신규)** | `SearchView.swift:84-90` 의 `linkMatches` → `public extension Link { func matches(keyword:) }` 로 이동 |
| 4 | `Features/LinkBox/Sources/SearchView.swift` | `:78`·`:84-90` 호출부 교체(함수 본문 삭제) |
| 5 | `Features/LinkBox/Tests/LinkSearchMatchTests.swift` | 호출부 `link.matches(keyword:)` 로 교체 |
| 6 | `Core/GalpiKit/Sources/Intents/LinkEntity.swift` **(신규)** | §2.4 |
| 7 | `Core/GalpiKit/Sources/Intents/LinkEntityQuery.swift` **(신규)** | §2.4 |
| 8 | `Core/GalpiKit/Sources/Intents/SaveLinkIntent.swift` **(신규)** | §2.5 |
| 9 | **검증 게이트** | `make build SCHEME=Galpi` 후 `Galpi.app/Metadata.appintents/` 확인. 비면 6·7·8 을 `Galpi/Sources/Intents/` 로 이동 (§2.1) |
| 10 | `Galpi/Sources/GalpiAppShortcuts.swift` **(신규, 앱 타깃)** | §2.5 |
| 11 | `Core/GalpiKit/Sources/Domain/SpotlightIndexUseCase.swift` **(신규)** | §2.3 |
| 12 | `Core/GalpiKit/Sources/App/GalpiSettings.swift` | `lastIndexedAt` + `Key.lastIndexedAt` + `reset()` 반영 |
| 13 | `Core/GalpiKit/Sources/App/GalpiUseCases.swift` | `spotlightIndex` 프로퍼티·조립 · `catchUpAfterForeground()` · `eraseAllData()` 에 `deleteAppEntities` |
| 14 | `Galpi/Sources/RootView.swift` | `:61-64` scenePhase 분기 확장 (§2.3) |
| 15 | `Core/GalpiKit/Tests/` **(신규 `LinkEntityTests.swift`)** | `LinkEntity(link:)` 매핑 · `attributeSet` 필드 · `matches(keyword:)` |

`Project.swift`·`Project+Core.swift`·`Project+Feature.swift` **수정 없음** —
`AppIntents`·`CoreSpotlight` 는 OS 프레임워크라 `import` 만으로 링크된다. `GalpiKit` 타깃에
`Sources/**` 글롭이 걸려 있어(`Project+Core.swift:38`) 새 하위 폴더 `Intents/` 는 자동 포함된다.
앱 타깃은 `buildableFolders: ["Galpi/Sources"]`(`Project.swift:60-62`)라 신규 파일이 자동 포함된다.
단 `make generate` 는 한 번 돌려야 한다.

검증: `make generate` → `make build SCHEME=Galpi` → `make build SCHEME=GalpiShare` → `make test`.
수동 QA: 링크 저장 → 앱 백그라운드 → Spotlight 에서 제목·태그·요약 단어로 검색 → 결과 탭 →
해당 갈피 상세로 진입. 단축어 앱에 "갈피에 저장" 액션이 보이는지. 시리에 구문이 먹는지(실기기).

---

## 3. 과제 3 — WP-1 동시성 검토

### 3.1 판정

**stage 2 는 타당하다.** `Task.detached` 가 **실제로 메인 스레드를 비워 준다.**
`GalpiModelContainer.make()` 경로에 메인 격리가 **없다.** 그리고 detached 로 만든
`ModelContainer` 를 `@MainActor` 소비자에게 넘기는 것은 **안전하다.**

단 두 가지 조건을 붙인다.

- **(a) stage 0 계측을 쪼개야 한다.** 지금 계획대로 `make()` 종료만 찍으면, 비용이 `make()` 에
  있는지 **첫 fetch** 에 있는지 구분이 안 된다. 첫 fetch 가 주범이면 stage 2 의 이득이 작다.
- **(b) `openingStore` 는 `viewDidLoad` 안이 아니라 프로퍼티 초기화로 둬야** 효과가 최대다
  (계획서가 이미 그렇게 적었다 — 맞다).

### 3.2 근거

**① `GalpiModelContainer.make()` 에 메인 격리가 없다 (SDK 인터페이스로 확인).**

- `GalpiModelContainer` 는 `public enum`, `make()` 는 평범한 `static func`
  (`GalpiModelContainer.swift:15`·`:38`) — 격리 속성이 없다.
- `ModelContainer.init(for:migrationPlan:configurations:)` 은 **격리 없음**:
  `iPhoneOS27.2.sdk/.../SwiftData.swiftinterface:182`.
  같은 클래스에서 `@MainActor` 가 붙은 건 `mainContext`(`:172`)뿐이고 `make()` 는 그걸 안 쓴다.
- `ModelConfiguration` 생성과 `FileManager.containerURL(...)`(`:24-27`)도 격리 없음.
→ `Task.detached` 안에서 **다른 스레드에서 실행된다.** 무의미하지 않다.

**② detached 컨테이너를 `@MainActor` 소비자에게 넘기는 것이 안전하다.**

- `ModelContainer` 는 SDK 가 직접 `@unchecked Sendable` 로 선언한다
  (`SwiftData.swiftinterface:165`) → 경계 통과가 **Swift 5·6 양쪽에서 합법**이고 경고가 없다.
  Apple 자신의 권장 사용법(컨테이너를 만들어 `@ModelActor` 에 넘김)과 같은 모양이다.
- `ModelContext` 는 MainActor 쪽에서 만들어지고 거기서 나가지 않는다 —
  `SwiftDataLinkRepository.init(container:)`(`LinkRepository.swift:81-83`)이
  `@MainActor` 클래스(`:68-69`) 안에서 `ModelContext(container)` 를 만들고 `private let context`
  (`:73`)로 가둔다. `ModelContext` 는 `Sendable` 이 **아니므로**(`:508` — `SendableMetatype` 만)
  이 가둠이 꼭 필요하고, 지금 코드가 이미 그렇게 돼 있다. **변경 불필요.**
- `GalpiUseCases`(`GalpiUseCases.swift:15` `@MainActor`)는 MainActor 에서 생성되고 거기서만 쓰인다.

**③ Swift 6 로 옮길 때 걸릴 한 줄 (지금은 문제 없음).**
`GalpiModelContainer.schema` 는 `public static let schema = Schema([...])`(`:19`)이고
`Schema` 는 `final class` 로 **`Sendable` 이 아니다**(`SwiftData.swiftinterface:873`).
Swift 5 모드에서는 진단이 없다. 모든 저장 프로퍼티가 `let`(`:874-877`)이라 실질적으로 불변이므로,
Swift 6 전환 시 `nonisolated(unsafe) public static let schema` 로 명시하면 된다.
**이번 작업에서는 손대지 않는다.** (문서에 남기는 이유: detached 접근을 새로 만드는 이 변경이
그 줄을 처음 "actor 경계를 넘는 전역" 으로 만들기 때문이다.)

**④ 취소.** `Task.cancel()` 은 동기 `ModelContainer.init` 을 끊지 못한다.
`deinit { openingStore.cancel() }` 같은 형식만 남는 코드는 넣지 않는다. 프로세스 종료가 처리한다.
(계획서 §6 의 "`viewDidLoad` 의 `Task {}` 가 취소되지 않는다"는 별건으로 남긴다.)

### 3.3 권고 코드 스케치

stage 1 + stage 2 를 한 덩이로. 파일은 `ShareViewController.swift` 하나.

```swift
import SwiftData   // ModelContainer 타입을 Task 의 Success 로 쓰므로 필요하다

final class ShareViewController: UIViewController {

    // MARK: - Property

    /// 스토어를 메인 스레드 밖에서 미리 연다.
    ///
    /// 프로퍼티 초기화 시점(확장이 principal class 를 만드는 순간)에 시작하므로 `viewDidLoad`
    /// 보다 먼저 돈다. `ModelContainer.init` 은 SDK 에서 격리가 없어
    /// (iPhoneOS27.2 `SwiftData.swiftinterface:182`) 실제로 다른 스레드에서 실행되고,
    /// `ModelContainer` 는 `@unchecked Sendable`(`:165`)이라 MainActor 로 넘겨도 된다.
    private let openingStore = Task.detached(priority: .userInitiated) {
        try GalpiModelContainer.make()
    }

    private var duplicateLinkID: UUID?

    // MARK: - Function

    override func viewDidLoad() {
        super.viewDidLoad()
        // 첫 프레임부터 의도한 딤을 칠한다 — embed 뒤의 `Color.black.opacity(0.35)`
        // (`:161`)와 같은 값이라 톤이 바뀌지 않는다.
        view.backgroundColor = UIColor.black.withAlphaComponent(0.35)

        Task {
            guard let urlString = await extractURLString() else {
                presentFailure(message: "공유한 내용에서 링크를 찾지 못했어요.")
                return
            }
            await present(urlString: urlString)
        }
    }

    /// `openingStore` 가 이미 돌고 있으므로 전체 대기는 `max(URL 추출, 스토어 오픈)` 이다.
    private func present(urlString: String) async {
        let useCases: GalpiUseCases
        do {
            useCases = GalpiUseCases(container: try await openingStore.value)
        } catch {
            presentFailure(
                message: "갈피 저장소를 열지 못했어요. 앱을 한 번 실행한 뒤 다시 시도해 주세요."
            )
            return
        }
        embed(SaveLinkSheetHost(/* 기존과 동일 */))
    }
}
```

`async let` 은 필요 없다 — detached 태스크가 이미 시작돼 있으므로 순차 `await` 두 개로도
`max(ⓐ, ⓑ)` 가 된다.

**stage 0 계측은 이렇게 쪼갠다** (커밋 전 제거):

```
t0  viewDidLoad 진입
t1  extractURLString 종료                    ← ⓐ
t2  openingStore.value 반환                  ← ⓑ (detached 완료 시각)
t3  embed 종료
t4  SaveLinkViewModel.prepare() 의 repository.folders() 종료   ← 첫 fetch 비용. 이게 빠진 계측은
                                                                쓸모가 없다(§3.1-a).
```
`t4 - t3` 가 크면 stage 2 로는 공백이 안 사라진다 → stage 3(시트 내용 단계화)이 필요해진다.
`t2 - t0` 가 `t1 - t0` 와 비슷하면 stage 2 로 충분하다.

**인접 개선 (WP-1 범위 밖 — 계획서 §6 결정 필요).**
detached 태스크 안에서 CloudKit 실패를 로컬 전용으로 폴백할 수 있다:

```swift
do { return try GalpiModelContainer.make() }
catch { return try GalpiModelContainer.make(cloudKitEnabled: false) }
```
`make(cloudKitEnabled: false)`(`:38`·`:42-45`)는 **같은 App Group 파일 URL**(`:22-31`)을 열므로
앱의 인메모리 폴백(`GalpiApp.swift:52`)과 달리 데이터가 갈라지지 않는다. 그래도 이건 §6 항목이니
WP-1 커밋에 섞지 않는다.

### 3.4 중첩 시트 전제 재검증 — 계획서가 부정확하다

**계획서 §1 3단계의 "지우면 확장을 닫을 길이 사라진다" 는 코드와 맞지 않는다.**

- `SaveLinkSheet` 의 두 종료 경로 모두 **`onFinish` 를 `dismiss()` 보다 먼저** 부른다:
  `:159-160`(기존 갈피 열기), `:168-169`(저장하기). 따라서 호스트가 `complete()` 를
  `.sheet(onDismiss:)`(`ShareViewController.swift:163`) 대신 `onFinish` 에서 불러도 닫힌다.
  **시트가 종료 경로를 쥐고 있지 않다.**

**그래도 중첩 시트는 유지한다 — 다만 이유가 다르다.** 시트가 실제로 들고 있는 것:

1. **카드의 외형 전체.** `.presentationDetents`(`:184`) · `.presentationDragIndicator`(`:185`) ·
   `.presentationCornerRadius(38)`(`:186`) · `.presentationBackground(GalpiColor.surface)`(`:187`).
   시트를 없애면 라운드 38 카드·배경·드래그 인디케이터를 손으로 다시 그려야 한다.
2. **확장의 유일한 취소 수단.** `SaveLinkSheet` 에 취소 버튼이 없다 — `:148-189` 를 확인했고,
   버튼은 "기존 갈피 열기"(`:158`)와 "저장하기"(`:167`) 둘뿐이다. 끌어 내려 닫기
   (→ `onDismiss` → `complete()`)가 "저장 안 하고 나가기"의 전부다. 시트를 없애면 취소 버튼을
   새로 만들어야 한다(계획서 §6 항목).

**stage 3 를 하게 되면 주의할 점.** 완료 경로는 지금 `onDismiss` **한 곳**이다. `onFinish` 에도
`complete()` 를 걸면 저장 시 `completeRequest` 가 **두 번** 불린다. 단일 지점을 유지할 것.

**3중 시트가 확장에서 뜨는가 (과제 1.1 재확인).** UIKit 수준에서 "이미 presenting 중인 VC 가
또 present" 는 표준이고 확장도 같은 메커니즘을 쓴다. 다만 **부분 높이 detent 시트 위에 전체 높이
시트**라는 조합이 호스트 확장 컨테이너 안에서 어떻게 보이는지 **이 작업에서 확인하지 못했다
(미확인).** §1.1 이 인라인 전환을 고른 이유 중 하나다.

### 3.5 구현 단계

| # | 파일 | 작업 |
|---|---|---|
| 1 | `ShareViewController.swift` | 0단계 계측(§3.3 t0–t4, 커밋 전 제거) · 실기기 Console.app 수치 확보 |
| 2 | `ShareViewController.swift` | 1단계 딤 배경 + 2단계 `openingStore` + `present(urlString:) async` + `import SwiftData` |
| 3 | 판단 | `t4 - t3` 가 눈에 보이면 3단계(시트 내용 단계화)로. 아니면 종료 |

검증: `make build SCHEME=GalpiShare` · `make build SCHEME=Galpi` · `make test`.
증상 확인은 **실기기 + 60fps 화면 녹화** — 시뮬레이터는 CloudKit·IPC 타이밍이 달라 대체 불가
(계획서 §1 과 같은 판단).

---

## 4. 미확인 (단정하지 않음)

| 항목 | 왜 확인 못 했나 | 영향 |
|---|---|---|
| `.staticFramework` 의 `AppIntent`/`AppEntity` 가 앱 타깃 AppIntents 메타데이터에 잡히는지 | 빌드 산출물 확인이 §2.8 9단계에 있음 | §2.1 배치. 폴백 정의됨(앱 타깃 이동) |
| `GalpiShare` 번들에도 `Metadata.appintents` 가 생기는지 | 같음 | 생기면 같은 폴백 |
| `@DeferredProperty(indexingKey:)` 값이 iOS 26 의 `indexAppEntities` 로 색인되는지 | 실기기 Spotlight 확인 필요 | §2.4 가 아예 안 쓰기로 해서 회피 |
| `EntityURLRepresentation` 의 `\(.id)` 가 `UUID.uuidString` 으로 치환되는지 | 컴파일·실행 확인 필요 | 어긋나면 `LinkEntity.ID` 를 `String` 으로 |
| `CSSearchableItemAttributeSet` 필드 타입 맞춤(`contentURL` 등) | 컴파일 미검증 | `attributeSet` 직접 구현이라 컴파일에서 즉시 드러난다 |
| 한국어 시리 구문 인식 | 실기기 시리 필요 | 단축어 앱 노출은 별개로 동작 |
| 공유 확장에서 "부분 높이 시트 위 전체 높이 시트"(3중) 거동 | 실기기 필요 | 채택하지 않기로 해서 회피 |
| 두 겹 `.interactiveDismissDisabled` 의 우선순위 | 실기기 필요 | 호스트 쪽(`:165`)을 지워 단일 소유자로 만들어 회피 |
| `GalpiModelContainer.make()` 실제 소요 ms · 첫 fetch 소요 ms | 실기기 계측 필요 | WP-1 3단계 필요 여부 · §2.2 의 "intent 안에서 make 금지" 근거 보강 |
| `reindexAll()` 비용(링크 1,000건 기준) | 실기기 필요 | 백그라운드 진입 시점이라 사용자 체감은 낮을 전망 |
| **컴파일 미검증** — 이 문서의 모든 코드 스케치 | 기능 코드를 수정하지 않는 작업이라 | 시그니처는 SDK `.swiftinterface` 로 대조했으나 빌드로 확인하지 않았다 |

**확인한 것** (근거를 코드·SDK 인터페이스로 잡음): `ModelContainer.init` 비격리 ·
`ModelContainer: @unchecked Sendable` · `ModelContext` 비 `Sendable` · `Schema` 비 `Sendable` ·
`SWIFT_VERSION = 5.0` · strict concurrency 미적용 · `FolderEditorView` 가 `internal` ·
`manageFolder.create`/`rename` 호출부가 2곳 · `SaveLinkSheet` 호출부가 2곳 ·
`SaveLinkSheet` 에 취소 버튼 없음 · `onFinish` 가 `dismiss` 보다 먼저 호출됨 ·
`onGeometryChange` → `presentationDetents` 연결 · 쓰려는 AppIntents/CoreSpotlight API 전부 ≤ iOS 26.0 ·
`IndexedEntityQuery`·`CSSearchableItem(appEntity:) async` 가 iOS 27.0 ·
`RootView` 가 이미 `onOpenURL` + `scenePhase` 를 들고 있음.

---

## 5. 저장소 규칙과의 긴장

1. **`docs/claude/build-and-modules.md` 가 코드와 어긋난다** (설계 판단은 코드 기준으로 했다).
   - `:189` "Bundle ID: Core → `dev.example.core.*`" ↔ 실제 `com.app.galpi.core.*`
     (`Project+Core.swift:3`).
   - `:188` "Deployment Target: iOS 26.4" ↔ 실제 **26.0** (`Project.swift:18`·`:97`).
   - `:66-79` 의 Core 모듈 목록(`Foundation`/`Network`/`UIComponents`/`DI`/`WatchConnectivity`/
     `WidgetShared`)과 `Features/{Auth,Home,MyPage}` 는 **존재하지 않는다.** 실제는
     `Core/GalpiKit` · `Core/DesignSystem` · `Features/{LinkBox,Settings}` 다.
   - `:177-182` 외부 의존성 표(Moya·Kingfisher·Kakao·Google)도 실제 타깃에 없다.
   - `:123-129` "Feature 는 3개 타깃" ↔ 실제는 Presentation 단일 타깃
     (`Project+Feature.swift:7-9` 가 그렇게 적어 뒀다 — 헬퍼 쪽이 맞다).
   - `:78-79` `GalpiWidget`·`GalpiWatchApp` 타깃도 `Project.swift` 에 없다.
   → **별건 문서 작업**으로 `seyoon-docs-writer` 에 넘길 것. 이번 구현에서 고치지 않는다.
2. **`docs/claude/architecture.md` 의 Feature 폴더 구조·DIContainer `register/resolve` 예시**
   (`:20-36`, `:69-84`)도 이 레포에 없다. 실제 DI 는 손으로 조립한 `GalpiUseCases` 단일 묶음이다
   (`GalpiUseCases.swift:11-14` 가 그 이유를 적어 뒀다). §2.2 의 `GalpiStore` 는 그 방식을
   그대로 따른다 — 범용 컨테이너를 새로 도입하지 않는다.
3. **"인터페이스 하나에 구현 하나" 긴장.** `SpotlightIndexUseCase` 는 구현이 하나다.
   그래도 프로토콜로 두는 이유: 이 레포의 모든 UseCase 가 `protocol` + `Default*` 쌍이고
   (`LinkUseCases.swift`·`LibraryUseCases.swift`·`EnrichLinkUseCase.swift` 전부),
   `GalpiUseCases` 가 `any` 로 들고 있어 테스트에서 갈아끼운다. **일관성이 근거다.**
   `LinkEntity`·`LinkEntityQuery`·`SaveLinkIntent` 에는 프로토콜을 새로 만들지 않는다.
4. **공유 확장의 `LinkBoxPresentation` 과다 의존**(계획서 §6, IA 명세 §6 과 불일치)을
   §1.2 가 **더 키우지 않는다** — 확장 타깃 코드는 1줄 삭제뿐이고, 폴더 생성은
   `LinkBoxPresentation` 안에서 끝난다. 새로 `public` 으로 여는 타입도 없다.
5. **`Makefile:19` 기본 destination 이 이 머신과 어긋난다** (위 검증 현황). 구현 담당자가
   `make build`·`make test` 를 그대로 치면 컴파일 에러가 아닌 destination 에러로 멈춘다.
   규칙상 표준 진입점은 Makefile 이므로, `DESTINATION=` 을 넘기는 것으로 우회하고
   기본값 수정은 별건 `chore` 이슈로 올린다.
6. **브랜치·PR 규칙.** 이 세 작업은 WP 별로 이슈를 먼저 만들고
   `feat/{번호}`(WP-2 · WP-4-B) · `bug/{번호}`(WP-1) 브랜치를 쓴다. 지금 브랜치 `bug/102` 에
   WP-2·WP-4-B 를 섞지 않는다 (`CLAUDE.md` 절대규칙 #9).

---

## 6. 구현 순서 체크리스트 (의존 순서)

### A. WP-1 — 공유 확장 흰 시트 (단독, 즉시 착수 가능)

- [ ] A1 `Galpi/Galpi/ShareExtension/Sources/ShareViewController.swift` — 0단계 계측 t0–t4 삽입 (§3.3)
- [ ] A2 실기기 실행 → Console.app 에서 t0–t4 수치 확보 (`t4-t3` 판단용)
- [ ] A3 `ShareViewController.swift` — 1단계 딤 + 2단계 `openingStore` + `present` async + `import SwiftData`
- [ ] A4 계측 제거 → `make build SCHEME=GalpiShare` · `make build SCHEME=Galpi`
- [ ] A5 실기기 60fps 녹화 전후 비교 → `t4-t3` 가 크면 3단계 별건 이슈로

### B. WP-4-A — 요약 파이프라인 (WP-4-B 선행, §2.7)

- [ ] B1 `Core/GalpiKit/Sources/Services/LinkSummaryService.swift` — 토큰 예산 · 에러 구분 · `supportsLocale`
- [ ] B2 `Core/GalpiKit/Sources/Domain/EnrichLinkUseCase.swift` — 중복 호출 제거
- [ ] B3 `Features/LinkBox/Sources/SaveLinkSheet.swift` — 시트 요약 결과를 `link` 에 기록
- [ ] B4 `Features/LinkBox/Sources/LinkDetailView.swift` — `:50-52`
- [ ] B5 `Core/GalpiKit/Sources/App/GalpiUseCases.swift` — `catchUpAfterForeground()` 의 **보강 백필** (§2.3·§2.7)

### C. WP-2 — 공유 뷰 폴더 생성 (B3 와 같은 파일 → B 뒤에)

- [ ] C1 `Core/GalpiKit/Sources/Models/Folder.swift` — `nameKey(_:)` (§1.4)
- [ ] C2 `Core/GalpiKit/Sources/Domain/LibraryUseCases.swift` — `duplicateName`·`emptyName` + `create`/`rename` 검사
- [ ] C3 `Features/LinkBox/Sources/FolderEditorView.swift` — `save()` do/catch + 인라인 에러 + `iconChoices` 이동 (**C2 보다 뒤는 안 된다**: 유일성만 넣고 실패 표시를 안 하면 조용히 닫힌다)
- [ ] C4 `Features/LinkBox/Sources/InlineFolderForm.swift` **(신규)** — 축약 폼 + `FolderIconChoices`
- [ ] C5 `Features/LinkBox/Sources/SaveLinkSheet.swift` — ViewModel 상태·`commitFolderCreation()` · 메뉴 '새 폴더' · 본문 분기 · `interactiveDismissDisabled`
- [ ] C6 `Galpi/Galpi/ShareExtension/Sources/ShareViewController.swift` — `:165` 1줄 삭제
- [ ] C7 `Features/LinkBox/Tests/FolderNameUniquenessTests.swift` **(신규)**
- [ ] C8 `make build SCHEME=Galpi` · `make build SCHEME=GalpiShare` · `make test`

### D. WP-4-B — AppEntity + IndexedEntity (B 완료 후)

- [ ] D1 `Core/GalpiKit/Sources/Data/GalpiStore.swift` **(신규)** (§2.2)
- [ ] D2 `Galpi/Sources/GalpiApp.swift` — `GalpiStore.adopt(useCases)` 1줄
- [ ] D3 `Core/GalpiKit/Sources/Domain/LinkSearchMatch.swift` **(신규)** — `Link.matches(keyword:)`
- [ ] D4 `Features/LinkBox/Sources/SearchView.swift` — 호출부 교체, 자유 함수 삭제
- [ ] D5 `Features/LinkBox/Tests/LinkSearchMatchTests.swift` — 호출부 교체
- [ ] D6 `Core/GalpiKit/Sources/Intents/LinkEntity.swift` **(신규)** (§2.4)
- [ ] D7 `Core/GalpiKit/Sources/Intents/LinkEntityQuery.swift` **(신규)**
- [ ] D8 `Core/GalpiKit/Sources/Intents/SaveLinkIntent.swift` **(신규)** (§2.5)
- [ ] **D9 검증 게이트** — `make generate` · `make build SCHEME=Galpi` → `Galpi.app/Metadata.appintents/` 에 `SaveLinkIntent` 가 있는지. 없으면 D6–D8 을 `Galpi/Sources/Intents/` 로 이동 (§2.1)
- [ ] D10 `Galpi/Sources/GalpiAppShortcuts.swift` **(신규, 앱 타깃)**
- [ ] D11 `Core/GalpiKit/Sources/Domain/SpotlightIndexUseCase.swift` **(신규)** (§2.3)
- [ ] D12 `Core/GalpiKit/Sources/App/GalpiSettings.swift` — `lastIndexedAt` + `Key` + `reset()`
- [ ] D13 `Core/GalpiKit/Sources/App/GalpiUseCases.swift` — `spotlightIndex` 조립 · `eraseAllData()` 에 `deleteAppEntities`
- [ ] D14 `Galpi/Sources/RootView.swift` — `:61-64` scenePhase 분기
- [ ] D15 `Core/GalpiKit/Tests/LinkEntityTests.swift` **(신규)**
- [ ] D16 `make build SCHEME=Galpi` · `make build SCHEME=GalpiShare` · `make test`
- [ ] D17 실기기 QA — Spotlight 검색·결과 탭 라우팅 · 단축어 앱 노출 · 시리 구문

### 파일 충돌 주의 (병렬 금지 쌍)

- `SaveLinkSheet.swift`: **B3 · C5** → 순차.
- `GalpiUseCases.swift`: **B5 · D13** → 순차.
- `SearchView.swift`: D4 단독.
- `ShareViewController.swift`: **A3 · C6** → 순차 (A 를 먼저 끝내고 C6).
