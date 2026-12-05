//
//  GalpiDesignSystemTests.swift
//  GalpiDesignSystemTests
//
//  Created by euijjang97 on 9/1/26.
//

import Foundation
import SwiftUI
import Testing
import UIKit

@testable import GalpiDesignSystem

/// 0~255 표기를 0~1 성분으로.
private func components(_ red: Double, _ green: Double, _ blue: Double) -> [Double] {
    [red / 255, green / 255, blue / 255]
}

/// 토큰 색을 0~1 성분으로 되돌린다 — 리터럴을 복사하지 않고 실제 토큰을 읽는다.
private func components(of color: Color) -> [Double]? {
    GalpiPastelDerivation.components(hex: color.galpiHex(in: EnvironmentValues()))
}

/// 시안이 정한 파스텔 13색. 폴더·스마트 리스트·설정 배지가 전부 이 안에서 고른다.
private let designPalette: [GalpiPastel] = [
    .red, .orange, .yellow, .green, .mint, .teal, .cyan,
    .blue, .indigo, .purple, .pink, .brown, .gray,
]

// MARK: - 커스텀 폴더 색 파생

@Suite("커스텀 폴더 색 파생")
struct GalpiPastelDerivationTests {

    @Test(
        "hex 를 0~1 sRGB 성분으로 읽는다",
        arguments: [
            ("#2E5AE5", components(46, 90, 229)),
            ("2e5ae5", components(46, 90, 229)),
            ("#FFFFFF", [1.0, 1.0, 1.0]),
            ("#000000", [0.0, 0.0, 0.0]),
        ]
    )
    func parsesHex(hex: String, expected: [Double]) throws {
        #expect(try #require(GalpiPastelDerivation.components(hex: hex)) == expected)
    }

    @Test(
        "hex 가 아니면 nil — 이 경우 GalpiPastel 은 blue 로 떨어진다",
        arguments: ["blue", "", "#12345", "#1234567", "#GGGGGG", "12 34 56"]
    )
    func rejectsNonHex(name: String) {
        #expect(GalpiPastelDerivation.components(hex: name) == nil)
    }

    /// 커스텀 색 배경이 시안 12색의 전경↔배경 관계를 그대로 재현하는지.
    @Test(
        "파생 배경이 시안 12색 표와 같은 톤이다",
        arguments: [
            (components(46, 90, 229), components(232, 237, 252)),   // blue
            (components(255, 59, 48), components(255, 232, 230)),   // red
            (components(162, 132, 94), components(243, 238, 232)),  // brown
            (components(142, 142, 147), components(240, 240, 243)), // gray
        ]
    )
    func derivesBackgroundLikeDesignTable(base: [Double], expected: [Double]) {
        let derived = GalpiPastelDerivation.backgroundComponents(base)
        for (actual, target) in zip(derived, expected) {
            #expect(abs(actual - target) < 0.03)
        }
    }

    /// 노랑·흰색처럼 밝은 색을 골라도 전경이 배경 위에서 읽혀야 한다. 전경은 아이콘
    /// 전용이 아니라 글자로도 쓰이므로 큰 텍스트(3:1)가 아니라 본문 기준을 따른다.
    @Test(
        "어떤 색을 골라도 전경 대비가 4.5:1 을 넘는다",
        arguments: [
            "#FFFF00", "#FFFFFF", "#FFFDE0", "#000000", "#2E5AE5", "#00C7BE",
        ]
    )
    func keepsForegroundReadable(hex: String) throws {
        let base = try #require(GalpiPastelDerivation.components(hex: hex))
        let background = GalpiPastelDerivation.backgroundComponents(base)
        let foreground = GalpiPastelDerivation.foregroundComponents(base, on: background)
        #expect(GalpiPastelDerivation.contrast(foreground, background) >= 4.5)
    }
}

// MARK: - 파스텔 13색 전경 대비

@Suite("파스텔 13색 전경 대비")
struct GalpiPastelForegroundContrastTests {

    /// `GalpiPastel.foreground` 는 아이콘 전용이 아니다 — 미열람 카드의 날짜 배지(12pt
    /// bold)·스와이프 버튼 채움처럼 글자 색으로도 쓰인다. 그래서 자기 배경 위에서도,
    /// 흰 카드 위에서도 본문 기준 4.5:1 을 넘어야 한다.
    @Test(
        "13색 전경이 자기 배경 위와 흰 배경 위에서 모두 4.5:1 을 넘는다",
        arguments: designPalette
    )
    func keepsForegroundReadableAsText(pastel: GalpiPastel) throws {
        let foreground = try #require(components(of: pastel.foreground))
        let background = try #require(components(of: pastel.background))

        #expect(GalpiPastelDerivation.contrast(foreground, background) >= 4.5)
        #expect(GalpiPastelDerivation.contrast(foreground, [1, 1, 1]) >= 4.5)
    }
}

// MARK: - 썸네일 띠 wash

@Suite("썸네일 띠 wash 대비")
struct GalpiPastelWashContrastTests {

    /// 홈 카드 띠는 `background` → `wash` 그라데이션 위에 `foreground` 글리프를 얹는다.
    /// 가장 진한 끝점(wash) 위에서도 아이콘 기준 3:1 을 넘어야 한다.
    @Test(
        "13색과 커스텀 hex 의 전경이 wash 위에서 3:1 을 넘는다",
        arguments: designPalette + [
            GalpiPastel(name: "#FFFF00"), GalpiPastel(name: "#FFFFFF"),
            GalpiPastel(name: "#00C7BE"), GalpiPastel(name: "#000000"),
        ]
    )
    func keepsGlyphVisibleOnWash(pastel: GalpiPastel) throws {
        let foreground = try #require(components(of: pastel.foreground))
        let wash = try #require(components(of: pastel.wash))

        #expect(GalpiPastelDerivation.contrast(foreground, wash) >= 3.0)
    }

    /// wash 는 원색 24% 혼합 — 원색 12% 인 배경보다 원색 쪽으로 정확히 두 배 간다.
    @Test("wash 는 원색을 흰색과 24% 로 섞은 색이다")
    func mixesTwiceTheBackgroundTint() throws {
        let base = try #require(GalpiPastelDerivation.components(hex: "#FF9500"))
        let wash = GalpiPastelDerivation.washComponents(
            background: GalpiPastelDerivation.backgroundComponents(base)
        )
        for (actual, channel) in zip(wash, base) {
            #expect(abs(actual - (channel * 0.24 + 0.76)) < 0.000_001)
        }
    }
}

// MARK: - 대비 증가

@Suite("대비 증가 색")
struct GalpiContrastColorTests {

    /// '대비 증가'를 켜면 장식 글리프 색이 `textSecondary` 로 올라가야 한다.
    @Test("textTertiary 는 대비 증가에서 textSecondary 로 바뀐다")
    func raisesTertiaryOnHighContrast() {
        let normalTraits = UITraitCollection(accessibilityContrast: .normal)
        let highTraits = UITraitCollection(accessibilityContrast: .high)
        let tertiary = UIColor(GalpiColor.textTertiary)
        let normal = tertiary.resolvedColor(with: normalTraits)
        let high = tertiary.resolvedColor(with: highTraits)
        let secondary = UIColor(GalpiColor.textSecondary).resolvedColor(with: highTraits)

        #expect(normal.cgColor.components != high.cgColor.components)
        #expect(high.cgColor.components == secondary.cgColor.components)
    }
}

// MARK: - 흐름 배치

@Suite("흐름 배치 행 분할")
struct GalpiFlowLayoutTests {

    private let sizes = Array(repeating: CGSize(width: 40, height: 20), count: 5)

    /// 폭 100 에 40pt 칩은 간격 8 을 끼워 두 개까지 들어간다 → 5개면 3줄.
    @Test("폭이 모자라면 다음 줄로 넘긴다")
    func wrapsWhenWidthRunsOut() {
        let rows = GalpiFlowLayout(spacing: 8, lineSpacing: 8).layout(sizes: sizes, maxWidth: 100)

        #expect(rows.map(\.indices) == [[0, 1], [2, 3], [4]])
        #expect(rows.map(\.y) == [0, 28, 56])
    }

    /// 캐시가 같은 제안 폭에서 다른 결과를 돌려주면 레이아웃이 패스마다 떨린다.
    @Test("같은 제안 폭이면 같은 행 분할이 나온다")
    func repeatsSameLayoutForSameWidth() {
        let layout = GalpiFlowLayout(spacing: 8, lineSpacing: 8)

        #expect(layout.layout(sizes: sizes, maxWidth: 100)
            == layout.layout(sizes: sizes, maxWidth: 100))
    }
}

// MARK: - 진행 트랙

@Suite("진행 트랙 채움 폭")
struct GalpiFractionLayoutTests {

    @Test(
        "비율만큼의 폭을 주고 0~1 밖은 잘라낸다",
        arguments: [
            (0.0, 0.0),
            (0.5, 150.0),
            (1.0, 300.0),
            (-0.3, 0.0),
            (1.4, 300.0),
        ]
    )
    func clampsFillWidth(fraction: Double, expected: CGFloat) {
        #expect(GalpiFractionLayout.fillWidth(of: 300, fraction: fraction) == expected)
    }

    /// 1~2% 처럼 짧은 채움도 막대 높이만큼은 남아야 캡슐 양 끝이 둥글다. 0 은 그대로 0.
    @Test(
        "채움이 있으면 최소 폭은 막대 높이, 없으면 0",
        arguments: [(0.0, 0.0), (0.01, 8.0), (0.5, 150.0), (1.0, 300.0)]
    )
    func keepsCapsuleRoundWhenShort(fraction: Double, expected: CGFloat) {
        #expect(GalpiFractionLayout.fillWidth(of: 300, fraction: fraction, minimum: 8) == expected)
    }

    /// 레이아웃 제안 폭이 아직 정해지지 않은 패스에서 음수 폭이 나오지 않아야 한다.
    @Test("폭이 0 이하면 채움도 0")
    func neverReturnsNegativeWidth() {
        #expect(GalpiFractionLayout.fillWidth(of: 0, fraction: 1) == 0)
        #expect(GalpiFractionLayout.fillWidth(of: -10, fraction: 1) == 0)
    }
}

// MARK: - 누름 피드백

@Suite("누름 피드백 버튼 스타일")
struct GalpiPressableButtonStyleTests {

    @Test(
        "누르는 동안만 줄어들고, '동작 줄이기'가 켜지면 크기는 그대로다",
        arguments: [
            (false, false, 1.0),
            (true, false, 0.97),
            (true, true, 1.0),
            (false, true, 1.0),
        ]
    )
    func scalesOnlyWhilePressed(isPressed: Bool, reduceMotion: Bool, expected: CGFloat) {
        let scale = GalpiPressableButtonStyle.pressedScale(
            isPressed: isPressed,
            reduceMotion: reduceMotion
        )

        #expect(scale == expected)
    }
}

// MARK: - 칩 접근성 라벨

@Suite("칩 접근성 라벨")
struct GalpiChipAccessibilityLabelTests {

    @Test("개수가 있으면 무엇을 세는 숫자인지 함께 읽는다")
    func readsCountAsCount() {
        #expect(GalpiChip.accessibilityLabel(title: "#개발", count: 12) == "#개발, 12개")
        #expect(GalpiChip.accessibilityLabel(title: "#개발", count: 0) == "#개발, 0개")
    }

    @Test("개수가 없으면 제목만 읽는다")
    func readsTitleOnlyWithoutCount() {
        #expect(GalpiChip.accessibilityLabel(title: "#개발", count: nil) == "#개발")
    }
}
