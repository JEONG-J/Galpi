//
//  HomeView.swift
//  LinkBoxPresentation
//
//  Created by euijjang97 on 9/1/26.
//

import GalpiDesignSystem
import GalpiKit
import SwiftUI

fileprivate enum Constants {

    /// 캐러셀 섹션은 `listSectionMargins(.horizontal, 0)` 으로 스크롤 뷰포트를 화면 좌우 끝까지 넓힌다.
    /// 걷어낸 섹션 여백(`insetGrouped` compact 기본 16)을 콘텐츠가 직접 얹어야
    /// 카드·빈 상태가 '이번 주 소비율'·'최근 저장' 카드와 같은 x 에 남는다.
    /// 섹션 헤더도 같은 값 — 검색·보관함처럼 헤더를 카드 좌측 라인에 맞춘다.
    static let unreadContentInset: CGFloat = 16

    /// 히어로 워시 높이 — 히어로와 캐러셀 뒤를 덮고 `background` 로 사라진다.
    static let heroWashHeight: CGFloat = 360
    /// 워시를 첫 행 위로 끌어올리는 길이 — 상태 바 아래 빈 띠까지 같은 색으로 잇는다.
    static let heroWashBleed: CGFloat = 120
    /// 마스코트와 히어로 글자 사이.
    static let heroMascotSpacing: CGFloat = 12
    /// 진입 모션을 받는 앞쪽 카드 수 — 뒤쪽 카드는 화면 밖이라 바로 보인다.
    static let entranceCardCount = 4
    /// 홈 캐러셀에 올리는 안 읽은 갈피 수.
    static let unreadCarouselLimit = 10
    /// 진입 모션의 카드 간 시차.
    static let entranceStagger: Double = 0.05
    /// 진입 전 카드가 밀려 있는 거리.
    static let entranceOffset: CGFloat = 24
}

/// 홈 히어로가 보여 줄 상태. 미열람이 있으면 저장 여부와 상관없이 '돌아온 갈피'가 우선이다.
enum HomeHeroState: Equatable {
    /// 저장 0건.
    case empty
    /// 저장은 있지만 미열람 0건 — 축하하지 않는다.
    case caughtUp
    /// 미열람 n건이 다시 펼쳐지길 기다린다.
    case returning(count: Int)

    init(hasSavedLinks: Bool, unreadCount: Int) {
        if unreadCount > 0 {
            self = .returning(count: unreadCount)
        } else {
            self = hasSavedLinks ? .caughtUp : .empty
        }
    }
}

/// 탭 안에서 이동하는 화면들.
enum LinkRoute: Hashable {
    case detail(UUID)
    case filtered(LinkFilter, title: String)
}

/// 클립보드에서 집어온, 저장 시트에 넘길 링크. `String` 을 `sheet(item:)` 에 쓰려면 식별자가 필요하다.
public struct ClipboardLink: Identifiable {

    public let urlString: String

    public var id: String { urlString }

    public init(urlString: String) {
        self.urlString = urlString
    }
}

/// 클립보드 문자열에서 갈피로 꽂을 수 있는 링크를 고른다.
///
/// `tel:`·`mailto:` 처럼 열어 읽을 수 없는 스킴은 저장해도 상세 화면에서 할 일이 없다.
/// 스킴이 아예 없는 `example.com/글` 은 공유 확장과 같은 규칙(`NormalizedURL`)으로 받는다.
public func savableClipboardURLString(_ raw: String?) -> String? {
    guard let raw else { return nil }
    let trimmed = raw.trimmingCharacters(in: .whitespacesAndNewlines)

    if let scheme = URL(string: trimmed)?.scheme?.lowercased(),
       scheme != "http", scheme != "https" {
        return nil
    }
    return NormalizedURL.canonical(trimmed)
}

/// 클립보드의 URL 표현을 먼저 보고, 못 쓰면 문자열 표현으로 넘어간다.
///
/// Safari '복사'는 URL 로, 본문에서 긁은 링크는 문자열로만 들어온다. 문자열은 URL 이 통과하지
/// 못했을 때만 읽는다(`@autoclosure`) — 읽을 때마다 붙여넣기 권한을 물을 수 있어서다.
public func savableClipboardURLString(
    url: URL?,
    string: @autoclosure () -> String?
) -> String? {
    savableClipboardURLString(url?.absoluteString) ?? savableClipboardURLString(string())
}

@MainActor
@Observable
final class HomeViewModel {

    // MARK: - Property

    private let useCases: GalpiUseCases

    /// 안 읽은 갈피 전부(오래된 순). 시간 칩이 거르기 전 목록이다.
    private(set) var allUnreadLinks: [Link] = []
    private(set) var recentLinks: [Link] = []
    private(set) var unreadCount = 0
    private(set) var report = WeeklyReport(
        savedCount: 0, readCount: 0, dailyReadCounts: Array(repeating: 0, count: 7),
        previousWeekReadCount: 0, streakDays: 0
    )

    /// 고른 시간 칩(분). `nil` 이면 거르지 않는다.
    var readingBudget: Int?

    // MARK: - Function

    init(useCases: GalpiUseCases) {
        self.useCases = useCases
    }

    /// 캐러셀에 올릴 안 읽은 갈피 — 시간 칩을 골랐으면 그 시간 안에 읽을 것만.
    var unreadLinks: [Link] {
        let candidates = readingBudget.map {
            ReadingTime.unreadLinks(allUnreadLinks, readableWithin: $0)
        } ?? allUnreadLinks
        return Array(candidates.prefix(Constants.unreadCarouselLimit))
    }

    func load() {
        allUnreadLinks = (try? useCases.fetchUnread.execute(limit: nil)) ?? []
        unreadCount = (try? useCases.fetchUnread.count()) ?? allUnreadLinks.count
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

    var heroState: HomeHeroState {
        HomeHeroState(hasSavedLinks: hasSavedLinks, unreadCount: unreadCount)
    }
}

/// 홈 탭 — 시안 ① 프레임.
public struct HomeView: View {

    // MARK: - Property

    @State private var viewModel: HomeViewModel
    @State private var path: [LinkRoute] = []
    @State private var deletionTarget: Link?
    /// 세션당 1회 진입 모션이 끝났는지 — 탭을 오가도 다시 돌지 않는다.
    @State private var hasEntered = false
    /// 방금 저장돼 캐러셀에 꽂힌 카드 — 테두리 강조가 사라지면 비운다.
    @State private var justSavedID: UUID?
    @Binding private var deepLink: GalpiDeepLink?
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    private let useCases: GalpiUseCases

    /// 앱 어디서든 저장이 끝날 때마다 오르는 값 — 저장 시트는 탭 바 액세서리가 띄운다.
    private let savedTick: Int

    /// 스플래시·온보딩이 걷혀 홈이 보이는지. 보이기 전에는 진입 모션을 아껴 둔다.
    private let isRevealed: Bool

    // MARK: - Function

    public init(
        useCases: GalpiUseCases,
        deepLink: Binding<GalpiDeepLink?> = .constant(nil),
        savedTick: Int = 0,
        isRevealed: Bool = true
    ) {
        self.useCases = useCases
        _deepLink = deepLink
        self.savedTick = savedTick
        self.isRevealed = isRevealed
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
                        // 워시는 `List` 배경이 아니라 첫 행 뒤에 붙인다 — 고정 배경이면
                        // 스크롤 중 탭 바 유리 아래로 색이 비친다.
                        .background(alignment: .top) { HomeHeroWash() }
                        .plainListRow(
                            insets: EdgeInsets(top: 8, leading: 0, bottom: 0, trailing: 0)
                        )
                }
                .listSectionMargins(.horizontal, 0)

                // 저장이 0건이면 0% 리포트와 빈 '최근 저장'이 같은 안내를 세 번 반복한다 —
                // 첫 화면은 안 읽은 갈피 섹션의 안내 하나로 끝낸다.
                if viewModel.hasSavedLinks {
                    weeklyStatCard
                        .plainListRow(
                            insets: EdgeInsets(top: 8, leading: 0, bottom: 8, trailing: 0)
                        )

                    recentSection
                }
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
        .onAppear {
            viewModel.load()
            enterIfRevealed()
        }
        .onChange(of: isRevealed) { enterIfRevealed() }
        // 저장 기록에 묶인 전환 — 새 갈피가 캐러셀 맨 앞에 꽂히는 걸 보여준다.
        .onChange(of: savedTick) {
            let previousIDs = Set(viewModel.unreadLinks.map(\.id))
            withAnimation(GalpiMotion.lively) { viewModel.load() }
            justSavedID = viewModel.unreadLinks.first { !previousIDs.contains($0.id) }?.id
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
        VStack(alignment: .leading, spacing: 16) {
            // 히어로가 '아직 안 읽은 갈피' 섹션 헤더와 배지를 대신한다.
            HomeHero(state: viewModel.heroState, showsCount: hasEntered || reduceMotion)
                .padding(.horizontal, Constants.unreadContentInset)

            if !viewModel.allUnreadLinks.isEmpty {
                readingBudgetChips
                    .padding(.horizontal, Constants.unreadContentInset)
            }

            if let budget = viewModel.readingBudget, viewModel.unreadLinks.isEmpty {
                GalpiEmptyState(
                    symbol: "clock",
                    title: "\(budget)분 안에 읽을 갈피가 없어요",
                    message: "읽는 시간을 아직 모르는 갈피는 빠져요. 다른 시간을 골라 보세요.",
                    action: .init(title: "모두 보기") { viewModel.readingBudget = nil }
                )
                .padding(.horizontal, Constants.unreadContentInset)
            } else if viewModel.unreadLinks.isEmpty {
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
                            + "링크를 복사해 아래 '링크 저장'을 누르면 여기에 쌓여요."
                    )
                    .padding(.horizontal, Constants.unreadContentInset)
                }
            } else {
                ScrollView(.horizontal) {
                    // 제목 길이가 달라도 카드 높이를 가장 긴 카드에 맞춘다 — 높이를 고정한 뒤
                    // 각 카드가 그 높이까지 늘어난다.
                    HStack(alignment: .top, spacing: 12) {
                        ForEach(
                            Array(viewModel.unreadLinks.enumerated()), id: \.element.id
                        ) { index, link in
                            Button { path.append(.detail(link.id)) } label: {
                                UnreadLinkCard(link: link)
                                    .overlay {
                                        if link.id == justSavedID {
                                            SavedCardHighlight { justSavedID = nil }
                                        }
                                    }
                            }
                            .buttonStyle(.galpiPressable)
                            .modifier(entrance(at: index))
                            .transition(insertionTransition)
                        }
                    }
                    .fixedSize(horizontal: false, vertical: true)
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

    /// "N분 안에 읽기" — 남는 시간에 맞춰 캐러셀을 거른다. 고른 칩을 다시 누르면 푼다.
    /// 칩이 폭을 넘으면 다음 줄로 넘긴다.
    private var readingBudgetChips: some View {
        GalpiFlowLayout(spacing: 8, lineSpacing: 8) {
            ForEach(ReadingTime.budgets, id: \.self) { budget in
                let isSelected = viewModel.readingBudget == budget
                Button {
                    withAnimation(GalpiMotion.lively) {
                        viewModel.readingBudget = isSelected ? nil : budget
                    }
                } label: {
                    GalpiChip("\(budget)분 안에 읽기", isSelected: isSelected)
                }
                .buttonStyle(.galpiPressable)
                .accessibilityAddTraits(isSelected ? .isSelected : [])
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
                    .galpiFont(21, .bold, relativeTo: .title2)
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
                    LinkListRow(link: link, useCases: useCases, onTogglePin: togglePin) { deletionTarget = $0 }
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

    /// 새 카드는 위에서 내려와 꽂히고, 읽어서 빠질 때는 흐려지기만 한다.
    /// '동작 줄이기'가 켜져 있으면 방향감만 빼고 꽂힌 사실은 투명도로 남긴다.
    private var insertionTransition: AnyTransition {
        guard !reduceMotion else { return .opacity }
        return .asymmetric(
            insertion: .push(from: .top).combined(with: .opacity),
            removal: .opacity
        )
    }

    /// 앞 4장은 오른쪽에서 밀려 들어오고, '동작 줄이기'면 시차 없이 투명도만 바뀐다.
    private func entrance(at index: Int) -> CardEntrance {
        let isAnimated = index < Constants.entranceCardCount
        return CardEntrance(
            isVisible: hasEntered || !isAnimated,
            offset: reduceMotion ? 0 : Constants.entranceOffset,
            animation: reduceMotion
                ? .easeInOut(duration: 0.2)
                : GalpiMotion.lively.delay(Double(index) * Constants.entranceStagger),
            trigger: hasEntered
        )
    }

    // MARK: - Function

    private func enterIfRevealed() {
        guard isRevealed, !hasEntered else { return }
        hasEntered = true
    }

    /// 고정 순서는 저장소가 매기므로 토글 뒤 다시 읽는다.
    private func togglePin(_ link: Link) {
        useCases.togglePin(link)
        viewModel.load()
    }
}

// MARK: - 히어로

/// 홈 맨 위 — '돌아올 갈피'가 몇 개인지 34pt 숫자로 세운다. 마스코트는 정지 그림이다.
private struct HomeHero: View {

    // MARK: - Property

    let state: HomeHeroState
    /// 진입 모션 전에는 0 을 보여 주고, 진입하면 `numericText` 로 n 까지 올린다.
    let showsCount: Bool

    // MARK: - Body

    var body: some View {
        // 글자 칸이 모자라면 마스코트가 먼저 빠지고 글자는 전부 남는다.
        ViewThatFits(in: .horizontal) {
            HStack(alignment: .top, spacing: Constants.heroMascotSpacing) {
                copy
                Spacer(minLength: 0)
                GalpiMascotIllustration()
            }
            copy
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(accessibilityText)
        .accessibilityAddTraits(.isHeader)
    }

    private var copy: some View {
        VStack(alignment: .leading, spacing: 4) {
            eyebrow
            // 워시 위 글자는 `text`·`main` 만 — `textSecondary` 는 4.06:1 로 모자란다.
            switch state {
            case .returning(let count):
                // 숫자 줄과 문장 줄을 두 `Text` 로 나눠 줄이 의도한 자리에서만 바뀐다.
                HStack(alignment: .firstTextBaseline, spacing: 2) {
                    Text("\(showsCount ? count : 0)")
                        .galpiFont(34, .heavy, relativeTo: .largeTitle)
                        .kerning(-0.5)
                        .foregroundStyle(GalpiColor.main)
                        .contentTransition(.numericText(value: Double(showsCount ? count : 0)))
                    Text("개")
                        .galpiFont(21, .bold, relativeTo: .title2)
                        .foregroundStyle(GalpiColor.text)
                }
                headline("오늘 다시 볼 갈피")
            case .caughtUp:
                headline("새로 펼칠 갈피가 없어요")
            case .empty:
                headline("첫 갈피를 꽂아 볼까요")
            }
        }
        .fixedSize(horizontal: false, vertical: true)
    }

    private var eyebrow: some View {
        HStack(spacing: 5) {
            if case .returning = state {
                // '돌아온 갈피' 리본 — 코랄은 이 표식과 미열람 카드의 점에만 쓴다.
                Image(systemName: "bookmark.fill")
                    .galpiFont(12, .bold)
                    .foregroundStyle(GalpiColor.returnAccent)
            }
            Text(state == .empty ? "갈피" : "아직 안 읽은 갈피")
                .galpiFont(13, .semibold)
                .foregroundStyle(GalpiColor.main)
        }
    }

    private func headline(_ text: String) -> some View {
        Text(text)
            .galpiFont(21, .bold, relativeTo: .title2)
            .kerning(-0.3)
            .foregroundStyle(GalpiColor.text)
    }

    private var accessibilityText: String {
        switch state {
        case .returning(let count): "아직 안 읽은 갈피 \(count)개, 오늘 다시 볼 갈피"
        case .caughtUp: "아직 안 읽은 갈피, 새로 펼칠 갈피가 없어요"
        case .empty: "갈피, 첫 갈피를 꽂아 볼까요"
        }
    }
}

/// 히어로 워시 — 정적 세로 그라데이션 1장. 스크롤하면 첫 행과 함께 올라간다.
private struct HomeHeroWash: View {

    var body: some View {
        LinearGradient(
            stops: [
                .init(color: GalpiColor.heroWashTop, location: 0),
                .init(color: GalpiColor.heroWashMiddle, location: 0.55),
                .init(color: GalpiColor.background, location: 1),
            ],
            startPoint: .top,
            endPoint: .bottom
        )
        .frame(height: Constants.heroWashHeight + Constants.heroWashBleed)
        .padding(.top, -Constants.heroWashBleed)
        .accessibilityHidden(true)
    }
}

// MARK: - 진입·저장 모션

/// 홈 첫 진입 때 카드가 밀려 들어오는 모습. `isVisible` 이 바뀔 때만 움직인다.
private struct CardEntrance: ViewModifier {

    let isVisible: Bool
    let offset: CGFloat
    let animation: Animation
    let trigger: Bool

    func body(content: Content) -> some View {
        content
            .opacity(isVisible ? 1 : 0)
            .offset(x: isVisible ? 0 : offset)
            .animation(animation, value: trigger)
    }
}

/// 방금 꽂힌 카드의 `main` 2pt 테두리 — 1.2초('동작 줄이기'면 0.6초)에 걸쳐 사라진다.
private struct SavedCardHighlight: View {

    // MARK: - Property

    let onFinish: () -> Void

    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var opacity: Double = 1

    // MARK: - Body

    var body: some View {
        RoundedRectangle(cornerRadius: GalpiRadius.prominent)
            .strokeBorder(GalpiColor.main, lineWidth: 2)
            .opacity(opacity)
            .allowsHitTesting(false)
            .accessibilityHidden(true)
            .onAppear {
                withAnimation(.easeOut(duration: reduceMotion ? 0.6 : 1.2)) {
                    opacity = 0
                } completion: {
                    onFinish()
                }
            }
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
