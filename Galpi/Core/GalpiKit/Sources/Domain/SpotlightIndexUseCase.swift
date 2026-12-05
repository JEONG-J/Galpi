//
//  SpotlightIndexUseCase.swift
//  GalpiKit
//
//  Created by euijjang97 on 12/4/26.
//

import AppIntents
import CoreSpotlight
import Foundation
import os

/// 저장한 갈피를 Spotlight 색인에 올린다.
///
/// 앱 프로세스에서만 부른다 — 공유 확장은 `completeRequest` 직후 내려가 비동기 작업이 잘린다.
@MainActor
public protocol SpotlightIndexUseCase {
    /// 전량 재색인. 멱등하다 — 삭제·다른 기기 변경까지 한 번에 맞춘다.
    ///
    /// - Returns: 색인을 끝까지 맞췄으면 `true`. 실패하면 `false` — 호출부는 따라잡기
    ///   타임스탬프를 갱신하지 않고 다음 진입이 다시 맡게 둔다.
    @discardableResult
    func reindexAll() async -> Bool
}

@MainActor
public struct DefaultSpotlightIndexUseCase: SpotlightIndexUseCase {

    // MARK: - Property

    private let repository: any LinkRepository

    /// 지난번에 무엇을 올렸는지 읽고 쓰는 자리 — `settings.indexedLinkIDs`.
    private let settings: GalpiSettings

    private static let logger = Logger(subsystem: "com.app.galpi", category: "spotlight")

    /// 한 요청에 담는 엔티티 수 상한. 수천 건을 한 번에 넘기면 요청 하나가 통째로
    /// 실패했을 때 색인이 전혀 갱신되지 않고, 직렬화 비용도 한 번에 몰린다.
    private static let chunkSize = 200

    // MARK: - Function

    public init(repository: any LinkRepository, settings: GalpiSettings) {
        self.repository = repository
        self.settings = settings
    }

    /// 증분 색인을 두지 않는 이유: 색인에서 사라져야 할 항목이 ⓐ 앱에서 지운 링크
    /// ⓑ 다른 기기에서 지워 CloudKit 으로 넘어온 삭제 ⓒ '모든 데이터 삭제' 세 가지인데,
    /// ⓑ 를 증분으로 잡을 워터마크가 없다. 전량 교체가 유일하게 정합성을 맞춘다.
    ///
    /// **순서가 계약이다.** 색인을 먼저 올리고, 지난번에 올렸지만 지금은 없는 id 만 지운다.
    /// 전량 삭제 → 재색인 순서는 그 사이에서 끊기면 Spotlight 가 텅 빈 채로 남고, 복구는
    /// 최소 간격(10분)에 막힌 다음 따라잡기까지 오지 않는다. 이 순서라면 중단의 최악이
    /// "이미 지운 갈피가 조금 더 남는 것"이다.
    ///
    /// 보관 처리한 갈피는 가져오지 않는다 — 사용자가 치운 것을 Spotlight 가 되살리면 안 된다.
    @discardableResult
    public func reindexAll() async -> Bool {
        let links = (try? repository.links(
            matching: .all, includeArchived: false, limit: nil
        )) ?? []
        let entities = links.map { LinkEntity($0) }
        let currentIDs = entities.map(\.id)
        let stale = Set(settings.indexedLinkIDs.compactMap(UUID.init(uuidString:)))
            .subtracting(currentIDs)

        let index = CSSearchableIndex.default()
        do {
            for chunk in Self.chunks(of: entities) {
                try await index.indexAppEntities(chunk)
            }
            if !stale.isEmpty {
                try await index.deleteAppEntities(
                    identifiedBy: Array(stale), ofType: LinkEntity.self
                )
            }
        } catch {
            // `try?` 로 삼키면 색인이 언제부터 어긋났는지 되짚을 단서가 없다. 기록한 id 목록을
            // 갱신하지 않고 실패를 알려, 다음 진입이 같은 일을 처음부터 다시 맡게 한다.
            Self.logger.error(
                "Spotlight 재색인 실패 — \(String(describing: error), privacy: .public)"
            )
            return false
        }

        settings.indexedLinkIDs = currentIDs.map(\.uuidString)
        return true
    }

    /// 색인 요청 하나에 담을 묶음으로 나눈다. 비어 있으면 요청도 보내지 않는다.
    private static func chunks(of entities: [LinkEntity]) -> [[LinkEntity]] {
        stride(from: 0, to: entities.count, by: chunkSize).map { start in
            Array(entities[start..<min(start + chunkSize, entities.count)])
        }
    }
}
