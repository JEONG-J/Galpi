//
//  LinkPageContent.swift
//  GalpiKit
//
//  Created by euijjang97 on 12/5/26.
//

import Foundation

/// 요약의 근거가 되는 페이지 내용 — 설명 메타와 본문 평문.
///
/// 원문 HTML 에서 뽑거나(`LinkPageExtractor.page(fromHTML:)`), Safari 공유가 넘긴
/// 렌더된 본문으로 바로 만든다. 후자는 다시 받지 않아 스크립트 렌더링 페이지에서도 본문이 있다.
public struct LinkPageContent: Equatable, Sendable {

    // MARK: - Property

    /// `og:title`. 없으면 `nil`.
    public let title: String?

    /// `og:description`, 없으면 `meta description`. 둘 다 없으면 `nil`.
    public let summaryDescription: String?

    /// 태그를 턴 본문 평문. 못 뽑았으면 빈 문자열.
    public let body: String

    // MARK: - Function

    public init(title: String? = nil, summaryDescription: String? = nil, body: String) {
        self.title = Self.nonEmpty(title)
        self.summaryDescription = Self.nonEmpty(summaryDescription)
        self.body = body.trimmingCharacters(in: .whitespacesAndNewlines)
    }

    private static func nonEmpty(_ text: String?) -> String? {
        let trimmed = text?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
        return trimmed.isEmpty ? nil : trimmed
    }
}

/// 원문 HTML 에서 요약 입력을 뽑는 순수 함수 모음. 파서 없이 정규식·Foundation 만 쓴다.
///
/// 정확한 DOM 이 아니라 "요약 입력으로 쓸 만한 평문"이 목표다 — 메뉴·쿠키 안내 같은
/// 둘레 텍스트를 먼저 걷어 내고, 본문 컨테이너(`article` → `main`)가 있으면 그 안만 쓴다.
public enum LinkPageExtractor {

    /// 이보다 짧은 본문은 메뉴 조각·"자바스크립트를 켜 주세요" 같은 안내일 확률이 높다.
    public static let minimumBodyLength = 200

    /// 통째로 걷어 낼 블록. 본문이 아닌 둘레(내비·머리·꼬리·곁)와 실행 코드다.
    private static let strippedBlocks = [
        "script", "style", "noscript", "svg", "nav", "header", "footer", "aside", "form",
    ]

    /// 둘레를 걷다 본문까지 사라졌을 때 되돌아가는 최소 목록 — 실행 코드만 걷는다.
    private static let codeBlocks = ["script", "style", "noscript", "svg"]

    // MARK: - 디코딩

    /// 응답 바이트를 문자열로 푼다.
    ///
    /// 인코딩은 응답 헤더(`textEncodingName`) → 문서의 `<meta charset>` → UTF-8 순으로 정한다.
    /// 국내 오래된 사이트는 EUC-KR(실제로는 CP949)이라 UTF-8 만 보면 본문이 통째로 빈다.
    public static func decode(_ data: Data, textEncodingName: String?) -> String? {
        let candidates = [textEncodingName, declaredCharset(in: data), "utf-8"]
            .compactMap { $0 }
            .compactMap(stringEncoding(ianaName:))

        for encoding in candidates {
            if let text = String(data: data, encoding: encoding) { return text }
        }
        return nil
    }

    /// 문서 앞부분의 `<meta charset=…>` 또는 `content="…; charset=…"` 값.
    static func declaredCharset(in data: Data) -> String? {
        // 선언은 `<head>` 앞쪽에 있다. Latin-1 은 어떤 바이트든 풀리므로 ASCII 선언을 읽기에 충분하다.
        guard let head = String(data: data.prefix(4_096), encoding: .isoLatin1) else { return nil }
        return firstCapture(
            in: head, pattern: "<meta[^>]+charset\\s*=\\s*[\"']?\\s*([A-Za-z0-9_\\-]+)"
        )
    }

    /// IANA 이름 → `String.Encoding`. EUC-KR 은 CP949 로 넓혀 확장 한글까지 푼다.
    static func stringEncoding(ianaName: String) -> String.Encoding? {
        let name = ianaName.lowercased()
        if ["euc-kr", "ks_c_5601-1987", "cp949", "x-windows-949", "windows-949"].contains(name) {
            let cp949 = CFStringEncoding(CFStringEncodings.dosKorean.rawValue)
            return String.Encoding(rawValue: CFStringConvertEncodingToNSStringEncoding(cp949))
        }
        let encoding = CFStringConvertIANACharSetNameToEncoding(name as CFString)
        guard encoding != kCFStringEncodingInvalidId else { return nil }
        return String.Encoding(rawValue: CFStringConvertEncodingToNSStringEncoding(encoding))
    }

    // MARK: - 추출

    /// HTML 한 장에서 설명 메타와 본문 평문을 뽑는다.
    public static func page(fromHTML html: String) -> LinkPageContent {
        let metas = metaContents(in: html)
        return LinkPageContent(
            title: metas["og:title"],
            summaryDescription: metas["og:description"] ?? metas["description"],
            body: bodyText(fromHTML: html)
        )
    }

    /// 둘레 블록을 걷고, 본문 컨테이너가 있으면 그 안만 평문으로 바꾼다.
    ///
    /// 페이지 전체를 `<form>`·`<header>` 로 감싼 사이트는 둘레를 걷으면 본문까지 사라진다 —
    /// 그때는 실행 코드 블록만 걷은 결과로 한 번 더 뽑는다.
    static func bodyText(fromHTML html: String) -> String {
        let text = bodyText(fromHTML: html, stripping: strippedBlocks)
        guard text.count < minimumBodyLength else { return text }
        let fallback = bodyText(fromHTML: html, stripping: codeBlocks)
        return fallback.count > text.count ? fallback : text
    }

    private static func bodyText(fromHTML html: String, stripping blocks: [String]) -> String {
        var cleaned = html.replacingOccurrences(
            of: "<!--[\\s\\S]*?-->", with: " ", options: .regularExpression
        )
        for tag in blocks {
            cleaned = cleaned.replacingOccurrences(
                of: "<\(tag)\\b[^>]*>[\\s\\S]*?</\(tag)\\s*>",
                with: " ",
                options: [.regularExpression, .caseInsensitive]
            )
        }

        // 첫 여는 태그부터 마지막 닫는 태그까지 — 컨테이너가 여럿이어도 본문이 빠지지 않게 넓게 잡는다.
        let container = ["article", "main"].lazy.compactMap { tag in
            firstCapture(in: cleaned, pattern: "<\(tag)\\b[^>]*>([\\s\\S]*)</\(tag)\\s*>")
        }.first

        return plainText(container ?? cleaned)
    }

    /// 태그·엔터티를 털고 공백을 하나로 모은다.
    static func plainText(_ html: String) -> String {
        decodeEntities(
            html.replacingOccurrences(of: "<[^>]+>", with: " ", options: .regularExpression)
        )
        .replacingOccurrences(of: "\\s+", with: " ", options: .regularExpression)
        .trimmingCharacters(in: .whitespacesAndNewlines)
    }

    /// `<meta property|name="…" content="…">` 를 이름(소문자) → 값으로 모은다. 먼저 나온 값이 이긴다.
    static func metaContents(in html: String) -> [String: String] {
        guard let tagPattern = try? NSRegularExpression(
            pattern: "<meta\\b[^>]*>", options: .caseInsensitive
        ) else { return [:] }

        var contents: [String: String] = [:]
        let range = NSRange(html.startIndex..., in: html)
        for match in tagPattern.matches(in: html, range: range) {
            guard let tagRange = Range(match.range, in: html) else { continue }
            let tag = String(html[tagRange])
            guard let name = attribute("property", in: tag) ?? attribute("name", in: tag),
                  let content = attribute("content", in: tag) else { continue }
            let key = name.lowercased()
            if contents[key] == nil { contents[key] = plainText(content) }
        }
        return contents
    }

    private static func attribute(_ name: String, in tag: String) -> String? {
        guard let pattern = try? NSRegularExpression(
            pattern: "\\b\(name)\\s*=\\s*(?:\"([^\"]*)\"|'([^']*)')",
            options: .caseInsensitive
        ),
            let match = pattern.firstMatch(in: tag, range: NSRange(tag.startIndex..., in: tag))
        else { return nil }

        for group in 1...2 {
            if let range = Range(match.range(at: group), in: tag) { return String(tag[range]) }
        }
        return nil
    }

    /// 자주 쓰는 이름 엔터티와 숫자 엔터티만 푼다. 나머지는 공백으로 둔다.
    static func decodeEntities(_ text: String) -> String {
        guard text.contains("&"),
              let pattern = try? NSRegularExpression(pattern: "&(#[xX]?[0-9A-Fa-f]+|[A-Za-z]+);")
        else { return text }

        let named = ["amp": "&", "lt": "<", "gt": ">", "quot": "\"", "apos": "'", "nbsp": " "]
        var result = ""
        var cursor = text.startIndex
        for match in pattern.matches(in: text, range: NSRange(text.startIndex..., in: text)) {
            guard let whole = Range(match.range, in: text),
                  let body = Range(match.range(at: 1), in: text) else { continue }
            result += text[cursor..<whole.lowerBound]
            result += entity(String(text[body]), named: named)
            cursor = whole.upperBound
        }
        result += text[cursor...]
        return result
    }

    private static func entity(_ body: String, named: [String: String]) -> String {
        guard body.hasPrefix("#") else { return named[body.lowercased()] ?? " " }
        let digits = body.dropFirst()
        let isHex = digits.first == "x" || digits.first == "X"
        let value = isHex ? UInt32(digits.dropFirst(), radix: 16) : UInt32(digits)
        return value.flatMap(Unicode.Scalar.init).map { String(Character($0)) } ?? " "
    }

    private static func firstCapture(in text: String, pattern: String) -> String? {
        guard let regex = try? NSRegularExpression(pattern: pattern, options: .caseInsensitive),
              let match = regex.firstMatch(in: text, range: NSRange(text.startIndex..., in: text)),
              let range = Range(match.range(at: 1), in: text) else { return nil }
        return String(text[range])
    }

    // MARK: - 판정

    /// 요약에 쓸 입력. 근거가 하나도 없으면 `nil` — 제목만 보고 지어내지 않는다.
    ///
    /// 짧은 본문은 둘레 조각일 확률이 높아 버리고, 설명 메타는 길이와 상관없이 남긴다.
    public static func usableInput(_ page: LinkPageContent) -> LinkPageContent? {
        let body = page.body.count >= minimumBodyLength ? page.body : ""
        guard !body.isEmpty || page.summaryDescription != nil else { return nil }
        return LinkPageContent(
            title: page.title, summaryDescription: page.summaryDescription, body: body
        )
    }

    // MARK: - 가져올 주소

    /// 실제로 받을 주소. 네이버 블로그 PC 화면은 본문이 iframe 안이라 모바일 주소로 받는다.
    /// 저장하는 주소는 바꾸지 않는다 — 여기서 고른 주소는 요약 입력을 받을 때만 쓴다.
    public static func fetchURL(for url: URL) -> URL {
        guard url.host()?.lowercased() == "blog.naver.com",
              var components = URLComponents(url: url, resolvingAgainstBaseURL: false)
        else { return url }
        components.host = "m.blog.naver.com"
        return components.url ?? url
    }
}
