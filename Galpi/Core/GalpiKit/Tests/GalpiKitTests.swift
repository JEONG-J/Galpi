//
//  GalpiKitTests.swift
//  GalpiKitTests
//
//  Created by euijjang97 on 9/1/26.
//

import CoreData
import Foundation
import SwiftData
import Testing

@testable import GalpiKit

@MainActor
private func makeRepository() throws -> SwiftDataLinkRepository {
    SwiftDataLinkRepository(container: try GalpiModelContainer.makeInMemory())
}

/// 테스트마다 빈 suite 를 써서 실제 App Group 설정값을 건드리지 않는다.
@MainActor
private func makeSettings() -> GalpiSettings {
    let suiteName = "galpi.tests.\(UUID().uuidString)"
    let defaults = UserDefaults(suiteName: suiteName)!
    defaults.removePersistentDomain(forName: suiteName)
    return GalpiSettings(defaults: defaults)
}

/// 시각 계산 테스트가 실행 지역·서머타임에 흔들리지 않게 UTC 로 고정한다.
private var fixedCalendar: Calendar {
    var calendar = Calendar(identifier: .gregorian)
    calendar.timeZone = TimeZone(identifier: "UTC")!
    return calendar
}

private func date(_ iso: String) -> Date {
    let formatter = ISO8601DateFormatter()
    formatter.timeZone = TimeZone(identifier: "UTC")
    return formatter.date(from: iso)!
}

// MARK: - 출처 판별

@Suite("SourceApp 호스트 판별")
struct SourceAppTests {

    @Test(
        "호스트에서 출처를 되짚는다",
        arguments: [
            ("https://www.youtube.com/watch?v=abc", SourceApp.youtube),
            ("https://m.youtube.com/watch?v=abc", SourceApp.youtube),
            ("https://youtu.be/abc", SourceApp.youtube),
            ("https://www.instagram.com/p/abc/", SourceApp.instagram),
            ("https://blog.naver.com/someone/123", SourceApp.naver),
            ("https://x.com/user/status/1", SourceApp.x),
            ("https://twitter.com/user/status/1", SourceApp.x),
            ("https://developer.apple.com/documentation", SourceApp.web),
            ("not a url at all", SourceApp.web),
        ]
    )
    func detectsSource(urlString: String, expected: SourceApp) {
        #expect(SourceApp(urlString: urlString) == expected)
    }

    @Test("youtube 를 포함하기만 한 남의 도메인은 매칭하지 않는다")
    func doesNotMatchLookalikeHost() {
        #expect(SourceApp(urlString: "https://notyoutube.com/watch") == .web)
        #expect(SourceApp(urlString: "https://youtube.com.evil.net/watch") == .web)
    }
}

// MARK: - URL 정규화

@Suite("URL 정규화")
struct NormalizedURLTests {

    @Test("추적 파라미터·프래그먼트·www·끝 슬래시를 털어낸다")
    func stripsNoise() {
        let canonical = NormalizedURL.canonical(
            "HTTPS://WWW.Example.com/post/?utm_source=kakao&id=7&fbclid=xyz#section"
        )
        #expect(canonical == "https://example.com/post?id=7")
    }

    @Test(
        "루트 주소는 www·끝 슬래시가 달라도 같은 표기로 맞춘다",
        arguments: [
            "https://apple.com", "https://www.apple.com/", "https://apple.com/",
            "HTTPS://WWW.APPLE.COM/#top", "apple.com/",
        ]
    )
    func normalizesRootPath(raw: String) {
        #expect(NormalizedURL.canonical(raw) == "https://apple.com")
    }

    @Test("루트 슬래시를 털어도 쿼리는 남는다")
    func keepsQueryOnRootPath() {
        #expect(NormalizedURL.canonical("https://example.com/?id=7") == "https://example.com?id=7")
    }

    @Test("스킴이 없으면 https 로 채운다")
    func addsMissingScheme() {
        #expect(NormalizedURL.canonical("example.com/a") == "https://example.com/a")
    }

    @Test("URL 로 볼 수 없는 문자열은 nil")
    func rejectsGarbage() {
        #expect(NormalizedURL.canonical("   ") == nil)
        #expect(NormalizedURL.canonical("https://") == nil)
    }
}

// MARK: - 저장 · 중복 감지

@MainActor
@Suite("저장 UseCase")
struct SaveLinkUseCaseTests {

    @Test("추적 파라미터만 다른 같은 링크는 중복으로 잡는다")
    func detectsDuplicate() throws {
        let repository = try makeRepository()
        let useCase = DefaultSaveLinkUseCase(repository: repository)

        guard case .saved(let savedID) = try useCase.execute(
            urlString: "https://www.example.com/post/"
        ) else {
            Issue.record("첫 저장은 .saved 여야 한다")
            return
        }

        let again = try useCase.execute(
            urlString: "https://example.com/post?utm_source=kakao#top"
        )
        #expect(again == .duplicate(id: savedID))
        #expect(try repository.count(matching: .all) == 1)
    }

    @Test("붙여넣은 루트 주소와 Safari 가 넘긴 루트 주소를 중복으로 잡는다")
    func detectsRootDuplicate() throws {
        let repository = try makeRepository()
        let useCase = DefaultSaveLinkUseCase(repository: repository)

        guard case .saved(let savedID) = try useCase.execute(urlString: "https://apple.com") else {
            Issue.record("첫 저장은 .saved 여야 한다")
            return
        }

        let again = try useCase.execute(urlString: "https://www.apple.com/")
        #expect(again == .duplicate(id: savedID))
        #expect(try repository.count(matching: .all) == 1)
    }

    @Test("스킴이 다르면 다른 링크로 본다")
    func httpAndHttpsAreDistinct() throws {
        let useCase = DefaultSaveLinkUseCase(repository: try makeRepository())
        let https = try useCase.execute(urlString: "https://example.com/post")
        let http = try useCase.execute(urlString: "http://example.com/post")
        #expect(https != http)
    }

    @Test("저장하면 출처와 태그가 함께 붙는다")
    func savesWithTags() throws {
        let repository = try makeRepository()
        let useCase = DefaultSaveLinkUseCase(repository: repository)

        _ = try useCase.execute(
            urlString: "https://www.youtube.com/watch?v=abc",
            tagNames: ["#스위프트", "스위프트", " 동시성 "]
        )

        let links = try repository.links(matching: .all, includeArchived: false, limit: nil)
        #expect(links.count == 1)
        #expect(links[0].sourceApp == .youtube)
        // "#스위프트" 와 "스위프트" 는 같은 태그다 — 정규화 후 재사용된다.
        #expect(Set(links[0].tags?.map(\.name) ?? []) == ["스위프트", "동시성"])
        #expect(try repository.tags().count == 2)
    }

    @Test("URL 이 아니면 저장하지 않고 던진다")
    func rejectsInvalidURL() throws {
        let useCase = DefaultSaveLinkUseCase(repository: try makeRepository())
        #expect(throws: SaveLinkError.self) {
            try useCase.execute(urlString: "  ")
        }
    }
}

// MARK: - 열람 기록

@MainActor
@Suite("열람 기록")
struct RecordLinkVisitTests {

    @Test("열면 조회수가 오르고 미열람에서 빠진다")
    func recordsVisit() throws {
        let repository = try makeRepository()
        let save = DefaultSaveLinkUseCase(repository: repository)
        let visit = DefaultRecordLinkVisitUseCase(repository: repository)
        let unread = DefaultFetchUnreadLinksUseCase(repository: repository)

        guard case .saved(let id) = try save.execute(urlString: "https://example.com/a") else {
            Issue.record("저장 실패")
            return
        }
        #expect(try unread.count() == 1)

        let openedAt = date("2026-09-01T12:00:00Z")
        try visit.execute(linkID: id, at: openedAt)
        try visit.execute(linkID: id, at: openedAt.addingTimeInterval(60))

        let link = try #require(try repository.link(id: id))
        #expect(link.viewCount == 2)
        #expect(link.lastViewedAt == openedAt.addingTimeInterval(60))
        #expect(link.isUnread == false)
        #expect(try unread.count() == 0)
    }

    @Test("미열람은 오래 묵은 순으로 나온다")
    func ordersUnreadByAge() throws {
        let repository = try makeRepository()
        repository.insert(Link(urlString: "https://a.com", createdAt: date("2026-08-20T00:00:00Z")))
        repository.insert(Link(urlString: "https://b.com", createdAt: date("2026-08-10T00:00:00Z")))
        repository.insert(Link(urlString: "https://c.com", createdAt: date("2026-08-30T00:00:00Z")))
        try repository.save()

        let result = try DefaultFetchUnreadLinksUseCase(repository: repository).execute(limit: 2)
        #expect(result.map(\.urlString) == ["https://b.com", "https://a.com"])
    }
}

// MARK: - 목록 정렬

@MainActor
@Suite("링크 목록 정렬")
struct LinkOrderingTests {

    @Test("고정한 갈피가 더 최신 갈피보다 앞에 오고, 고정끼리는 최신순이다")
    func pinnedLinksComeFirst() throws {
        let repository = try makeRepository()

        func insert(_ host: String, at iso: String, isPinned: Bool = false) {
            repository.insert(
                Link(urlString: "https://\(host).com", createdAt: date(iso), isPinned: isPinned)
            )
        }

        insert("newest", at: "2026-08-30T00:00:00Z")
        insert("pinned-old", at: "2026-08-01T00:00:00Z", isPinned: true)
        insert("middle", at: "2026-08-20T00:00:00Z")
        insert("pinned-new", at: "2026-08-10T00:00:00Z", isPinned: true)
        try repository.save()

        let links = try repository.links(matching: .all, includeArchived: false, limit: nil)
        #expect(
            links.map(\.urlString) == [
                "https://pinned-new.com",
                "https://pinned-old.com",
                "https://newest.com",
                "https://middle.com",
            ]
        )
    }

    @Test("고정을 풀면 다시 최신순 자리로 돌아간다")
    func unpinningRestoresRecencyOrder() throws {
        let repository = try makeRepository()
        let pinned = Link(
            urlString: "https://old.com", createdAt: date("2026-08-01T00:00:00Z"), isPinned: true
        )
        repository.insert(pinned)
        repository.insert(
            Link(urlString: "https://new.com", createdAt: date("2026-08-30T00:00:00Z"))
        )
        try repository.save()

        pinned.isPinned = false
        try repository.save()

        let links = try repository.links(matching: .all, includeArchived: false, limit: nil)
        #expect(links.map(\.urlString) == ["https://new.com", "https://old.com"])
    }
}

// MARK: - 카운트

@MainActor
@Suite("링크 카운트")
struct LinkCountTests {

    /// 내 정보의 '저장·읽음' 숫자는 전체와 미열람 카운트의 차로 만든다 —
    /// 두 카운트가 목록을 센 값과 어긋나면 숫자가 틀어진다.
    @Test("카운트가 목록을 센 값과 같다")
    func countMatchesListedLinks() throws {
        let repository = try makeRepository()
        repository.insert(Link(urlString: "https://a.com"))
        repository.insert(
            Link(urlString: "https://b.com", lastViewedAt: date("2026-09-01T00:00:00Z"))
        )
        repository.insert(Link(urlString: "https://c.com", isFavorite: true))
        repository.insert(Link(urlString: "https://d.com", isArchived: true))
        try repository.save()

        for filter in [LinkFilter.all, .unread, .favorite, .unfiled] {
            let listed = try repository
                .links(matching: filter, includeArchived: false, limit: nil).count
            #expect(try repository.count(matching: filter) == listed)
        }

        // 보관한 갈피는 어느 카운트에도 들어가지 않는다.
        #expect(try repository.count(matching: .all) == 3)
        #expect(try repository.count(matching: .unread) == 2)
        #expect(try repository.count(matching: .favorite) == 1)
    }
}

// MARK: - 폴더

@MainActor
@Suite("폴더 관리")
struct ManageFolderUseCaseTests {

    @Test("폴더를 지워도 링크는 미분류로 남는다")
    func deletingFolderKeepsLinks() throws {
        let repository = try makeRepository()
        let folders = DefaultManageFolderUseCase(repository: repository, settings: makeSettings())

        let folderID = try folders.create(name: "개발", color: .purple, iconName: "chevron.left.forwardslash.chevron.right")
        _ = try DefaultSaveLinkUseCase(repository: repository)
            .execute(urlString: "https://example.com/a", folderID: folderID)

        #expect(try repository.count(matching: .folder(folderID)) == 1)
        #expect(try repository.count(matching: .unfiled) == 0)

        try folders.delete(folderID: folderID)

        #expect(try repository.folders().isEmpty)
        #expect(try repository.count(matching: .all) == 1)
        #expect(try repository.count(matching: .unfiled) == 1)
    }

    @Test("재정렬하면 sortOrder 가 인자 순서대로 다시 매겨진다")
    func reordersFolders() throws {
        let repository = try makeRepository()
        let useCase = DefaultManageFolderUseCase(repository: repository, settings: makeSettings())

        let a = try useCase.create(name: "A", color: .red, iconName: "folder")
        let b = try useCase.create(name: "B", color: .blue, iconName: "folder")
        let c = try useCase.create(name: "C", color: .green, iconName: "folder")

        try useCase.reorder(orderedIDs: [c, a, b])
        #expect(try repository.folders().map(\.name) == ["C", "A", "B"])
    }

    @Test("기본 저장 폴더는 삭제되지 않는다")
    func refusesToDeleteDefaultFolder() throws {
        let repository = try makeRepository()
        let settings = makeSettings()
        let useCase = DefaultManageFolderUseCase(repository: repository, settings: settings)

        let folderID = try useCase.create(name: "읽을거리", color: .blue, iconName: "folder")
        settings.defaultFolderID = folderID

        #expect(throws: ManageFolderError.self) {
            try useCase.delete(folderID: folderID)
        }
        #expect(try repository.folders().map(\.id) == [folderID])
        // 죽은 UUID 가 남지 않도록 설정값도 그대로여야 한다.
        #expect(settings.defaultFolderID == folderID)
    }

    @Test("기본 폴더가 아니면 그대로 삭제된다")
    func deletesNonDefaultFolder() throws {
        let repository = try makeRepository()
        let settings = makeSettings()
        let useCase = DefaultManageFolderUseCase(repository: repository, settings: settings)

        let defaultFolderID = try useCase.create(name: "읽을거리", color: .blue, iconName: "folder")
        let otherID = try useCase.create(name: "레시피", color: .green, iconName: "folder")
        settings.defaultFolderID = defaultFolderID

        try useCase.delete(folderID: otherID)
        #expect(try repository.folders().map(\.id) == [defaultFolderID])
    }
}

// MARK: - 리마인드 시각

@MainActor
@Suite("미열람 리마인드 시각 계산")
struct ReminderSchedulerTests {

    private func scheduler(hour: Int = 21) -> ReminderScheduler {
        ReminderScheduler(calendar: fixedCalendar, hour: hour)
    }

    @Test("첫 알림은 주기만큼 지난 날의 지정 시각이다")
    func firstFireDate() {
        let now = date("2026-09-01T10:00:00Z")
        let next = scheduler().nextFireDate(cadence: .everyThreeDays, lastNotifiedAt: nil, now: now)
        #expect(next == date("2026-09-04T21:00:00Z"))
    }

    @Test("마지막 알림 기준으로 다음 주기를 잡는다")
    func fireDateFromLastNotification() {
        let next = scheduler().nextFireDate(
            cadence: .daily,
            lastNotifiedAt: date("2026-09-01T21:00:00Z"),
            now: date("2026-09-02T08:00:00Z")
        )
        #expect(next == date("2026-09-02T21:00:00Z"))
    }

    @Test("오래 잠들어 있었어도 항상 미래 시각이 나온다")
    func skipsPastOccurrences() throws {
        let now = date("2026-09-20T10:00:00Z")
        let next = try #require(
            scheduler().nextFireDate(
                cadence: .weekly, lastNotifiedAt: date("2026-08-01T21:00:00Z"), now: now
            )
        )
        #expect(next > now)
        #expect(fixedCalendar.component(.hour, from: next) == 21)
    }

    @Test("끄기면 예약하지 않는다")
    func offCadenceHasNoFireDate() {
        #expect(scheduler().nextFireDate(cadence: .off, lastNotifiedAt: nil) == nil)
    }

    /// 스케줄러가 자기 기본 시각을 따로 들고 있으면 설정은 9시인데 알림은 21시에 오는
    /// 식으로 어긋난다. 발송 시각의 출처는 설정 하나뿐이어야 한다.
    @Test("발송 시각은 설정값에서 온다")
    func followsSettingsHour() throws {
        let settings = makeSettings()
        let useCases = GalpiUseCases(repository: try makeRepository(), settings: settings)

        #expect(useCases.reminderScheduler.hour == settings.reminderHour)
        #expect(useCases.reminderScheduler.hour == 9)
    }

    /// 알림 탭은 `userInfo` 에 실린 딥링크로만 길을 찾는다 — 싣는 쪽과 꺼내는 쪽이
    /// 어긋나면 탭이 조용히 버려진다.
    @Test(
        "알림 userInfo 에 실은 딥링크를 그대로 되읽는다",
        arguments: [GalpiDeepLink.unread, .link(UUID())]
    )
    func deepLinkSurvivesUserInfo(link: GalpiDeepLink) {
        #expect(GalpiDeepLink(userInfo: link.notificationUserInfo) == link)
    }

    @Test("딥링크가 없거나 형식이 어긋난 userInfo 는 nil")
    func rejectsBrokenUserInfo() {
        #expect(GalpiDeepLink(userInfo: [:]) == nil)
        #expect(GalpiDeepLink(userInfo: ["deepLink": "https://example.com"]) == nil)
        #expect(GalpiDeepLink(userInfo: ["deepLink": 3]) == nil)
    }
}

// MARK: - 주간 리포트

@MainActor
@Suite("주간 리포트")
struct WeeklyReportUseCaseTests {

    @Test("이번 주 저장·읽음과 지난주 대비를 센다")
    func countsThisWeek() throws {
        let repository = try makeRepository()
        let calendar = fixedCalendar
        let now = date("2026-09-03T12:00:00Z")   // 목요일
        let weekStart = try #require(calendar.dateInterval(of: .weekOfYear, for: now)?.start)

        func makeLink(_ host: String, createdOffset: Int, viewedOffset: Int?) {
            let created = calendar.date(byAdding: .hour, value: createdOffset, to: weekStart)!
            repository.insert(
                Link(
                    urlString: "https://\(host).com",
                    createdAt: created,
                    lastViewedAt: viewedOffset.map {
                        calendar.date(byAdding: .hour, value: $0, to: weekStart)!
                    }
                )
            )
        }

        makeLink("a", createdOffset: 1, viewedOffset: 2)      // 주 1일차 읽음
        makeLink("b", createdOffset: 26, viewedOffset: 27)    // 주 2일차 읽음
        makeLink("c", createdOffset: 30, viewedOffset: nil)   // 미열람
        // 지난주에 저장하고 지난주에 읽은 링크
        repository.insert(
            Link(
                urlString: "https://old.com",
                createdAt: calendar.date(byAdding: .day, value: -8, to: weekStart)!,
                lastViewedAt: calendar.date(byAdding: .day, value: -6, to: weekStart)!
            )
        )
        try repository.save()

        let report = try DefaultWeeklyReportUseCase(repository: repository)
            .execute(now: now, calendar: calendar)

        #expect(report.savedCount == 3)
        #expect(report.readCount == 2)
        #expect(report.previousWeekReadCount == 1)
        #expect(report.readCountDelta == 1)
        #expect(report.dailyReadCounts.count == 7)
        #expect(report.dailyReadCounts[0] == 1)
        #expect(report.dailyReadCounts[1] == 1)
        #expect(abs(report.consumptionRate - 2.0 / 3.0) < 0.0001)
    }

    @Test("읽은 기록이 없으면 소비율 0, 연속 0")
    func emptyReport() throws {
        let report = try DefaultWeeklyReportUseCase(repository: try makeRepository())
            .execute(now: date("2026-09-03T12:00:00Z"), calendar: fixedCalendar)

        #expect(report.savedCount == 0)
        #expect(report.consumptionRate == 0)
        #expect(report.streakDays == 0)
    }

    @Test("연속 일수는 오늘부터 거꾸로 센다")
    func countsStreak() throws {
        let repository = try makeRepository()
        let calendar = fixedCalendar
        let now = date("2026-09-03T12:00:00Z")

        for dayOffset in [0, -1, -2, -4] {   // -3 이 비어 있으므로 연속은 3일에서 끊긴다
            repository.insert(
                Link(
                    urlString: "https://d\(dayOffset).com",
                    lastViewedAt: calendar.date(byAdding: .day, value: dayOffset, to: now)!
                )
            )
        }
        try repository.save()

        let report = try DefaultWeeklyReportUseCase(repository: repository)
            .execute(now: now, calendar: calendar)
        #expect(report.streakDays == 3)
    }
}

// MARK: - 모든 데이터 삭제

@MainActor
@Suite("모든 데이터 삭제")
struct EraseAllDataTests {

    @Test("갈피·폴더·태그가 함께 사라진다")
    func deletesEveryRecord() throws {
        let repository = try makeRepository()
        repository.insert(Folder(name: "개발"))
        repository.insert(Link(urlString: "https://example.com/a"))
        _ = try repository.tag(named: "swift")
        try repository.save()

        try repository.deleteAll()

        #expect(try repository.count(matching: .all) == 0)
        #expect(try repository.folders().isEmpty)
        #expect(try repository.tags().isEmpty)
    }

    @Test("환경설정이 첫 실행 값으로 돌아간다")
    func resetsSettings() {
        let settings = makeSettings()
        settings.reminderCadence = .off
        settings.reminderHour = 22
        settings.isAIOrganizeEnabled = false
        settings.defaultFolderID = UUID()
        settings.lastSyncedAt = date("2026-09-01T00:00:00Z")
        settings.nickname = "테스터"
        settings.addRecentSearch("스위프트")

        settings.reset(now: date("2026-09-03T12:00:00Z"))

        #expect(settings.reminderCadence == .everyThreeDays)
        #expect(settings.reminderHour == 9)
        #expect(settings.isAIOrganizeEnabled)
        #expect(settings.defaultFolderID == nil)
        #expect(settings.lastSyncedAt == nil)
        #expect(settings.nickname == "부지런한 갈피 수집가")
        #expect(settings.recentSearches.isEmpty)
        #expect(settings.installedAt == date("2026-09-03T12:00:00Z"))
    }

    @Test("import·export 성공만 '마지막 동기화' 로 찍힌다")
    func stampsOnlySucceededImportOrExport() {
        let end = date("2026-09-01T00:00:00Z")

        #expect(GalpiSettings.syncStamp(type: .export, succeeded: true, endDate: end) == end)
        #expect(GalpiSettings.syncStamp(type: .import, succeeded: true, endDate: end) == end)
        #expect(GalpiSettings.syncStamp(type: .setup, succeeded: true, endDate: end) == nil)
        #expect(GalpiSettings.syncStamp(type: .export, succeeded: false, endDate: end) == nil)
        #expect(GalpiSettings.syncStamp(type: .export, succeeded: true, endDate: nil) == nil)
    }

    @Test("초기화한 값은 같은 저장소를 다시 열어도 유지된다")
    func resetSurvivesReload() {
        let suiteName = "galpi.tests.\(UUID().uuidString)"
        let defaults = UserDefaults(suiteName: suiteName)!
        defaults.removePersistentDomain(forName: suiteName)

        let settings = GalpiSettings(defaults: defaults)
        settings.nickname = "테스터"
        settings.reminderHour = 22
        settings.reset(now: date("2026-09-03T12:00:00Z"))

        let reloaded = GalpiSettings(defaults: defaults)
        #expect(reloaded.nickname == "부지런한 갈피 수집가")
        #expect(reloaded.reminderHour == 9)
        #expect(reloaded.installedAt == date("2026-09-03T12:00:00Z"))
    }

    @Test("온보딩 완료는 모든 데이터 삭제 뒤에도 되돌아가지 않는다")
    func onboardingSurvivesErase() {
        let suiteName = "galpi.tests.\(UUID().uuidString)"
        let defaults = UserDefaults(suiteName: suiteName)!
        defaults.removePersistentDomain(forName: suiteName)

        let settings = GalpiSettings(defaults: defaults)
        #expect(settings.hasCompletedOnboarding == false)
        settings.hasCompletedOnboarding = true
        settings.reset(now: date("2026-09-03T12:00:00Z"))

        #expect(settings.hasCompletedOnboarding)
        #expect(GalpiSettings(defaults: defaults).hasCompletedOnboarding)
    }
}

// MARK: - 최근 검색 기록

@MainActor
@Suite("최근 검색 기록")
struct RecentSearchTests {

    @Test("검색한 순서의 역순으로 쌓인다")
    func keepsNewestFirst() {
        let settings = makeSettings()
        settings.addRecentSearch("스위프트")
        settings.addRecentSearch("옵저베이션")

        #expect(settings.recentSearches == ["옵저베이션", "스위프트"])
    }

    @Test("같은 말을 다시 검색하면 줄이 늘지 않고 맨 위로 올라온다")
    func movesDuplicateToTop() {
        let settings = makeSettings()
        settings.addRecentSearch("스위프트")
        settings.addRecentSearch("옵저베이션")
        settings.addRecentSearch("스위프트")

        #expect(settings.recentSearches == ["스위프트", "옵저베이션"])
    }

    @Test("대소문자만 다른 말도 같은 말로 본다")
    func treatsCaseInsensitiveMatchAsDuplicate() {
        let settings = makeSettings()
        settings.addRecentSearch("SwiftUI")
        settings.addRecentSearch("swiftui")

        #expect(settings.recentSearches == ["swiftui"])
    }

    @Test("앞뒤 공백을 털고, 빈 말은 남기지 않는다")
    func ignoresBlankKeyword() {
        let settings = makeSettings()
        settings.addRecentSearch("  스위프트  ")
        settings.addRecentSearch("   ")
        settings.addRecentSearch("")

        #expect(settings.recentSearches == ["스위프트"])
    }

    @Test("최대 10개까지만 남고 오래된 것부터 밀려난다")
    func capsAtTen() {
        let settings = makeSettings()
        for index in 1...12 {
            settings.addRecentSearch("검색어\(index)")
        }

        #expect(settings.recentSearches.count == 10)
        #expect(settings.recentSearches.first == "검색어12")
        #expect(settings.recentSearches.last == "검색어3")
    }

    @Test("한 건 삭제·전체 삭제가 각각 동작한다")
    func removesOneAndAll() {
        let settings = makeSettings()
        settings.addRecentSearch("스위프트")
        settings.addRecentSearch("옵저베이션")

        settings.removeRecentSearch("스위프트")
        #expect(settings.recentSearches == ["옵저베이션"])

        settings.clearRecentSearches()
        #expect(settings.recentSearches.isEmpty)
    }

    @Test("기록은 저장소를 다시 열어도 남아 있다")
    func survivesReload() {
        let suiteName = "galpi.tests.\(UUID().uuidString)"
        let defaults = UserDefaults(suiteName: suiteName)!
        defaults.removePersistentDomain(forName: suiteName)

        let settings = GalpiSettings(defaults: defaults)
        settings.addRecentSearch("스위프트")

        #expect(GalpiSettings(defaults: defaults).recentSearches == ["스위프트"])
    }
}
