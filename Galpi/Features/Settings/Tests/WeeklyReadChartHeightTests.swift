//
//  WeeklyReadChartHeightTests.swift
//  SettingsPresentationTests
//
//  Created by euijjang97 on 12/4/26.
//

import CoreGraphics
import Testing

@testable import SettingsPresentation

@Suite("주간 차트 막대 높이")
struct WeeklyReadChartHeightTests {

    @Test("0건인 날은 1건인 날보다 낮다")
    func emptyDayIsShorterThanSingleRead() {
        let empty = WeeklyReadChart.barHeight(count: 0, peak: 5, minimum: 6, maximum: 64)
        let single = WeeklyReadChart.barHeight(count: 1, peak: 5, minimum: 6, maximum: 64)
        #expect(empty < single)
        #expect(empty == 3)
    }

    @Test("한 주가 전부 0건이어도 흔적 막대만 남는다")
    func emptyWeekKeepsTraceBar() {
        #expect(WeeklyReadChart.barHeight(count: 0, peak: 0, minimum: 6, maximum: 64) == 3)
    }

    @Test("최대치인 날은 상한 높이까지 찬다")
    func peakDayFillsMaximum() {
        #expect(WeeklyReadChart.barHeight(count: 5, peak: 5, minimum: 6, maximum: 64) == 64)
    }
}
