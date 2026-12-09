//
//  ProfileView.swift
//  SettingsPresentation
//
//  Created by euijjang97 on 9/1/26.
//

import GalpiDesignSystem
import GalpiKit
import SwiftUI
import UniformTypeIdentifiers

// MARK: - 상수

fileprivate enum Constants {

    /// 설정 행 아이콘 배지 한 변.
    static let badgeSize: CGFloat = 29

    /// 배지와 라벨 사이 간격 — 구분선이 배지 오른쪽에서 시작하도록 inset 계산에도 쓴다.
    static let badgeSpacing: CGFloat = 11

    /// 주간 차트 막대 폭 — 배율이 얹히고 상한에서 멈춘다. 글자가 아니라 도형이라
    /// 끝까지 키우면 7칸이 카드 폭을 넘는다.
    static let chartBarWidth: CGFloat = 22
    static let chartBarWidthLimit: CGFloat = 35

    /// 0건인 날의 흔적 막대. 배율을 얹지 않는다 — 1건인 날보다 늘 낮아야 구분된다.
    static let emptyBarHeight: CGFloat = 3
}

@MainActor
@Observable
final class ProfileViewModel {

    // MARK: - Property

    let useCases: GalpiUseCases

    private(set) var savedCount = 0
    private(set) var readCount = 0
    private(set) var report: WeeklyReport?
    private(set) var folders: [Folder] = []

    /// 삭제가 도는 동안 행을 잠가 확인 다이얼로그가 두 번 열리지 않게 한다.
    private(set) var isErasing = false

    /// 삭제 실패 사유. 성공하면 `nil` 이라 화면은 아무것도 띄우지 않는다.
    var eraseFailureMessage: String?

    /// 가져오기가 도는 동안 행을 잠가 파일 선택기가 두 번 열리지 않게 한다.
    private(set) var isImporting = false

    /// 가져오기가 끝난 뒤 알림에 띄울 문구. 확인하면 `nil` 로 돌아간다.
    var importMessage: String?

    var settings: GalpiSettings { useCases.settings }

    // MARK: - Function

    init(useCases: GalpiUseCases) {
        self.useCases = useCases
    }

    /// 카운트는 `count(matching:)` 로 센다 — 두 숫자를 얻으려고 링크를 전부 메모리에
    /// 올릴 이유가 없다. '읽음'은 따로 필터가 없어 전체에서 미열람을 뺀다.
    func load() {
        savedCount = (try? useCases.repository.count(matching: .all)) ?? 0
        let unreadCount = (try? useCases.repository.count(matching: .unread)) ?? 0
        readCount = max(savedCount - unreadCount, 0)
        report = try? useCases.weeklyReport.execute(now: .now, calendar: .current)
        folders = (try? useCases.repository.folders()) ?? []
    }

    var sinceText: String {
        "갈피와 함께한 지 \(settings.daysSinceInstall())일째"
    }

    var streakDays: Int { report?.streakDays ?? 0 }

    var consumptionPercent: Int { Int((report?.consumptionRate ?? 0) * 100) }

    /// 이번 주에 읽은 기록이 하나라도 있는지. 없으면 0 막대만 그리는 대신 빈 상태를 보여준다.
    var hasReadRecord: Bool { (report?.dailyReadCounts ?? []).contains { $0 > 0 } }

    /// 시안 문구의 '상위 N%' 는 비교할 모수가 기기 안에 없어 쓰지 않는다.
    var weeklySummary: String {
        guard let report, report.savedCount > 0 || report.readCount > 0 else {
            return "이번 주엔 아직 저장한 갈피가 없어요"
        }
        let delta = report.readCountDelta
        let tail = delta > 0 ? "지난주보다 \(delta)개 더!"
            : delta < 0 ? "지난주보다 \(-delta)개 적어요" : "지난주와 같아요"
        return "이번 주 \(report.savedCount)개 저장 · \(report.readCount)개 읽음 — \(tail)"
    }

    var defaultFolderName: String {
        folders.first { $0.id == settings.defaultFolderID }?.name ?? Folder.unfiledName
    }

    var syncedText: String {
        guard let lastSyncedAt = settings.lastSyncedAt else { return "대기 중" }
        return lastSyncedAt.formatted(.relative(presentation: .named))
    }

    var reminderValue: String {
        guard settings.reminderCadence != .off else { return "끄기" }
        let hour = settings.reminderHour
        let period = hour < 12 ? "오전" : "오후"
        let display = hour % 12 == 0 ? 12 : hour % 12
        return "\(settings.reminderCadence.displayName) · \(period) \(display)시"
    }

    func updateReminder(cadence: ReminderCadence) {
        settings.reminderCadence = cadence
        Task {
            if cadence != .off { _ = await useCases.reminderScheduler.requestAuthorization() }
            await useCases.refreshReminder()
        }
    }

    func updateReminder(hour: Int) {
        settings.reminderHour = hour
        Task { await useCases.refreshReminder() }
    }

    /// 북마크 HTML 을 읽어 보관함에 넣는다. 파일 선택기가 준 URL 은 보안 범위라 여닫아야 한다.
    func importLinks(from fileURL: URL) async {
        isImporting = true
        defer { isImporting = false }

        let hasAccess = fileURL.startAccessingSecurityScopedResource()
        defer { if hasAccess { fileURL.stopAccessingSecurityScopedResource() } }

        do {
            let size = try fileURL.resourceValues(forKeys: [.fileSizeKey]).fileSize ?? 0
            guard size <= Self.importFileSizeLimit else {
                importMessage = "파일이 너무 커요. 20MB 이하 파일을 골라주세요"
                return
            }
            guard let html = String(data: try Data(contentsOf: fileURL), encoding: .utf8) else {
                importMessage = "파일을 읽을 수 없어요. UTF-8 형식의 북마크 파일인지 확인해주세요"
                return
            }
            let result = try await useCases.importLinks.execute(html: html)
            importMessage = Self.message(for: result)
        } catch {
            importMessage = "가져오지 못했어요. \(error.localizedDescription)"
        }
        load()
    }

    private static let importFileSizeLimit = 20 * 1024 * 1024

    static func message(for result: ImportLinksResult) -> String {
        var parts: [String] = []
        if result.added > 0 { parts.append("\(result.added)개를 가져왔어요") }
        if result.duplicated > 0 { parts.append("이미 있던 \(result.duplicated)개") }
        if result.invalid > 0 { parts.append("가져올 수 없는 \(result.invalid)개") }
        return parts.isEmpty ? "가져올 링크를 찾지 못했어요" : parts.joined(separator: " · ")
    }

    /// 실패해도 조용히 넘기지 않는다 — 지워진 줄 알고 기기를 넘기는 게 제일 나쁜 결말이라
    /// 사유를 그대로 띄운다.
    func eraseAllData() async {
        isErasing = true
        do {
            try await useCases.eraseAllData()
        } catch {
            eraseFailureMessage = error.localizedDescription
        }
        isErasing = false
        load()
    }
}

/// 내 정보 — 시안 ③ 프레임.
public struct ProfileView: View {

    // MARK: - Property

    @State private var viewModel: ProfileViewModel
    @State private var showsEraseConfirmation = false
    @State private var showsImporter = false

    // MARK: - Function

    public init(useCases: GalpiUseCases) {
        _viewModel = State(initialValue: ProfileViewModel(useCases: useCases))
    }

    // MARK: - Body

    public var body: some View {
        NavigationStack {
            List {
                profileCard
                    .plainListRow(insets: cardRowInsets)

                weeklyCard
                    .plainListRow(insets: cardRowInsets)

                settingsSection
            }
            .listStyle(.insetGrouped)
            .listSectionSpacing(18)
            .scrollContentBackground(.hidden)
            .scrollIndicators(.hidden)
            .background(GalpiColor.background)
            .confirmationDialog(
                "모든 데이터를 삭제할까요?",
                isPresented: $showsEraseConfirmation,
                titleVisibility: .visible
            ) {
                Button("모두 삭제", role: .destructive) {
                    Task { await viewModel.eraseAllData() }
                }
                Button("취소", role: .cancel) {}
            } message: {
                Text("갈피·폴더·태그와 환경설정이 이 기기와 iCloud에서 지워져요. 되돌릴 수 없어요.")
            }
            .alert("삭제하지 못했어요", isPresented: eraseFailureBinding) {
                Button("확인", role: .cancel) {}
            } message: {
                Text(viewModel.eraseFailureMessage ?? "")
            }
            .fileImporter(isPresented: $showsImporter, allowedContentTypes: [.html]) { result in
                guard case .success(let fileURL) = result else { return }
                Task { await viewModel.importLinks(from: fileURL) }
            }
            .alert("링크 가져오기", isPresented: importMessageBinding) {
                Button("확인", role: .cancel) {}
            } message: {
                Text(viewModel.importMessage ?? "")
            }
            .navigationTitle("내 정보")
            .navigationBarTitleDisplayMode(.inline)
        }
        .onAppear { viewModel.load() }
    }

    /// 카드는 자기 그림자를 갖고 있어 위아래로 번질 자리를 남긴다.
    /// 좌우 여백은 `.insetGrouped` 섹션 인셋에 맡긴다 — 여기에 여백을 더 얹으면
    /// '환경설정' 섹션 카드보다 안쪽으로 들어가 카드 좌우 라인이 어긋난다.
    private var cardRowInsets: EdgeInsets {
        EdgeInsets(top: 8, leading: 0, bottom: 8, trailing: 0)
    }

    // MARK: - Profile

    private var profileCard: some View {
        VStack(spacing: 15) {
            GalpiMascotIllustration()

            VStack(spacing: 4) {
                Text(viewModel.settings.nickname)
                    .galpiFont(17, .bold)
                    .foregroundStyle(GalpiColor.text)
                Text(viewModel.sinceText)
                    .galpiFont(12, .medium)
                    .foregroundStyle(GalpiColor.textSecondary)
            }

            GalpiSeparator()

            HStack {
                statColumn("\(viewModel.savedCount)", "저장")
                statColumn("\(viewModel.readCount)", "읽음")
                statColumn("\(viewModel.streakDays)일", "연속")
            }
        }
        .padding(18)
        .frame(maxWidth: .infinity)
        .galpiCard(shadow: .profileCard)
    }

    private func statColumn(_ value: String, _ label: String) -> some View {
        VStack(spacing: 3) {
            Text(value)
                .galpiFont(18, .bold, relativeTo: .headline)
                .foregroundStyle(GalpiColor.text)
            Text(label)
                .galpiFont(12, .medium)
                .foregroundStyle(GalpiColor.textSecondary)
        }
        .frame(maxWidth: .infinity)
        // 숫자와 라벨이 "24, 저장" 으로 끊겨 읽히지 않게 한 덩어리로 묶는다.
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("\(label) \(value)")
    }

    // MARK: - Weekly

    @ViewBuilder
    private var weeklyCard: some View {
        if viewModel.hasReadRecord {
            weeklyChartCard
        } else {
            GalpiEmptyState(
                symbol: "chart.bar",
                title: "주간 리포트가 아직 비어 있어요",
                message: "갈피를 하나만 읽어도 요일별 기록이 여기에 쌓여요."
            )
        }
    }

    private var weeklyChartCard: some View {
        VStack(alignment: .leading, spacing: 12) {
            // 지표 카드는 숫자가 주인공이다 — 제목을 보조 레이블 규격으로 낮춰야
            // 19pt 값이 시선을 먼저 받는다. 홈의 '이번 주 소비율' 카드와 같은 조판이다.
            HStack {
                Text("주간 리포트")
                    .galpiFont(13, .semibold)
                    .foregroundStyle(GalpiColor.textSecondary)
                Spacer()
                Text("\(viewModel.consumptionPercent)%")
                    .galpiFont(19, .bold, relativeTo: .title3)
                    .foregroundStyle(GalpiColor.main)
            }

            Text(viewModel.weeklySummary)
                .galpiFont(12, .medium)
                .foregroundStyle(GalpiColor.textSecondary)

            WeeklyReadChart(counts: viewModel.report?.dailyReadCounts ?? [])
        }
        .padding(16)
        .galpiCard()
        // 홈의 '이번 주 소비율' 카드와 같은 조합 — 막대 7개가 개별로 읽히지 않는다.
        .accessibilityElement(children: .combine)
        .accessibilityLabel(
            "주간 리포트 \(viewModel.consumptionPercent)퍼센트. \(viewModel.weeklySummary)"
        )
    }

    // MARK: - Settings

    private var settingsSection: some View {
        Section {
            Menu {
                Picker("주기", selection: reminderCadenceBinding) {
                    ForEach(ReminderCadence.allCases, id: \.self) { cadence in
                        Text(cadence.displayName).tag(cadence)
                    }
                }
                Menu("발송 시각") {
                    Picker("발송 시각", selection: reminderHourBinding) {
                        ForEach(Array(stride(from: 6, through: 23, by: 1)), id: \.self) { hour in
                            Text("\(hour)시").tag(hour)
                        }
                    }
                }
            } label: {
                SettingsRow(
                    symbol: "bell.fill", pastel: .orange, label: "미열람 리마인더",
                    value: viewModel.reminderValue
                )
            }
            .settingsRow()

            Toggle(isOn: aiOrganizeBinding) {
                SettingsLabel(symbol: "sparkles", pastel: .blue, label: "AI 자동 정리")
            }
            .tint(GalpiColor.main)
            .settingsRow()

            Menu {
                Picker("기본 저장 폴더", selection: defaultFolderBinding) {
                    Text(Folder.unfiledName).tag(UUID?.none)
                    ForEach(viewModel.folders) { folder in
                        Text(folder.name).tag(UUID?.some(folder.id))
                    }
                }
            } label: {
                SettingsRow(
                    symbol: "folder.fill", pastel: .green, label: "기본 저장 폴더",
                    value: viewModel.defaultFolderName
                )
            }
            .settingsRow()

            SettingsRow(
                symbol: "cloud.fill", pastel: .cyan, label: "iCloud 동기화",
                value: viewModel.syncedText, showsChevron: false
            )
            .settingsRow()

            Button {
                showsImporter = true
            } label: {
                importRowLabel
            }
            .disabled(viewModel.isImporting)
            .settingsRow()

            Button {
                showsEraseConfirmation = true
            } label: {
                SettingsLabel(
                    symbol: "trash.fill", pastel: .red, label: "모든 데이터 삭제",
                    labelColor: GalpiColor.danger
                )
            }
            .disabled(viewModel.isErasing)
            .settingsRow()
        } header: {
            GalpiSectionHeader("환경설정")
                .textCase(nil)
                // 좌우는 섹션 인셋에만 맡긴다 — 홈·검색 헤더와 같은 기준이다.
                .listRowInsets(EdgeInsets(top: 0, leading: 0, bottom: 8, trailing: 0))
        } footer: {
            Text(footerText)
                .galpiFont(12, .medium)
                .foregroundStyle(GalpiColor.textSecondary)
                .frame(maxWidth: .infinity, alignment: .center)
                .padding(.top, 12)
        }
    }

    /// 설정 푸터 — 버전은 번들에서 읽는다(`MARKETING_VERSION`). 하드코딩하면 배포마다
    /// 어긋나므로, 읽지 못하면 버전만 빼고 안내 문구를 그대로 보여준다.
    private var footerText: String {
        let notice = "모든 데이터는 내 기기와 iCloud에만 저장돼요"
        guard let version = Bundle.main
            .infoDictionary?["CFBundleShortVersionString"] as? String else { return notice }
        return "갈피 \(version) — \(notice)"
    }

    private var reminderCadenceBinding: Binding<ReminderCadence> {
        Binding(
            get: { viewModel.settings.reminderCadence },
            set: { viewModel.updateReminder(cadence: $0) }
        )
    }

    private var reminderHourBinding: Binding<Int> {
        Binding(
            get: { viewModel.settings.reminderHour },
            set: { viewModel.updateReminder(hour: $0) }
        )
    }

    private var aiOrganizeBinding: Binding<Bool> {
        Binding(
            get: { viewModel.settings.isAIOrganizeEnabled },
            set: { viewModel.settings.isAIOrganizeEnabled = $0 }
        )
    }

    private var importMessageBinding: Binding<Bool> {
        Binding(
            get: { viewModel.importMessage != nil },
            set: { if !$0 { viewModel.importMessage = nil } }
        )
    }

    private var importRowLabel: some View {
        HStack(spacing: 8) {
            SettingsLabel(
                symbol: "square.and.arrow.down.fill", pastel: .purple, label: "링크 가져오기",
                detail: "사파리·크롬·Pocket·Raindrop 에서 내보낸 북마크 HTML 파일"
            )
            if viewModel.isImporting {
                Spacer(minLength: 0)
                ProgressView()
            }
        }
    }

    private var eraseFailureBinding: Binding<Bool> {
        Binding(
            get: { viewModel.eraseFailureMessage != nil },
            set: { if !$0 { viewModel.eraseFailureMessage = nil } }
        )
    }

    private var defaultFolderBinding: Binding<UUID?> {
        Binding(
            get: { viewModel.settings.defaultFolderID },
            set: { viewModel.settings.defaultFolderID = $0 }
        )
    }
}

/// 설정 행 — 아이콘 배지 + 라벨, 오른쪽에 현재 값.
private struct SettingsRow: View {

    // MARK: - Property

    let symbol: String
    let pastel: GalpiPastel
    let label: String
    var value: String?

    /// `Menu`·`ShareLink` 처럼 눌러서 더 들어가는 행만 갈매기를 단다.
    var showsChevron = true

    // MARK: - Body

    var body: some View {
        LabeledContent {
            HStack(spacing: 6) {
                // 리마인드 시각·동기화 상태·기본 폴더는 사용자가 읽어야 하는 값이다 —
                // 장식 색(`textTertiary`)과 캡션 크기에서 한 단계 올린다.
                if let value {
                    // 줄을 자르지 않는다 — 긴 폴더 이름도 줄을 늘려 끝까지 보인다.
                    Text(value)
                        .galpiFont(13, .medium)
                        .foregroundStyle(GalpiColor.textSecondary)
                        .multilineTextAlignment(.trailing)
                }

                // 셰브론은 장식이라 `textTertiary` 그대로 두고 배율만 얹는다.
                if showsChevron {
                    Image(systemName: "chevron.right")
                        .galpiFont(13, .semibold)
                        .foregroundStyle(GalpiColor.textTertiary)
                        .accessibilityHidden(true)
                }
            }
        } label: {
            SettingsLabel(symbol: symbol, pastel: pastel, label: label)
        }
    }
}

/// 설정 행의 왼쪽 — 토글 행도 같은 모양을 써야 배지 위치가 어긋나지 않는다.
private struct SettingsLabel: View {

    // MARK: - Property

    let symbol: String
    let pastel: GalpiPastel
    let label: String

    /// 라벨 아래 보조 설명. 줄을 늘려 끝까지 보여준다 — 자르지 않는다.
    var detail: String?

    /// 파괴적인 행만 글자색을 바꾼다.
    var labelColor: Color = GalpiColor.text

    @Environment(\.dynamicTypeSize) private var dynamicTypeSize

    // MARK: - Body

    var body: some View {
        // 접근성 글자 크기에서 리스트의 `Label` 은 배지 높이를 행 높이에 넣지 않아, 감긴 라벨과
        // 아래 값이 배지 밑으로 겹쳐 그려진다. 배지를 위에, 글자를 아래에 따로 쌓는다.
        if dynamicTypeSize.isAccessibilitySize {
            VStack(alignment: .leading, spacing: Constants.badgeSpacing) {
                badge
                title
            }
        } else {
            Label {
                title
            } icon: {
                badge
            }
        }
    }

    // MARK: - Function

    private var title: some View {
        VStack(alignment: .leading, spacing: 4) {
            Text(label)
                .galpiFont(14, .medium)
                .foregroundStyle(labelColor)
            if let detail {
                Text(detail)
                    .galpiFont(12, .medium)
                    .foregroundStyle(GalpiColor.textSecondary)
                    .multilineTextAlignment(.leading)
            }
        }
    }

    private var badge: some View {
        GalpiIconBadge(
            symbol: symbol, pastel: pastel,
            size: Constants.badgeSize, cornerRadius: 9, iconSize: 14
        )
    }
}

private extension View {

    /// 설정 섹션의 행 공통 — 카드 배경 토큰과 시안의 구분선 시작점(배지 오른쪽).
    func settingsRow() -> some View {
        modifier(SettingsRowModifier())
    }
}

/// 구분선 시작점은 배지와 같은 배율을 따라야 한다 — `GalpiIconBadge` 가 `@ScaledMetric` 으로
/// 커지는데 고정 상수로 계산하면 큰 글자에서 선이 배지 위를 지나간다.
private struct SettingsRowModifier: ViewModifier {

    // MARK: - Property

    @ScaledMetric(relativeTo: .body) private var badgeSize = Constants.badgeSize
    @ScaledMetric(relativeTo: .body) private var badgeSpacing = Constants.badgeSpacing

    // MARK: - Body

    func body(content: Content) -> some View {
        content
            .listRowBackground(GalpiColor.surface)
            .alignmentGuide(.listRowSeparatorLeading) { _ in badgeSize + badgeSpacing }
    }
}

/// 주간 읽기 막대 — 시안 ③ 92h · 7칸.
struct WeeklyReadChart: View {

    // MARK: - Property

    let counts: [Int]

    private static let dayLabels = ["월", "화", "수", "목", "금", "토", "일"]

    /// 시안의 92·64·6 은 기본 배율 값이다. 요일 라벨이 커지면 고정 92pt 안에서 눌리므로
    /// 차트 높이와 막대를 같은 배율로 키운다. 넘칠 때를 대비해 상한이 아니라 하한으로 둔다.
    @ScaledMetric(relativeTo: .body) private var chartHeight: CGFloat = 92
    @ScaledMetric(relativeTo: .body) private var maxBarHeight: CGFloat = 64
    @ScaledMetric(relativeTo: .body) private var minBarHeight: CGFloat = 6
    @ScaledMetric(relativeTo: .body) private var barWidth = Constants.chartBarWidth

    private var normalized: [Int] {
        counts.count == 7 ? counts : Array(repeating: 0, count: 7)
    }

    // MARK: - Body

    var body: some View {
        HStack(alignment: .bottom, spacing: 0) {
            ForEach(Array(normalized.enumerated()), id: \.offset) { index, count in
                VStack(spacing: 6) {
                    RoundedRectangle(cornerRadius: 5)
                        .fill(count > 0 ? GalpiColor.main : GalpiColor.thumbnail)
                        .frame(
                            width: min(barWidth, Constants.chartBarWidthLimit),
                            height: height(for: count)
                        )
                    Text(Self.dayLabels[index])
                        .galpiFont(12, .medium)
                        .foregroundStyle(GalpiColor.textSecondary)
                }
                .frame(maxWidth: .infinity)
                .accessibilityElement(children: .ignore)
                .accessibilityLabel("\(Self.dayLabels[index])요일 \(count)개")
            }
        }
        .frame(minHeight: chartHeight, alignment: .bottom)
    }

    // MARK: - Function

    private func height(for count: Int) -> CGFloat {
        Self.barHeight(
            count: count,
            peak: normalized.max() ?? 0,
            minimum: minBarHeight,
            maximum: maxBarHeight
        )
    }

    /// 0건인 날이 `minimum` 으로 그려지면 1건인 날과 높이가 같아 '쉰 날'이 사라진다.
    /// 배율이 얹힌 값을 받아야 해서 인스턴스 프로퍼티 대신 인자로 넘긴다.
    static func barHeight(
        count: Int,
        peak: Int,
        minimum: CGFloat,
        maximum: CGFloat
    ) -> CGFloat {
        guard peak > 0, count > 0 else { return Constants.emptyBarHeight }
        let ratio = CGFloat(count) / CGFloat(peak)
        return minimum + (maximum - minimum) * ratio
    }
}

#if DEBUG
#Preview("데이터 0건") {
    ProfileView(useCases: .empty())
}
#endif
