//
//  SaveLinkSheet.swift
//  LinkBoxPresentation
//
//  Created by euijjang97 on 9/1/26.
//

import GalpiDesignSystem
import GalpiKit
import SwiftUI

@MainActor
@Observable
public final class SaveLinkViewModel {

    // MARK: - Property

    private let useCases: GalpiUseCases

    public let urlString: String

    private(set) var title = ""
    private(set) var thumbnailData: Data?
    private(set) var folders: [Folder] = []
    private(set) var suggestedTags: [String] = []
    /// AI 요약·추천 태그를 받는 중. 요약 칸은 진행 상태로, 태그 머리는 작은 스피너로 보인다.
    private(set) var isSummarizing = false
    private(set) var duplicateLinkID: UUID?

    /// 폴더 생성 폼이 카드 안에 열려 있는지. 본문 분기·끌어 닫기 차단이 같은 값을 본다.
    private(set) var isCreatingFolder = false
    /// 폴더 생성이 거절된 사유. `nil` 이 아니면 폼 안에 인라인으로 붙는다.
    private(set) var folderCreateFailure: String?
    /// 갈피 저장이 거절된 사유. `nil` 이 아니면 저장 버튼 위에 인라인으로 붙는다.
    private(set) var saveFailure: String?

    var selectedFolderID: UUID?
    var selectedTags: Set<String> = []
    var memo = ""

    /// 요약 칸의 내용. AI 초안이 오면 채우고, 사용자가 고치면 그대로 사용자 요약이 된다.
    var summaryDraft = ""

    var draftFolderName = ""
    var draftFolderPalette: FolderPalette = .blue
    var draftFolderIconName = "folder"

    /// 시트에서 이미 받아 둔 요약. 저장 시점에 링크로 옮겨 같은 URL 을 두 번 요약하지 않는다.
    private(set) var preparedSummary: LinkSummary?

    /// Safari 공유가 넘긴 렌더된 페이지 내용. 있으면 요약이 원문을 다시 받지 않는다.
    private let page: LinkPageContent?

    // MARK: - Function

    public init(urlString: String, page: LinkPageContent? = nil, useCases: GalpiUseCases) {
        self.urlString = urlString
        self.page = page
        self.useCases = useCases
        self.selectedFolderID = useCases.settings.defaultFolderID
    }

    var host: String {
        guard var host = URL(string: urlString)?.host() else { return urlString }
        if host.hasPrefix("www.") { host.removeFirst(4) }
        return host
    }

    var displayTitle: String { title.isEmpty ? LinkFormat.wrappable(host: host) : title }

    /// `displayTitle` 의 VoiceOver 용 — 폭 없는 공백 없이 원래 제목 또는 호스트.
    var spokenTitle: String { title.isEmpty ? host : title }

    /// AI 초안과 다르게 고쳤는지. 고친 순간부터 사용자 요약이다 — 다 지워도 마찬가지다.
    var isSummaryEditedByUser: Bool {
        trimmedSummaryDraft != (preparedSummary?.summary ?? "")
    }

    /// 요약 칸 머리 문구. AI 초안 그대로면 "AI 요약", 고쳤으면 "내 요약", 초안이 없으면 직접 쓰기.
    var summaryLabel: String {
        if isSummaryEditedByUser { return "내 요약" }
        return preparedSummary == nil ? "요약 직접 쓰기" : "AI 요약"
    }

    private var trimmedSummaryDraft: String {
        summaryDraft.trimmingCharacters(in: .whitespacesAndNewlines)
    }

    var selectedFolderName: String {
        folders.first { $0.id == selectedFolderID }?.name ?? Folder.unfiledName
    }

    var selectedFolderPastel: GalpiPastel {
        folders.first { $0.id == selectedFolderID }.map(\.pastel) ?? .green
    }

    var selectedFolderIcon: String {
        folders.first { $0.id == selectedFolderID }?.iconName ?? "tray.fill"
    }

    /// 시트를 여는 즉시 부른다. 저장은 이걸 기다리지 않는다.
    func prepare() async {
        folders = (try? useCases.repository.folders()) ?? []
        duplicateLinkID = NormalizedURL.canonical(urlString)
            .flatMap { try? useCases.repository.link(urlString: $0) }?.id

        // 이미 자주 쓰는 태그를 먼저 깔아두고, AI 추천이 오면 앞에 끼워 넣는다.
        suggestedTags = ((try? useCases.repository.tags()) ?? [])
            .sorted { $0.linkCount > $1.linkCount }
            .prefix(4)
            .map(\.name)

        guard let url = URL(string: urlString) else { return }

        if let metadata = try? await useCases.metadataService.fetch(for: url) {
            title = metadata.title ?? ""
            thumbnailData = metadata.thumbnailData
        }
        if title.isEmpty, let pageTitle = page?.title { title = pageTitle }

        guard useCases.settings.isAIOrganizeEnabled, useCases.summaryService.isAvailable else {
            return
        }
        isSummarizing = true
        let generated = await useCases.summaryService.summarize(url: url, title: title, page: page)
        isSummarizing = false

        guard let generated else { return }
        preparedSummary = generated
        // 생성 중에는 요약 칸이 진행 상태라 입력이 없다 — 덮어써도 사용자 글이 사라지지 않는다.
        summaryDraft = generated.summary
        let merged = generated.tagNames + suggestedTags.filter { !generated.tagNames.contains($0) }
        suggestedTags = Array(merged.prefix(5))
        selectedTags.formUnion(generated.tagNames)
    }

    /// 저장하고 곧바로 시트를 닫는다. 제목·썸네일·요약 채우기는 뒤에서 마저 돈다.
    ///
    /// 거절되면 `nil` 을 돌려주고 사유를 `saveFailure` 에 남긴다 — 호출부는 시트를 닫지
    /// 않는다. 실패를 삼키고 닫으면 사용자는 저장된 줄 알고, 공유 확장은 그대로 사라져
    /// 다시 확인할 길도 없다(`commitFolderCreation()` 과 같은 판단).
    @discardableResult
    func save() -> SaveLinkOutcome? {
        saveFailure = nil
        let trimmedMemo = memo.trimmingCharacters(in: .whitespacesAndNewlines)
        let outcome: SaveLinkOutcome
        do {
            outcome = try useCases.saveLink.execute(
                urlString: urlString,
                folderID: selectedFolderID,
                tagNames: Array(selectedTags),
                memo: trimmedMemo.isEmpty ? nil : trimmedMemo
            )
        } catch {
            saveFailure = FolderFailureMessage.text(for: error)
            return nil
        }

        if case .saved(let id) = outcome {
            applyPreparedValues(to: id)
            let includeSummary = useCases.settings.isAIOrganizeEnabled
            Task { await useCases.enrichLink.execute(linkID: id, includeSummary: includeSummary) }
        }
        return outcome
    }

    /// 시트가 이미 받아 둔 제목·썸네일·요약을 저장되는 링크에 바로 얹는다.
    ///
    /// 안 얹으면 뒤이어 도는 `EnrichLinkUseCase` 가 `summary == nil` 가드를 통과해 **같은 URL 을
    /// 한 번 더** 받아 요약한다(저장 1회당 모델·네트워크 2회). 여기서 채워 두면 그 가드가 바로
    /// 끝나고, 공유 확장처럼 뒤 작업이 끊기는 환경에서도 제목·썸네일이 남는다.
    /// 시트가 아직 값을 못 받았으면 아무것도 안 하고, 채우기는 enrich 가 그대로 맡는다.
    ///
    /// 사용자가 쓰거나 고친 요약은 사용자 요약으로 표시해 enrich 가 덮어쓰지 않게 한다.
    /// AI 초안을 다 지웠으면 요약 없이 사용자 몫으로 남긴다 — 지운 걸 AI 가 다시 채우지 않는다.
    private func applyPreparedValues(to linkID: UUID) {
        guard let link = try? useCases.repository.link(id: linkID) else { return }

        if link.title.isEmpty, !title.isEmpty { link.title = title }
        if link.thumbnailData == nil { link.thumbnailData = thumbnailData }
        // Safari 공유가 넘긴 본문이 있으면 읽기 시간도 여기서 잰다 — 원문을 다시 받지 않는다.
        if link.readingMinutes == nil, let minutes = page.flatMap(ReadingTime.minutes(for:)) {
            link.readingMinutes = minutes
        }
        if isSummaryEditedByUser {
            link.summary = trimmedSummaryDraft.isEmpty ? nil : trimmedSummaryDraft
            link.isSummaryWrittenByUser = true
        } else if link.summary == nil, let preparedSummary {
            link.summary = preparedSummary.summary
        }
        try? useCases.repository.save()
    }

    func beginFolderCreation() {
        draftFolderName = ""
        draftFolderPalette = .blue
        draftFolderIconName = "folder"
        folderCreateFailure = nil
        isCreatingFolder = true
    }

    func cancelFolderCreation() {
        draftFolderName = ""
        folderCreateFailure = nil
        isCreatingFolder = false
    }

    /// 만들고 곧바로 그 폴더를 고른 상태로 둔다.
    ///
    /// 실패하면 폼을 닫지 않는다 — 공유 확장은 곧 사라지는 프로세스라 조용히 닫히면
    /// 사용자는 폴더가 만들어진 줄 안다. 사유를 폼 안에 남기고 입력도 그대로 둔다.
    func commitFolderCreation() {
        folderCreateFailure = nil
        do {
            let folderID = try useCases.manageFolder.create(
                name: draftFolderName,
                color: draftFolderPalette,
                iconName: draftFolderIconName
            )
            // `prepare()` 와 같은 조회 — 외부에서 끌어올 것이 없다.
            folders = (try? useCases.repository.folders()) ?? folders
            selectedFolderID = folderID
            isCreatingFolder = false
        } catch {
            folderCreateFailure = FolderFailureMessage.text(for: error)
        }
    }

    func toggle(_ tag: String) {
        if selectedTags.contains(tag) {
            selectedTags.remove(tag)
        } else {
            selectedTags.insert(tag)
        }
    }
}

/// 저장 카드 · 공유 시트 — 시안 ⑤ 프레임.
///
/// 앱 안(클립보드에서 저장)과 공유 확장이 같은 화면을 쓰도록 `public` 으로 연다.
public struct SaveLinkSheet: View {

    // MARK: - Property

    @State private var viewModel: SaveLinkViewModel
    @State private var sheetHeight: CGFloat = 430
    /// 저장에 성공할 때마다 오른다 — 성공 햅틱의 트리거.
    @State private var savedTick = 0
    @Environment(\.dismiss) private var dismiss
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize

    private let onFinish: (SaveLinkOutcome?) -> Void
    /// 중복일 때 '기존 갈피 열기'를 줄지. 공유 확장은 앱을 열 수 없어(`extensionContext.open`
    /// 은 위젯 전용) 안내와 닫기만 둔다.
    private let opensExistingLink: Bool

    // MARK: - Function

    public init(
        urlString: String,
        page: LinkPageContent? = nil,
        useCases: GalpiUseCases,
        opensExistingLink: Bool = true,
        onFinish: @escaping (SaveLinkOutcome?) -> Void = { _ in }
    ) {
        _viewModel = State(
            initialValue: SaveLinkViewModel(urlString: urlString, page: page, useCases: useCases)
        )
        self.opensExistingLink = opensExistingLink
        self.onFinish = onFinish
    }

    // MARK: - Body

    public var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 20) {
                // 폴더 생성은 시트를 더 쌓지 않고 카드 안 콘텐츠를 갈아 끼운다 — 부분 높이
                // 시트 위에 또 시트를 올리면 확장 컨테이너에서 어떻게 그려질지 알 수 없다.
                if viewModel.isCreatingFolder {
                    folderForm
                } else {
                    header
                    linkRow
                    saveFields
                }
            }
            .padding(.horizontal, 20)
            .padding(.top, 24)
            .padding(.bottom, 26)
            .onGeometryChange(for: CGFloat.self) { $0.size.height } action: { sheetHeight = $0 }
        }
        .scrollBounceBehavior(.basedOnSize)
        // 메모 키보드가 올라온 뒤에도 시트를 끌어 닫을 수 있게 — 시트 높이가 콘텐츠에
        // 묶여 있어 키보드가 가린 자리를 스크롤로 되찾을 수 없다.
        .scrollDismissesKeyboard(.immediately)
        // 폴더 이름을 쓰는 중에 끌어 내리면 저장하려던 링크까지 사라진다.
        .interactiveDismissDisabled(viewModel.isCreatingFolder)
        .presentationDetents([.height(sheetHeight)])
        .presentationDragIndicator(.visible)
        .presentationCornerRadius(38)
        .presentationBackground(GalpiColor.surface)
        .task { await viewModel.prepare() }
        // 시트가 바로 닫혀 화면으로는 확인할 틈이 없다. '동작 줄이기'와 무관하게 남는 신호다.
        .sensoryFeedback(.success, trigger: savedTick)
    }

    /// 저장에 필요한 입력 묶음. 중복이면 저장할 게 없다 — 폴더·태그·메모를 고르게 두면
    /// 눌러도 사라지는 입력이 된다(`SaveLinkOutcome.duplicate` 는 "기존 링크로 안내"가 계약).
    @ViewBuilder
    private var saveFields: some View {
        if let duplicateID = viewModel.duplicateLinkID {
            duplicateNotice
            GalpiPrimaryButton(opensExistingLink ? "기존 갈피 열기" : "닫기") {
                onFinish(.duplicate(id: duplicateID))
                dismiss()
            }
            .padding(.top, 4)
        } else {
            summaryField
            folderRow
            tagSection
            memoField
            if let saveFailure = viewModel.saveFailure {
                FolderFailureNotice(message: saveFailure)
            }
            GalpiPrimaryButton("저장하기") {
                // 거절되면 시트를 닫지 않는다 — 사유가 버튼 위에 남고 입력도 그대로다.
                guard let outcome = viewModel.save() else { return }
                if case .saved = outcome { savedTick += 1 }
                onFinish(outcome)
                dismiss()
            }
            .padding(.top, 4)
        }
    }

    /// 카드 안에서 바로 폴더를 만드는 자리. `dismiss` 를 넘기지 않는다 —
    /// 여기서 시트를 닫으면 공유 확장이 통째로 끝나고 저장하려던 링크가 날아간다.
    private var folderForm: some View {
        InlineFolderForm(
            name: $viewModel.draftFolderName,
            palette: $viewModel.draftFolderPalette,
            iconName: $viewModel.draftFolderIconName,
            failureMessage: viewModel.folderCreateFailure,
            onCancel: { viewModel.cancelFolderCreation() },
            onCreate: { viewModel.commitFolderCreation() }
        )
    }

    private var header: some View {
        HStack(spacing: 8) {
            Image(systemName: "bookmark.fill")
                .font(.system(size: 16, weight: .semibold))
                .foregroundStyle(GalpiColor.main)
            Text("갈피에 저장")
                .galpiFont(18, .bold, relativeTo: .headline)
                .foregroundStyle(GalpiColor.text)
        }
    }

    private var linkRow: some View {
        HStack(spacing: 12) {
            GalpiThumbnail(
                imageData: viewModel.thumbnailData,
                symbol: "link",
                cornerRadius: 14,
                glyphSize: 20,
                pastel: viewModel.selectedFolderPastel
            )
            .frame(width: 44, height: 44)

            VStack(alignment: .leading, spacing: 4) {
                Text(viewModel.displayTitle)
                    .galpiFont(14, .semibold)
                    .foregroundStyle(GalpiColor.text)
                    .accessibilityLabel(viewModel.spokenTitle)
                Text(LinkFormat.wrappable(host: viewModel.host))
                    .galpiFont(12, .medium)
                    .foregroundStyle(GalpiColor.textSecondary)
                    .accessibilityLabel(viewModel.host)
            }
            Spacer(minLength: 0)
        }
        .padding(10)
        .background(GalpiColor.background, in: .rect(cornerRadius: 16))
    }

    /// 중복이라 저장 대신 안내를 하는 이유 — 버튼 라벨만으로는 왜 입력란이 없는지 모른다.
    private var duplicateNotice: some View {
        HStack(spacing: 7) {
            Image(systemName: "checkmark.circle.fill")
                .font(.system(size: 13, weight: .semibold))
            Text(
                opensExistingLink
                    ? "이미 꽂아둔 갈피예요. 메모·폴더는 기존 갈피에서 고칠 수 있어요."
                    : "이미 꽂아둔 갈피예요. 메모·폴더는 갈피 앱에서 고칠 수 있어요."
            )
                .galpiFont(12, .medium)
                .fixedSize(horizontal: false, vertical: true)
            Spacer(minLength: 0)
        }
        .foregroundStyle(GalpiColor.main)
        .padding(12)
        .background(GalpiColor.aiBox, in: .rect(cornerRadius: 16))
    }

    /// 이 링크가 무슨 내용인지 — AI 초안을 고치거나 직접 쓴다. 메모(내 생각)와 칸을 나눈다.
    ///
    /// 여러 줄 입력이라 글이 길면 칸과 시트가 함께 늘어난다(시트 높이는 콘텐츠를 따른다).
    @ViewBuilder
    private var summaryField: some View {
        if viewModel.isSummarizing {
            HStack(spacing: 10) {
                ProgressView()
                Text("요약하는 중…")
                    .galpiFont(13, .semibold)
                    .foregroundStyle(GalpiColor.main)
                    .fixedSize(horizontal: false, vertical: true)
                Spacer(minLength: 0)
            }
            .padding(12)
            .frame(minHeight: 44)
            .background(GalpiColor.aiBox, in: .rect(cornerRadius: 16))
            .accessibilityElement(children: .combine)
        } else {
            let isAIDraft = viewModel.preparedSummary != nil && !viewModel.isSummaryEditedByUser
            VStack(alignment: .leading, spacing: 9) {
                HStack(spacing: 5) {
                    Image(systemName: isAIDraft ? "sparkles" : "text.alignleft")
                        .font(.system(size: 12, weight: .semibold))
                        .accessibilityHidden(true)
                    Text(viewModel.summaryLabel)
                        .galpiFont(13, .semibold)
                }
                .foregroundStyle(isAIDraft ? GalpiColor.main : GalpiColor.textSecondary)

                TextField(
                    "이 링크가 무슨 내용인지 적어두세요 (선택)",
                    text: $viewModel.summaryDraft,
                    axis: .vertical
                )
                    .galpiFont(14, .medium)
                    .foregroundStyle(GalpiColor.text)
                    .padding(12)
                    .frame(minHeight: 44)
                    .background(
                        isAIDraft ? GalpiColor.aiBox : GalpiColor.background,
                        in: .rect(cornerRadius: 16)
                    )
                    .accessibilityLabel(viewModel.summaryLabel)
            }
        }
    }

    /// 저장하는 순간 남기는 한 줄 메모. 긴 메모는 상세 화면의 메모 편집이 받는다.
    private var memoField: some View {
        VStack(alignment: .leading, spacing: 9) {
            Text("메모")
                .galpiFont(13, .semibold)
                .foregroundStyle(GalpiColor.textSecondary)

            TextField("내 생각이나 저장한 이유를 남겨두세요", text: $viewModel.memo)
                .galpiFont(14, .medium)
                .foregroundStyle(GalpiColor.text)
                .submitLabel(.done)
                .padding(12)
                // 큰 글자에서 입력란이 글자를 자르지 않게 높이는 최소값만 잡는다.
                .frame(minHeight: 44)
                .background(GalpiColor.background, in: .rect(cornerRadius: 16))
        }
    }

    private var folderRow: some View {
        Menu {
            Button(Folder.unfiledName) { viewModel.selectedFolderID = nil }
            ForEach(viewModel.folders) { folder in
                Button(folder.name) { viewModel.selectedFolderID = folder.id }
            }
            Divider()
            Button {
                viewModel.beginFolderCreation()
            } label: {
                Label("새 폴더", systemImage: "folder.badge.plus")
            }
        } label: {
            Group {
                // 접근성 글자 크기에서는 한 줄에 다 넣으면 '미분/류'처럼 단어 가운데서 감긴다.
                // 배지·셰브론을 윗줄에 두고 라벨과 선택 값에 행 폭을 다 준다.
                if dynamicTypeSize.isAccessibilitySize {
                    VStack(alignment: .leading, spacing: 8) {
                        HStack {
                            folderBadge
                            Spacer(minLength: 0)
                            folderChevron
                        }
                        folderLabel
                        folderValue
                    }
                    .frame(maxWidth: .infinity, alignment: .leading)
                } else {
                    HStack(spacing: 12) {
                        folderBadge
                        folderLabel
                        Spacer()
                        folderValue
                        folderChevron
                    }
                }
            }
            .padding(.horizontal, 12)
            // 고정 높이는 하한으로만 쓴다 — 상한이면 큰 글자에서 라벨이 눌린다.
            .padding(.vertical, 11)
            .frame(minHeight: 52)
            .background(GalpiColor.background, in: .rect(cornerRadius: 16))
        }
        .accessibilityLabel("저장 폴더 \(viewModel.selectedFolderName)")
    }

    private var folderBadge: some View {
        GalpiIconBadge(
            symbol: viewModel.selectedFolderIcon,
            pastel: viewModel.selectedFolderPastel,
            size: 29, cornerRadius: 9, iconSize: 14
        )
    }

    private var folderLabel: some View {
        Text("저장 폴더")
            .galpiFont(14, .medium)
            .foregroundStyle(GalpiColor.text)
    }

    private var folderValue: some View {
        Text(viewModel.selectedFolderName)
            .galpiFont(14, .semibold)
            .foregroundStyle(GalpiColor.main)
    }

    private var folderChevron: some View {
        Image(systemName: "chevron.down")
            .font(.system(size: 13, weight: .semibold))
            .foregroundStyle(GalpiColor.textTertiary)
    }

    @ViewBuilder
    private var tagSection: some View {
        if !viewModel.suggestedTags.isEmpty || viewModel.isSummarizing {
            VStack(alignment: .leading, spacing: 9) {
                HStack(spacing: 5) {
                    Image(systemName: "sparkles")
                        .font(.system(size: 12, weight: .semibold))
                    Text("추천 태그")
                        .galpiFont(13, .semibold)
                    if viewModel.isSummarizing {
                        ProgressView().controlSize(.mini)
                    }
                }
                .foregroundStyle(GalpiColor.main)

                GalpiFlowLayout(spacing: 8, lineSpacing: 8) {
                    ForEach(viewModel.suggestedTags, id: \.self) { tag in
                        Button { viewModel.toggle(tag) } label: {
                            SaveLinkTagChip(
                                title: "#\(tag)",
                                isSelected: viewModel.selectedTags.contains(tag)
                            )
                        }
                        .buttonStyle(.galpiPressable)
                    }
                }
            }
        }
    }
}

/// 저장 카드의 태그 칩 — 비선택 채움이 `$bg` 라 보관함의 태그 칩과 다르다(시안 ⑤).
private struct SaveLinkTagChip: View {

    let title: String
    let isSelected: Bool

    var body: some View {
        Text(title)
            .galpiFont(12, .semibold)
            .foregroundStyle(isSelected ? GalpiColor.main : GalpiColor.textSecondary)
            .padding(.horizontal, 12)
            // 고정 높이는 하한으로만 쓴다 — 상한으로 쓰면 큰 글자에서 글씨가 눌린다.
            .padding(.vertical, 7)
            .frame(minHeight: 30)
            .background(
                isSelected ? GalpiColor.tint : GalpiColor.background,
                in: .capsule
            )
    }
}
