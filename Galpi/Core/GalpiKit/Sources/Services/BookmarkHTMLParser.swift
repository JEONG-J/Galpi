//
//  BookmarkHTMLParser.swift
//  GalpiKit
//
//  Created by euijjang97 on 12/9/26.
//

import Foundation

public struct ImportedBookmark: Sendable, Equatable {

    public let url: String
    public let title: String
    public let addedAt: Date?
    /// 가장 안쪽 폴더 이름. 폴더 밖이면 `nil`.
    public let folderName: String?

    public init(url: String, title: String, addedAt: Date?, folderName: String?) {
        self.url = url
        self.title = title
        self.addedAt = addedAt
        self.folderName = folderName
    }
}

public struct BookmarkParseResult: Sendable, Equatable {

    public let bookmarks: [ImportedBookmark]
    /// http(s) 가 아니거나 주소가 없어 버린 항목 수.
    public let skippedCount: Int

    public init(bookmarks: [ImportedBookmark], skippedCount: Int) {
        self.bookmarks = bookmarks
        self.skippedCount = skippedCount
    }
}

/// 사파리·크롬·Pocket·Raindrop 이 내보내는 Netscape 북마크 HTML 파서.
///
/// 닫히지 않는 `<DT>`·`<p>` 가 섞인 깨진 HTML 이라 `XMLParser` 를 쓰지 않고 태그만 훑는다.
public enum BookmarkHTMLParser {

    // MARK: - Function

    public static func parse(_ html: String) -> BookmarkParseResult {
        let source = html as NSString
        let tags = tagPattern.matches(in: html, range: NSRange(location: 0, length: source.length))

        var bookmarks: [ImportedBookmark] = []
        var skippedCount = 0
        /// `<DL>` 한 겹마다 하나. 이름 없는 겹(루트 등)은 `nil`.
        var folderStack: [String?] = []
        var pendingFolderName: String?

        var openKind: String?
        var anchorAttributes: [String: String] = [:]
        var buffer = ""
        var cursor = 0

        func finishOpenElement() {
            guard let kind = openKind else { return }
            let text = decode(buffer).trimmingCharacters(in: .whitespacesAndNewlines)
            if kind == "h3" {
                pendingFolderName = text.isEmpty ? nil : text
            } else {
                let href = decode(anchorAttributes["href"] ?? "")
                    .trimmingCharacters(in: .whitespacesAndNewlines)
                let lowered = href.lowercased()
                if lowered.hasPrefix("http://") || lowered.hasPrefix("https://") {
                    bookmarks.append(ImportedBookmark(
                        url: href,
                        title: text,
                        addedAt: date(from: anchorAttributes["add_date"]),
                        folderName: folderStack.last(where: { $0 != nil }) ?? nil
                    ))
                } else {
                    skippedCount += 1
                }
            }
            openKind = nil
            buffer = ""
        }

        for match in tags {
            if openKind != nil {
                buffer += source.substring(
                    with: NSRange(location: cursor, length: match.range.location - cursor)
                )
            }
            cursor = match.range.location + match.range.length

            let isClosing = match.range(at: 1).length > 0
            let name = source.substring(with: match.range(at: 2)).lowercased()
            switch (name, isClosing) {
            case ("a", false), ("h3", false):
                finishOpenElement()
                openKind = name
                let rawAttributes = source.substring(with: match.range(at: 3))
                anchorAttributes = name == "a" ? attributes(in: rawAttributes) : [:]
            case ("a", true), ("h3", true):
                finishOpenElement()
            case ("dl", false):
                finishOpenElement()
                folderStack.append(pendingFolderName)
                pendingFolderName = nil
            case ("dl", true):
                finishOpenElement()
                if !folderStack.isEmpty { folderStack.removeLast() }
            default:
                break
            }
        }
        finishOpenElement()

        return BookmarkParseResult(bookmarks: bookmarks, skippedCount: skippedCount)
    }

    // MARK: - Private

    private static let tagPattern = try! NSRegularExpression(
        pattern: "<(/?)([a-zA-Z][a-zA-Z0-9]*)([^>]*)>"
    )
    private static let attributePattern = try! NSRegularExpression(
        pattern: "([a-zA-Z_:][a-zA-Z0-9_:.-]*)\\s*=\\s*"
            + "(?:\"([^\"]*)\"|'([^']*)'|([^\\s\"'>]+))"
    )
    private static let entityPattern = try! NSRegularExpression(
        pattern: "&(#[xX][0-9a-fA-F]+|#[0-9]+|[a-zA-Z]+);"
    )

    private static let namedEntities = [
        "amp": "&", "lt": "<", "gt": ">", "quot": "\"", "apos": "'", "nbsp": " ",
    ]

    private static func attributes(in raw: String) -> [String: String] {
        let source = raw as NSString
        var result: [String: String] = [:]
        let matches = attributePattern.matches(
            in: raw, range: NSRange(location: 0, length: source.length)
        )
        for match in matches {
            let key = source.substring(with: match.range(at: 1)).lowercased()
            let valueRange = (2...4).map { match.range(at: $0) }
                .first { $0.location != NSNotFound }
            if result[key] == nil, let valueRange {
                result[key] = source.substring(with: valueRange)
            }
        }
        return result
    }

    private static func decode(_ raw: String) -> String {
        guard raw.contains("&") else { return raw }
        let source = raw as NSString
        var result = raw
        // 뒤에서부터 바꿔야 앞쪽 범위가 어긋나지 않는다.
        let matches = entityPattern.matches(
            in: raw, range: NSRange(location: 0, length: source.length)
        )
        for match in matches.reversed() {
            let body = source.substring(with: match.range(at: 1))
            let replacement: String?
            if body.hasPrefix("#x") || body.hasPrefix("#X") {
                replacement = UInt32(body.dropFirst(2), radix: 16)
                    .flatMap(Unicode.Scalar.init).map(String.init)
            } else if body.hasPrefix("#") {
                replacement = UInt32(body.dropFirst())
                    .flatMap(Unicode.Scalar.init).map(String.init)
            } else {
                replacement = namedEntities[body.lowercased()]
            }
            guard let replacement, let range = Range(match.range, in: result) else { continue }
            result.replaceSubrange(range, with: replacement)
        }
        return result
    }

    private static func date(from raw: String?) -> Date? {
        guard let raw, var seconds = Double(raw.trimmingCharacters(in: .whitespaces)),
              seconds > 0 else { return nil }
        if seconds > 1e11 { seconds /= 1000 }
        return Date(timeIntervalSince1970: seconds)
    }
}
