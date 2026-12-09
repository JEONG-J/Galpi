//
//  TodayLinkPickerTests.swift
//  GalpiKitTests
//
//  Created by euijjang97 on 12/9/26.
//

import Foundation
import Testing

@testable import GalpiKit

/// 실행 지역·서머타임에 흔들리지 않게 UTC 로 고정한다.
private var utcCalendar: Calendar {
    var calendar = Calendar(identifier: .gregorian)
    calendar.timeZone = TimeZone(identifier: "UTC")!
    return calendar
}

private func utcDate(_ iso: String) -> Date {
    let formatter = ISO8601DateFormatter()
    formatter.timeZone = TimeZone(identifier: "UTC")
    return formatter.date(from: iso)!
}

private func makeLink(savedOn iso: String, lastViewedAt: Date? = nil) -> Link {
    Link(
        urlString: "https://example.com/\(UUID().uuidString)",
        createdAt: utcDate(iso),
        lastViewedAt: lastViewedAt
    )
}

@Suite("오늘의 갈피 선택")
struct TodayLinkPickerTests {

    @Test("같은 날이면 시각과 입력 순서가 달라도 같은 갈피를 고른다")
    func sameDaySamePick() {
        let links = [
            makeLink(savedOn: "2026-12-01T09:00:00Z"),
            makeLink(savedOn: "2026-12-02T09:00:00Z"),
            makeLink(savedOn: "2026-12-03T09:00:00Z"),
        ]

        let morning = TodayLinkPicker.pick(
            from: links,
            on: utcDate("2026-12-09T00:05:00Z"),
            calendar: utcCalendar
        )
        let night = TodayLinkPicker.pick(
            from: links.reversed(),
            on: utcDate("2026-12-09T23:55:00Z"),
            calendar: utcCalendar
        )

        #expect(morning != nil)
        #expect(morning?.id == night?.id)
    }

    @Test("후보가 둘 이상이면 다음 날에는 다른 갈피를 고른다")
    func nextDayRotates() {
        let links = [
            makeLink(savedOn: "2026-12-01T09:00:00Z"),
            makeLink(savedOn: "2026-12-02T09:00:00Z"),
        ]

        let today = TodayLinkPicker.pick(
            from: links,
            on: utcDate("2026-12-09T12:00:00Z"),
            calendar: utcCalendar
        )
        let tomorrow = TodayLinkPicker.pick(
            from: links,
            on: utcDate("2026-12-10T12:00:00Z"),
            calendar: utcCalendar
        )

        #expect(today != nil && tomorrow != nil)
        #expect(today?.id != tomorrow?.id)
    }

    @Test("후보가 없으면 nil")
    func emptyCandidates() {
        #expect(TodayLinkPicker.pick(from: [], on: .now, calendar: utcCalendar) == nil)
    }

    @Test("읽은 갈피와 보관한 갈피는 고르지 않는다")
    func excludesReadAndArchived() {
        let read = makeLink(savedOn: "2026-12-01T09:00:00Z", lastViewedAt: .now)
        let archived = makeLink(savedOn: "2026-12-02T09:00:00Z")
        archived.isArchived = true
        let unread = makeLink(savedOn: "2026-12-03T09:00:00Z")

        for offset in 0..<5 {
            let day = utcCalendar.date(
                byAdding: .day,
                value: offset,
                to: utcDate("2026-12-09T12:00:00Z")
            )!
            let picked = TodayLinkPicker.pick(
                from: [read, archived, unread],
                on: day,
                calendar: utcCalendar
            )
            #expect(picked?.id == unread.id)
        }

        #expect(
            TodayLinkPicker.pick(from: [read, archived], on: .now, calendar: utcCalendar) == nil
        )
    }
}
