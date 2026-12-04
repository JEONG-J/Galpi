//
//  LinkRepository.swift
//  GalpiKit
//
//  Created by euijjang97 on 9/1/26.
//

import Foundation
import SwiftData

/// 보관함 화면의 필터 축.
///
/// `unfiled` 는 별도 폴더 레코드가 아니라 "폴더가 지정되지 않은 링크"를 뜻한다.
public enum LinkFilter: Hashable, Sendable {
    case all
    case unread
    case favorite
    case unfiled
    case folder(UUID)
    case tag(UUID)
}

/// 주간 리포트가 세는 기준 — 저장한 날인지, 읽은 날인지.
public enum LinkDateField: Sendable {
    case created
    case viewed
}

@MainActor
public protocol LinkRepository: AnyObject {

    // MARK: - Read

    /// 고정된 갈피가 먼저, 그 안에서 최신순. `limit` 이 `nil` 이면 전부 가져온다.
    func links(matching filter: LinkFilter, includeArchived: Bool, limit: Int?) throws -> [Link]
    func count(matching filter: LinkFilter) throws -> Int
    func link(id: UUID) throws -> Link?

    /// 중복 저장 감지용 — 정규화된 URL 문자열이 정확히 일치하는 링크.
    func link(urlString: String) throws -> Link?

    /// 주간 리포트용. `range` 안에 저장/열람된 링크.
    func links(in range: Range<Date>, by field: LinkDateField) throws -> [Link]

    func folders() throws -> [Folder]
    func tags() throws -> [Tag]

    // MARK: - Write

    func insert(_ link: Link)
    func insert(_ folder: Folder)

    /// 같은 이름의 태그가 있으면 재사용하고, 없을 때만 만든다.
    /// CloudKit 스키마에서 `.unique` 를 못 쓰기 때문에 중복 방지가 이 메서드의 책임이다.
    func tag(named name: String) throws -> Tag

    func delete(_ link: Link)
    func delete(_ folder: Folder)

    /// 갈피·폴더·태그를 통째로 비운다 — 내 정보의 '모든 데이터 삭제'가 부르는 유일한 진입점.
    func deleteAll() throws

    func save() throws
}

// MARK: - SwiftData 구현

@MainActor
public final class SwiftDataLinkRepository: LinkRepository {

    // MARK: - Property

    private let context: ModelContext

    // MARK: - Function

    public init(context: ModelContext) {
        self.context = context
    }

    public convenience init(container: ModelContainer) {
        self.init(context: ModelContext(container))
    }

    public func links(
        matching filter: LinkFilter,
        includeArchived: Bool = false,
        limit: Int? = nil
    ) throws -> [Link] {
        var descriptor = FetchDescriptor<Link>(
            sortBy: [SortDescriptor(\.createdAt, order: .reverse)]
        )

        descriptor.predicate = Self.predicate(for: filter, includeArchived: includeArchived)

        var results = try context.fetch(descriptor)

        switch filter {
        case .unfiled:
            results = results.filter { $0.folder == nil }
        case .folder(let id):
            results = results.filter { $0.folder?.id == id }
        case .tag(let id):
            results = results.filter { $0.tags?.contains { $0.id == id } ?? false }
        case .all, .unread, .favorite:
            break
        }

        // 고정한 갈피는 언제 저장했든 맨 위에 붙잡아 둔다. `SortDescriptor` 는 Bool 키패스를
        // 받지 못해(NSObject 전용) 최신순으로 받아 온 뒤 고정만 앞으로 당긴다 —
        // 두 갈래 모두 원래 순서를 지키므로 그룹 안의 최신순은 그대로다.
        results = results.filter(\.isPinned) + results.filter { !$0.isPinned }

        if let limit { results = Array(results.prefix(limit)) }
        return results
    }

    /// 술어만으로 거를 수 있는 필터는 객체를 올리지 않고 센다 — 숫자 두 개를 위해 링크를
    /// 전부 메모리에 불러오던 자리(내 정보·보관함 카운트)가 여기로 모인다.
    public func count(matching filter: LinkFilter) throws -> Int {
        switch filter {
        case .all, .unread, .favorite:
            return try context.fetchCount(
                FetchDescriptor<Link>(
                    predicate: Self.predicate(for: filter, includeArchived: false)
                )
            )
        case .unfiled, .folder, .tag:
            // 관계 조건은 메모리에서 걸러야 해서 가져온 뒤 센다.
            return try links(matching: filter, includeArchived: false, limit: nil).count
        }
    }

    /// 술어로 표현되는 스칼라 조건.
    ///
    /// 관계(folder/tag)를 타고 들어가는 조건은 SwiftData 에서 표현이 까다로워 담지 않고
    /// 호출부가 메모리에서 거른다. `fetch` 와 `fetchCount` 가 같은 조건을 보도록 한 곳에 둔다.
    /// ponytail: 링크 수천 건까지는 문제없다. 그 이상 늘면 folderID 를 비정규화해 술어로 옮긴다.
    private static func predicate(
        for filter: LinkFilter,
        includeArchived: Bool
    ) -> Predicate<Link> {
        switch filter {
        case .all, .folder, .tag, .unfiled:
            return #Predicate { includeArchived || !$0.isArchived }
        case .unread:
            return #Predicate {
                $0.lastViewedAt == nil && (includeArchived || !$0.isArchived)
            }
        case .favorite:
            return #Predicate {
                $0.isFavorite && (includeArchived || !$0.isArchived)
            }
        }
    }

    public func link(id: UUID) throws -> Link? {
        var descriptor = FetchDescriptor<Link>(predicate: #Predicate { $0.id == id })
        descriptor.fetchLimit = 1
        return try context.fetch(descriptor).first
    }

    public func link(urlString: String) throws -> Link? {
        var descriptor = FetchDescriptor<Link>(predicate: #Predicate { $0.urlString == urlString })
        descriptor.fetchLimit = 1
        return try context.fetch(descriptor).first
    }

    public func links(in range: Range<Date>, by field: LinkDateField) throws -> [Link] {
        let lower = range.lowerBound
        let upper = range.upperBound
        let predicate: Predicate<Link>

        switch field {
        case .created:
            predicate = #Predicate { $0.createdAt >= lower && $0.createdAt < upper }
        case .viewed:
            predicate = #Predicate {
                if let viewedAt = $0.lastViewedAt {
                    viewedAt >= lower && viewedAt < upper
                } else {
                    false
                }
            }
        }

        return try context.fetch(FetchDescriptor<Link>(predicate: predicate))
    }

    public func folders() throws -> [Folder] {
        try context.fetch(
            FetchDescriptor<Folder>(sortBy: [
                SortDescriptor(\.sortOrder),
                SortDescriptor(\.createdAt),
            ])
        )
    }

    public func tags() throws -> [Tag] {
        try context.fetch(FetchDescriptor<Tag>(sortBy: [SortDescriptor(\.name)]))
    }

    public func insert(_ link: Link) { context.insert(link) }

    public func insert(_ folder: Folder) { context.insert(folder) }

    public func tag(named name: String) throws -> Tag {
        let normalized = Tag.normalized(name)
        var descriptor = FetchDescriptor<Tag>(predicate: #Predicate { $0.name == normalized })
        descriptor.fetchLimit = 1

        if let existing = try context.fetch(descriptor).first { return existing }

        let tag = Tag(name: normalized)
        context.insert(tag)
        return tag
    }

    public func delete(_ link: Link) { context.delete(link) }

    public func delete(_ folder: Folder) { context.delete(folder) }

    /// 모델별 일괄 삭제라 링크가 몇 만 개여도 메모리에 올리지 않는다.
    /// 태그·폴더는 링크가 사라져도 남는 독립 레코드라 따로 지워야 한다.
    public func deleteAll() throws {
        try context.delete(model: Link.self)
        try context.delete(model: Folder.self)
        try context.delete(model: Tag.self)
        try context.save()
    }

    public func save() throws {
        guard context.hasChanges else { return }
        try context.save()
    }
}
