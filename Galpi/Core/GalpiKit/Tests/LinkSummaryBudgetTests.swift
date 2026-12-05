//
//  LinkSummaryBudgetTests.swift
//  GalpiKitTests
//
//  Created by euijjang97 on 12/4/26.
//

import Foundation
import Testing

@testable import GalpiKit

// MARK: - 토큰 예산 환산

@Suite("요약 본문 토큰 예산")
struct LinkSummaryOverflowDropTests {

    @Test("예산을 넘겼으면 최소 1자는 줄인다 — 루프가 제자리에 머물면 안 된다")
    func dropsAtLeastOneCharacter() {
        let drop = DefaultLinkSummaryService.overflowDrop(
            promptCharacters: 100,
            promptTokens: 100,
            overflowTokens: 0,
            bodyCharacters: 50
        )

        #expect(drop == 1)
    }

    @Test("본문 길이보다 많이 자르지 않는다")
    func neverDropsMoreThanBody() {
        let drop = DefaultLinkSummaryService.overflowDrop(
            promptCharacters: 1_000,
            promptTokens: 500,
            overflowTokens: 10_000,
            bodyCharacters: 30
        )

        #expect(drop == 30)
    }

    @Test("측정된 '토큰당 문자'로 환산하고 여유를 얹는다")
    func scalesByMeasuredRatio() {
        // 1토큰 = 2자로 측정된 문서에서 100토큰이 넘쳤다 → 110토큰 × 2자 = 220자.
        let drop = DefaultLinkSummaryService.overflowDrop(
            promptCharacters: 2_000,
            promptTokens: 1_000,
            overflowTokens: 100,
            bodyCharacters: 1_000
        )

        #expect(drop == 220)
    }
}

// MARK: - 문자 예산 경로

@Suite("요약 본문 문자 예산")
struct LinkSummaryCharacterBudgetTests {

    @Test("지시문·프롬프트 틀을 뺀 몫만 본문에 준다")
    func leavesRoomForInstructionsAndFrame() {
        let fitted = DefaultLinkSummaryService.fittedBodyByCharacterBudget(
            String(repeating: "가", count: 5_000),
            heading: "제목",
            budget: 1_000
        )

        #expect(!fitted.isEmpty)
        #expect(fitted.count < 1_000)
    }

    @Test("예산이 틀만으로 차면 본문을 비운다 — 실패가 확정된 요청을 보내지 않는다")
    func yieldsEmptyBodyWhenFrameFillsBudget() {
        let fitted = DefaultLinkSummaryService.fittedBodyByCharacterBudget(
            String(repeating: "가", count: 5_000),
            heading: "제목",
            budget: 10
        )

        #expect(fitted.isEmpty)
    }

    @Test("예산 안에 들어오는 본문은 그대로 둔다")
    func keepsShortBody() {
        let fitted = DefaultLinkSummaryService.fittedBodyByCharacterBudget(
            "짧은 본문",
            heading: "제목",
            budget: 4_000
        )

        #expect(fitted == "짧은 본문")
    }
}
