//
//  LinkDetailView.swift
//  LinkBoxPresentation
//
//  Created by euijjang97 on 9/1/26.
//

import GalpiDesignSystem
import GalpiKit
import SwiftUI

fileprivate enum Constants {

    /// 메모 박스의 최소 높이 — 시안 ④ 의 84pt. 메모가 길면 여기서 늘어난다.
    static let memoMinHeight: CGFloat = 84

    /// 편집 중 메모 박스 높이. 읽기 상태보다 넉넉히 둬 여러 줄을 보면서 고칠 수 있게 한다.
    static let editingMemoHeight: CGFloat = 160
}

@MainActor
@Observable
final class LinkDetailViewModel {

    // MARK: - Property

    private let useCases: GalpiUseCases
    private let linkID: UUID

    private(set) var link: Link?
    private(set) var isSummarizing = false

    var memoDraft = ""
    var isEditingMemo = false

    var summaryDraft = ""
    var isEditingSummary = false

    /// 요약 쓰기·만들기가 실패한 사유. `nil` 이 아니면 Alert 으로 뜬다.
    var summaryFailure: String?

    // MARK: - Function

    init(linkID: UUID, useCases: GalpiUseCases) {
        self.linkID = linkID
        self.useCases = useCases
    }

    func load() {
        link = try? useCases.repository.link(id: linkID)
        memoDraft = link?.memo ?? ""
    }

    var tagNames: [String] { (link?.tags ?? []).map(\.name).sorted() }

    /// AI 로 (다시) 만들 수 있는지. 생성 중이거나 편집 중이면 막는다.
    var canSummarize: Bool {
        useCases.summaryService.isAvailable && !isSummarizing && !isEditingSummary
    }

    /// 요약 카드 머리 문구 — 누가 썼는지 드러낸다.
    var summaryLabel: String {
        guard link?.summary != nil else { return "요약" }
        return link?.isSummaryWrittenByUser == true ? "내 요약" : "AI 요약"
    }

    /// 원문을 여는 순간 열람으로 기록한다 — 미열람 뱃지·소비율이 여기서 움직인다.
    func openOriginal(using openURL: OpenURLAction) {
        guard let url = link?.url else { return }
        try? useCases.recordVisit.execute(linkID: linkID, at: .now)
        openURL(url)
        // 열람 기록에 묶인 전환 — 안 읽음 리본이 회수된다(기본 전환이 투명도라
        // '동작 줄이기'에서도 페이드만 남는다).
        withAnimation(GalpiMotion.stateChange) { load() }
    }

    func saveMemo() {
        guard let link else { return }
        let trimmed = memoDraft.trimmingCharacters(in: .whitespacesAndNewlines)
        link.memo = trimmed.isEmpty ? nil : trimmed
        try? useCases.repository.save()
        isEditingMemo = false
    }

    func toggleFavorite() {
        guard let link else { return }
        link.isFavorite.toggle()
        try? useCases.repository.save()
    }

    func delete() {
        guard let link else { return }
        useCases.delete([link])
    }

    /// AI 로 요약을 만들거나 다시 만든다. 사용자 요약 덮어쓰기 확인은 화면이 먼저 받는다.
    func summarize() async {
        guard !isSummarizing else { return }
        isSummarizing = true
        let didSummarize = await useCases.editSummary.regenerate(linkID: linkID)
        isSummarizing = false
        load()
        if !didSummarize {
            summaryFailure = "이 페이지에서 요약할 본문을 찾지 못했어요. 요약을 직접 써 보세요."
        }
    }

    func beginEditingSummary() {
        summaryDraft = link?.summary ?? ""
        isEditingSummary = true
    }

    func cancelEditingSummary() {
        isEditingSummary = false
    }

    func saveSummary() {
        do {
            try useCases.editSummary.update(linkID: linkID, summary: summaryDraft)
            isEditingSummary = false
        } catch {
            summaryFailure = FolderFailureMessage.text(for: error)
        }
        load()
    }

    func deleteSummary() {
        do {
            try useCases.editSummary.update(linkID: linkID, summary: nil)
        } catch {
            summaryFailure = FolderFailureMessage.text(for: error)
        }
        load()
    }

    /// 제목이 비어 있는 갈피를 화면에 들어온 김에 다시 채운다.
    ///
    /// 공유 확장에서 저장하면 저장 직후의 enrich 가 확장 프로세스 종료로 중간에 끊겨 제목이
    /// 빈 링크가 남는다. 앱(포그라운드)에서 그 갈피를 열 때 한 번 더 돌린다 —
    /// `EnrichLinkUseCase` 가 비어 있는 값만 채우므로 여러 번 돌아도 결과가 같다.
    func backfillIfNeeded() async {
        if link == nil { load() }
        guard let link, link.title.isEmpty, !isSummarizing else { return }

        let includeSummary = useCases.settings.isAIOrganizeEnabled && link.summary == nil
        // 요약까지 받는 경우에는 '만들기' 버튼 대신 진행 상태를 보여주고, 수동 요약과 겹치지 않게 한다.
        isSummarizing = includeSummary
        await useCases.enrichLink.execute(linkID: linkID, includeSummary: includeSummary)
        isSummarizing = false
        load()
    }
}

/// 링크 노트 · 상세 — 시안 ④ 프레임.
struct LinkDetailView: View {

    // MARK: - Property

    @State private var viewModel: LinkDetailViewModel
    @State private var reminder: LinkReminderViewModel
    @State private var isDeleteConfirmPresented = false
    @State private var isSummaryDeleteConfirmPresented = false
    @State private var isSummaryReplaceConfirmPresented = false

    @Environment(\.openURL) private var openURL
    @Environment(\.dismiss) private var dismiss

    // MARK: - Function

    init(linkID: UUID, useCases: GalpiUseCases) {
        _viewModel = State(initialValue: LinkDetailViewModel(linkID: linkID, useCases: useCases))
        _reminder = State(initialValue: LinkReminderViewModel(useCases: useCases))
    }

    // MARK: - Body

    var body: some View {
        ScrollView {
            if let link = viewModel.link {
                VStack(alignment: .leading, spacing: 18) {
                    GalpiThumbnail(
                        imageData: link.thumbnailData,
                        symbol: link.glyphSymbol,
                        cornerRadius: 20,
                        glyphSize: 46,
                        pastel: link.pastel
                    )
                    .frame(height: 182)

                    heading(link)
                    summarySection(link)
                    memoSection(link)
                }
                .padding(.horizontal, 16)
                .padding(.top, 6)
                .padding(.bottom, 24)
            } else {
                // 삭제된 갈피 id 로 딥링크(`galpi://link/{uuid}`)가 들어오면 여기로 떨어진다.
                // 백지 대신 안내를 깔고, 반응 없는 툴바·하단 바는 아래에서 함께 내린다.
                GalpiEmptyState(
                    symbol: "bookmark.slash",
                    title: "갈피를 찾을 수 없어요",
                    message: "이미 삭제됐거나 열 수 없는 갈피예요. 이전 화면으로 돌아가 주세요."
                )
                .padding(.horizontal, 16)
                .padding(.top, 6)
            }
        }
        .scrollIndicators(.hidden)
        .background(GalpiColor.background)
        .navigationTitle("링크 노트")
        .toolbarTitleDisplayMode(.inline)
        .toolbar { toolbarActions }
        .safeAreaBar(edge: .bottom) { bottomBar }
        // 시안 ④ 는 하단이 '원문 열기' 버튼이라 탭 바가 없다.
        .toolbar(.hidden, for: .tabBar)
        .linkReminderPresentation(reminder)
        .onAppear { viewModel.load() }
        .task { await viewModel.backfillIfNeeded() }
        .confirmationDialog(
            "이 갈피를 삭제할까요?",
            isPresented: $isDeleteConfirmPresented,
            titleVisibility: .visible
        ) {
            Button("삭제", role: .destructive) {
                viewModel.delete()
                dismiss()
            }
            Button("취소", role: .cancel) {}
        }
        .confirmationDialog(
            "요약을 삭제할까요?",
            isPresented: $isSummaryDeleteConfirmPresented,
            titleVisibility: .visible
        ) {
            Button("요약 삭제", role: .destructive) { viewModel.deleteSummary() }
            Button("취소", role: .cancel) {}
        }
        .confirmationDialog(
            "내 요약을 AI 요약으로 바꿀까요?",
            isPresented: $isSummaryReplaceConfirmPresented,
            titleVisibility: .visible
        ) {
            Button("AI 요약으로 바꾸기", role: .destructive) {
                Task { await viewModel.summarize() }
            }
            Button("취소", role: .cancel) {}
        } message: {
            Text("직접 쓴 요약은 사라져요.")
        }
        .alert(
            "요약을 저장하지 못했어요",
            isPresented: Binding(
                get: { viewModel.summaryFailure != nil },
                set: { if !$0 { viewModel.summaryFailure = nil } }
            )
        ) {
            Button("확인", role: .cancel) {}
        } message: {
            Text(viewModel.summaryFailure ?? "")
        }
    }

    // MARK: - 제목·출처

    private func heading(_ link: Link) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            Text(LinkFormat.title(link))
                .galpiFont(21, .bold, relativeTo: .title2)
                .kerning(-0.4)
                .foregroundStyle(GalpiColor.text)
                .fixedSize(horizontal: false, vertical: true)
                .accessibilityLabel(link.displayTitle)

            HStack(spacing: 8) {
                // 읽었으면 그리지 않는다 — 자리는 `HStack` 이 거둔다.
                if link.isUnread {
                    Image(systemName: "bookmark.fill")
                        .galpiFont(12, .semibold)
                        .foregroundStyle(GalpiColor.main)
                        .accessibilityLabel("안 읽음")
                }
                // '약 N분'까지 붙어 길어지면 감긴다 — 말줄임하지 않는다.
                Text(
                    "\(LinkFormat.wrappable(host: LinkFormat.host(link))) · "
                        + "\(LinkFormat.relativeDay(link.createdAt)) 저장"
                        + (LinkFormat.readingTime(link).map { " · \($0)" } ?? "")
                )
                    .galpiFont(12, .medium)
                    .foregroundStyle(GalpiColor.textSecondary)
                    .fixedSize(horizontal: false, vertical: true)
                    .accessibilityLabel(
                        "\(LinkFormat.host(link)) · \(LinkFormat.relativeDay(link.createdAt)) 저장"
                            + LinkFormat.spokenReadingTime(link)
                    )
            }
        }
    }

    // MARK: - 요약

    /// 요약 카드 — 읽기·편집·생성 중·없음 네 상태. 없을 때도 카드를 남겨 직접 쓰기를 준다.
    @ViewBuilder
    private func summarySection(_ link: Link) -> some View {
        VStack(alignment: .leading, spacing: 10) {
            if viewModel.isEditingSummary {
                summaryHeader(link)
                summaryEditor
            } else if viewModel.isSummarizing {
                HStack(spacing: 10) {
                    ProgressView()
                    Text("요약하는 중…")
                        .galpiFont(12, .semibold)
                        .foregroundStyle(GalpiColor.main)
                }
                .frame(minHeight: 44)
                .accessibilityElement(children: .combine)
            } else if let summary = link.summary {
                HStack(spacing: 6) {
                    summaryHeader(link)
                    Spacer(minLength: 0)
                    summaryMenu(link)
                }

                Text(summary)
                    .galpiFont(13, .medium)
                    .lineSpacing(13 * 0.55)
                    .foregroundStyle(GalpiColor.text)
                    .fixedSize(horizontal: false, vertical: true)
            } else {
                emptySummaryRow(link)
            }

            if !viewModel.isEditingSummary, link.summary != nil, !viewModel.tagNames.isEmpty {
                // 태그가 많으면 한 줄로는 넘친다 — 저장 시트와 같은 흐름 배치를 쓴다.
                GalpiFlowLayout(spacing: 7, lineSpacing: 7) {
                    ForEach(viewModel.tagNames, id: \.self) { name in
                        // 반투명 `aiBox` 안이라 선택 채움(`tint`)을 쓰면 반투명이 겹친다.
                        GalpiChip("#\(name)")
                    }
                }
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(14)
        .background(GalpiColor.aiBox, in: .rect(cornerRadius: GalpiRadius.card))
    }

    private func summaryHeader(_ link: Link) -> some View {
        // 반짝이는 AI 가 쓴 요약을 읽고 있을 때만 — 편집 중·직접 쓴 요약·빈 카드는 글 아이콘이다.
        let isAISummary = !viewModel.isEditingSummary
            && link.summary != nil && !link.isSummaryWrittenByUser
        return HStack(spacing: 5) {
            Image(systemName: isAISummary ? "sparkles" : "text.alignleft")
                .font(.system(size: 13, weight: .semibold))
                .accessibilityHidden(true)
            Text(viewModel.isEditingSummary ? "내 요약" : viewModel.summaryLabel)
                .galpiFont(13, .semibold)
        }
        .foregroundStyle(GalpiColor.main)
        .accessibilityAddTraits(.isHeader)
    }

    /// 요약이 없을 때 — AI 를 쓸 수 있으면 만들기와 직접 쓰기, 못 쓰면 직접 쓰기만.
    /// 좁은 화면에서 머리와 버튼이 한 줄에 안 들어가면 버튼을 아랫줄로 내린다.
    private func emptySummaryRow(_ link: Link) -> some View {
        ViewThatFits(in: .horizontal) {
            HStack(spacing: 6) {
                summaryHeader(link)
                Spacer(minLength: 8)
                emptySummaryActions
            }
            VStack(alignment: .leading, spacing: 4) {
                summaryHeader(link)
                emptySummaryActions
            }
        }
    }

    private var emptySummaryActions: some View {
        HStack(spacing: 4) {
            if viewModel.canSummarize {
                summaryActionButton("만들기", hint: "AI 로 요약을 만들어요") {
                    Task { await viewModel.summarize() }
                }
            }
            summaryActionButton("직접 쓰기", hint: "이 링크가 무슨 내용인지 직접 적어요") {
                viewModel.beginEditingSummary()
            }
        }
    }

    /// 요약 카드 안의 글자 버튼. 글자는 작아도 누르는 자리는 44pt 를 지킨다.
    private func summaryActionButton(
        _ title: String,
        hint: String,
        action: @escaping () -> Void
    ) -> some View {
        Button(action: action) {
            Text(title)
                .galpiFont(12, .semibold)
                .foregroundStyle(GalpiColor.main)
                .padding(.horizontal, 10)
                .frame(minWidth: 44, minHeight: 44)
                .contentShape(.rect)
        }
        .buttonStyle(.galpiPressable)
        .accessibilityHint(hint)
    }

    private func summaryMenu(_ link: Link) -> some View {
        Menu {
            Button {
                viewModel.beginEditingSummary()
            } label: {
                Label("요약 편집", systemImage: "pencil")
            }

            if viewModel.canSummarize {
                Button {
                    if link.isSummaryWrittenByUser {
                        isSummaryReplaceConfirmPresented = true
                    } else {
                        Task { await viewModel.summarize() }
                    }
                } label: {
                    Label("다시 요약", systemImage: "arrow.clockwise")
                }
            }

            Divider()

            // 루트 `.tint` 가 `role: .destructive` 의 빨강을 덮어 색을 명시한다(툴바 삭제와 같다).
            Button(role: .destructive) {
                isSummaryDeleteConfirmPresented = true
            } label: {
                Label("요약 삭제", systemImage: "trash")
            }
            .linkSwipeTint(.destructive)
        } label: {
            Image(systemName: "ellipsis")
                .font(.system(size: 15, weight: .semibold))
                .foregroundStyle(GalpiColor.main)
                .frame(width: 44, height: 44)
                .contentShape(.rect)
        }
        .accessibilityLabel("요약 더보기")
    }

    /// 요약 편집 — 메모 편집과 같은 이유로 `TextEditor` 높이를 명시한다.
    private var summaryEditor: some View {
        VStack(alignment: .leading, spacing: 8) {
            TextEditor(text: $viewModel.summaryDraft)
                .galpiFont(13, .medium)
                .scrollContentBackground(.hidden)
                .padding(8)
                .frame(height: Constants.editingMemoHeight)
                .background(GalpiColor.surface, in: .rect(cornerRadius: 12))
                .accessibilityLabel("요약")

            HStack(spacing: 4) {
                Spacer(minLength: 0)
                summaryActionButton("취소", hint: "고친 내용을 버려요") {
                    viewModel.cancelEditingSummary()
                }
                summaryActionButton("저장", hint: "내 요약으로 저장해요") {
                    viewModel.saveSummary()
                }
            }
        }
    }

    // MARK: - 메모

    private func memoSection(_ link: Link) -> some View {
        VStack(alignment: .leading, spacing: 10) {
            // 편집/저장은 상단 툴바(`toolbarActions`)로 옮겼다 — 섹션 헤더는 레이블만 남긴다.
            Text("메모")
                .galpiFont(15, .bold)
                .foregroundStyle(GalpiColor.text)

            Group {
                if viewModel.isEditingMemo {
                    // `TextEditor` 는 세로 `ScrollView` 안에서 제안 높이를 받지 못해 스스로
                    // 크기를 못 정한다 — 편집 중에만 높이를 명시하고, 그대신 읽기보다 넉넉히 준다.
                    TextEditor(text: $viewModel.memoDraft)
                        .galpiFont(13, .medium)
                        .scrollContentBackground(.hidden)
                        .frame(height: Constants.editingMemoHeight)
                } else {
                    // 고정 높이면 긴 메모가 잘린다. 최소 높이만 잡고 길면 늘어나게 둔다.
                    Text(link.memo ?? "이 갈피에 남길 메모를 적어보세요.")
                        .galpiFont(13, .medium)
                        // 값과 안내를 색으로 가른다 — 플레이스홀더만 보조색이다.
                        .foregroundStyle(
                            link.memo == nil ? GalpiColor.textSecondary : GalpiColor.text
                        )
                        .fixedSize(horizontal: false, vertical: true)
                        .frame(
                            maxWidth: .infinity,
                            minHeight: Constants.memoMinHeight,
                            alignment: .topLeading
                        )
                }
            }
            .padding(14)
            .background(GalpiColor.surface, in: .rect(cornerRadius: 16))
        }
    }

    // MARK: - 하단 바

    @ViewBuilder
    private var bottomBar: some View {
        if viewModel.link != nil {
            GalpiPrimaryButton("원문 열기", symbol: "arrow.up.right") {
                viewModel.openOriginal(using: openURL)
            }
            .padding(.horizontal, 16)
            .padding(.vertical, 10)
        }
    }

    @ToolbarContentBuilder
    private var toolbarActions: some ToolbarContent {
        // 즐겨찾기·삭제·공유·메모 편집이 전부 `guard let link` 에 걸려 no-op 이 되므로,
        // 갈피를 못 찾았을 때는 눌리지 않는 버튼을 남기지 않고 통째로 내린다.
        if viewModel.link != nil {
            ToolbarItem(placement: .topBarTrailing) {
                let isFavorite = viewModel.link?.isFavorite == true
                Button {
                    viewModel.toggleFavorite()
                } label: {
                    Image(systemName: isFavorite ? "star.fill" : "star")
                }
                // 시스템 `.orange` 는 흰 배경 위 2.20:1 로 본문 기준(4.5:1)에 못 미친다 —
                // 디자인 시스템이 대비를 맞춰 둔 노란색 전경(#8D6600, 5.21:1)을 쓴다.
                .tint(isFavorite ? GalpiPastel.yellow.foreground : GalpiColor.text)
                .accessibilityLabel(isFavorite ? "즐겨찾기 해제" : "즐겨찾기")
            }

            ToolbarItem(placement: .topBarTrailing) {
                // 나머지 액션은 더보기 메뉴로 접는다 — 유리 캡슐이 타이틀을 밀어내지 않게.
                Menu {
                    Button {
                        if viewModel.isEditingMemo {
                            viewModel.saveMemo()
                        } else {
                            viewModel.isEditingMemo = true
                        }
                    } label: {
                        Label(
                            viewModel.isEditingMemo ? "메모 저장" : "메모 편집",
                            systemImage: viewModel.isEditingMemo ? "checkmark" : "pencil"
                        )
                    }

                    if let link = viewModel.link, let url = link.url {
                        ShareLink(item: url, preview: SharePreview(link.displayTitle)) {
                            Label("공유", systemImage: "square.and.arrow.up")
                        }
                    }

                    if let link = viewModel.link {
                        LinkReminderMenu(link: link, viewModel: reminder)
                    }

                    Divider()

                    // 다중 선택 툴바와 같은 이유로 색을 명시한다 — 루트 `.tint(GalpiColor.main)` 이
                    // 환경을 타고 내려와 `role: .destructive` 의 빨강까지 덮는다.
                    Button(role: .destructive) {
                        isDeleteConfirmPresented = true
                    } label: {
                        Label("삭제", systemImage: "trash")
                    }
                    .linkSwipeTint(.destructive)
                } label: {
                    Image(systemName: "ellipsis")
                }
                .tint(GalpiColor.text)
                .accessibilityLabel("더보기")
            }
        }
    }
}

#if DEBUG
#Preview("갈피 없음") {
    NavigationStack {
        LinkDetailView(linkID: UUID(), useCases: .empty())
    }
}
#endif
