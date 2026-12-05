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

    var canSummarize: Bool {
        link?.summary == nil && useCases.summaryService.isAvailable && !isSummarizing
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
        useCases.repository.delete(link)
        try? useCases.repository.save()
    }

    func summarize() async {
        guard !isSummarizing else { return }
        isSummarizing = true
        await useCases.enrichLink.execute(linkID: linkID, includeSummary: true)
        isSummarizing = false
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
    @State private var isDeleteConfirmPresented = false

    @Environment(\.openURL) private var openURL
    @Environment(\.dismiss) private var dismiss

    // MARK: - Function

    init(linkID: UUID, useCases: GalpiUseCases) {
        _viewModel = State(initialValue: LinkDetailViewModel(linkID: linkID, useCases: useCases))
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
                Text(
                    "\(LinkFormat.wrappable(host: LinkFormat.host(link))) · "
                        + "\(LinkFormat.relativeDay(link.createdAt)) 저장"
                )
                    .galpiFont(12, .medium)
                    .foregroundStyle(GalpiColor.textSecondary)
                    .accessibilityLabel(
                        "\(LinkFormat.host(link)) · \(LinkFormat.relativeDay(link.createdAt)) 저장"
                    )
            }
        }
    }

    // MARK: - AI 요약

    @ViewBuilder
    private func summarySection(_ link: Link) -> some View {
        if let summary = link.summary {
            VStack(alignment: .leading, spacing: 10) {
                summaryHeader

                Text(summary)
                    .galpiFont(13, .medium)
                    .lineSpacing(13 * 0.55)
                    .foregroundStyle(GalpiColor.text)
                    .fixedSize(horizontal: false, vertical: true)

                if !viewModel.tagNames.isEmpty {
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
        } else if viewModel.isSummarizing {
            HStack(spacing: 10) {
                ProgressView()
                Text("요약하는 중…")
                    .galpiFont(12, .semibold)
                    .foregroundStyle(GalpiColor.main)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(14)
            .background(GalpiColor.aiBox, in: .rect(cornerRadius: GalpiRadius.card))
        } else if viewModel.canSummarize {
            Button { Task { await viewModel.summarize() } } label: {
                HStack(spacing: 6) {
                    summaryHeader
                    Spacer()
                    Text("만들기")
                        .galpiFont(12, .semibold)
                        .foregroundStyle(GalpiColor.main)
                }
                .padding(14)
                .background(GalpiColor.aiBox, in: .rect(cornerRadius: GalpiRadius.card))
            }
            .buttonStyle(.galpiPressable)
        }
    }

    private var summaryHeader: some View {
        HStack(spacing: 5) {
            Image(systemName: "sparkles")
                .font(.system(size: 13, weight: .semibold))
            Text("AI 요약")
                .galpiFont(13, .semibold)
        }
        .foregroundStyle(GalpiColor.main)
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
