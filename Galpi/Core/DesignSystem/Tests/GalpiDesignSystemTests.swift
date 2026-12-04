//
//  GalpiDesignSystemTests.swift
//  GalpiDesignSystemTests
//
//  Created by euijjang97 on 9/1/26.
//

import Foundation
import Testing

@testable import GalpiDesignSystem

/// 0~255 표기를 0~1 성분으로.
private func components(_ red: Double, _ green: Double, _ blue: Double) -> [Double] {
    [red / 255, green / 255, blue / 255]
}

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

    /// 노랑·흰색처럼 밝은 색을 골라도 배지 아이콘이 배경 위에서 읽혀야 한다.
    @Test(
        "어떤 색을 골라도 전경 대비가 3:1 을 넘는다",
        arguments: [
            "#FFFF00", "#FFFFFF", "#FFFDE0", "#000000", "#2E5AE5", "#00C7BE",
        ]
    )
    func keepsForegroundReadable(hex: String) throws {
        let base = try #require(GalpiPastelDerivation.components(hex: hex))
        let background = GalpiPastelDerivation.backgroundComponents(base)
        let foreground = GalpiPastelDerivation.foregroundComponents(base, on: background)
        #expect(GalpiPastelDerivation.contrast(foreground, background) >= 3.0)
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
