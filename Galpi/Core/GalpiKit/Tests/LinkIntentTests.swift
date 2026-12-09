//
//  LinkIntentTests.swift
//  GalpiKitTests
//
//  Created by euijjang97 on 12/9/26.
//

import AppIntents
import Foundation
import Testing

@testable import GalpiKit

@MainActor
private func makeUseCases() throws -> GalpiUseCases {
    let suiteName = "galpi.tests.\(UUID().uuidString)"
    let defaults = UserDefaults(suiteName: suiteName)!
    defaults.removePersistentDomain(forName: suiteName)
    return GalpiUseCases(
        repository: SwiftDataLinkRepository(container: try GalpiModelContainer.makeInMemory()),
        settings: GalpiSettings(defaults: defaults)
    )
}

@MainActor
private func saveLink(_ urlString: String, in useCases: GalpiUseCases) throws -> Link {
    let outcome = try useCases.saveLink.execute(
        urlString: urlString, folderID: nil, tagNames: [], memo: nil
    )
    guard case .saved(let id) = outcome, let link = try useCases.repository.link(id: id) else {
        throw CancellationError()
    }
    return link
}

@Suite("MarkLinkReadIntent")
@MainActor
struct MarkLinkReadIntentTests {

    @Test("대상 갈피만 읽음으로 돌린다")
    func marksOnlyTheTarget() throws {
        let useCases = try makeUseCases()
        let target = try saveLink("https://galpi.test/a", in: useCases)
        let other = try saveLink("https://galpi.test/b", in: useCases)
        let readAt = Date(timeIntervalSince1970: 1_700_000_000)

        try MarkLinkReadIntent.markRead(id: target.id, using: useCases, at: readAt)

        #expect(target.lastViewedAt == readAt)
        #expect(target.viewCount == 0)
        #expect(other.isUnread)
    }

    @Test("이미 읽은 갈피는 읽은 시각을 덮어쓰지 않는다")
    func keepsFirstReadDate() throws {
        let useCases = try makeUseCases()
        let link = try saveLink("https://galpi.test/a", in: useCases)
        let first = Date(timeIntervalSince1970: 1_700_000_000)

        try MarkLinkReadIntent.markRead(id: link.id, using: useCases, at: first)
        try MarkLinkReadIntent.markRead(id: link.id, using: useCases, at: .now)

        #expect(link.lastViewedAt == first)
    }

    @Test("없는 갈피는 사용자에게 설명 가능한 에러를 던진다")
    func throwsReadableErrorWhenMissing() throws {
        let useCases = try makeUseCases()

        #expect(throws: MarkLinkReadIntentError.self) {
            try MarkLinkReadIntent.markRead(id: UUID(), using: useCases)
        }
        let message = String(localized: MarkLinkReadIntentError.notFound.localizedStringResource)
        #expect(message.contains("찾을 수 없어요"))
    }
}

@Suite("열기 인텐트")
@MainActor
struct OpenIntentTests {

    @Test("OpenLinkIntent 는 galpi://link/{id} 로 연다")
    func opensLinkDeepLink() throws {
        let useCases = try makeUseCases()
        let link = try saveLink("https://galpi.test/a", in: useCases)

        let deepLink = OpenLinkIntent.deepLink(for: LinkEntity(link))

        #expect(deepLink == .link(link.id))
        #expect(deepLink.url.absoluteString == "galpi://link/\(link.id.uuidString)")
        #expect(GalpiDeepLink(url: deepLink.url) == deepLink)
    }

    @Test("OpenUnreadIntent 와 OpenLinkIntent 의 perform 이 끝까지 돈다")
    func performCompletes() async throws {
        let useCases = try makeUseCases()
        let link = try saveLink("https://galpi.test/a", in: useCases)

        _ = try await OpenUnreadIntent().perform()
        _ = try await OpenLinkIntent(link: LinkEntity(link)).perform()
    }
}
