//
//  ForegroundCatchUpTests.swift
//  GalpiKitTests
//
//  Created by euijjang97 on 12/4/26.
//

import Foundation
import Testing

@testable import GalpiKit

/// 테스트마다 빈 suite 를 써서 실제 App Group 설정값을 건드리지 않는다.
@MainActor
private func makeCatchUpSettings(suiteName: String = "galpi.tests.\(UUID().uuidString)")
    -> GalpiSettings {
    let defaults = UserDefaults(suiteName: suiteName)!
    defaults.removePersistentDomain(forName: suiteName)
    return GalpiSettings(defaults: defaults)
}

private func utcDate(_ iso: String) -> Date {
    let formatter = ISO8601DateFormatter()
    formatter.timeZone = TimeZone(identifier: "UTC")
    return formatter.date(from: iso)!
}

/// 호출 횟수를 격리 경계 밖에서 세는 자리 — 두 서비스 모두 `Sendable` 이라 값으로 못 센다.
private actor CallCounter {

    private(set) var count = 0

    func increment() { count += 1 }
}

/// 네트워크를 타지 않는 메타데이터 서비스. 제목만 채워 돌려준다.
private struct CountingMetadataService: LinkMetadataService {

    let counter: CallCounter

    func fetch(for url: URL) async throws -> LinkMetadata {
        await counter.increment()
        return LinkMetadata(title: "받아온 제목", thumbnailData: nil)
    }
}

/// 온디바이스 모델을 타지 않는 요약 서비스. 호출만 세고 요약은 돌려주지 않는다.
private struct CountingSummaryService: LinkSummaryService {

    let counter: CallCounter

    var isAvailable: Bool { true }

    func summarize(url: URL, title: String, page: LinkPageContent?) async -> LinkSummary? {
        await counter.increment()
        return nil
    }
}

/// 재색인을 흉내 내는 대역. 실제 `CSSearchableIndex` 를 타지 않고 호출만 센다.
@MainActor
private final class FakeSpotlightIndex: SpotlightIndexUseCase {

    private(set) var startCount = 0
    var result = true

    /// `true` 면 `release()` 가 올 때까지 재색인 안에서 멈춘다 — 두 호출을 겹치게 만들 때 쓴다.
    var holdsUntilReleased = false
    private var gate: CheckedContinuation<Void, Never>?

    func reindexAll() async -> Bool {
        startCount += 1
        if holdsUntilReleased {
            await withCheckedContinuation { gate = $0 }
        }
        return result
    }

    func release() {
        gate?.resume()
        gate = nil
    }
}

@MainActor
private func makeUseCases(
    settings: GalpiSettings? = nil
) throws -> (GalpiUseCases, FakeSpotlightIndex, CallCounter, CallCounter) {
    let metadataCounter = CallCounter()
    let summaryCounter = CallCounter()
    let spotlight = FakeSpotlightIndex()
    let useCases = GalpiUseCases(
        repository: SwiftDataLinkRepository(container: try GalpiModelContainer.makeInMemory()),
        settings: settings ?? makeCatchUpSettings(),
        metadataService: CountingMetadataService(counter: metadataCounter),
        summaryService: CountingSummaryService(counter: summaryCounter),
        spotlightIndex: spotlight
    )
    return (useCases, spotlight, metadataCounter, summaryCounter)
}

// MARK: - 최소 간격 · 재진입

@Suite("포그라운드 따라잡기")
@MainActor
struct ForegroundCatchUpTests {

    private static let start = utcDate("2026-12-04T09:00:00Z")

    @Test("최소 간격 안에 다시 들어오면 재색인을 건너뛴다")
    func skipsWithinMinimumInterval() async throws {
        let (useCases, spotlight, _, _) = try makeUseCases()

        await useCases.catchUpAfterForeground(now: Self.start)
        await useCases.catchUpAfterForeground(now: Self.start.addingTimeInterval(60))

        #expect(spotlight.startCount == 1)
    }

    @Test("최소 간격이 지나면 다시 돈다")
    func runsAgainAfterMinimumInterval() async throws {
        let (useCases, spotlight, _, _) = try makeUseCases()

        await useCases.catchUpAfterForeground(now: Self.start)
        await useCases.catchUpAfterForeground(now: Self.start.addingTimeInterval(601))

        #expect(spotlight.startCount == 2)
    }

    @Test("재색인에 성공하면 시작 시각이 기준으로 남는다")
    func stampsStartTimeOnSuccess() async throws {
        let (useCases, _, _, _) = try makeUseCases()

        await useCases.catchUpAfterForeground(now: Self.start)

        #expect(useCases.settings.lastIndexedAt == Self.start)
    }

    @Test("재색인이 실패하면 시각을 되돌려 다음 진입이 다시 맡는다")
    func retriesAfterFailedReindex() async throws {
        let (useCases, spotlight, _, _) = try makeUseCases()
        spotlight.result = false

        await useCases.catchUpAfterForeground(now: Self.start)
        #expect(useCases.settings.lastIndexedAt == nil)

        await useCases.catchUpAfterForeground(now: Self.start.addingTimeInterval(60))
        #expect(spotlight.startCount == 2)
    }

    @Test("돌고 있는 따라잡기가 있으면 겹쳐 돌지 않는다")
    func doesNotOverlapWithRunningCatchUp() async throws {
        let (useCases, spotlight, _, _) = try makeUseCases()
        spotlight.holdsUntilReleased = true

        let first = Task { await useCases.catchUpAfterForeground(now: Self.start) }
        // 첫 호출이 재색인 안에서 멈출 때까지 양보한다.
        for _ in 0..<Fixture.yieldLimit where spotlight.startCount == 0 { await Task.yield() }

        let second = Task { await useCases.catchUpAfterForeground(now: Self.start) }
        for _ in 0..<Fixture.yieldLimit { await Task.yield() }

        spotlight.release()
        await first.value
        await second.value

        #expect(spotlight.startCount == 1)
    }
}

// MARK: - 보강 백필

@Suite("보강 백필")
@MainActor
struct BackfillEnrichmentTests {

    @Test("한 번에 처리할 건수에 상한을 둔다")
    func stopsAtBackfillLimit() async throws {
        let (useCases, _, metadataCounter, _) = try makeUseCases()
        for index in 0..<(Fixture.backfillLimit + 5) {
            _ = try useCases.saveLink.execute(
                urlString: "https://galpi.test/\(index)", folderID: nil, tagNames: [], memo: nil
            )
        }

        await useCases.backfillEnrichment()

        #expect(await metadataCounter.count == Fixture.backfillLimit)
    }

    @Test("AI 자동 정리가 꺼져 있으면 요약만 비어 있는 갈피는 고르지 않는다")
    func ignoresSummaryOnlyTargetsWhenAIIsOff() async throws {
        let settings = makeCatchUpSettings()
        let (useCases, _, metadataCounter, summaryCounter) = try makeUseCases(settings: settings)
        try fillTitles(of: useCases, count: 3)
        settings.isAIOrganizeEnabled = false

        await useCases.backfillEnrichment()

        #expect(await metadataCounter.count == 0)
        #expect(await summaryCounter.count == 0)
    }

    @Test("AI 자동 정리가 켜져 있으면 요약이 없는 갈피를 고른다")
    func picksSummaryOnlyTargetsWhenAIIsOn() async throws {
        let settings = makeCatchUpSettings()
        let (useCases, _, _, summaryCounter) = try makeUseCases(settings: settings)
        try fillTitles(of: useCases, count: 3)
        settings.isAIOrganizeEnabled = true

        await useCases.backfillEnrichment()

        #expect(await summaryCounter.count == 3)
    }

    /// 제목은 차 있고 요약만 비어 있는 갈피를 만든다 — 두 필터를 갈라 보기 위한 상태다.
    private func fillTitles(of useCases: GalpiUseCases, count: Int) throws {
        for index in 0..<count {
            let outcome = try useCases.saveLink.execute(
                urlString: "https://galpi.test/filled/\(index)",
                folderID: nil, tagNames: [], memo: nil
            )
            guard case .saved(let id) = outcome,
                  let link = try useCases.repository.link(id: id) else { continue }
            link.title = "제목 \(index)"
            link.thumbnailData = Data([0x01])
        }
        try useCases.repository.save()
    }
}

// MARK: - 색인 기록

@Suite("Spotlight 색인 기록")
@MainActor
struct IndexedLinkIDsTests {

    @Test("기록한 id 는 다시 열어도 남아 있다")
    func persistsAcrossInstances() {
        let suiteName = "galpi.tests.\(UUID().uuidString)"
        let settings = makeCatchUpSettings(suiteName: suiteName)
        let identifier = UUID().uuidString

        settings.indexedLinkIDs = [identifier]

        #expect(GalpiSettings(defaults: UserDefaults(suiteName: suiteName)!)
            .indexedLinkIDs == [identifier])
    }

    @Test("'모든 데이터 삭제'는 기록도 비운다")
    func resetClearsIndexedIDs() {
        let settings = makeCatchUpSettings()
        settings.indexedLinkIDs = [UUID().uuidString]

        settings.reset()

        #expect(settings.indexedLinkIDs.isEmpty)
        #expect(settings.lastIndexedAt == nil)
    }
}

private enum Fixture {

    /// `GalpiUseCases.CatchUp.backfillLimit` 과 같은 값 — private 이라 여기 한 벌 둔다.
    static let backfillLimit = 20

    /// 겹침 테스트가 무한히 양보하지 않게 두는 상한.
    static let yieldLimit = 100
}
