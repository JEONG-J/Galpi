//
//  RootView.swift
//  Galpi
//
//  Created by euijjang97 on 9/1/26.
//

import GalpiDesignSystem
import GalpiKit
import LinkBoxPresentation
import SettingsPresentation
import SwiftUI
import UIKit
import WidgetKit

/// 4개 탭 루트 — 시스템 탭 바(Liquid Glass)에 화면만 꽂는다.
struct RootView: View {

    // MARK: - Property

    let useCases: GalpiUseCases
    let notificationRouter: NotificationDeepLinkRouter
    /// 스플래시·온보딩이 걷혀 홈이 실제로 보이는지 — 홈 진입 모션이 가려진 채 끝나지 않게 한다.
    let isRevealed: Bool

    @State private var selection: RootTab = .home
    @State private var deepLink: GalpiDeepLink?
    @State private var clipboardLink: ClipboardLink?
    @State private var isClipboardEmptyAlertPresented = false
    /// 시트가 닫힌 뒤에 처리할 저장 결과 — 닫히는 동안 홈이 움직이면 시트에 가려 안 보인다.
    @State private var pendingSaveOutcome: SaveLinkOutcome?
    /// 저장이 끝날 때마다 1씩 오른다. 홈이 이 값으로 새 카드를 꽂는 전환을 튼다.
    @State private var savedTick = 0
    @Environment(\.scenePhase) private var scenePhase

    private enum RootTab: Hashable {
        case home, library, profile, search
    }

    // MARK: - Body

    var body: some View {
        TabView(selection: $selection) {
            Tab("홈", systemImage: "house.fill", value: .home) {
                HomeView(
                    useCases: useCases,
                    deepLink: $deepLink,
                    savedTick: savedTick,
                    isRevealed: isRevealed
                )
            }
            Tab("보관함", systemImage: "folder.fill", value: .library) {
                LibraryView(useCases: useCases)
            }
            Tab("내 정보", systemImage: "person.fill", value: .profile) {
                ProfileView(useCases: useCases)
            }
            // search role 탭은 시스템이 탭 바 오른쪽 끝에 따로 떼어 놓고 검색 필드로
            // 모핑시킨다. 그 자리가 고정이라 코드 순서도 맨 뒤에 둔다.
            Tab("검색", systemImage: "magnifyingglass", value: .search, role: .search) {
                SearchView(useCases: useCases)
            }
        }
        .tabBarMinimizeBehavior(.onScrollDown)
        .tint(GalpiColor.main)
        // 저장은 탭 하나의 기능이 아니라 앱 전역 동작이라 탭 바 위 시스템 슬롯에 둔다.
        // 네 탭 모두에 노출한다 — 내용을 비워도 빈 유리 캡슐이 남고, 슬롯을 끄는
        // `isEnabled:` 오버로드는 iOS 26.1 부터다.
        .tabViewBottomAccessory {
            SaveLinkAccessory(action: saveFromClipboard)
        }
        .sheet(item: $clipboardLink, onDismiss: finishSave) { target in
            SaveLinkSheet(urlString: target.urlString, useCases: useCases) { outcome in
                pendingSaveOutcome = outcome
            }
        }
        .alert("복사한 링크가 없어요", isPresented: $isClipboardEmptyAlertPresented) {
            Button("확인", role: .cancel) {}
        } message: {
            Text("저장할 링크를 먼저 복사하거나, 공유 시트에서 '갈피'를 눌러 보내주세요.")
        }
        .onOpenURL { url in
            guard let link = GalpiDeepLink(url: url) else { return }
            route(to: link)
        }
        // 알림으로 콜드 스타트하면 이 뷰가 뜨기 전에 목적지가 꽂힐 수 있어 `initial` 로도 본다.
        .onChange(of: notificationRouter.pending, initial: true) { _, pending in
            guard let pending else { return }
            route(to: pending)
            notificationRouter.pending = nil
        }
        // 콜드 런치가 곧바로 `.active` 로 시작하면 전환이 없어 따라잡기가 아예 돌지 않는다 —
        // 위 알림 라우팅과 같은 이유로 `initial` 로도 본다.
        .onChange(of: scenePhase, initial: true) { _, phase in
            switch phase {
            case .background:
                // 세션 중 편집이 모두 끝난 지점이고, 여기엔 이미 백그라운드 작업이 돈다.
                // 위젯은 앱이 떠 있는 동안 안 보이므로 읽음·삭제·저장을 여기서 한 번에 반영한다.
                WidgetCenter.shared.reloadAllTimelines()
                Task { await finishBackgroundWork() }
            case .active:
                // 첫 실행·업데이트 직후 전량 백필, 그리고 공유 확장이 저장한 링크 따라잡기.
                Task { await useCases.catchUpAfterForeground() }
                // 따라잡기의 최소 간격과 무관하게 매 진입마다 — 다른 기기의 예약 변경을 바로 반영한다.
                Task { await useCases.linkReminder.sync(now: .now) }
            default:
                break
            }
        }
    }

    // MARK: - Function

    /// 딥링크는 홈 탭이 받는다 — 미열람 목록·상세 라우팅이 모두 거기 있다.
    private func route(to link: GalpiDeepLink) {
        selection = .home
        deepLink = link
    }

    /// 복사한 링크로 저장 시트를 띄운다 — 앱 안의 저장 경로(공유 확장과 같은 시트).
    ///
    /// 클립보드는 사용자가 이 버튼을 누른 직후에만 읽는다. `hasURLs`·`hasStrings` 는 붙여넣기
    /// 권한 프롬프트를 띄우지 않으므로, 아무것도 없으면 프롬프트 없이 안내로 끝난다.
    private func saveFromClipboard() {
        let pasteboard = UIPasteboard.general
        guard pasteboard.hasURLs || pasteboard.hasStrings else {
            isClipboardEmptyAlertPresented = true
            return
        }

        // `url` 은 URL 로 복사된 것만 준다 — 본문에서 긁어온 링크는 문자열로만 들어온다.
        let urlString = savableClipboardURLString(
            url: pasteboard.hasURLs ? pasteboard.url : nil,
            string: pasteboard.hasStrings ? pasteboard.string : nil
        )
        guard let urlString else {
            isClipboardEmptyAlertPresented = true
            return
        }
        clipboardLink = ClipboardLink(urlString: urlString)
    }

    /// 저장 시트가 다 닫힌 뒤 결과를 반영한다. 끌어 내려 닫으면 결과가 없어 아무것도 안 한다.
    private func finishSave() {
        defer { pendingSaveOutcome = nil }
        switch pendingSaveOutcome {
        case .saved:
            // 어느 탭에서 저장했든 새 갈피가 꽂히는 자리는 홈 캐러셀이다.
            selection = .home
            savedTick += 1
        case .duplicate(let id):
            route(to: .link(id))
        case nil:
            break
        }
    }

    /// 백그라운드 전환 뒤처리 — 리마인드 재예약과 Spotlight 전량 재색인.
    ///
    /// 백그라운드 작업으로 감싸지 않으면 전환 직후 실행이 멈춰 재색인이 중간에서 끊긴다.
    /// 끊긴 자리는 다음 포그라운드 따라잡기가 맡지만 그때까지 색인이 낡은 채로 남고,
    /// 리마인드 재예약도 한 주기를 건너뛴다.
    private func finishBackgroundWork() async {
        let token = BackgroundWorkToken(name: Constants.backgroundTaskName)
        await useCases.refreshReminder()
        await useCases.spotlightIndex.reindexAll()
        token.end()
    }
}

/// 탭 바 위 액세서리 슬롯의 '링크 저장' — 재질은 시스템 유리 그대로 두고 내용만 얹는다.
private struct SaveLinkAccessory: View {

    // MARK: - Property

    let action: () -> Void

    // MARK: - Body

    var body: some View {
        Button(action: action) {
            HStack(spacing: 8) {
                Image(systemName: "plus.circle.fill")
                    .galpiFont(17, .semibold)
                Text("링크 저장")
                    .galpiFont(15, .semibold)
            }
            .foregroundStyle(GalpiColor.main)
            // 높이는 슬롯이 정한다 — 하한을 걸면 탭 바가 줄어든 인라인 배치에서 캡슐을 넘친다.
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .contentShape(.rect)
        }
        .buttonStyle(.galpiPressable)
        // 슬롯 높이는 시스템이 정해 글자가 끝까지 커지면 캡슐 밖으로 잘린다. 탭 바 라벨과
        // 같은 방식으로 배율을 멈추고, 더 큰 글자는 길게 눌러 여는 큰 콘텐츠 뷰어가 받는다.
        .dynamicTypeSize(...DynamicTypeSize.xxxLarge)
        .accessibilityShowsLargeContentViewer()
    }
}

/// `beginBackgroundTask` 토큰 한 개를 들고 있는 상자.
///
/// 만료 핸들러와 정상 종료 두 경로가 같은 토큰을 보고 **한 번만** 돌려주게 한다.
/// 돌려주지 않으면 시스템이 앱을 강제 종료하고, 두 번 돌려주면 다음 토큰과 어긋난다.
@MainActor
private final class BackgroundWorkToken {

    // MARK: - Property

    private var identifier: UIBackgroundTaskIdentifier = .invalid

    // MARK: - Function

    init(name: String) {
        identifier = UIApplication.shared.beginBackgroundTask(withName: name) { [weak self] in
            // 시간이 끝나면 시스템이 더 기다려 주지 않는다 — 하던 일과 무관하게 토큰부터.
            Task { @MainActor in self?.end() }
        }
    }

    func end() {
        guard identifier != .invalid else { return }
        UIApplication.shared.endBackgroundTask(identifier)
        identifier = .invalid
    }
}

fileprivate enum Constants {

    /// 백그라운드 뒤처리 작업 이름 — 기기 로그에서 어느 작업이 만료됐는지 알아보기 위한 것.
    static let backgroundTaskName = "galpi.scene.background.finish"
}
