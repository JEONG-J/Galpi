//
//  InlineFolderForm.swift
//  LinkBoxPresentation
//
//  Created by euijjang97 on 12/4/26.
//

import GalpiDesignSystem
import GalpiKit
import SwiftUI

/// 폴더 아이콘 추천 12종 — 축약 폼과 `FolderEditorView` 가 같은 목록을 본다.
///
/// 어느 화면에서 폴더를 만들었는지에 따라 고를 수 있는 아이콘이 달라지면 안 되므로 한곳에 둔다.
enum FolderIconChoices {

    /// 검색어가 비었을 때 보여줄 추천 아이콘. 시안의 폴더 4종에 쓰인 것부터 앞에 둔다.
    static let recommended = [
        "folder", "chevron.left.forwardslash.chevron.right", "paintpalette.fill",
        "fork.knife", "airplane", "book", "cart", "music.note",
        "film", "dumbbell", "briefcase", "heart",
    ]

    /// 아이콘을 사람이 알아들을 수 있게 — 별칭 표에 한글 낱말이 있으면 그걸 읽어준다.
    /// 표에 없는 심볼은 점을 띄어 읽혀 `chevron.left...` 가 한 단어로 뭉치지 않게 한다.
    static func label(for symbol: String) -> String {
        if let korean = SFSymbolCatalog.koreanName(for: symbol) {
            return "\(korean) 아이콘"
        }
        return "아이콘 " + symbol.replacingOccurrences(of: ".", with: " ")
    }
}

/// 시스템 12색의 한글 이름 — VoiceOver 가 읽을 라벨.
///
/// `rawValue`("blue")를 그대로 읽히면 영문으로 읽는다. 폴더 색을 고르는 자리가 두 곳이라
/// 표를 한곳에 둔다.
enum FolderPaletteName {

    static func korean(for palette: FolderPalette) -> String {
        Constants.paletteNames[palette.rawValue] ?? "직접 고른 색"
    }
}

/// 폴더 만들기·수정·갈피 저장이 거절된 사유를 한 문단으로 — 보관함의 삭제
/// 실패(`LibraryViewModel.delete`)와 같은 조립이다.
/// 무엇이 막혔는지 다음에 무엇을 하면 되는지를 빈 줄로 띄워 잇는다.
enum FolderFailureMessage {

    static func text(for error: any Error) -> String {
        [
            error.localizedDescription,
            (error as? LocalizedError)?.recoverySuggestion,
        ]
        .compactMap { $0 }
        .joined(separator: "\n\n")
    }
}

/// 저장이 거절됐다는 안내 행 — 폼·입력이 선 자리 그대로 붙는다(폴더 만들기·갈피 저장 공용).
///
/// Alert 을 쓰지 않는 이유는 둘이다. 공유 확장은 곧 사라지는 프로세스라 Alert 이 떠도 읽히지
/// 않고(`ShareViewController` 의 실패 안내와 같은 판단), 사용자가 이름을 고치는 중이라 흐름을
/// 끊을 자리가 아니다. 모양은 저장 카드의 중복 안내와 같게 두고 색만 경고로 바꾼다.
struct FolderFailureNotice: View {

    // MARK: - Property

    let message: String

    // MARK: - Body

    var body: some View {
        HStack(spacing: 7) {
            Image(systemName: "exclamationmark.triangle.fill")
                .font(.system(size: 13, weight: .semibold))
            Text(message)
                .galpiFont(12, .medium)
                .fixedSize(horizontal: false, vertical: true)
            Spacer(minLength: 0)
        }
        .foregroundStyle(GalpiColor.danger)
        .padding(12)
        .background(
            GalpiColor.danger.opacity(Constants.noticeTintOpacity),
            in: .rect(cornerRadius: 16)
        )
        .accessibilityElement(children: .combine)
    }
}

/// 저장 카드 안에서 폴더를 만드는 축약 폼.
///
/// `FolderEditorView` 를 쓰지 않는 이유는 그쪽이 `@Environment(\.dismiss)` 로 끝나기 때문이다 —
/// 시트가 아닌 자리에 끼우면 저장 카드(= 공유 확장)가 통째로 닫힌다. 그래서 이 폼은 `dismiss` 를
/// 쓰지 않고 끝맺음을 `onCancel`·`onCreate` 클로저로만 알린다.
///
/// 커스텀 색(`ColorPicker`)·아이콘 전체 검색·미리보기는 일부러 빼고 앱의 `FolderEditorView` 에
/// 남긴다. 공유 저장은 3초·2탭 흐름이라 시스템 모달을 또 띄우는 입력을 둘 자리가 아니다.
struct InlineFolderForm: View {

    // MARK: - Property

    @Binding var name: String
    @Binding var palette: FolderPalette
    @Binding var iconName: String
    /// `nil` 이 아니면 폼 아래에 붙는다. 실패해도 폼을 닫지 않으므로 입력이 남는다.
    let failureMessage: String?
    let onCancel: () -> Void
    let onCreate: () -> Void

    @FocusState private var isNameFocused: Bool

    /// 스와치·아이콘 칸도 글자와 같은 배율로 커진다. 글자가 아니라 도형이라 상한을 둔다 —
    /// 끝까지 키우면 6열 그리드가 카드 폭을 넘는다.
    @ScaledMetric(relativeTo: .body) private var swatchDiameter = Constants.swatchDiameter

    private let gridColumns = Array(
        repeating: GridItem(.flexible(), spacing: Constants.gridSpacing),
        count: Constants.gridColumnCount
    )

    // MARK: - Body

    var body: some View {
        // 키보드가 올라오면 스크롤 뷰는 포커스된 이름 칸만 보이게 둔다 — 폼이 키보드 위 공간보다
        // 길어 끝의 안내·버튼이 키보드 밑에 남는다. 꼬리를 고정 푸터로 두면 넘칠 때만 키보드 위에
        // 붙고, 다 들어가면 폼 끝에 그대로 선다.
        LazyVStack(alignment: .leading, spacing: 18, pinnedViews: .sectionFooters) {
            Section {
                header
                nameField
                // 아이콘 기본값이 `"folder"` 라 안 바꾸면 폴더가 색으로만 갈린다 — 먼저 고르게 한다.
                iconSection
                colorSection
            } footer: {
                VStack(spacing: 18) {
                    if let failureMessage {
                        FolderFailureNotice(message: failureMessage)
                    }
                    actions
                }
                // 키보드에 붙었을 때 숨 쉴 틈. 배경은 밑으로 스크롤되는 그리드를 가린다.
                .padding(.bottom, 8)
                .background(GalpiColor.surface)
            }
        }
        // 폴더를 만들려고 들어온 길이라 이름부터 받는다.
        .onAppear { isNameFocused = true }
    }

    // MARK: - Function

    private var pastel: GalpiPastel { GalpiPastel(name: palette.rawValue) }

    /// `FolderEditorView` 와 같은 기준 — UseCase 의 빈 이름 가드도 개행까지 털어 본다.
    private var trimmedName: String { name.trimmingCharacters(in: .whitespacesAndNewlines) }

    private var canCreate: Bool { !trimmedName.isEmpty }

    private var header: some View {
        HStack(spacing: 8) {
            GalpiIconBadge(
                symbol: iconName,
                pastel: pastel,
                size: 29, cornerRadius: 9, iconSize: 14
            )
            Text("새 폴더")
                .galpiFont(18, .bold, relativeTo: .headline)
                .foregroundStyle(GalpiColor.text)
        }
    }

    private var nameField: some View {
        VStack(alignment: .leading, spacing: 9) {
            fieldLabel("이름")

            TextField("예: 개발 아티클", text: $name)
                .galpiFont(14, .semibold)
                .foregroundStyle(GalpiColor.text)
                .focused($isNameFocused)
                .submitLabel(.done)
                .onSubmit(submit)
                .padding(12)
                // 큰 글자에서 입력란이 글자를 자르지 않게 높이는 최소값만 잡는다.
                .frame(minHeight: Constants.minimumHitTarget)
                .background(GalpiColor.background, in: .rect(cornerRadius: 16))
        }
    }

    private var colorSection: some View {
        VStack(alignment: .leading, spacing: 9) {
            fieldLabel("색")

            LazyVGrid(columns: gridColumns, spacing: Constants.gridSpacing) {
                ForEach(FolderPalette.allCases, id: \.self) { candidate in
                    swatch(candidate)
                }
            }
        }
    }

    private var iconSection: some View {
        VStack(alignment: .leading, spacing: 9) {
            fieldLabel("아이콘")

            LazyVGrid(columns: gridColumns, spacing: Constants.gridSpacing) {
                ForEach(FolderIconChoices.recommended, id: \.self) { symbol in
                    iconOption(symbol)
                }
            }
        }
    }

    private var actions: some View {
        HStack(spacing: 10) {
            Button(action: onCancel) {
                Text("취소")
                    .galpiFont(16, .bold)
                    .foregroundStyle(GalpiColor.textSecondary)
                    .padding(.vertical, 14)
                    .frame(maxWidth: .infinity, minHeight: Constants.actionHeight)
                    .background(GalpiColor.background, in: .capsule)
            }
            .buttonStyle(.galpiPressable)

            GalpiPrimaryButton("만들기", handler: onCreate)
                .disabled(!canCreate)
                .opacity(canCreate ? 1 : Constants.disabledOpacity)
        }
        .padding(.top, 2)
    }

    private func fieldLabel(_ title: String) -> some View {
        Text(title)
            .galpiFont(13, .semibold)
            .foregroundStyle(GalpiColor.textSecondary)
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

    private func iconOption(_ symbol: String) -> some View {
        Button { iconName = symbol } label: {
            Image(systemName: symbol)
                .font(.system(size: 16, weight: .semibold))
                .foregroundStyle(symbol == iconName ? GalpiColor.main : GalpiColor.textSecondary)
                .frame(height: min(swatchDiameter, Constants.swatchDiameterLimit))
                .frame(maxWidth: .infinity)
                .background(
                    symbol == iconName ? GalpiColor.tint : GalpiColor.background,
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

    /// 키보드 'done' 으로도 만들 수 있게 — 빈 이름이면 아무것도 하지 않는다.
    private func submit() {
        guard canCreate else { return }
        onCreate()
    }
}

fileprivate enum Constants {

    /// 색·아이콘 그리드 한 줄에 들어가는 칸 수. `FolderEditorView` 와 같은 6열이다.
    static let gridColumnCount = 6

    static let gridSpacing: CGFloat = 10

    /// 시안의 스와치·아이콘 칸 한 변. 보이는 크기는 그대로 두고 히트 영역만 넓힌다.
    static let swatchDiameter: CGFloat = 34

    /// 스와치·아이콘 칸의 배율 상한. 도형이라 끝까지 키우면 6열이 카드 폭을 넘는다.
    static let swatchDiameterLimit: CGFloat = 48

    /// HIG 최소 터치 타깃.
    static let minimumHitTarget: CGFloat = 44

    /// 취소 버튼 높이 하한 — `GalpiPrimaryButton` 과 같은 값이라 두 버튼이 나란히 선다.
    static let actionHeight: CGFloat = 54

    /// 이름이 비어 만들기를 누를 수 없는 동안의 흐림. 눌리지 않는다는 걸 색만으로 알린다.
    static let disabledOpacity: Double = 0.45

    /// 경고 안내 행의 배경 — 저장 카드의 중복 안내(`GalpiColor.aiBox`)와 같은 묽기.
    static let noticeTintOpacity: Double = 0.08

    /// 시스템 12색의 한글 이름 — VoiceOver 가 읽을 라벨.
    static let paletteNames: [String: String] = [
        "red": "빨강", "orange": "주황", "yellow": "노랑", "green": "초록",
        "mint": "민트", "teal": "청록", "cyan": "하늘", "blue": "파랑",
        "indigo": "남색", "purple": "보라", "pink": "분홍", "brown": "갈색",
    ]
}
