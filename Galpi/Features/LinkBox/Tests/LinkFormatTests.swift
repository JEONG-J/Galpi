//
//  LinkFormatTests.swift
//  LinkBoxPresentationTests
//
//  Created by euijjang97 on 12/5/26.
//

import GalpiKit
import Testing

@testable import LinkBoxPresentation

@Suite("도메인 줄바꿈 표기")
struct LinkFormatTests {

    @Test("점마다 뒤에 폭 없는 공백을 넣고, 점이 없으면 그대로 둔다")
    func wrappableHostBreaksOnlyAfterDots() {
        #expect(
            LinkFormat.wrappable(host: "developer.apple.com")
                == "developer.\u{200B}apple.\u{200B}com"
        )
        #expect(LinkFormat.wrappable(host: "localhost") == "localhost")
    }

    @Test("제목이 비면 호스트를 점에서 감기게, 제목이 있으면 그대로 쓴다")
    func titleWrapsHostFallbackOnly() {
        let untitled = Link(urlString: "https://developer.apple.com/documentation")
        #expect(LinkFormat.title(untitled) == "developer.\u{200B}apple.\u{200B}com")

        let titled = Link(urlString: "https://developer.apple.com", title: "Swift.org 소식")
        #expect(LinkFormat.title(titled) == "Swift.org 소식")
    }
}
