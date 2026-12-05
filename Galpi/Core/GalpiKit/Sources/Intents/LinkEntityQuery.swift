//
//  LinkEntityQuery.swift
//  GalpiKit
//
//  Created by euijjang97 on 12/4/26.
//

import AppIntents
import Foundation

/// 단축어·Spotlight 가 갈피를 찾는 질의.
///
/// `EntityQuery.entities(for:)` 는 격리가 없는 요구사항이라 **nonisolated async** 로 들어온다.
/// 안에서 `MainActor.run` 한 번으로 올라타고, 경계를 넘는 값은 `LinkEntity` 뿐이다 —
/// `Link`·`ModelContext` 는 MainActor 안에 가둔다.
public struct LinkEntityQuery: EntityQuery, EntityStringQuery, EnumerableEntityQuery {

    // MARK: - Function

    public init() {}

    public func entities(for identifiers: [UUID]) async throws -> [LinkEntity] {
        try await MainActor.run {
            let repository = try GalpiStore.useCases().repository
            return try identifiers.compactMap { try repository.link(id: $0) }
                .map { LinkEntity($0) }
        }
    }

    /// 검색 탭과 **같은 규칙**으로 찾는다 — 판정은 `Link.matches(keyword:)` 한 곳에만 있다.
    public func entities(matching string: String) async throws -> [LinkEntity] {
        try await MainActor.run {
            let keyword = string.trimmingCharacters(in: .whitespacesAndNewlines)
            guard !keyword.isEmpty else { return [] }

            return try Self.links(filter: .all, limit: nil)
                .filter { $0.matches(keyword: keyword) }
                .map { LinkEntity($0) }
        }
    }

    public func allEntities() async throws -> [LinkEntity] {
        try await MainActor.run {
            try Self.links(filter: .all, limit: nil).map { LinkEntity($0) }
        }
    }

    /// 단축어 제안에 뜨는 것 — 미열람 최신 몇 건.
    public func suggestedEntities() async throws -> [LinkEntity] {
        try await MainActor.run {
            try Self.links(filter: .unread, limit: Default.suggestionLimit)
                .map { LinkEntity($0) }
        }
    }

    /// 보관 처리한 갈피는 내보내지 않는다 — 사용자가 치운 것을 되살리면 안 된다.
    @MainActor
    private static func links(filter: LinkFilter, limit: Int?) throws -> [Link] {
        try GalpiStore.useCases().repository.links(
            matching: filter, includeArchived: false, limit: limit
        )
    }

    /// `GalpiSettings` 와 같은 자리 규칙 — 숫자 상수는 이름을 붙여 한곳에 둔다.
    private enum Default {
        static let suggestionLimit = 10
    }
}
