//
//  LinkSummaryEditTests.swift
//  GalpiKitTests
//
//  Created by euijjang97 on 12/5/26.
//

import Foundation
import Testing

@testable import GalpiKit

/// 온디바이스 모델 대신 정해 둔 요약을 돌려준다. `result` 가 `nil` 이면 실패를 흉내 낸다.
private struct FixedSummaryService: LinkSummaryService {

    var result: LinkSummary? = LinkSummary(summary: "AI 가 만든 요약", tagNames: ["스위프트"])

    var isAvailable: Bool { true }

    func summarize(url: URL, title: String, page: LinkPageContent?) async -> LinkSummary? {
        result
    }
}

/// 네트워크를 타지 않는 메타데이터 서비스 — 보강이 요약 단계까지 가게 제목을 채운다.
private struct StubMetadataService: LinkMetadataService {

    func fetch(for url: URL) async throws -> LinkMetadata {
        LinkMetadata(title: "제목", thumbnailData: nil)
    }
}

/// 네트워크를 타지 않는 원문 받기 — 받지 못한 것으로 둔다.
private struct OfflinePageFetcher: LinkPageFetcher {

    func page(of url: URL) async -> LinkPageContent? { nil }
}

@MainActor
private func makeUseCases(summary: FixedSummaryService = FixedSummaryService()) throws
    -> GalpiUseCases {
    let suiteName = "galpi.tests.\(UUID().uuidString)"
    let defaults = UserDefaults(suiteName: suiteName)!
    defaults.removePersistentDomain(forName: suiteName)
    return GalpiUseCases(
        repository: SwiftDataLinkRepository(container: try GalpiModelContainer.makeInMemory()),
        settings: GalpiSettings(defaults: defaults),
        metadataService: StubMetadataService(),
        summaryService: summary,
        pageFetcher: OfflinePageFetcher()
    )
}

@MainActor
private func saveLink(in useCases: GalpiUseCases) throws -> Link {
    let outcome = try useCases.saveLink.execute(
        urlString: "https://galpi.test/summary", folderID: nil, tagNames: [], memo: nil
    )
    guard case .saved(let id) = outcome, let link = try useCases.repository.link(id: id) else {
        throw CancellationError()
    }
    return link
}

@Suite("요약 보강은 사용자 요약을 덮어쓰지 않는다")
@MainActor
struct EnrichKeepsUserSummaryTests {

    @Test("사용자가 쓴 요약은 그대로 남는다")
    func keepsWrittenSummary() async throws {
        let useCases = try makeUseCases()
        let link = try saveLink(in: useCases)
        try useCases.editSummary.update(linkID: link.id, summary: "내가 쓴 요약")

        await useCases.enrichLink.execute(linkID: link.id, includeSummary: true)

        #expect(link.summary == "내가 쓴 요약")
        #expect(link.isSummaryWrittenByUser)
    }

    @Test("사용자가 지운 요약은 보강이 되살리지 않는다")
    func keepsDeletedSummaryEmpty() async throws {
        let useCases = try makeUseCases()
        let link = try saveLink(in: useCases)
        try useCases.editSummary.update(linkID: link.id, summary: nil)

        await useCases.enrichLink.execute(linkID: link.id, includeSummary: true)

        #expect(link.summary == nil)
    }

    @Test("요약이 비어 있고 사용자 몫이 아니면 AI 요약을 채운다")
    func fillsEmptySummary() async throws {
        let useCases = try makeUseCases()
        let link = try saveLink(in: useCases)

        await useCases.enrichLink.execute(linkID: link.id, includeSummary: true)

        #expect(link.summary == "AI 가 만든 요약")
        #expect(!link.isSummaryWrittenByUser)
    }
}

@Suite("요약 편집 UseCase")
@MainActor
struct EditLinkSummaryUseCaseTests {

    @Test("쓴 요약은 앞뒤 공백을 털고 사용자 요약으로 남긴다")
    func updatesTrimmedSummary() throws {
        let useCases = try makeUseCases()
        let link = try saveLink(in: useCases)

        try useCases.editSummary.update(linkID: link.id, summary: "  내 요약  \n")

        #expect(link.summary == "내 요약")
        #expect(link.isSummaryWrittenByUser)
    }

    @Test("공백뿐이면 요약을 지운다")
    func clearsBlankSummary() throws {
        let useCases = try makeUseCases()
        let link = try saveLink(in: useCases)
        link.summary = "AI 요약"

        try useCases.editSummary.update(linkID: link.id, summary: "   ")

        #expect(link.summary == nil)
    }

    @Test("다시 요약하면 사용자 요약도 AI 요약으로 바뀌고 추천 태그가 붙는다")
    func regenerateReplacesUserSummary() async throws {
        let useCases = try makeUseCases()
        let link = try saveLink(in: useCases)
        try useCases.editSummary.update(linkID: link.id, summary: "내 요약")

        let didRegenerate = await useCases.editSummary.regenerate(linkID: link.id)

        #expect(didRegenerate)
        #expect(link.summary == "AI 가 만든 요약")
        #expect(!link.isSummaryWrittenByUser)
        #expect((link.tags ?? []).map(\.name) == ["스위프트"])
    }

    @Test("다시 요약이 실패하면 기존 요약을 그대로 둔다")
    func regenerateFailureKeepsSummary() async throws {
        let useCases = try makeUseCases(summary: FixedSummaryService(result: nil))
        let link = try saveLink(in: useCases)
        try useCases.editSummary.update(linkID: link.id, summary: "내 요약")

        let didRegenerate = await useCases.editSummary.regenerate(linkID: link.id)

        #expect(!didRegenerate)
        #expect(link.summary == "내 요약")
        #expect(link.isSummaryWrittenByUser)
    }
}
