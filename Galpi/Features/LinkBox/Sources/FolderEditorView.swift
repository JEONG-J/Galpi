//
//  FolderEditorView.swift
//  LinkBoxPresentation
//
//  Created by euijjang97 on 9/1/26.
//

import GalpiDesignSystem
import GalpiKit
import SwiftUI

/// 폴더 편집 시트가 무엇을 하는지 — 새로 만들기인지, 기존 폴더 수정인지.
enum FolderEditorTarget: Identifiable {
    case create
    case edit(UUID)

    var id: String {
        switch self {
        case .create: "create"
        case .edit(let id): id.uuidString
        }
    }
}

/// 폴더 만들기·수정 시트. 시안의 '새 폴더' 셀과 '편집' 메뉴가 여기로 온다.
struct FolderEditorView: View {

    // MARK: - Property

    /// 시트 안에서 키보드를 받을 수 있는 자리.
    private enum Field: Hashable {
        case name
        case iconQuery
    }

    let target: FolderEditorTarget
    let useCases: GalpiUseCases
    let onFinish: () -> Void

    @Environment(\.dismiss) private var dismiss
    /// `ColorPicker` 가 준 색을 hex 로 굳히려면 해석 환경이 필요하다.
    @Environment(\.self) private var environment

    @State private var name = ""
    @State private var palette: FolderPalette = .blue
    @State private var customColor = Color(rgba: 0x2E5AE5FF)
    @State private var iconName = "folder"
    @State private var iconQuery = ""

    @FocusState private var focusedField: Field?

    /// 스와치·아이콘 칸도 글자와 같은 배율로 커진다. 글자가 아니라 도형이라 상한을 둔다 —
    /// 끝까지 키우면 6열 그리드가 카드 폭을 넘는다.
    @ScaledMetric(relativeTo: .body) private var swatchDiameter = Constants.swatchDiameter

    /// 저장이 거절된 사유. `nil` 이 아니면 이름 입력란 아래에 인라인으로 붙는다.
    @State private var failureMessage: String?

    private let gridColumns = Array(repeating: GridItem(.flexible(), spacing: 10), count: 6)

    // MARK: - Body

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 22) {
                    VStack(alignment: .leading, spacing: 10) {
                        fieldLabel("미리보기")
                        preview
                    }

                    VStack(alignment: .leading, spacing: 10) {
                        fieldLabel("이름")
                        nameField

                        // 거절 사유는 대부분 이름 때문이라 이름 바로 아래에 둔다.
                        if let failureMessage {
                            FolderFailureNotice(message: failureMessage)
                        }
                    }

                    // 아이콘을 색보다 위에 둔다. 아이콘 검색만 키보드를 부르는데, 맨 아래에 있으면
                    // 검색란 바로 밑의 결과 그리드가 통째로 키보드에 덮인다.
                    iconSection

                    section("색") {
                        ForEach(FolderPalette.allCases, id: \.self) { candidate in
                            swatch(candidate)
                        }
                        customSwatch
                    }
                }
                .padding(16)
            }
            .scrollIndicators(.hidden)
            // 결과를 훑으려고 그리드를 끌면 키보드가 비켜서 한 화면을 다 쓴다.
            .scrollDismissesKeyboard(.immediately)
            .background(GalpiColor.background)
            .navigationTitle(isCreating ? "새 폴더" : "폴더 편집")
            .toolbarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("취소") { dismiss() }
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button("저장") { save() }
                        .disabled(trimmedName.isEmpty)
                }
            }
            .onAppear {
                loadExisting()
                // 새 폴더는 이름부터 받는다. 편집은 이름이 이미 차 있어 키보드를 띄우지 않는다.
                if isCreating { focusedField = .name }
            }
        }
    }

    // MARK: - Function

    private var isCreating: Bool {
        if case .create = target { true } else { false }
    }

    private var pastel: GalpiPastel { GalpiPastel(name: palette.rawValue) }

    /// 저장 버튼의 활성 판정과 UseCase 의 빈 이름 가드가 **같은 기준**을 봐야 한다.
    /// `.whitespaces` 만 털면 개행만 붙여 넣은 이름으로 버튼이 활성화된다.
    private var trimmedName: String { name.trimmingCharacters(in: .whitespacesAndNewlines) }

    /// 저장하면 보관함에 이렇게 보인다는 결과 카드 — 탭해도 입력되지 않는다.
    /// 아래 입력란과 헷갈리지 않도록 라벨·빈 값 문구를 서로 다르게 뒀다.
    private var preview: some View {
        let displayName = trimmedName.isEmpty ? "이름 없는 폴더" : trimmedName
        return HStack(spacing: 12) {
            GalpiIconBadge(
                symbol: iconName, pastel: pastel, size: 44, cornerRadius: 14, iconSize: 20
            )
            Text(displayName)
                .galpiFont(15, .bold)
                .foregroundStyle(trimmedName.isEmpty ? GalpiColor.textSecondary : GalpiColor.text)
            Spacer()
        }
        .padding(14)
        .galpiCard(cornerRadius: 20)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("미리보기")
        .accessibilityValue(displayName)
    }

    private var nameField: some View {
        TextField("예: 개발 아티클", text: $name)
            .galpiFont(15, .semibold)
            .focused($focusedField, equals: .name)
            .submitLabel(.done)
            .modifier(InputFieldStyle(isFocused: focusedField == .name))
    }

    private func fieldLabel(_ title: String) -> some View {
        Text(title)
            .galpiFont(13, .semibold)
            .foregroundStyle(GalpiColor.textSecondary)
    }

    private func section<Content: View>(
        _ title: String,
        @ViewBuilder content: () -> Content
    ) -> some View {
        VStack(alignment: .leading, spacing: 10) {
            fieldLabel(title)
            LazyVGrid(columns: gridColumns, spacing: 10, content: content)
        }
    }

    /// 추천 12종만 두면 그 밖의 아이콘을 쓸 방법이 없어서, 위에 검색창을 두고
    /// 검색어가 있을 때는 SF Symbols 전체에서 찾는다.
    private var iconSection: some View {
        VStack(alignment: .leading, spacing: 10) {
            fieldLabel("아이콘")

            TextField("아이콘 검색 (한글·영문)", text: $iconQuery)
                .galpiFont(15, .medium)
                .textInputAutocapitalization(.never)
                .autocorrectionDisabled()
                .focused($focusedField, equals: .iconQuery)
                .submitLabel(.search)
                .modifier(InputFieldStyle(isFocused: focusedField == .iconQuery))

            if displayedIcons.isEmpty {
                GalpiEmptyState(
                    symbol: "magnifyingglass",
                    title: "찾는 아이콘이 없어요",
                    message: "한글 낱말이나 영문 이름으로 검색해보세요. 예: 여행, 운동, book"
                )
            } else {
                LazyVGrid(columns: gridColumns, spacing: 10) {
                    ForEach(displayedIcons, id: \.self) { symbol in
                        iconOption(symbol)
                    }
                }
            }
        }
    }

    /// 검색어가 있으면 전체 심볼에서, 없으면 추천 목록에서 고른다. 편집으로 들어온 폴더가
    /// 추천에 없는 아이콘을 쓰고 있으면 맨 앞에 붙여 선택 상태가 보이게 한다.
    private var displayedIcons: [String] {
        let query = iconQuery.trimmingCharacters(in: .whitespaces)
        guard query.isEmpty else {
            return SFSymbolCatalog.search(query, limit: Constants.iconSearchLimit)
        }
        let choices = FolderIconChoices.recommended
        return choices.contains(iconName) ? choices : [iconName] + choices
    }

    private func swatch(_ candidate: FolderPalette) -> some View {
        let candidatePastel = GalpiPastel(name: candidate.rawValue)
        return Button { palette = candidate } label: {
            // 보이는 원은 배율대로 두고 히트 영역만 44pt 로 넓힌다 — 프레임을 라벨
            // 바깥에 걸면 버튼 크기만 커지고 실제로 눌리는 영역은 그대로다.
            Circle()
                .fill(candidatePastel.foreground)
                .frame(
                    width: min(swatchDiameter, Constants.swatchDiameterLimit),
                    height: min(swatchDiameter, Constants.swatchDiameterLimit)
                )
                .overlay {
                    if candidate == palette {
                        Circle().strokeBorder(GalpiColor.text.opacity(0.35), lineWidth: 2)
                    }
                }
                .frame(
                    minWidth: Constants.minimumHitTarget,
                    minHeight: Constants.minimumHitTarget
                )
                .contentShape(.rect)
        }
        .buttonStyle(.galpiPressable)
        .accessibilityLabel(FolderPaletteName.korean(for: candidate))
        .accessibilityAddTraits(candidate == palette ? [.isSelected] : [])
    }

    /// 12색 밖의 색을 고르는 자리. 시스템 `ColorPicker` 를 스와치처럼 그대로 쓴다.
    ///
    /// 피커가 값을 쓰는 순간이 곧 "커스텀 색 선택"이라, 값이 바뀌면 팔레트도 그 색으로 옮긴다.
    private var customSwatch: some View {
        ColorPicker("직접 선택", selection: $customColor, supportsOpacity: false)
            .labelsHidden()
            .frame(height: min(swatchDiameter, Constants.swatchDiameterLimit))
            .overlay {
                if palette.isCustom {
                    Circle()
                        .strokeBorder(GalpiColor.text.opacity(0.35), lineWidth: 2)
                        .allowsHitTesting(false)
                }
            }
            .onChange(of: customColor) { _, color in
                palette = FolderPalette(rawValue: color.galpiHex(in: environment))
            }
    }

    private func iconOption(_ symbol: String) -> some View {
        Button { iconName = symbol } label: {
            Image(systemName: symbol)
                .font(.system(size: 16, weight: .semibold))
                .foregroundStyle(symbol == iconName ? GalpiColor.main : GalpiColor.textSecondary)
                .frame(height: min(swatchDiameter, Constants.swatchDiameterLimit))
                .frame(maxWidth: .infinity)
                .background(
                    symbol == iconName ? GalpiColor.tint : GalpiColor.surface,
                    in: .rect(cornerRadius: 12)
                )
                // 스와치와 같은 이유 — 보이는 스퀘어클은 배율대로, 눌리는 영역은 44pt.
                .frame(minHeight: Constants.minimumHitTarget)
                .contentShape(.rect)
        }
        .buttonStyle(.galpiPressable)
        .accessibilityLabel(FolderIconChoices.label(for: symbol))
        .accessibilityAddTraits(symbol == iconName ? [.isSelected] : [])
    }

    private func loadExisting() {
        guard case .edit(let id) = target,
              let folder = try? useCases.repository.folders().first(where: { $0.id == id })
        else { return }
        name = folder.name
        palette = folder.color
        if palette.isCustom, let picked = Color(galpiHex: palette.rawValue) {
            customColor = picked
        }
        // 예전 버전이 남긴 이름이 지금 OS 에서 안 그려질 수 있다. 그때는 기본값으로 되돌린다.
        iconName = SFSymbolCatalog.isRenderable(folder.iconName) ? folder.iconName : "folder"
    }

    /// 실패를 삼키면 "저장을 눌렀는데 아무 일도 안 일어나고 시트가 닫히는" 상태가 된다.
    /// 거절되면 시트를 닫지 않고 사유만 띄워 입력을 그대로 둔다.
    private func save() {
        do {
            switch target {
            case .create:
                _ = try useCases.manageFolder.create(
                    name: trimmedName, color: palette, iconName: iconName
                )
            case .edit(let id):
                try useCases.manageFolder.rename(folderID: id, to: trimmedName)
                try useCases.manageFolder.update(folderID: id, color: palette, iconName: iconName)
            }
        } catch {
            failureMessage = FolderFailureMessage.text(for: error)
            return
        }
        onFinish()
        dismiss()
    }
}

/// 입력란 공통 외형. 테두리로 '눌러서 쓰는 칸'임을 드러내고, 포커스되면 브랜드색으로 강조한다.
/// 같은 시트의 이름·아이콘 검색 입력란이 서로 다르게 보이지 않도록 한 곳에 모아 둔다.
fileprivate struct InputFieldStyle: ViewModifier {

    let isFocused: Bool

    @Environment(\.colorSchemeContrast) private var contrast

    func body(content: Content) -> some View {
        content
            .padding(14)
            .background(GalpiColor.surface, in: .rect(cornerRadius: 16))
            .overlay {
                RoundedRectangle(cornerRadius: 16)
                    .strokeBorder(
                        borderColor,
                        lineWidth: isFocused || contrast == .increased ? 1.5 : 1
                    )
            }
    }

    /// 비포커스 `dash` 는 흰 위 1.60:1 이라 '대비 증가'에서는 장식색으로 올린다.
    private var borderColor: Color {
        if isFocused { return GalpiColor.main }
        return contrast == .increased ? GalpiColor.textTertiary : GalpiColor.dash
    }
}

fileprivate enum Constants {

    /// 한 번에 보여줄 검색 결과 수. 그리드 길이와 렌더 확인 비용을 같이 묶는다.
    /// 6열 × 6줄 — 이보다 길면 아래 '색' 섹션이 검색 결과 뒤로 묻힌다. 더 좁히는 건 검색어 몫.
    static let iconSearchLimit = 36

    /// 시안의 스와치·아이콘 칸 한 변. 보이는 크기는 그대로 두고 히트 영역만 넓힌다.
    static let swatchDiameter: CGFloat = 34

    /// 스와치·아이콘 칸의 배율 상한. 도형이라 끝까지 키우면 6열이 카드 폭을 넘는다.
    static let swatchDiameterLimit: CGFloat = 48

    /// HIG 최소 터치 타깃.
    static let minimumHitTarget: CGFloat = 44
}
