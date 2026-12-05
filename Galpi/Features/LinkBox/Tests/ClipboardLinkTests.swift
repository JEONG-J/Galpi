//
//  ClipboardLinkTests.swift
//  LinkBoxPresentationTests
//
//  Created by euijjang97 on 12/3/26.
//

import Foundation
import Testing

@testable import LinkBoxPresentation

@Suite("클립보드 링크 판별")
struct ClipboardLinkTests {

    @Test("http(s) 링크는 정규화해서 받는다")
    func acceptsWebLinks() {
        #expect(
            savableClipboardURLString("https://example.com/post?utm_source=x")
                == "https://example.com/post"
        )
        #expect(savableClipboardURLString(" http://example.com ") == "http://example.com")
    }

    @Test("스킴이 없으면 https 로 받는다 — 공유 확장과 같은 규칙")
    func acceptsSchemelessLinks() {
        #expect(savableClipboardURLString("www.example.com/a") == "https://example.com/a")
    }

    @Test("열어 읽을 수 없는 스킴은 거른다")
    func rejectsNonWebSchemes() {
        #expect(savableClipboardURLString("mailto:me@example.com") == nil)
        #expect(savableClipboardURLString("tel:0212345678") == nil)
        #expect(savableClipboardURLString("galpi://link/1") == nil)
    }

    @Test("링크가 아니면 nil")
    func rejectsNonLinks() {
        #expect(savableClipboardURLString(nil) == nil)
        #expect(savableClipboardURLString("   ") == nil)
        #expect(savableClipboardURLString("저장할 링크 없음") == nil)
    }

    @Test("URL 표현이 없거나 못 쓰면 문자열 표현으로 받는다")
    func fallsBackToStringRepresentation() {
        #expect(
            savableClipboardURLString(url: nil, string: "https://example.com/a")
                == "https://example.com/a"
        )
        #expect(
            savableClipboardURLString(
                url: URL(string: "mailto:me@example.com"),
                string: "https://example.com/b"
            ) == "https://example.com/b"
        )
        #expect(
            savableClipboardURLString(
                url: URL(string: "https://example.com/url"),
                string: "https://example.com/string"
            ) == "https://example.com/url"
        )
        #expect(savableClipboardURLString(url: nil, string: nil) == nil)
    }
}
