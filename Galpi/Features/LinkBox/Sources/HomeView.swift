//
//  HomeView.swift
//  LinkBoxPresentation
//
//  Created by euijjang97 on 9/1/26.
//

import GalpiDesignSystem
import GalpiKit
import SwiftUI
import UIKit

fileprivate enum Constants {

    /// 캐러셀 섹션은 `listSectionMargins(.horizontal, 0)` 으로 스크롤 뷰포트를 화면 좌우 끝까지 넓힌다.
    /// 걷어낸 섹션 여백(`insetGrouped` compact 기본 16)을 콘텐츠가 직접 얹어야
    /// 카드·빈 상태가 '이번 주 소비율'·'최근 저장' 카드와 같은 x 에 남는다.
    /// 섹션 헤더도 같은 값 — 검색·보관함처럼 헤더를 카드 좌측 라인에 맞춘다.
    static let unreadContentInset: CGFloat = 16
}

/// 탭 안에서 이동하는 화면들.
enum LinkRoute: Hashable {
    case detail(UUID)
    case filtered(LinkFilter, title: String)
}

/// 클립보드에서 집어온, 저장 시트에 넘길 링크. `String` 을 `sheet(item:)` 에 쓰려면 식별자가 필요하다.
struct ClipboardLink: Identifiable {

    let urlString: String

    var id: String { urlString }
}

/// 클립보드 문자열에서 갈피로 꽂을 수 있는 링크를 고른다.
///
/// `tel:`·`mailto:` 처럼 열어 읽을 수 없는 스킴은 저장해도 상세 화면에서 할 일이 없다.
/// 스킴이 아예 없는 `example.com/글` 은 공유 확장과 같은 규칙(`NormalizedURL`)으로 받는다.
func savableClipboardURLString(_ raw: String?) -> String? {
    guard let raw else { return nil }
    let trimmed = raw.trimmingCharacters(in: .whitespacesAndNewlines)

    if let scheme = URL(string: trimmed)?.scheme?.lowercased(),
       scheme != "http", scheme != "https" {
        return nil
    }
    return NormalizedURL.canonical(trimmed)
}

@MainActor
@Observable
final class HomeViewModel {

    // MARK: - Property

    private let useCases: GalpiUseCases

    private(set) var unreadLinks: [Link] = []
    private(set) var recentLinks: [Link] = []
    private(set) var unreadCount = 0
    private(set) var report = WeeklyReport(
        savedCount: 0, readCount: 0, dailyReadCounts: Array(repeating: 0, count: 7),
        previousWeekReadCount: 0, streakDays: 0
    )

    // MARK: - Function

    init(useCases: GalpiUseCases) {
        self.useCases = useCases
    }

    func load() {
        unreadLinks = (try? useCases.fetchUnread.execute(limit: 10)) ?? []
        unreadCount = (try? useCases.fetchUnread.count()) ?? unreadLinks.count
        recentLinks = (try? useCases.repository.links(
            matching: .all, includeArchived: false, limit: 4
        )) ?? []
        report = (try? useCases.weeklyReport.execute(now: .now, calendar: .current)) ?? report
    }

    /// 시안의 '12개 중 8개를 읽었어요 · 지난주보다 2개 더!'
    var weeklyCaption: String {
        // 지난주 저장분을 이번 주에 읽으면 읽음이 저장을 넘어서 '2개 중 3개' 가 된다.
        let base = report.readCount > report.savedCount
            ? "이번 주 \(report.readCount)개를 읽었어요"
            : "\(report.savedCount)개 중 \(report.readCount)개를 읽었어요"
        let delta = report.readCountDelta
        return switch delta {
        case 1...: base + " · 지난주보다 \(delta)개 더!"
        case ..<0: base + " · 지난주보다 \(-delta)개 적어요"
        default: base
        }
    }

    var consumptionPercent: Int { Int((report.consumptionRate * 100).rounded()) }

    /// 저장된 갈피가 하나라도 있는지. '최근 저장'은 최신 4건을 읽으므로 이게 비면 전체가 비어 있다.
    var hasSavedLinks: Bool { !recentLinks.isEmpty }

    /// 이번 주에 저장도 읽음도 없는 상태 — 소비율 0% 를 보여줄 이유가 없다.
    var hasWeeklyActivity: Bool { report.savedCount > 0 || report.readCount > 0 }
}

/// 홈 탭 — 시안 ① 프레임.
public struct HomeView: View {

    // MARK: - Property

    @State private var viewModel: HomeViewModel
    @State private var path: [LinkRoute] = []
    @State private var deletionTarget: Link?
    @State private var clipboardLink: ClipboardLink?
    @State private var isClipboardEmptyAlertPresented = false
    @Binding private var deepLink: GalpiDeepLink?

    private let useCases: GalpiUseCases

    // MARK: - Function

    public init(useCases: GalpiUseCases, deepLink: Binding<GalpiDeepLink?> = .constant(nil)) {
        self.useCases = useCases
        _deepLink = deepLink
        _viewModel = State(initialValue: HomeViewModel(useCases: useCases))
    }

    // MARK: - Body

    public var body: some View {
        NavigationStack(path: $path) {
            List {
                // 캐러셀만 섹션 여백까지 0 으로 돌려야 스크롤 뷰포트가 화면 좌우 끝까지 닿는다 —
                // 그러지 않으면 다음 카드가 뷰포트 밖으로 밀려 통째로 보이지 않는다.
                // 걷어낸 여백은 콘텐츠가 `Constants.unreadContentInset` 으로 되얹어,
                // '최근 저장' 섹션 카드와 좌우 라인을 그대로 맞춘다.
                Section {
                    unreadSection
                        .plainListRow(
                            insets: EdgeInsets(top: 8, leading: 0, bottom: 0, trailing: 0)
                        )
                }
                .listSectionMargins(.horizontal, 0)

                weeklyStatCard
                    .plainListRow(insets: EdgeInsets(top: 8, leading: 0, bottom: 8, trailing: 0))

                recentSection
            }
            .listStyle(.insetGrouped)
            .listSectionSpacing(18)
            .scrollContentBackground(.hidden)
            .scrollIndicators(.hidden)
            .background(GalpiColor.background)
            .toolbar(.hidden, for: .navigationBar)
            .navigationDestination(for: LinkRoute.self) { route in
                LinkRouteView(route: route, useCases: useCases)
            }
            .linkDeleteConfirmation(
                target: $deletionTarget,
                useCases: useCases,
                onDeleted: viewModel.load
            )
        }
        .onAppear { viewModel.load() }
        .sheet(item: $clipboardLink) { target in
            SaveLinkSheet(urlString: target.urlString, useCases: useCases) { outcome in
                switch outcome {
                case .saved:
                    viewModel.load()
                case .duplicate(let id):
                    path = [.detail(id)]
                case nil:
                    break
                }
            }
        }
        .alert("복사한 링크가 없어요", isPresented: $isClipboardEmptyAlertPresented) {
            Button("확인", role: .cancel) {}
        } message: {
            Text("저장할 링크를 먼저 복사하거나, 공유 시트에서 '갈피'를 눌러 보내주세요.")
        }
        .onChange(of: deepLink) { _, link in
            guard let link else { return }
            deepLink = nil
            switch link {
            case .unread:
                path = [.filtered(.unread, title: "아직 안 읽은 갈피")]
            case .link(let id):
                path = [.detail(id)]
            }
        }
    }

    // MARK: - 아직 안 읽은 갈피

    private var unreadSection: some View {
        VStack(alignment: .leading, spacing: 12) {
            // 앱 안의 저장 진입점은 이 섹션 액션 자리다 — 홈은 내비게이션 바를 숨기고
            // 하단은 탭 바(`.tabBarMinimizeBehavior`)가 쓰고 있어, 시안을 건드리지 않고
            // 버튼을 놓을 수 있는 자리가 여기뿐이다.
            GalpiSectionHeader("아직 안 읽은 갈피", badgeCount: viewModel.unreadCount) {
                GalpiSectionAction("링크 저장", handler: saveFromClipboard)
            }
            .padding(.horizontal, Constants.unreadContentInset)

            if viewModel.unreadLinks.isEmpty {
                // 저장이 0건인데 '다 읽었어요'가 뜨면 완료로 오해한다. 두 상태를 갈라 놓는다.
                if viewModel.hasSavedLinks {
                    GalpiEmptyState(
                        symbol: "checkmark.circle",
                        title: "다 읽었어요",
                        message: "안 읽은 갈피가 하나도 없어요.",
                        action: .init(title: "전체 갈피 보기") {
                            path.append(.filtered(.all, title: "전체 갈피"))
                        }
                    )
                    .padding(.horizontal, Constants.unreadContentInset)
                } else {
                    GalpiEmptyState(
                        symbol: "bookmark",
                        title: "아직 갈피가 없어요",
                        message: "읽고 싶은 글을 공유 시트에서 갈피로 보내거나, "
                            + "링크를 복사해 위 '링크 저장'을 누르면 여기에 쌓여요."
                    )
                    .padding(.horizontal, Constants.unreadContentInset)
                }
            } else {
                ScrollView(.horizontal) {
                    // 큰 Dynamic Type 에서 카드 높이가 벌어져도 상단은 맞춰 둔다.
                    HStack(alignment: .top, spacing: 12) {
                        ForEach(viewModel.unreadLinks) { link in
                            Button { path.append(.detail(link.id)) } label: {
                                UnreadLinkCard(link: link)
                            }
                            .buttonStyle(.galpiPressable)
                        }
                    }
                    .scrollTargetLayout()
                    // 카드 그림자가 잘리지 않도록 스크롤 콘텐츠에 여백을 준다.
                    .padding(.vertical, 6)
                }
                // 좌우 여백은 `padding` 이 아니라 콘텐츠 마진으로 준다 — 패딩으로 주면
                // `.viewAligned` 가 패딩까지 카드 폭으로 보고 스냅 위치를 16pt 씩 밀어낸다.
                .contentMargins(.horizontal, Constants.unreadContentInset, for: .scrollContent)
                .scrollTargetBehavior(.viewAligned)
                .scrollIndicators(.hidden)
                .scrollClipDisabled()
            }
        }
    }

    // MARK: - 이번 주 소비율

    @ViewBuilder
    private var weeklyStatCard: some View {
        if viewModel.hasWeeklyActivity {
            weeklyProgressCard
        } else {
            GalpiEmptyState(
                symbol: "chart.bar",
                title: "이번 주 기록이 아직 없어요",
                message: "이번 주에 저장하거나 읽은 갈피가 생기면 소비율이 여기에 나와요."
            )
        }
    }

    private var weeklyProgressCard: some View {
        VStack(alignment: .leading, spacing: 11) {
            HStack {
                Text("이번 주 소비율")
                    .galpiFont(13, .semibold)
                    .foregroundStyle(GalpiColor.textSecondary)
                Spacer()
                Text("\(viewModel.consumptionPercent)%")
                    .galpiFont(19, .bold, relativeTo: .title3)
                    .foregroundStyle(GalpiColor.main)
            }

            GalpiProgressTrack(progress: viewModel.report.consumptionRate)

            Text(viewModel.weeklyCaption)
                .galpiFont(12, .medium)
                .foregroundStyle(GalpiColor.textSecondary)
        }
        .padding(16)
        .galpiCard(cornerRadius: 20)
        .accessibilityElement(children: .combine)
        .accessibilityLabel(
            "이번 주 소비율 \(viewModel.consumptionPercent)퍼센트. \(viewModel.weeklyCaption)"
        )
    }

    // MARK: - 최근 저장

    @ViewBuilder
    private var recentSection: some View {
        Section {
            if viewModel.recentLinks.isEmpty {
                GalpiEmptyState(
                    symbol: "tray",
                    title: "아직 꽂아둔 갈피가 없어요",
                    message: "링크를 복사해 '링크 저장'을 누르거나 공유 시트에서 '갈피'를 "
                        + "누르면 첫 링크가 여기에 꽂혀요."
                )
                .plainListRow(insets: EdgeInsets(top: 0, leading: 0, bottom: 8, trailing: 0))
            } else {
                ForEach(viewModel.recentLinks) { link in
                    LinkListRow(link: link, onTogglePin: togglePin) { deletionTarget = $0 }
                }
            }
        } header: {
            // 시안의 섹션 헤더 — 기본 `Section` 헤더(대문자 캡션)로 대체하지 않는다.
            GalpiSectionHeader("최근 저장") {
                GalpiSectionAction("전체 보기") {
                    path.append(.filtered(.all, title: "전체 갈피"))
                }
            }
            .textCase(nil)
            // 좌우는 섹션 인셋에만 맡긴다 — 여기에 여백을 더 얹으면 헤더가 리스트 카드보다
            // 안쪽으로 들어가 '아직 안 읽은 갈피' 헤더와도 라인이 어긋난다.
            .listRowInsets(EdgeInsets(top: 0, leading: 0, bottom: 8, trailing: 0))
        }
    }

    // MARK: - Function

    /// 복사한 링크로 저장 시트를 띄운다 — 앱 안의 저장 경로(공유 확장과 같은 시트).
    ///
    /// 클립보드는 사용자가 이 버튼을 누른 직후에만 읽는다. `hasURLs` 는 붙여넣기 권한
    /// 프롬프트를 띄우지 않으므로, 링크가 없으면 프롬프트 없이 안내로 끝난다.
    private func saveFromClipboard() {
        let pasteboard = UIPasteboard.general
        guard pasteboard.hasURLs else {
            isClipboardEmptyAlertPresented = true
            return
        }

        // `url` 은 URL 로 복사된 것만 준다 — 본문에서 긁어온 링크는 문자열로만 들어온다.
        let candidate = pasteboard.url?.absoluteString ?? pasteboard.string
        guard let urlString = savableClipboardURLString(candidate) else {
            isClipboardEmptyAlertPresented = true
            return
        }
        clipboardLink = ClipboardLink(urlString: urlString)
    }

    /// 고정 순서는 저장소가 매기므로 토글 뒤 다시 읽는다.
    private func togglePin(_ link: Link) {
        useCases.togglePin(link)
        viewModel.load()
    }
}

/// 탭 내부 라우팅 — 스택에 쌓이는 화면을 한 곳에서 만든다.
struct LinkRouteView: View {

    let route: LinkRoute
    let useCases: GalpiUseCases

    var body: some View {
        switch route {
        case .detail(let id):
            LinkDetailView(linkID: id, useCases: useCases)
        case .filtered(let filter, let title):
            FilteredLinkListView(filter: filter, title: title, useCases: useCases)
        }
    }
}

#if DEBUG
#Preview("데이터 0건") {
    HomeView(useCases: .empty())
}
#endif
