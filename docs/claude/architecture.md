# Architecture + Observation + 에러 처리

> 아키텍처 계층, ViewModel/View 패턴, 에러 처리 시스템에 대한 상세 레퍼런스.
> 핵심 요약은 `CLAUDE.md` 참고.

- 작성자: 제옹(euijjang97)

## Architecture

**Feature-Based Modular + Clean Architecture + Observation**

### 데이터 흐름

```
View ←→ ViewModel(@Observable) → UseCase(Protocol) → Repository → DataSource
                                    ↑
        GalpiUseCases(@MainActor)가 구현체를 직접 조립해 주입
```

### Feature 폴더 구조

```
Features/{Feature}/
├── Presentation/
│   ├── Views/           # SwiftUI View
│   ├── ViewModels/      # @Observable ViewModel
│   ├── Components/      # Feature 전용 컴포넌트
│   └── Router/          # Feature Router
├── Domain/
│   ├── UseCases/        # Protocol + Implementations/
│   ├── Models/          # Entity
│   └── Interfaces/      # Repository Protocol
└── Data/
    ├── Repositories/    # Repository 구현체
    └── DataSources/     # API, Local Storage
```

### 계층 원칙

- **Presentation → Domain**: View/ViewModel은 UseCase Protocol에만 의존
- **Domain → Data**: UseCase는 Repository Protocol 사용, 구현체 모름
- **Protocol 기반 주입**: `GalpiUseCases` 가 이니셜라이저에서 구현체를 결정 (아래 "의존성 조립" 참고)

### SOLID 원칙

| 원칙 | 적용 |
|------|------|
| **S**ingle Responsibility | View(UI 렌더링), ViewModel(상태 관리), UseCase(비즈니스 로직), Repository(데이터 접근) 분리 |
| **O**pen/Closed | Protocol 기반 설계로 기존 코드 수정 없이 새 구현체 추가 가능 |
| **L**iskov Substitution | Protocol 구현체는 언제든 교체 가능 (Mock, Real, Stub) |
| **I**nterface Segregation | 큰 Protocol보다 작고 명확한 Protocol 여러 개로 분리 |
| **D**ependency Inversion | 상위 모듈(UseCase)이 하위 모듈(Repository) 구현체가 아닌 Protocol에 의존 |

```swift
// DIP 예시: UseCase는 Protocol에만 의존
protocol UserRepositoryProtocol {
    func fetchUser(id: String) async throws -> User
}

final class FetchUserUseCase {
    private let repository: UserRepositoryProtocol  // 구현체가 아닌 Protocol

    init(repository: UserRepositoryProtocol) {
        self.repository = repository
    }
}
```

### 의존성 조립 (`GalpiUseCases`)

`register`/`resolve` 형태의 DI 컨테이너는 없다. `@MainActor public final class GalpiUseCases`
(`Galpi/Core/GalpiKit/Sources/App/GalpiUseCases.swift`)가 UseCase 구현체를 손으로 조립하는
유일한 자리다. 컨테이너 프레임워크를 두지 않는 이유는 주입 지점이 앱 루트 하나뿐이기 때문이다
(`GalpiUseCases` 타입 doc 주석).

```swift
// GalpiUseCases.init(repository:container:settings:metadataService:summaryService:spotlightIndex:) 발췌
saveLink = DefaultSaveLinkUseCase(repository: repository)
recordVisit = DefaultRecordLinkVisitUseCase(repository: repository)
fetchUnread = DefaultFetchUnreadLinksUseCase(repository: repository)
manageFolder = DefaultManageFolderUseCase(repository: repository, settings: settings)
weeklyReport = DefaultWeeklyReportUseCase(repository: repository)
```

- **조립 순서**: convenience `init(container:)` 가 `SwiftDataLinkRepository(container:)` 를 만들어
  지정 이니셜라이저에 넘기고, 지정 이니셜라이저가 모든 `Default*UseCase` 에 같은
  `LinkRepository` 하나를 넣는다.
- **교체 지점**: 지정 이니셜라이저가 `repository`·`settings`·`metadataService`·`summaryService`·
  `spotlightIndex` 를 인자로 받는다 — 테스트·프리뷰는 여기로 대체 구현을 넣는다.
  나머지 UseCase 는 프로퍼티 타입만 `any …UseCase` 이고 구현체는 고정이다.
- **프로세스당 한 벌**: `GalpiStore`(`Galpi/Core/GalpiKit/Sources/Data/GalpiStore.swift`)가
  `GalpiUseCases` 를 캐시한다. 앱 루트(`GalpiApp.init`)는 `GalpiStore.adopted` 를 먼저 보고
  없을 때만 새로 만들어 `GalpiStore.adopt(_:)` 로 등록하고, App Intents·Spotlight 질의는
  `GalpiStore.useCases()` 로 같은 묶음을 받는다. 컨테이너를 두 번 열면 CloudKit 미러링 스택이
  두 벌 돌기 때문이다(`GalpiStore` 타입 doc 주석).
- **공유 확장은 별도 프로세스**라 `GalpiStore` 를 거치지 않고 `GalpiUseCases(container:)` 를 직접
  만든다(`ShareViewController.present(urlString:)`).
- **화면 전달**: 화면은 `GalpiUseCases` 를 이니셜라이저로 받아 ViewModel 에 그대로 넘긴다
  (예: `HomeView.init(useCases:deepLink:)` → `HomeViewModel(useCases:)`).
  SwiftUI Environment 주입은 쓰지 않는다.
- **초기화**: 캐시 리셋 API 는 없다. '모든 데이터 삭제'는 `GalpiUseCases.eraseAllData(now:)` 가
  저장소·환경설정·Spotlight 색인을 함께 비운다.

### 내비게이션

별도 Router 타입은 없다. 시스템 `TabView` + 탭별 `NavigationStack` + `navigationDestination` 이 전부다.

- **탭**: `RootView`(`Galpi/Galpi/Sources/RootView.swift`)가 `TabView(selection:)` 에 홈·보관함·
  내 정보·검색 4개 `Tab` 을 꽂는다. 검색 탭은 `role: .search` 라 시스템이 탭 바 끝에 따로 둔다.
- **탭 안 이동**: 홈·보관함·검색 탭이 각자 `@State private var path: [LinkRoute]` 를 갖고
  `NavigationStack(path:)` + `.navigationDestination(for: LinkRoute.self)` 로 `LinkRouteView` 를
  띄운다. 탭마다 path 가 따로라 탭을 옮겨도 각 탭의 스택이 유지된다.

```swift
// Galpi/Features/LinkBox/Sources/HomeView.swift
enum LinkRoute: Hashable {
    case detail(UUID)
    case filtered(LinkFilter, title: String)
}
```

- **딥링크**: 진입은 두 갈래다 — URL(`galpi://unread`, `galpi://link/{id}`)은 `RootView.onOpenURL`,
  알림 탭은 `NotificationDeepLinkRouter.pending`(알림은 `onOpenURL` 로 오지 않아
  `UNUserNotificationCenterDelegate` 로 받는다). 둘 다 `GalpiDeepLink` 로 바뀌어
  `RootView.route(to:)` 에서 홈 탭을 고른 뒤 `HomeView` 의 `deepLink` 바인딩으로 넘어가고,
  `HomeView` 가 `.onChange(of: deepLink)` 에서 `path` 를 `.filtered(.unread, …)` 또는
  `.detail(id)` 로 바꾼다.
- **모달**: 저장 시트·폴더 편집은 `.sheet(item:)` 로 띄운다(`HomeView` 의 `clipboardLink`,
  `LibraryView` 의 `editingFolder`).

## Observation 패턴

### ViewModel 규칙

```swift
// Galpi/Features/LinkBox/Sources/HomeView.swift — HomeViewModel 발췌
@MainActor
@Observable
final class HomeViewModel {
    private let useCases: GalpiUseCases

    private(set) var unreadLinks: [Link] = []
    private(set) var unreadCount = 0

    init(useCases: GalpiUseCases) {
        self.useCases = useCases
    }

    func load() {
        unreadLinks = (try? useCases.fetchUnread.execute(limit: 10)) ?? []
        unreadCount = (try? useCases.fetchUnread.count()) ?? unreadLinks.count
    }
}
```

**필수 규칙:**
- `@Observable` 매크로 사용 (**NOT** `@StateObject`, `@ObservedObject`, `@Published`)
- 예외: 앱 생명주기 연결 전역 상태 관리자 (`AppFlowViewModel`)

### View 규칙

```swift
// Galpi/Features/LinkBox/Sources/HomeView.swift — HomeView 발췌
@State private var viewModel: HomeViewModel
private let useCases: GalpiUseCases

public init(useCases: GalpiUseCases, deepLink: Binding<GalpiDeepLink?> = .constant(nil)) {
    self.useCases = useCases
    _deepLink = deepLink
    _viewModel = State(initialValue: HomeViewModel(useCases: useCases))
}
```

- `@State private var viewModel` 패턴으로 소유권 명시
- 화면은 `.onAppear { viewModel.load() }` 로 다시 읽는다(`LibraryView`·`ProfileView` 등)

## 에러 처리 시스템

`Loadable`·`ErrorHandler`·`AlertPrompt` 같은 공용 타입은 없다. 서버·로그인이 없어 세션 만료·
네트워크 오류 같은 전역 흐름 중단이 없으므로, 각 화면이 SwiftUI 기본 모디파이어로 처리한다.

### 조회 실패 — 빈 값으로 폴백

목록·카운트 조회는 `try?` 에 기본값을 붙여 실패해도 빈 목록·0 으로 그린다
(`HomeViewModel.load()`, `LibraryViewModel.load()`, `ProfileViewModel.load()`). 로딩/실패 상태를
따로 두지 않는다 — 로컬 SwiftData 조회라 별도 로딩 화면이 없다.

### 쓰기 실패 — 사유를 문자열로 남겨 보여준다

쓰기(저장·폴더 생성·삭제)는 `do/catch` 로 잡아 ViewModel 의 `String?` 프로퍼티에 사유를 남긴다.
문구는 `FolderFailureMessage.text(for:)`(`InlineFolderForm.swift`)가 `localizedDescription` 과
`recoverySuggestion` 을 빈 줄로 이어 만든다.

| 위치 | 상태 프로퍼티 | 표시 방식 |
|------|---------------|-----------|
| `SaveLinkViewModel.save()` · `commitFolderCreation()` | `saveFailure` · `folderCreateFailure` | 인라인 `FolderFailureNotice` |
| `FolderEditorView` (폴더 수정) | 화면 내 실패 메시지 | 인라인 `FolderFailureNotice` |
| `LibraryViewModel.delete(_:)` | `folderDeleteFailure` | `.alert("폴더를 삭제할 수 없어요", …)` |
| `ProfileViewModel.eraseAllData()` | `eraseFailureMessage` | `.alert("삭제하지 못했어요", …)` |

- 저장 시트는 Alert 대신 **인라인 안내**를 쓴다. 공유 확장은 곧 사라지는 프로세스라 Alert 이
  읽히지 않고, 사용자가 입력을 고치는 중이라 흐름을 끊을 자리가 아니기 때문이다
  (`FolderFailureNotice` doc 주석). 실패하면 시트를 닫지 않는다(`SaveLinkViewModel.save()` 주석).
- 공유 확장이 저장소를 못 열면 `ShareViewController.presentFailure(message:)` 로 안내한다.
- 앱 루트는 App Group·iCloud 를 못 열어도 인메모리 컨테이너로 폴백해 뜬다
  (`GalpiApp.openContainer()`).

### 확인 다이얼로그 — `confirmationDialog`

파괴적 작업 전 확인은 `.confirmationDialog(… titleVisibility: .visible)` 에 `role: .destructive`·
`role: .cancel` 버튼을 둔다.

- 갈피 삭제: 목록 스와이프는 `View.linkDeleteConfirmation(target:useCases:onDeleted:)`
  (`LinkBoxShared.swift`), 상세는 `LinkDetailView` 가 같은 문구("이 갈피를 삭제할까요?")를 쓴다.
  여러 개 선택 삭제는 `FilteredLinkListView` 의 "N개의 갈피를 삭제할까요?".
- 모든 데이터 삭제: `ProfileView` 의 "모든 데이터를 삭제할까요?".
- 단순 안내(되돌릴 행동 없음)는 `.alert` 에 확인 버튼 하나만 둔다(예: `HomeView` 의
  "복사한 링크가 없어요").
