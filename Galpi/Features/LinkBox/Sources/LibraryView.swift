//
//  LibraryView.swift
//  LinkBoxPresentation
//
//  Created by euijjang97 on 9/1/26.
//

import GalpiDesignSystem
import GalpiKit
import SwiftUI

@MainActor
@Observable
final class LibraryViewModel {

    // MARK: - Property

    let useCases: GalpiUseCases

    private(set) var folders: [Folder] = []
    private(set) var tags: [Tag] = []
    private(set) var unreadCount = 0
    private(set) var favoriteCount = 0
    private(set) var unfiledCount = 0

    var isEditingFolders = false
    /// 삭제가 거절된 사유. `nil` 이 아니면 보관함 alert 로 뜬다.
    var folderDeleteFailure: String?

    // MARK: - Function

    init(useCases: GalpiUseCases) {
        self.useCases = useCases
    }

    func load() {
        let repository = useCases.repository
        folders = (try? repository.folders()) ?? []
        // 링크가 하나도 안 붙은 태그는 시안의 태그 클라우드에 나올 자리가 없다.
        tags = ((try? repository.tags()) ?? []).filter { $0.linkCount > 0 }
        unreadCount = (try? repository.count(matching: .unread)) ?? 0
        favoriteCount = (try? repository.count(matching: .favorite)) ?? 0
        unfiledCount = (try? repository.count(matching: .unfiled)) ?? 0
    }

    func delete(_ folder: Folder) {
        do {
            try useCases.manageFolder.delete(folderID: folder.id)
            load()
        } catch {
            folderDeleteFailure = [
                error.localizedDescription,
                (error as? LocalizedError)?.recoverySuggestion
            ]
            .compactMap { $0 }
            .joined(separator: "\n\n")
        }
    }
}

/// 보관함 탭 — 시안 ② 프레임.
public struct LibraryView: View {

    // MARK: - Property

    @State private var viewModel: LibraryViewModel
    @State private var path: [LinkRoute] = []
    @State private var editingFolder: FolderEditorTarget?
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize

    private let useCases: GalpiUseCases

    /// 접근성 글자 크기에서는 2열 칸이 글자 서너 개 폭으로 좁아져 한 글자씩 감긴다 — 1열로 편다.
    private var columns: [GridItem] {
        Array(
            repeating: GridItem(.flexible(), spacing: 12),
            count: dynamicTypeSize.isAccessibilitySize ? 1 : 2
        )
    }

    // MARK: - Function

    public init(useCases: GalpiUseCases) {
        self.useCases = useCases
        _viewModel = State(initialValue: LibraryViewModel(useCases: useCases))
    }

    // MARK: - Body

    public var body: some View {
        NavigationStack(path: $path) {
            ScrollView {
                VStack(alignment: .leading, spacing: 22) {
                    smartLists
                    folderSection
                    tagSection
                }
                .padding(.horizontal, 16)
                .padding(.bottom, 24)
            }
            .scrollIndicators(.hidden)
            .background(GalpiColor.background)
            .navigationTitle("보관함")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                // 폴더 유무에 따라 버튼이 1↔2개로 바뀌면 타이틀 위치가 흔들린다.
                // 툴바에는 항상 버튼 하나만 두고 액션은 메뉴 항목으로 묶는다.
                ToolbarItem(placement: .topBarTrailing) {
                    if viewModel.isEditingFolders {
                        // 편집 종료는 메뉴 안에 숨기지 않는다 — 두 탭이 되면 안 된다.
                        Button {
                            viewModel.isEditingFolders.toggle()
                        } label: {
                            Label("완료", systemImage: "checkmark")
                        }
                        .accessibilityLabel("폴더 편집 완료")
                    } else {
                        Menu {
                            Button {
                                editingFolder = .create
                            } label: {
                                Label("새 폴더", systemImage: "folder.badge.plus")
                            }
                            if !viewModel.folders.isEmpty {
                                Button {
                                    viewModel.isEditingFolders.toggle()
                                } label: {
                                    Label("폴더 편집", systemImage: "folder.badge.gearshape")
                                }
                            }
                        } label: {
                            Label("폴더 관리", systemImage: "ellipsis")
                        }
                    }
                }
            }
            .navigationDestination(for: LinkRoute.self) { route in
                LinkRouteView(route: route, useCases: useCases)
            }
        }
        .onAppear { viewModel.load() }
        .sheet(item: $editingFolder) { target in
            FolderEditorView(target: target, useCases: useCases) { viewModel.load() }
        }
        .alert("폴더를 삭제할 수 없어요", isPresented: folderDeleteFailureBinding) {
            Button("확인", role: .cancel) {}
        } message: {
            Text(viewModel.folderDeleteFailure ?? "")
        }
    }

    // MARK: - 스마트 리스트

    private var smartLists: some View {
        // 이름 길이가 달라도 아이콘 배지가 한 줄에 놓여야 한다 — 가운데 정렬이면 이름이
        // 두 줄인 카드만 배지가 위로 밀린다. 접근성 글자 크기에서는 3열 카드에 '즐겨찾기'도
        // 한 줄로 안 들어가 한 글자씩 감기므로 카드를 세로로 쌓는다.
        let layout = dynamicTypeSize.isAccessibilitySize
            ? AnyLayout(VStackLayout(spacing: 10))
            : AnyLayout(HStackLayout(alignment: .top, spacing: 10))
        return layout {
            smartCard("미열람", count: viewModel.unreadCount, symbol: "bookmark.fill",
                      pastel: .blue, filter: .unread)
            smartCard("즐겨찾기", count: viewModel.favoriteCount, symbol: "star.fill",
                      pastel: .yellow, filter: .favorite)
            smartCard(Folder.unfiledName, count: viewModel.unfiledCount, symbol: "tray.fill",
                      pastel: .gray, filter: .unfiled)
        }
        // 세 카드 높이를 가장 긴 카드에 맞춘다 — 높이를 고정한 뒤 각 카드가 그만큼 늘어난다.
        .fixedSize(horizontal: false, vertical: true)
    }

    private func smartCard(
        _ name: String,
        count: Int,
        symbol: String,
        pastel: GalpiPastel,
        filter: LinkFilter
    ) -> some View {
        Button {
            path.append(.filtered(filter, title: name))
        } label: {
            VStack(alignment: .leading, spacing: 8) {
                GalpiIconBadge(
                    symbol: symbol, pastel: pastel, size: 32, cornerRadius: 16, iconSize: 15
                )
                // 이름은 필요한 만큼 감고, 개수는 카드 바닥에 붙여 세 장의 개수 줄을 맞춘다.
                Text(name)
                    .galpiFont(12, .semibold)
                    .foregroundStyle(GalpiColor.textSecondary)
                Spacer(minLength: 0)
                Text("\(count)개")
                    .galpiFont(16, .bold)
                    .foregroundStyle(GalpiColor.text)
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .leading)
            .padding(13)
            .galpiCard(cornerRadius: GalpiRadius.card)
        }
        .buttonStyle(.galpiPressable)
        .accessibilityLabel("\(name) \(count)개")
    }

    // MARK: - 폴더

    private var folderSection: some View {
        VStack(alignment: .leading, spacing: 12) {
            GalpiSectionHeader("폴더")

            if viewModel.folders.isEmpty {
                GalpiEmptyState(
                    symbol: "folder",
                    title: "아직 폴더가 없어요",
                    message: "폴더를 만들면 갈피를 주제별로 모아둘 수 있어요.",
                    action: .init(title: "새 폴더 만들기") { editingFolder = .create }
                )
            } else {
                LazyVGrid(columns: columns, spacing: 12) {
                    ForEach(viewModel.folders) { folder in
                        folderCell(folder)
                    }
                }
            }
        }
    }

    /// 편집 모드의 `ellipsis` 메뉴와 길게 눌러 여는 컨텍스트 메뉴가 같은 항목을 쓴다.
    @ViewBuilder
    private func folderActions(_ folder: Folder) -> some View {
        Button {
            editingFolder = .edit(folder.id)
        } label: {
            Label("이름·색 바꾸기", systemImage: "pencil")
        }
        Button(role: .destructive) {
            viewModel.delete(folder)
        } label: {
            Label("폴더 삭제", systemImage: "trash")
        }
    }

    /// 뱃지를 왼쪽에 두고 이름·개수를 오른쪽에 쌓는다. 세로 스택이던 시절엔 카드 폭
    /// (2열 기준 ≈174pt)의 절반 이상이 빈 채로 남아 고정 높이 104pt 를 억지로 채워야 했다.
    /// 높이는 콘텐츠가 정하게 두어 상·하 여백이 저절로 대칭이 된다.
    ///
    /// 이름이 뱃지 옆 한 줄에 안 들어가면 뱃지를 위로 올리고 이름에 카드 폭을 다 준다 —
    /// 옆에 둔 채 감으면 '아주아주긴폴더이/름' 처럼 마지막 글자만 다음 줄로 떨어진다.
    private func folderCell(_ folder: Folder) -> some View {
        Button {
            path.append(.filtered(.folder(folder.id), title: folder.name))
        } label: {
            HStack(spacing: Constants.badgeGap) {
                ViewThatFits(in: .horizontal) {
                    HStack(spacing: Constants.badgeGap) {
                        folderBadge(folder)
                        folderText(folder)
                    }
                    VStack(alignment: .leading, spacing: Constants.badgeGap) {
                        folderBadge(folder)
                        folderText(folder)
                    }
                }
                .frame(maxWidth: .infinity, alignment: .leading)

                if viewModel.isEditingFolders {
                    Menu {
                        folderActions(folder)
                    } label: {
                        Image(systemName: "ellipsis")
                            .galpiFont(15, .semibold)
                            .foregroundStyle(GalpiColor.textTertiary)
                            .frame(width: Constants.menuIconBox, height: Constants.menuIconBox)
                            // 레이아웃은 20pt 만 차지하고 히트 영역만 44pt 로 넓힌다. 2열 카드는
                            // 폭이 ≈174pt 라 버튼이 44pt 를 실제로 점유하면 폴더 이름이 서너 자에서
                            // 잘린다.
                            .contentShape(Rectangle().inset(by: Constants.menuHitInset))
                    }
                    .accessibilityLabel("\(folder.name) 폴더 더 보기")
                }
            }
            // 이름이 감겨 한 칸만 커져도 같은 행의 이웃 칸이 그 높이까지 늘어난다.
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .leading)
            .padding(Constants.cardPadding)
            .galpiCard(cornerRadius: GalpiRadius.card)
        }
        .buttonStyle(.galpiPressable)
        .contextMenu { folderActions(folder) }
    }

    private func folderBadge(_ folder: Folder) -> some View {
        GalpiIconBadge(
            symbol: folder.iconName, pastel: folder.pastel,
            size: 36, cornerRadius: 12, iconSize: 17
        )
    }

    /// 이름과 개수는 한 덩어리로 읽혀야 해서 뱃지와의 간격보다 훨씬 좁게 붙인다.
    private func folderText(_ folder: Folder) -> some View {
        VStack(alignment: .leading, spacing: 2) {
            Text(folder.name)
                .galpiFont(15, .bold)
                .foregroundStyle(GalpiColor.text)
            Text("\(folder.linkCount)개")
                .galpiFont(12, .medium)
                .foregroundStyle(GalpiColor.textSecondary)
        }
    }

    // MARK: - 태그

    private var tagSection: some View {
        VStack(alignment: .leading, spacing: 12) {
            GalpiSectionHeader("태그")

            if viewModel.tags.isEmpty {
                GalpiEmptyState(
                    symbol: "number",
                    title: "아직 태그가 없어요",
                    message: "갈피를 저장할 때 추천 태그를 고르면 여기에 모여요."
                )
            } else {
                GalpiFlowLayout(spacing: 8, lineSpacing: 8) {
                    ForEach(viewModel.tags) { tag in
                        Button {
                            path.append(.filtered(.tag(tag.id), title: "#\(tag.name)"))
                        } label: {
                            GalpiChip("#\(tag.name)", count: tag.linkCount)
                        }
                        .buttonStyle(.galpiPressable)
                    }
                }
            }
        }
    }

    private var folderDeleteFailureBinding: Binding<Bool> {
        Binding(
            get: { viewModel.folderDeleteFailure != nil },
            set: { if !$0 { viewModel.folderDeleteFailure = nil } }
        )
    }
}

// MARK: - Constants

fileprivate enum Constants {

    /// 뱃지와 텍스트 그룹 사이. 이름↔개수(2pt)보다 훨씬 넓어야 두 덩어리로 읽힌다.
    static let badgeGap: CGFloat = 12
    static let cardPadding: CGFloat = 12
    /// 편집 모드 `ellipsis` 가 레이아웃에서 차지하는 크기.
    static let menuIconBox: CGFloat = 20
    /// `menuIconBox` 를 HIG 최소 터치 타깃(44pt)까지 넓히는 음수 인셋.
    static let menuHitInset: CGFloat = (menuIconBox - 44) / 2
}

#if DEBUG
#Preview("데이터 0건") {
    LibraryView(useCases: .empty())
}
#endif
