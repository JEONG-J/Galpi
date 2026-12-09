//
//  LinkReminderTests.swift
//  GalpiKitTests
//
//  Created by euijjang97 on 12/9/26.
//

import Foundation
import Testing
import UserNotifications

@testable import GalpiKit

private let seoul: Calendar = {
    var calendar = Calendar(identifier: .gregorian)
    calendar.timeZone = TimeZone(identifier: "Asia/Seoul")!
    return calendar
}()

/// 서울 기준 시각. 2026-12-09 는 수요일이다.
private func seoulDate(_ day: Int, _ hour: Int, _ minute: Int = 0, month: Int = 12) -> Date {
    seoul.date(from: DateComponents(
        year: 2026, month: month, day: day, hour: hour, minute: minute
    ))!
}

@Suite("나중에 알림 시각")
struct LinkReminderTimeTests {

    @Test("저녁 전이면 오늘 19시")
    func tonightBeforeEvening() {
        let result = LinkReminderTime.tonight(now: seoulDate(9, 10), calendar: seoul)
        #expect(result == seoulDate(9, 19))
    }

    @Test("19시가 지났으면 내일 19시")
    func tonightAfterEvening() {
        let next = seoulDate(10, 19)
        #expect(LinkReminderTime.tonight(now: seoulDate(9, 19), calendar: seoul) == next)
        #expect(LinkReminderTime.tonight(now: seoulDate(9, 23), calendar: seoul) == next)
    }

    @Test("내일 아침은 다음 날 8시, 월말도 넘어간다")
    func tomorrowMorning() {
        #expect(
            LinkReminderTime.tomorrowMorning(now: seoulDate(9, 23), calendar: seoul)
                == seoulDate(10, 8)
        )
        let newYear = seoul.date(from: DateComponents(year: 2027, month: 1, day: 1, hour: 8))
        #expect(
            LinkReminderTime.tomorrowMorning(now: seoulDate(31, 12), calendar: seoul) == newYear
        )
    }

    @Test("주말은 가장 가까운 토요일 10시")
    func weekend() {
        // 수요일 → 이번 주 토요일(12일)
        let weekend = { (now: Date) in LinkReminderTime.weekend(now: now, calendar: seoul) }
        #expect(weekend(seoulDate(9, 10)) == seoulDate(12, 10))
        // 토요일 10시 전 → 오늘
        #expect(weekend(seoulDate(12, 9)) == seoulDate(12, 10))
        // 토요일 10시 이후 → 다음 주 토요일
        #expect(weekend(seoulDate(12, 11)) == seoulDate(19, 10))
    }
}

@Suite("나중에 알림 문구")
struct LinkReminderMessageTests {

    @Test("읽기 시간을 알면 제목과 약 N분")
    func withReadingTime() {
        let link = Link(urlString: "https://a.com", title: "글 제목", readingMinutes: 7)
        let message = ReminderMessage(remindingAbout: link)
        #expect(message.title == "다시 볼 시간이에요")
        #expect(message.body == "글 제목 · 약 7분")
        #expect(message.deepLink == .link(link.id))
    }

    @Test("읽기 시간을 모르면 제목만, 제목이 없으면 호스트")
    func withoutReadingTime() {
        let link = Link(urlString: "https://a.com/x")
        #expect(ReminderMessage(remindingAbout: link).body == "a.com")
    }
}

@MainActor
private final class FakeCenter: LinkReminderCenter {
    var status: UNAuthorizationStatus = .authorized
    var grantsOnRequest = true
    private(set) var requested = false
    var added: [String: Date] = [:]

    func authorizationStatus() async -> UNAuthorizationStatus { status }

    func requestAuthorization() async -> Bool {
        requested = true
        return grantsOnRequest
    }

    func add(identifier: String, message: ReminderMessage, at date: Date) async throws {
        added[identifier] = date
    }

    func removePending(identifiers: [String]) {
        identifiers.forEach { added[$0] = nil }
    }

    func pendingIdentifiers() async -> Set<String> { Set(added.keys) }
}

@MainActor
@Suite("나중에 알림 UseCase")
struct LinkReminderUseCaseTests {

    private let now = seoulDate(9, 10)

    private func make(
        _ center: FakeCenter
    ) throws -> (DefaultLinkReminderUseCase, SwiftDataLinkRepository, Link) {
        let repository = SwiftDataLinkRepository(
            container: try GalpiModelContainer.makeInMemory()
        )
        let link = Link(urlString: "https://a.com", title: "글")
        repository.insert(link)
        try repository.save()
        let useCase = DefaultLinkReminderUseCase(repository: repository, center: center)
        return (useCase, repository, link)
    }

    @Test("예약하면 접두사 식별자로 알림이 걸리고 remindAt 이 채워진다")
    func schedules() async throws {
        let center = FakeCenter()
        let (useCase, _, link) = try make(center)
        let fire = seoulDate(9, 19)

        try await useCase.schedule(linkID: link.id, at: fire, now: now)

        let identifier = DefaultLinkReminderUseCase.identifier(for: link.id)
        #expect(center.added[identifier] == fire)
        #expect(identifier.hasPrefix(GalpiConstants.linkReminderIdentifierPrefix))
        #expect(identifier != GalpiConstants.reminderNotificationIdentifier)
        #expect(link.remindAt == fire)
    }

    @Test("권한이 거부면 던지고 아무것도 남기지 않는다")
    func denied() async throws {
        let center = FakeCenter()
        center.status = .denied
        let (useCase, _, link) = try make(center)

        await #expect(throws: LinkReminderError.notificationsDenied) {
            try await useCase.schedule(linkID: link.id, at: seoulDate(9, 19), now: now)
        }
        #expect(center.added.isEmpty)
        #expect(link.remindAt == nil)
    }

    @Test("권한이 미결정이면 요청하고, 허용하면 예약된다")
    func requestsWhenUndetermined() async throws {
        let center = FakeCenter()
        center.status = .notDetermined
        let (useCase, _, link) = try make(center)

        try await useCase.schedule(linkID: link.id, at: seoulDate(9, 19), now: now)
        #expect(center.requested)
        #expect(link.remindAt != nil)
    }

    @Test("지난 시각은 거절한다")
    func pastDate() async throws {
        let center = FakeCenter()
        let (useCase, _, link) = try make(center)

        await #expect(throws: LinkReminderError.pastDate) {
            try await useCase.schedule(linkID: link.id, at: seoulDate(9, 9), now: now)
        }
    }

    @Test("취소하면 알림과 remindAt 이 사라진다")
    func cancels() async throws {
        let center = FakeCenter()
        let (useCase, _, link) = try make(center)
        try await useCase.schedule(linkID: link.id, at: seoulDate(9, 19), now: now)

        useCase.cancel(linkID: link.id)

        #expect(center.added.isEmpty)
        #expect(link.remindAt == nil)
    }

    @Test("읽음 처리하면 예약이 지워진다")
    func visitCancels() async throws {
        let center = FakeCenter()
        let (useCase, repository, link) = try make(center)
        try await useCase.schedule(linkID: link.id, at: seoulDate(9, 19), now: now)

        let visit = DefaultRecordLinkVisitUseCase(repository: repository, reminders: useCase)
        try visit.execute(linkID: link.id, at: now)

        #expect(center.added.isEmpty)
        #expect(link.remindAt == nil)
    }

    @Test("동기화는 지난 예약을 비우고, 빠진 알림을 다시 걸고, 남은 알림을 걷는다")
    func syncs() async throws {
        let center = FakeCenter()
        let (useCase, repository, missing) = try make(center)
        let expired = Link(urlString: "https://b.com", remindAt: seoulDate(9, 8))
        let orphanID = UUID()
        repository.insert(expired)
        missing.remindAt = seoulDate(10, 19)
        center.added[DefaultLinkReminderUseCase.identifier(for: orphanID)] = seoulDate(10, 8)
        center.added[GalpiConstants.reminderNotificationIdentifier] = seoulDate(10, 21)
        try repository.save()

        await useCase.sync(now: now)

        #expect(expired.remindAt == nil)
        #expect(center.added[DefaultLinkReminderUseCase.identifier(for: missing.id)]
            == seoulDate(10, 19))
        #expect(center.added[DefaultLinkReminderUseCase.identifier(for: orphanID)] == nil)
        // 미열람 리마인드는 건드리지 않는다.
        #expect(center.added[GalpiConstants.reminderNotificationIdentifier] != nil)
    }
}
