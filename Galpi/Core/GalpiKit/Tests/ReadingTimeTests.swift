//
//  ReadingTimeTests.swift
//  GalpiKitTests
//
//  Created by euijjang97 on 12/9/26.
//

import Foundation
import Testing

@testable import GalpiKit

private let start = Date(timeIntervalSince1970: 1_800_000_000)

private func makeLink(
    title: String = "제목",
    readingMinutes: Int?,
    daysAgo: Int = 0,
    isRead: Bool = false
) -> Link {
    Link(
        urlString: "https://galpi.test/\(UUID().uuidString)",
        title: title,
        readingMinutes: readingMinutes,
        createdAt: start.addingTimeInterval(-Double(daysAgo) * 86_400),
        lastViewedAt: isRead ? start : nil
    )
}

// MARK: - 계산

@Suite("읽기 시간 계산")
struct ReadingTimeMinutesTests {

    @Test("본문이 없거나 본문으로 치기 짧으면 재지 않는다", arguments: [
        0, LinkPageExtractor.minimumBodyLength - 1,
    ])
    func returnsNilForMissingBody(characterCount: Int) {
        #expect(ReadingTime.minutes(characterCount: characterCount) == nil)
    }

    @Test("1분이 안 되는 본문도 1분으로 보여 준다")
    func roundsUpToOneMinute() {
        #expect(ReadingTime.minutes(characterCount: LinkPageExtractor.minimumBodyLength) == 1)
    }

    @Test("0.5분 미만은 버리고 0.5분부터 올린다", arguments: [
        (749, 1), (750, 2), (1_249, 2), (1_250, 3), (2_500, 5),
    ])
    func roundsHalfUp(characterCount: Int, expected: Int) {
        #expect(ReadingTime.charactersPerMinute == 500)
        #expect(ReadingTime.minutes(characterCount: characterCount) == expected)
    }

    @Test("페이지 본문 길이로 잰다 — 설명 메타는 세지 않는다")
    func measuresPageBodyOnly() {
        let page = LinkPageContent(
            summaryDescription: String(repeating: "설", count: 5_000),
            body: String(repeating: "본", count: 1_500)
        )

        #expect(ReadingTime.minutes(for: page) == 3)
    }

    @Test("잴 수 없다는 표시는 화면에 나오지 않는다")
    func hidesUnmeasurable() {
        #expect(makeLink(readingMinutes: ReadingTime.unmeasurable).estimatedReadingMinutes == nil)
        #expect(makeLink(readingMinutes: nil).estimatedReadingMinutes == nil)
        #expect(makeLink(readingMinutes: 4).estimatedReadingMinutes == 4)
    }
}

// MARK: - 시간 맞춤 필터

@Suite("N분 안에 읽기")
struct ReadingTimeFilterTests {

    @Test("안 읽은 갈피 중 시간 안에 읽을 것만 순서대로 남긴다")
    func keepsUnreadWithinBudget() {
        let short = makeLink(title: "짧은 글", readingMinutes: 2)
        let exact = makeLink(title: "딱 5분", readingMinutes: 5)
        let long = makeLink(title: "긴 글", readingMinutes: 6)
        let read = makeLink(title: "읽은 글", readingMinutes: 1, isRead: true)
        let unknown = makeLink(title: "모름", readingMinutes: nil)
        let unmeasurable = makeLink(title: "못 잼", readingMinutes: ReadingTime.unmeasurable)

        let result = ReadingTime.unreadLinks(
            [long, short, read, unknown, exact, unmeasurable], readableWithin: 5
        )

        #expect(result.map(\.title) == ["짧은 글", "딱 5분"])
    }

    @Test("맞는 갈피가 없으면 빈 목록이다")
    func returnsEmptyWhenNothingFits() {
        let result = ReadingTime.unreadLinks(
            [makeLink(readingMinutes: 12), makeLink(readingMinutes: nil)], readableWithin: 3
        )

        #expect(result.isEmpty)
    }

    @Test("칩은 3분·5분·10분이다")
    func offersThreeBudgets() {
        #expect(ReadingTime.budgets == [3, 5, 10])
    }
}

// MARK: - 리마인드 문구

@Suite("리마인드 알림 문구")
struct ReminderMessageTests {

    @Test("안 읽은 갈피가 없으면 알림을 잡지 않는다")
    func returnsNilWithoutUnread() {
        #expect(ReminderMessage(unreadLinks: []) == nil)
        #expect(ReminderMessage(unreadLinks: [makeLink(readingMinutes: 3, isRead: true)]) == nil)
    }

    @Test("읽기 시간을 아는 갈피 중 가장 오래된 것을 권하고 그 상세로 연다")
    func suggestsOldestLinkWithReadingTime() {
        let newer = makeLink(title: "최근 글", readingMinutes: 2, daysAgo: 1)
        let older = makeLink(title: "묵은 글", readingMinutes: 5, daysAgo: 4)
        let oldestUnknown = makeLink(title: "모르는 글", readingMinutes: nil, daysAgo: 9)

        let message = ReminderMessage(unreadLinks: [newer, oldestUnknown, older])

        #expect(message == ReminderMessage(
            title: "잠깐 시간 있으세요?",
            body: "5분이면 읽어요 — 묵은 글",
            deepLink: .link(older.id)
        ))
    }

    @Test("제목이 비어 있으면 호스트를 대신 쓴다")
    func fallsBackToHostForEmptyTitle() {
        let link = makeLink(title: "", readingMinutes: 3)

        #expect(ReminderMessage(unreadLinks: [link])?.body == "3분이면 읽어요 — galpi.test")
    }

    @Test("읽기 시간을 아는 갈피가 없으면 예전 문구로 미열람 목록을 연다")
    func fallsBackToUnreadCount() {
        let links = [
            makeLink(readingMinutes: nil),
            makeLink(readingMinutes: ReadingTime.unmeasurable),
            makeLink(readingMinutes: 4, isRead: true),
        ]

        #expect(ReminderMessage(unreadLinks: links) == ReminderMessage(
            title: "아직 안 읽은 갈피 2개",
            body: "잊기 전에 하나만 꺼내 볼까요?",
            deepLink: .unread
        ))
    }

    @Test("추천한 갈피의 딥링크는 알림 userInfo 로 그대로 돌아온다")
    func deepLinkRoundTripsThroughUserInfo() throws {
        let link = makeLink(readingMinutes: 3)
        let message = try #require(ReminderMessage(unreadLinks: [link]))

        #expect(GalpiDeepLink(userInfo: message.deepLink.notificationUserInfo) == .link(link.id))
    }
}
