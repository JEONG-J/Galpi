//
//  ImportLinksUseCase.swift
//  GalpiKit
//
//  Created by euijjang97 on 12/9/26.
//

import Foundation

public struct ImportLinksResult: Sendable, Equatable {

    public let added: Int
    public let duplicated: Int
    public let invalid: Int

    public init(added: Int, duplicated: Int, invalid: Int) {
        self.added = added
        self.duplicated = duplicated
        self.invalid = invalid
    }
}

@MainActor
public protocol ImportLinksUseCase {
    /// 북마크 HTML 을 읽어 보관함에 넣는다. 이미 있는 링크는 건너뛴다.
    func execute(html: String) async throws -> ImportLinksResult
}

@MainActor
public struct DefaultImportLinksUseCase: ImportLinksUseCase {

    private let repository: any LinkRepository
    private let manageFolder: any ManageFolderUseCase

    public init(repository: any LinkRepository, manageFolder: any ManageFolderUseCase) {
        self.repository = repository
        self.manageFolder = manageFolder
    }

    /// 요약·썸네일 보강(`EnrichLinkUseCase`)은 부르지 않는다 — 수천 건이 동시에 네트워크를
    /// 타지 않게 포그라운드 백필에 맡긴다.
    ///
    /// 저장은 끝에 한 번이다. 중간에 던지면 롤백하지 않는다 — 그때까지 만든 폴더는 이미
    /// 저장돼 있고, 컨텍스트에 올라간 링크는 다음 저장 때 함께 반영될 수 있다.
    public func execute(html: String) async throws -> ImportLinksResult {
        let parsed = BookmarkHTMLParser.parse(html)

        // 건마다 fetch 하지 않고 기존 URL 집합을 한 번만 읽는다.
        var knownURLs = Set(
            try repository.links(matching: .all, includeArchived: true, limit: nil)
                .map(\.urlString)
        )
        var folders: [String: Folder] = [:]
        for folder in try repository.folders() {
            folders[Folder.nameKey(folder.name)] = folder
        }

        var added = 0
        var duplicated = 0
        var invalid = parsed.skippedCount

        for (index, bookmark) in parsed.bookmarks.enumerated() {
            if index % 100 == 99 { await Task.yield() }

            guard let canonical = NormalizedURL.canonical(bookmark.url) else {
                invalid += 1
                continue
            }
            guard knownURLs.insert(canonical).inserted else {
                duplicated += 1
                continue
            }

            let folder = try folder(named: bookmark.folderName, cache: &folders)
            repository.insert(Link(
                urlString: canonical,
                title: bookmark.title,
                sourceApp: SourceApp(urlString: canonical),
                createdAt: bookmark.addedAt ?? .now,
                lastViewedAt: nil,
                folder: folder
            ))
            added += 1
        }

        try repository.save()
        return ImportLinksResult(added: added, duplicated: duplicated, invalid: invalid)
    }

    // MARK: - Function

    private func folder(named name: String?, cache: inout [String: Folder]) throws -> Folder? {
        guard let name, !name.isEmpty else { return nil }
        let key = Folder.nameKey(name)
        if let cached = cache[key] { return cached }
        let id = try manageFolder.create(name: name, color: .blue, iconName: "folder")
        let created = try repository.folders().first { $0.id == id }
        cache[key] = created
        return created
    }
}
