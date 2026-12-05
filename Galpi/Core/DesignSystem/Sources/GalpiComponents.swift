//
//  GalpiComponents.swift
//  GalpiDesignSystem
//
//  Created by euijjang97 on 9/1/26.
//

import SwiftUI

// MARK: - 카드

/// 시안의 흰 카드 — `$surface` 채움 + 라운드 + 그림자.
public struct GalpiCardBackground: ViewModifier {

    // MARK: - Property

    private let cornerRadius: CGFloat
    private let shadow: GalpiShadow

    // MARK: - Function

    public init(cornerRadius: CGFloat, shadow: GalpiShadow) {
        self.cornerRadius = cornerRadius
        self.shadow = shadow
    }

    // MARK: - Body

    public func body(content: Content) -> some View {
        content
            .background(GalpiColor.surface, in: .rect(cornerRadius: cornerRadius))
            .galpiShadow(shadow)
    }
}

public extension View {

    /// 흰 카드. 기본 반경은 전폭 카드 기준(`prominent`) — 2열 카드·블록은 `card` 를 넘긴다.
    func galpiCard(
        cornerRadius: CGFloat = GalpiRadius.prominent,
        shadow: GalpiShadow = .card
    ) -> some View {
        modifier(GalpiCardBackground(cornerRadius: cornerRadius, shadow: shadow))
    }
}

// MARK: - 리스트 행

public extension View {

    /// 카드·헤더처럼 `List` 의 행 배경을 쓰지 않는 행. 배경·기본 여백·구분선을 모두 걷어내
    /// `ScrollView` 안에 있던 모습 그대로 얹는다.
    func plainListRow(insets: EdgeInsets = EdgeInsets()) -> some View {
        listRowBackground(Color.clear)
            .listRowInsets(insets)
            .listRowSeparator(.hidden)
    }
}

// MARK: - 섹션 헤더

/// `제목 [뱃지]  ⟷  액션` — 홈·보관함·내 정보가 공유하는 헤더.
public struct GalpiSectionHeader<Action: View>: View {

    // MARK: - Property

    private let title: String
    private let badgeCount: Int?
    private let action: Action

    // 뱃지가 고정 18pt 면 글자만 커져 숫자가 잘린다. 지름도 같은 배율로 키운다.
    @ScaledMetric(relativeTo: .body) private var badgeDiameter: CGFloat = 18

    // MARK: - Function

    public init(
        _ title: String,
        badgeCount: Int? = nil,
        @ViewBuilder action: () -> Action = { EmptyView() }
    ) {
        self.title = title
        self.badgeCount = badgeCount
        self.action = action()
    }

    // MARK: - Body

    public var body: some View {
        HStack(spacing: 7) {
            Text(title)
                .galpiFont(21, .bold, relativeTo: .title2)
                .kerning(-0.3)
                .foregroundStyle(GalpiColor.text)

            if let badgeCount, badgeCount > 0 {
                Text("\(badgeCount)")
                    .galpiFont(12, .bold)
                    .foregroundStyle(.white)
                    // 열람으로 숫자가 줄어드는 게 보여야 한다 — 방향은 값의 증감을 따른다.
                    .contentTransition(.numericText(value: Double(badgeCount)))
                    .frame(minWidth: badgeDiameter, minHeight: badgeDiameter)
                    .background(GalpiColor.main, in: .circle)
                    .accessibilityLabel("\(badgeCount)개")
            }

            Spacer(minLength: 8)
            action
        }
    }
}

/// 섹션 헤더 우측의 텍스트 액션 — '전체 보기' · '편집'
public struct GalpiSectionAction: View {

    // MARK: - Property

    private let title: String
    private let handler: () -> Void

    // MARK: - Function

    public init(_ title: String, handler: @escaping () -> Void) {
        self.title = title
        self.handler = handler
    }

    // MARK: - Body

    public var body: some View {
        Button(action: handler) {
            // 13pt 글자만으로는 터치 영역이 20pt 도 안 된다. 라벨을 44pt 로 넓혀 최소 터치
            // 타깃을 확보한다 — 프레임은 라벨 안쪽에 둬야 글자 바깥 여백까지 눌린다.
            // 44pt 보다 짧은 '나중에' 가 가운데 배치에서 오른쪽으로 쏠리지 않게 가운데 맞춘다.
            Text(title)
                .galpiFont(13, .semibold)
                .foregroundStyle(GalpiColor.main)
                .frame(minWidth: 44, minHeight: 44)
                .contentShape(.rect)
        }
        .buttonStyle(.galpiPressable)
    }
}

// MARK: - 아이콘 배지

/// 파스텔 배경 위의 아이콘 — 폴더·설정·스마트 리스트가 전부 이 형태다.
///
/// 모양 규칙: `cornerRadius == size / 2` 인 **원형**은 스마트 리스트처럼 개수를 세는
/// 고정 항목에, `size` 의 1/3 안팎인 **스퀘어클**은 폴더처럼 사용자가 만든 항목에 쓴다.
/// 두 모양이 한 화면에 섞이는 건 의도된 구분이다.
public struct GalpiIconBadge: View {

    // MARK: - Property

    private let symbol: String
    private let pastel: GalpiPastel
    private let size: CGFloat
    private let cornerRadius: CGFloat
    private let iconSize: CGFloat

    // 지름만 키우면 원형·스퀘어클 비율이 깨지므로 지름의 배율을 글리프·라운드에 같이 쓴다.
    @ScaledMetric private var scaledSize: CGFloat

    private var scale: CGFloat { size > 0 ? scaledSize / size : 1 }

    // MARK: - Function

    public init(
        symbol: String,
        pastel: GalpiPastel,
        size: CGFloat,
        cornerRadius: CGFloat,
        iconSize: CGFloat
    ) {
        self.symbol = symbol
        self.pastel = pastel
        self.size = size
        self.cornerRadius = cornerRadius
        self.iconSize = iconSize
        self._scaledSize = ScaledMetric(wrappedValue: size, relativeTo: .body)
    }

    // MARK: - Body

    public var body: some View {
        Image(systemName: symbol)
            .font(.system(size: iconSize * scale, weight: .semibold))
            .foregroundStyle(pastel.foreground)
            .frame(width: scaledSize, height: scaledSize)
            .background(pastel.background, in: .rect(cornerRadius: cornerRadius * scale))
    }
}

/// 시안의 파스텔 조합(전경 아이콘색 + 연한 배경). 폴더 색 12종에 1:1로 대응한다.
///
/// 12색 이름·`gray` 는 시안 값을 그대로 쓰고, 그 밖의 이름은 사용자가 고른 `#RRGGBB` 로
/// 보고 hex 하나에서 두 색을 파생한다. 이름도 hex 도 아니면 예전처럼 blue 로 떨어진다.
public struct GalpiPastel: Hashable, Sendable {

    // MARK: - Property

    /// 12색 이름·`gray`, 또는 `#RRGGBB` 커스텀 hex.
    public let name: String

    public static let red = GalpiPastel(name: "red")
    public static let orange = GalpiPastel(name: "orange")
    public static let yellow = GalpiPastel(name: "yellow")
    public static let green = GalpiPastel(name: "green")
    public static let mint = GalpiPastel(name: "mint")
    public static let teal = GalpiPastel(name: "teal")
    public static let cyan = GalpiPastel(name: "cyan")
    public static let blue = GalpiPastel(name: "blue")
    public static let indigo = GalpiPastel(name: "indigo")
    public static let purple = GalpiPastel(name: "purple")
    public static let pink = GalpiPastel(name: "pink")
    public static let brown = GalpiPastel(name: "brown")
    /// 시안의 '미분류'·'데이터 내보내기' 같은 무채색 자리.
    public static let gray = GalpiPastel(name: "gray")

    /// 13색 모두 자기 배경 위·흰 배경 위에서 4.5:1 을 넘는다(4.66~5.01 한 띠).
    ///
    /// 전경은 아이콘 전용이 아니라 배지 글자·스와이프 버튼 채움에도 쓰이므로 큰 텍스트
    /// 기준(3:1)이 아니라 본문 기준을 따른다. `blue`·`indigo` 는 이미 4.8 대라 그대로 둔다.
    /// 커스텀 hex 는 `GalpiPastelDerivation` 이 같은 바를 넘기고, 배경 13색은 손대지 않아
    /// 파스텔의 색 정체성이 그대로 남는다.
    public var foreground: Color {
        switch name {
        case "red": Color(rgba: 0xC62828FF)
        case "orange": Color(rgba: 0xA35800FF)
        case "yellow": Color(rgba: 0x8D6600FF)
        case "green": Color(rgba: 0x1B7A3BFF)
        case "mint": Color(rgba: 0x007A72FF)
        case "teal": Color(rgba: 0x00758AFF)
        case "cyan": Color(rgba: 0x0B74A0FF)
        case "blue": Color(rgba: 0x2E5AE5FF)
        case "indigo": Color(rgba: 0x5856D6FF)
        case "purple": Color(rgba: 0x9141C0FF)
        case "pink": Color(rgba: 0xC2185BFF)
        case "brown": Color(rgba: 0x825F38FF)
        case "gray": Color(rgba: 0x67676CFF)
        default: GalpiPastelDerivation.derive(hex: name)?.foreground
            ?? Color(rgba: 0x2E5AE5FF)
        }
    }

    public var background: Color {
        switch name {
        case "red": Color(rgba: 0xFFE8E6FF)
        case "orange": Color(rgba: 0xFFF3E0FF)
        case "yellow": Color(rgba: 0xFFF6D9FF)
        case "green": Color(rgba: 0xE5F8EAFF)
        case "mint": Color(rgba: 0xDFF7F5FF)
        case "teal": Color(rgba: 0xE2F3F7FF)
        case "cyan": Color(rgba: 0xE4F5FEFF)
        case "blue": Color(rgba: 0xE8EDFCFF)
        case "indigo": Color(rgba: 0xECECFAFF)
        case "purple": Color(rgba: 0xF3E9FBFF)
        case "pink": Color(rgba: 0xFFE7EEFF)
        case "brown": Color(rgba: 0xF3EEE8FF)
        case "gray": Color(rgba: 0xF0F0F3FF)
        default: GalpiPastelDerivation.derive(hex: name)?.background
            ?? Color(rgba: 0xE8EDFCFF)
        }
    }

    /// 썸네일 띠 그라데이션의 우하단 끝점 — 원색을 흰색과 24% 로 섞은 색.
    /// `foreground` 가 이 위에서 아이콘 기준 3:1 을 넘는다(테스트로 고정).
    public var wash: Color {
        let resolved = background.resolve(in: EnvironmentValues())
        let rgb = GalpiPastelDerivation.washComponents(
            background: [Double(resolved.red), Double(resolved.green), Double(resolved.blue)]
        )
        return Color(.sRGB, red: rgb[0], green: rgb[1], blue: rgb[2])
    }

    // MARK: - Function

    public init(name: String) {
        self.name = name
    }
}

// MARK: - 칩

/// 태그·추천 태그 칩. 선택 여부로 채움과 글자색이 바뀐다(시안 저장 카드).
public struct GalpiChip: View {

    // MARK: - Property

    private let title: String
    private let count: Int?
    private let isSelected: Bool

    // MARK: - Function

    public init(_ title: String, count: Int? = nil, isSelected: Bool = false) {
        self.title = title
        self.count = count
        self.isSelected = isSelected
    }

    /// VoiceOver 라벨 — 조판 그대로 읽으면 "#개발 12" 라 12 가 무엇인지 알 수 없다.
    static func accessibilityLabel(title: String, count: Int?) -> String {
        guard let count else { return title }
        return "\(title), \(count)개"
    }

    // MARK: - Body

    public var body: some View {
        HStack(spacing: 5) {
            Text(title)
                .galpiFont(12, .semibold)
                .foregroundStyle(isSelected ? GalpiColor.main : GalpiColor.text)

            if let count {
                Text("\(count)")
                    .galpiFont(12, .semibold)
                    .foregroundStyle(GalpiColor.textSecondary)
            }
        }
        .padding(.horizontal, 11)
        // 고정 높이는 하한으로만 쓴다 — 상한으로 쓰면 큰 글자에서 글씨가 눌린다.
        // 기본 배율에서는 16(글자) + 14(여백) = 30 으로 지금 모습과 같다.
        .padding(.vertical, 7)
        .frame(minHeight: 30)
        // 높이가 커지면 반경 15 는 더 이상 캡슐이 아니다.
        .background(
            isSelected ? GalpiColor.tint : GalpiColor.surface,
            in: .capsule
        )
        .galpiShadow(.chip)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(Self.accessibilityLabel(title: title, count: count))
    }
}

// MARK: - 진행 트랙

/// '이번 주 소비율' 막대. 트랙 8pt 캡슐, 채움은 `$main` → `#7DA0F7` 가로 그라데이션 캡슐.
public struct GalpiProgressTrack: View {

    // MARK: - Property

    private let progress: Double

    // MARK: - Function

    public init(progress: Double) {
        self.progress = min(max(progress, 0), 1)
    }

    // MARK: - Body

    public var body: some View {
        Capsule()
            .fill(GalpiColor.thumbnail)
            .overlay(alignment: .leading) {
                GalpiFractionLayout(fraction: progress) {
                    Capsule().fill(
                        LinearGradient(
                            colors: [GalpiColor.main, GalpiMascot.gradientTop],
                            startPoint: .leading,
                            endPoint: .trailing
                        )
                    )
                }
            }
            .frame(height: 8)
            .accessibilityHidden(true)
    }
}

/// 제안된 폭의 일부만 자식에게 내주는 레이아웃.
///
/// 채움 폭은 트랙 폭을 알아야 나오는데 프로젝트 규칙상 `GeometryReader` 를 쓸 수 없다.
/// `Layout` 은 제안 폭을 그대로 받으므로 비율 계산이 배치 단계에서 끝나고,
/// `scaleEffect` 와 달리 캡슐 양 끝의 둥근 모양이 눌리지 않는다.
struct GalpiFractionLayout: Layout {

    // MARK: - Property

    /// 자식이 차지할 폭의 비율(0~1).
    let fraction: Double

    // MARK: - Function

    /// 트랙 위에 겹치는 자리라 제안된 크기를 그대로 차지한다.
    func sizeThatFits(
        proposal: ProposedViewSize,
        subviews: Subviews,
        cache: inout ()
    ) -> CGSize {
        proposal.replacingUnspecifiedDimensions()
    }

    func placeSubviews(
        in bounds: CGRect,
        proposal: ProposedViewSize,
        subviews: Subviews,
        cache: inout ()
    ) {
        guard let fill = subviews.first else { return }
        fill.place(
            at: CGPoint(x: bounds.minX, y: bounds.midY),
            anchor: .leading,
            proposal: ProposedViewSize(
                width: Self.fillWidth(
                    of: bounds.width, fraction: fraction, minimum: bounds.height
                ),
                height: bounds.height
            )
        )
    }

    /// 0%·100% 를 포함해 트랙 밖으로 넘치지 않는 채움 폭.
    ///
    /// 0 보다 크면 `minimum`(막대 높이) 아래로 줄이지 않는다 — 그보다 짧은 캡슐은 양 끝이
    /// 둥글지 못하고 세로로 눌린 점이 된다.
    static func fillWidth(of width: CGFloat, fraction: Double, minimum: CGFloat = 0) -> CGFloat {
        let track = max(width, 0)
        let clamped = min(max(fraction, 0), 1)
        guard clamped > 0 else { return 0 }
        return min(max(track * clamped, minimum), track)
    }
}

// MARK: - 썸네일

/// 링크 썸네일. 이미지가 없으면 바탕 위에 출처·폴더 글리프를 얹는다.
///
/// 폴더 파스텔을 넘기면 바탕은 `background` → `wash` 사선 그라데이션, 글리프는 `foreground`.
/// 넘기지 않으면 시안 기본형(`$thumb` 위 `glyph`)이다.
public struct GalpiThumbnail: View {

    // MARK: - Property

    private let imageData: Data?
    private let symbol: String
    private let pastel: GalpiPastel?
    private let cornerRadius: CGFloat
    private let glyphSize: CGFloat

    /// 디코드를 끝낸 이미지. `body` 안에서 `UIImage(data:)` 를 부르면 목록을 스크롤하는
    /// 동안 같은 데이터를 다시 디코드한다.
    @State private var decoded: UIImage?

    // MARK: - Function

    public init(
        imageData: Data?,
        symbol: String,
        cornerRadius: CGFloat,
        glyphSize: CGFloat,
        pastel: GalpiPastel? = nil
    ) {
        self.imageData = imageData
        self.symbol = symbol
        self.pastel = pastel
        self.cornerRadius = cornerRadius
        self.glyphSize = glyphSize
    }

    // MARK: - Body

    public var body: some View {
        Group {
            if let decoded {
                // `scaledToFill()` 은 확대된 결과 크기를 자기 크기로 보고해 `clipShape` 가
                // 무력해진다. `Color.clear` 로 제안 크기를 고정하고 이미지는 오버레이로 얹는다.
                Color.clear.overlay {
                    Image(uiImage: decoded)
                        .resizable()
                        .scaledToFill()
                }
            } else {
                Rectangle().fill(placeholderFill).overlay {
                    // 이미지가 올 자리면 디코드가 끝날 때까지 빈 플레이스홀더로 둔다 —
                    // 한 프레임 동안 출처 글리프가 번쩍이는 게 더 눈에 걸린다.
                    if imageData == nil {
                        Image(systemName: symbol)
                            .font(.system(size: glyphSize, weight: .medium))
                            .foregroundStyle(pastel?.foreground ?? GalpiColor.glyph)
                    }
                }
            }
        }
        .clipShape(.rect(cornerRadius: cornerRadius))
        // 메타데이터가 나중에 채워지는 경로(nil → 값)도 id 가 바뀌어 다시 돈다.
        .task(id: imageData) { decoded = await Self.decode(imageData) }
    }

    private var placeholderFill: AnyShapeStyle {
        guard let pastel else { return AnyShapeStyle(GalpiColor.thumbnail) }
        return AnyShapeStyle(
            LinearGradient(
                colors: [pastel.background, pastel.wash],
                startPoint: .topLeading,
                endPoint: .bottomTrailing
            )
        )
    }

    /// `byPreparingForDisplay()` 가 백그라운드에서 디코드까지 끝낸다. 실패하면 원본을 쓴다.
    private static func decode(_ data: Data?) async -> UIImage? {
        guard let data, let image = UIImage(data: data) else { return nil }
        return await image.byPreparingForDisplay() ?? image
    }
}

// MARK: - 버튼 스타일

/// 누르는 동안 살짝 줄고 흐려지는 공용 버튼 스타일.
///
/// `.plain` 은 누름 피드백이 아예 없어 탭이 먹었는지 알 수 없다. 제스처 모멘텀이 없는
/// 탭 피드백이라 스프링은 바운스 없이(`bounce: 0`) 쓴다. '동작 줄이기'가 켜져 있으면
/// 크기 변화만 빼고 투명도 변화는 남겨 피드백 자체는 유지한다.
public struct GalpiPressableButtonStyle: ButtonStyle {

    // MARK: - Function

    public init() {}

    public func makeBody(configuration: Configuration) -> some View {
        Feedback(configuration: configuration)
    }

    /// 누름 중 배율 — '동작 줄이기'가 켜져 있으면 크기는 그대로 두고 투명도만 바꾼다.
    static func pressedScale(isPressed: Bool, reduceMotion: Bool) -> CGFloat {
        isPressed && !reduceMotion ? 0.97 : 1
    }

    /// `@Environment` 는 `ButtonStyle` 본체에서 갱신되지 않아 뷰로 한 겹 감싼다.
    private struct Feedback: View {

        // MARK: - Property

        let configuration: ButtonStyleConfiguration

        @Environment(\.accessibilityReduceMotion) private var reduceMotion

        private var scale: CGFloat {
            GalpiPressableButtonStyle.pressedScale(
                isPressed: configuration.isPressed,
                reduceMotion: reduceMotion
            )
        }

        // MARK: - Body

        var body: some View {
            configuration.label
                .scaleEffect(scale)
                .opacity(configuration.isPressed ? 0.9 : 1)
                .animation(GalpiMotion.stateChange, value: configuration.isPressed)
        }
    }
}

public extension ButtonStyle where Self == GalpiPressableButtonStyle {

    /// 누름 피드백이 있는 기본 버튼 스타일 — 앱의 `.plain` 자리를 이것으로 바꾼다.
    static var galpiPressable: Self { .init() }
}

// MARK: - 주요 버튼

/// '원문 열기' · '저장하기' — 최소 54pt 높이의 캡슐, `$main` 채움.
public struct GalpiPrimaryButton: View {

    // MARK: - Property

    private let title: String
    private let symbol: String?
    private let handler: () -> Void

    // MARK: - Function

    public init(_ title: String, symbol: String? = nil, handler: @escaping () -> Void) {
        self.title = title
        self.symbol = symbol
        self.handler = handler
    }

    // MARK: - Body

    public var body: some View {
        Button(action: handler) {
            HStack(spacing: 8) {
                Text(title).galpiFont(16, .bold)
                if let symbol {
                    Image(systemName: symbol).galpiFont(17, .semibold)
                }
            }
            .foregroundStyle(.white)
            // 54 는 하한이다 — 고정 높이로 두면 큰 글자에서 라벨이 눌린다.
            .padding(.vertical, 14)
            .frame(maxWidth: .infinity, minHeight: 54)
            .background(GalpiColor.main, in: .capsule)
            .galpiShadow(.primaryButton)
        }
        .buttonStyle(.galpiPressable)
    }
}

// MARK: - 리스트 구분선

/// 카드 안쪽 행 사이 1pt 선. 시안은 좌우 여백 없이 카드 폭 전체를 가른다.
public struct GalpiSeparator: View {

    // MARK: - Property

    private let leadingInset: CGFloat

    /// 29% 알파 선은 '대비 증가'를 켠 사용자에게 사실상 사라진다 — 불투명 장식색으로 바꾼다.
    @Environment(\.colorSchemeContrast) private var contrast

    // MARK: - Function

    public init(leadingInset: CGFloat = 0) {
        self.leadingInset = leadingInset
    }

    // MARK: - Body

    public var body: some View {
        (contrast == .increased ? GalpiColor.textTertiary : GalpiColor.separator)
            .frame(height: 1)
            .padding(.leading, leadingInset)
    }
}
