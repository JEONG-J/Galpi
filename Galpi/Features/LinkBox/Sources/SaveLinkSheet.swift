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
    private(set) var isSuggestingTags = false
    private(set) var duplicateLinkID: UUID?

    var selectedFolderID: UUID?
    var selectedTags: Set<String> = []
    var memo = ""

    // MARK: - Function

    public init(urlString: String, useCases: GalpiUseCases) {
        self.urlString = urlString
        self.useCases = useCases
        self.selectedFolderID = useCases.settings.defaultFolderID
    }

    var host: String {
        guard var host = URL(string: urlString)?.host() else { return urlString }
        if host.hasPrefix("www.") { host.removeFirst(4) }
        return host
    }

    var displayTitle: String { title.isEmpty ? host : title }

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

        guard useCases.settings.isAIOrganizeEnabled, useCases.summaryService.isAvailable else {
            return
        }
        isSuggestingTags = true
        let generated = await useCases.summaryService.summarize(url: url, title: title)
        isSuggestingTags = false

        guard let generated else { return }
        let merged = generated.tagNames + suggestedTags.filter { !generated.tagNames.contains($0) }
        suggestedTags = Array(merged.prefix(5))
        selectedTags.formUnion(generated.tagNames)
    }

    /// 저장하고 곧바로 시트를 닫는다. 제목·썸네일·요약 채우기는 뒤에서 마저 돈다.
    @discardableResult
    func save() -> SaveLinkOutcome? {
        let trimmedMemo = memo.trimmingCharacters(in: .whitespacesAndNewlines)
        let outcome = try? useCases.saveLink.execute(
            urlString: urlString,
            folderID: selectedFolderID,
            tagNames: Array(selectedTags),
            memo: trimmedMemo.isEmpty ? nil : trimmedMemo
        )

        if case .saved(let id) = outcome {
            let includeSummary = useCases.settings.isAIOrganizeEnabled
            Task { await useCases.enrichLink.execute(linkID: id, includeSummary: includeSummary) }
        }
        return outcome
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
    @Environment(\.dismiss) private var dismiss

    private let onFinish: (SaveLinkOutcome?) -> Void

    // MARK: - Function

    public init(
        urlString: String,
        useCases: GalpiUseCases,
        onFinish: @escaping (SaveLinkOutcome?) -> Void = { _ in }
    ) {
        _viewModel = State(
            initialValue: SaveLinkViewModel(urlString: urlString, useCases: useCases)
        )
        self.onFinish = onFinish
    }

    // MARK: - Body

    public var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 20) {
                header
                linkRow

                // 중복이면 저장할 게 없다 — 폴더·태그·메모를 고르게 두면 눌러도 사라지는
                // 입력이 된다(`SaveLinkOutcome.duplicate` 는 "기존 링크로 안내"가 계약).
                if let duplicateID = viewModel.duplicateLinkID {
                    duplicateNotice
                    GalpiPrimaryButton("기존 갈피 열기") {
                        onFinish(.duplicate(id: duplicateID))
                        dismiss()
                    }
                    .padding(.top, 4)
                } else {
                    folderRow
                    tagSection
                    memoField
                    GalpiPrimaryButton("저장하기") {
                        let outcome = viewModel.save()
                        onFinish(outcome)
                        dismiss()
                    }
                    .padding(.top, 4)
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
        .presentationDetents([.height(sheetHeight)])
        .presentationDragIndicator(.visible)
        .presentationCornerRadius(38)
        .presentationBackground(GalpiColor.surface)
        .task { await viewModel.prepare() }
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
                cornerRadius: 13,
                glyphSize: 20
            )
            .frame(width: 46, height: 46)

            VStack(alignment: .leading, spacing: 4) {
                Text(viewModel.displayTitle)
                    .galpiFont(14, .semibold)
                    .foregroundStyle(GalpiColor.text)
                    .lineLimit(2)
                Text(viewModel.host)
                    .galpiFont(12, .medium)
                    .foregroundStyle(GalpiColor.textSecondary)
                    .lineLimit(1)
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
            Text("이미 꽂아둔 갈피예요. 메모·폴더는 기존 갈피에서 고칠 수 있어요.")
                .galpiFont(12, .medium)
                .fixedSize(horizontal: false, vertical: true)
            Spacer(minLength: 0)
        }
        .foregroundStyle(GalpiColor.main)
        .padding(12)
        .background(GalpiColor.aiBox, in: .rect(cornerRadius: 16))
    }

    /// 저장하는 순간 남기는 한 줄 메모. 긴 메모는 상세 화면의 메모 편집이 받는다.
    private var memoField: some View {
        VStack(alignment: .leading, spacing: 9) {
            Text("메모")
                .galpiFont(12, .bold)
                .foregroundStyle(GalpiColor.textSecondary)

            TextField("왜 저장했는지 한 줄 남겨두면 나중에 찾기 쉬워요", text: $viewModel.memo)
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
        } label: {
            HStack(spacing: 12) {
                GalpiIconBadge(
                    symbol: viewModel.selectedFolderIcon,
                    pastel: viewModel.selectedFolderPastel,
                    size: 29, cornerRadius: 9, iconSize: 14
                )
                Text("저장 폴더")
                    .galpiFont(14, .medium)
                    .foregroundStyle(GalpiColor.text)
                Spacer()
                Text(viewModel.selectedFolderName)
                    .galpiFont(14, .semibold)
                    .foregroundStyle(GalpiColor.main)
                Image(systemName: "chevron.down")
                    .font(.system(size: 13, weight: .semibold))
                    .foregroundStyle(GalpiColor.textTertiary)
            }
            .padding(.horizontal, 12)
            .frame(height: 52)
            .background(GalpiColor.background, in: .rect(cornerRadius: 16))
        }
        .accessibilityLabel("저장 폴더 \(viewModel.selectedFolderName)")
    }

    @ViewBuilder
    private var tagSection: some View {
        if !viewModel.suggestedTags.isEmpty || viewModel.isSuggestingTags {
            VStack(alignment: .leading, spacing: 9) {
                HStack(spacing: 5) {
                    Image(systemName: "sparkles")
                        .font(.system(size: 12, weight: .semibold))
                    Text("추천 태그")
                        .galpiFont(12, .bold)
                    if viewModel.isSuggestingTags {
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
            .frame(height: 30)
            .background(
                isSelected ? GalpiColor.tint : GalpiColor.background,
                in: .rect(cornerRadius: 15)
            )
    }
}
