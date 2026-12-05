//
//  LinkSearchMatchTests.swift
//  LinkBoxPresentationTests
//
//  Created by euijjang97 on 12/3/26.
//

import GalpiKit
import Testing

@testable import LinkBoxPresentation

@Suite("검색어 매칭")
struct LinkSearchMatchTests {

    private func link(
        title: String = "",
        urlString: String = "https://example.com",
        memo: String? = nil,
        summary: String? = nil,
        tagNames: [String] = []
    ) -> Link {
        Link(
            urlString: urlString,
            title: title,
            summary: summary,
            memo: memo,
            tags: tagNames.isEmpty ? nil : tagNames.map { Tag(name: $0) }
        )
    }

    @Test("태그는 대소문자를 가리지 않는다")
    func tagMatchIgnoresCase() {
        let target = link(tagNames: ["SwiftUI"])
        #expect(target.matches(keyword: "swiftui"))
        #expect(target.matches(keyword: "SWIFTUI"))
    }

    @Test("제목·주소·메모·요약도 대소문자를 가리지 않는다")
    func textFieldsIgnoreCase() {
        #expect(link(title: "WWDC 정리").matches(keyword: "wwdc"))
        #expect(link(urlString: "https://Apple.com").matches(keyword: "apple"))
        #expect(link(memo: "Later 읽기").matches(keyword: "later"))
        #expect(link(summary: "Observation 매크로").matches(keyword: "observation"))
    }

    @Test("어디에도 없으면 안 걸린다")
    func noMatchWhenKeywordIsAbsent() {
        #expect(!link(title: "갈피", tagNames: ["독서"]).matches(keyword: "swift"))
    }
}
