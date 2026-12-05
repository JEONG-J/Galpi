//
//  GalpiTheme.swift
//  GalpiDesignSystem
//
//  Created by euijjang97 on 9/1/26.
//

import SwiftUI
import UIKit

/// 시안(`Galpi.pen`)의 디자인 변수를 그대로 옮긴 색 토큰.
///
/// 시안은 라이트 전용이라 다크 팔레트가 없다. 다크 대응은 시안이 나온 뒤에 붙이고,
/// 그때까지 앱은 `UIUserInterfaceStyle: Light` 로 라이트에 고정한다.
public enum GalpiColor {

    // MARK: - Property

    /// `$main` — 브랜드 블루.
    public static let main = Color(rgba: 0x2E5AE5FF)
    /// `$bg` — 화면 배경.
    public static let background = Color(rgba: 0xF2F5FCFF)
    /// `$surface` — 카드 배경.
    public static let surface = Color(rgba: 0xFFFFFFFF)
    /// `$thumb` — 썸네일 플레이스홀더.
    public static let thumbnail = Color(rgba: 0xE8EDF6FF)
    /// `$text` — 본문.
    public static let text = Color(rgba: 0x1C1C1EFF)
    /// `$text2` — 메타·캡션·사용자가 읽는 값.
    ///
    /// 알파를 얹지 않는다 — 같은 토큰이 `surface`(흰색)와 `background` 위에서 다른 대비를
    /// 내기 때문이다. 불투명 값으로 못 박아 최악값이 `background` 위 4.65:1 로 확정된다.
    /// 다만 그 둘 위에서만 보장된다 — `aiBox`·`tint` 위 글자는 `text` 나 `main` 을 쓴다.
    public static let textSecondary = Color(rgba: 0x6E6E73FF)
    /// `$text3` — **장식 전용**(셰브론·구분 점·비활성 글리프).
    ///
    /// 흰 배경 위 3.44:1 로 글자에는 모자란다. 사용자가 읽어야 하는 값은 `textSecondary`.
    /// '대비 증가'를 켜면 `textSecondary` 로 올라간다 — 장식이어도 길잡이 글리프가 흐려지지 않게.
    public static let textTertiary = Color(uiColor: UIColor { traits in
        UIColor(traits.accessibilityContrast == .high ? textSecondary : Color(rgba: 0x8A8A8FFF))
    })
    /// `$sep` — 구분선.
    public static let separator = Color(rgba: 0x3C3C434A)
    /// `$tint` — 선택된 칩·탭 채움.
    public static let tint = Color(rgba: 0x2E5AE51F)
    /// `$aibox` — AI 요약 박스 배경.
    public static let aiBox = Color(rgba: 0x2E5AE514)
    /// `$dash` — "새 폴더" 점선 테두리·파비콘 자리.
    public static let dash = Color(rgba: 0xB9C6EAFF)
    /// 파괴적 액션 문구 — 흰 글자와 5.62:1. 뜻은 '삭제·파괴' 하나다.
    public static let danger = Color(rgba: 0xC62828FF)

    /// 썸네일 자리에 얹는 글리프 색. 시안에 변수로는 없고 리터럴로 반복된다.
    public static let glyph = Color(rgba: 0x9AA8CCFF)

    /// 홈 히어로 워시의 시작색. 이 위 글자는 `text`(13.62:1)·`main`(4.53:1)만 쓴다 —
    /// `textSecondary` 는 4.06:1 로 모자란다. 이보다 진하게 바꾸면 `main` 이 4.5 아래로 내려간다.
    public static let heroWashTop = Color(rgba: 0xDCE6FFFF)
    /// 히어로 워시 0.55 지점 — `heroWashTop` 에서 `background` 로 넘어가는 중간 스톱.
    public static let heroWashMiddle = Color(rgba: 0xEAF0FFFF)
    /// **'돌아온 갈피' 전용** 코랄 — 히어로의 리본 표식과 미열람 카드의 점 표식에만 쓴다.
    ///
    /// 버튼·탭·링크·진행 막대·폴더 색에는 쓰지 않는다. 글자색이 아니라 채움 전용이다 —
    /// 흰 위 3.83:1·`heroWashTop` 위 3.07:1(라이트), `#1C1C1E` 위 6.67:1(다크)로
    /// 그래픽 기준 3:1 만 넘긴다.
    /// 색조 8°로 폴더 `red`(0°·`#C62828`)보다 밝고 `orange`(32°·`#A35800`)와 떨어져 있다.
    public static let returnAccent = Color(uiColor: UIColor { traits in
        UIColor(traits.userInterfaceStyle == .dark
            ? Color(rgba: 0xFF7A66FF)
            : Color(rgba: 0xE2513CFF))
    })
}

/// 코너 반경 — 요소의 패딩과 폭에서 나온 3단계. 네 번째 값은 만들지 않는다.
///
/// 칩·주요 버튼·인라인 pill 은 `.capsule` 을 쓰고, 스퀘어클 배지와 46pt 이하 썸네일은
/// `floor(size / 3)`, 스마트 리스트처럼 개수를 세는 원형 배지는 `size / 2` 를 직접 쓴다 —
/// 크기에서 바로 나오는 값이라 토큰으로 묶지 않는다.
public enum GalpiRadius {

    // MARK: - Property

    /// 그리드 셀·소형 컨테이너 — 패딩 8~10.
    public static let compact: CGFloat = 12
    /// 2열 카드·카드와 시트 안의 블록 — 패딩 12~14.
    public static let card: CGFloat = 16
    /// 화면 폭을 통째로 쓰는 1열 카드·전폭 미디어, 홈 미열람 캐러셀 카드 — 패딩 16~18.
    /// 캐러셀 카드는 홈의 주인공이라 폭과 상관없이 이 값을 쓴다.
    public static let prominent: CGFloat = 20
    /// 시트 표면 — 시스템 표면이라 3단계 밖에 둔다.
    public static let sheet: CGFloat = 38
}

/// 프로필 마스코트 일러스트의 색.
///
/// 시맨틱 UI 색과 한 네임스페이스에 두면 다른 화면에서 일러스트 색을 가져다 쓰게 되므로
/// `GalpiColor` 와 분리한다. 값은 시안(`Galpi.pen` Mascot 노드)의 스톱 그대로다.
public enum GalpiMascot {

    // MARK: - Property

    /// 몸통 그라데이션 — 위.
    public static let gradientTop = Color(rgba: 0x7DA0F7FF)
    /// 몸통 그라데이션 — 가운데.
    public static let gradientMiddle = Color(rgba: 0x3D63E8FF)
    /// 몸통 그라데이션 — 아래.
    public static let gradientBottom = Color(rgba: 0x1E3FBEFF)
    /// 볼 — `#FF9FC7` 를 60% 로.
    public static let blush = Color(rgba: 0xFF9FC799)
    /// 반짝임 — `#FFFFFF` 를 90% 로.
    public static let highlight = Color(rgba: 0xFFFFFFE6)
}

/// 시안의 텍스트 스타일을 Dynamic Type 배율에 얹는 모디파이어.
///
/// 시안은 Noto Sans KR 를 쓰지만 폰트 파일이 레포에 없고 iOS 기본 폰트에도 없다.
/// 지금은 시스템 폰트로 그리고, 폰트를 넣게 되면 이 구조체 한 곳만 고치면 된다.
///
/// 시안 포인트 값(34/21/19/18/17/15/14/13/12)은 그대로 쓰고 `@ScaledMetric` 으로 배율만
/// 얹는다. `Font.system(_ style:)` 로 바꾸면 시안의 크기 리듬이 깨진다.
public struct GalpiFontModifier: ViewModifier {

    // MARK: - Property

    @ScaledMetric private var size: CGFloat
    private let weight: Font.Weight

    // MARK: - Function

    public init(size: CGFloat, weight: Font.Weight, relativeTo textStyle: Font.TextStyle) {
        self._size = ScaledMetric(wrappedValue: size, relativeTo: textStyle)
        self.weight = weight
    }

    // MARK: - Body

    public func body(content: Content) -> some View {
        content.font(.system(size: size, weight: weight))
    }
}

public extension View {

    /// 시안 포인트 값을 Dynamic Type 배율에 맞춰 키운 시스템 폰트.
    ///
    /// `relativeTo` 는 어떤 텍스트 스타일의 배율을 따를지 고른다 — 본문·메타는 기본값
    /// `.body`, 라지 타이틀(34)·제목(21/19/18)은 호출부에서 성격에 맞는 스타일을 넘긴다.
    func galpiFont(
        _ size: CGFloat,
        _ weight: Font.Weight,
        relativeTo textStyle: Font.TextStyle = .body
    ) -> some View {
        modifier(GalpiFontModifier(size: size, weight: weight, relativeTo: textStyle))
    }
}

/// 시안의 그림자 토큰. `blur` 는 디자인 툴 기준값이라 SwiftUI `radius` 로는 절반을 쓴다.
public struct GalpiShadow: Sendable {

    // MARK: - Property

    public let color: Color
    public let blur: CGFloat
    public let y: CGFloat

    /// 미열람 카드 — blur16 `#2E5AE514` (0,4)
    public static let unreadCard = GalpiShadow(color: Color(rgba: 0x2E5AE514), blur: 16, y: 4)
    /// 주간 통계·설정 카드 — blur10 `#2E5AE50D` (0,2)
    public static let card = GalpiShadow(color: Color(rgba: 0x2E5AE50D), blur: 10, y: 2)
    /// 태그 칩 — blur6 `#2E5AE50D` (0,1)
    public static let chip = GalpiShadow(color: Color(rgba: 0x2E5AE50D), blur: 6, y: 1)
    /// 미열람 캐러셀 카드 — 폴더 전경색 18% · blur20 (0,8). 주황 폴더 카드는 주황빛 그림자를 받는다.
    public static func tinted(_ pastel: GalpiPastel) -> GalpiShadow {
        GalpiShadow(color: pastel.foreground.opacity(0.18), blur: 20, y: 8)
    }
    /// 프로필 카드 — blur14 `#2E5AE514` (0,3)
    public static let profileCard = GalpiShadow(color: Color(rgba: 0x2E5AE514), blur: 14, y: 3)
    /// 마스코트 — blur12 `#2E5AE53D` (0,4)
    public static let mascot = GalpiShadow(color: Color(rgba: 0x2E5AE53D), blur: 12, y: 4)
    /// 토글 손잡이 — blur3 `#00000026` (0,1)
    public static let toggleKnob = GalpiShadow(color: Color(rgba: 0x00000026), blur: 3, y: 1)
    /// 주요 액션 버튼 — blur14 `#2E5AE54D` (0,4)
    public static let primaryButton = GalpiShadow(color: Color(rgba: 0x2E5AE54D), blur: 14, y: 4)
}

public extension View {
    func galpiShadow(_ shadow: GalpiShadow) -> some View {
        self.shadow(color: shadow.color, radius: shadow.blur / 2, x: 0, y: shadow.y)
    }
}

/// 모션 토큰 — 앱의 움직임은 저장·열람이라는 실제 상태 변화와 홈 첫 진입 1회에만 붙는다.
/// 계속 도는(반복) 모션은 두지 않는다.
public enum GalpiMotion {
    /// 저장·열람처럼 상태가 실제로 바뀔 때만 쓴다. 장식 전환에는 쓰지 않는다.
    public static let stateChange = Animation.spring(duration: 0.3, bounce: 0)
    /// 홈 첫 진입(세션당 1회)과 저장된 카드가 꽂히는 순간 전용. 누름·상태 전환은 `stateChange`.
    public static let lively = Animation.spring(duration: 0.45, bounce: 0.2)
}

public extension Color {
    /// `0xRRGGBBAA` 리터럴 — 시안 변수를 눈으로 대조할 수 있게 알파까지 한 값에 담는다.
    init(rgba: UInt32) {
        self.init(
            .sRGB,
            red: Double((rgba >> 24) & 0xFF) / 255,
            green: Double((rgba >> 16) & 0xFF) / 255,
            blue: Double((rgba >> 8) & 0xFF) / 255,
            opacity: Double(rgba & 0xFF) / 255
        )
    }
}

public extension Color {
    /// `#RRGGBB` 문자열로 만든 색. 형식이 어긋나면 nil.
    init?(galpiHex: String) {
        guard let rgb = GalpiPastelDerivation.components(hex: galpiHex) else { return nil }
        self.init(.sRGB, red: rgb[0], green: rgb[1], blue: rgb[2])
    }

    /// ColorPicker 가 준 색을 `#RRGGBB` 로 — `Folder.colorName` 에 그대로 저장한다.
    func galpiHex(in environment: EnvironmentValues) -> String {
        GalpiPastelDerivation.hex(resolve(in: environment))
    }
}

/// 사용자가 고른 `#RRGGBB` 하나에서 배지 전경·배경을 만든다.
///
/// 시안 12색의 배경은 "전경색을 흰색과 12% 로 섞은 것"이다 — `#2E5AE5` → `#E8EDFC`,
/// `#FF3B30` → `#FFE8E6` 가 모두 이 비율로 재현된다. 커스텀 색도 같은 규칙을 쓴다.
/// 다만 노란색처럼 밝은 색을 고르면 아이콘이 배경에 묻히므로, 대비가 4.5:1(WCAG 본문
/// 기준)을 넘을 때까지 전경을 어둡게 죈다. 배경은 고른 색 그대로 두어 색감을 지킨다.
enum GalpiPastelDerivation {

    // MARK: - Property

    /// 배경에 남는 원색 비율 — 시안 12색 표를 역산한 값.
    private static let backgroundTint = 0.12
    /// 전경이 배경 위에서 읽히는 최소 대비.
    ///
    /// `GalpiPastel.foreground` 는 아이콘 전용이 아니라 배지 글자·스와이프 버튼 채움에도
    /// 쓰인다. 12pt bold 는 WCAG 의 큰 텍스트가 아니라 본문 기준(4.5)을 따라야 한다.
    private static let minimumContrast = 4.5
    /// 대비가 모자랄 때 전경을 한 번에 죄는 비율.
    private static let darkenStep = 0.85

    // MARK: - Function

    /// 하나의 hex 에서 배지 전경·배경을 만든다. 형식이 어긋나면 nil.
    static func derive(hex: String) -> (foreground: Color, background: Color)? {
        guard let base = components(hex: hex) else { return nil }
        let background = backgroundComponents(base)
        return (color(foregroundComponents(base, on: background)), color(background))
    }

    /// `#RRGGBB` / `RRGGBB` → 0~1 sRGB 3성분. 형식이 어긋나면 nil.
    static func components(hex: String) -> [Double]? {
        let digits = hex.hasPrefix("#") ? String(hex.dropFirst()) : hex
        guard digits.count == 6,
              digits.allSatisfy(\.isHexDigit),
              let value = UInt32(digits, radix: 16)
        else { return nil }
        return [
            Double((value >> 16) & 0xFF) / 255,
            Double((value >> 8) & 0xFF) / 255,
            Double(value & 0xFF) / 255,
        ]
    }

    /// 썸네일 띠 그라데이션 끝점(wash) — 원색을 흰색과 24% 로 섞은 값.
    ///
    /// 배경이 원색 12% 이므로 24% 는 `2 × 배경 − 1` 로 배경에서 바로 나온다. 원색이 없는 시안
    /// 13색도 배경 하나로 같은 규칙을 탄다.
    static func washComponents(background: [Double]) -> [Double] {
        background.map { min(max($0 * 2 - 1, 0), 1) }
    }

    /// 고른 색을 흰색 쪽으로 밀어 만든 연한 배경.
    static func backgroundComponents(_ base: [Double]) -> [Double] {
        base.map { $0 * backgroundTint + (1 - backgroundTint) }
    }

    /// 배경 위에서 최소 대비를 넘길 때까지 어둡게 죈 전경.
    static func foregroundComponents(_ base: [Double], on background: [Double]) -> [Double] {
        var foreground = base
        while contrast(foreground, background) < minimumContrast,
              foreground.contains(where: { $0 > 0.004 }) {
            foreground = foreground.map { $0 * darkenStep }
        }
        return foreground
    }

    /// WCAG 상대 휘도.
    static func relativeLuminance(_ rgb: [Double]) -> Double {
        let linear = rgb.map { channel in
            channel <= 0.03928 ? channel / 12.92 : pow((channel + 0.055) / 1.055, 2.4)
        }
        return 0.2126 * linear[0] + 0.7152 * linear[1] + 0.0722 * linear[2]
    }

    /// WCAG 명암비 — 1.0(같은 색) ~ 21.0(흑백).
    static func contrast(_ one: [Double], _ other: [Double]) -> Double {
        let first = relativeLuminance(one)
        let second = relativeLuminance(other)
        return (max(first, second) + 0.05) / (min(first, second) + 0.05)
    }

    /// `Color.Resolved` → `#RRGGBB`. 색 영역 밖 성분은 0~1 로 자른다.
    static func hex(_ resolved: Color.Resolved) -> String {
        [resolved.red, resolved.green, resolved.blue]
            .map { String(format: "%02X", Int((min(max(Double($0), 0), 1) * 255).rounded())) }
            .reduce("#", +)
    }

    private static func color(_ rgb: [Double]) -> Color {
        Color(.sRGB, red: rgb[0], green: rgb[1], blue: rgb[2])
    }
}
