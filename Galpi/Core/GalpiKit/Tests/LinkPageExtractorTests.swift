//
//  LinkPageExtractorTests.swift
//  GalpiKitTests
//
//  Created by euijjang97 on 12/5/26.
//

import Foundation
import Testing

@testable import GalpiKit

/// 요약 입력 기준을 넘기는 본문 — 둘레 텍스트와 섞여도 어느 쪽이 남았는지 보이게 한다.
private let articleBody = String(repeating: "본문 문장입니다. ", count: 30)

@Suite("요약 입력 추출")
struct LinkPageExtractorTests {

    @Test("article 이 있으면 그 안쪽만 본문으로 쓴다")
    func prefersArticle() {
        let html = """
        <html><body><div>사이드 광고 문구</div>
        <article><h1>제목</h1><p>\(articleBody)</p></article>
        <div>관련 글 목록</div></body></html>
        """

        let body = LinkPageExtractor.page(fromHTML: html).body

        #expect(body.contains("본문 문장입니다."))
        #expect(!body.contains("사이드 광고 문구"))
        #expect(!body.contains("관련 글 목록"))
    }

    @Test("article 이 없으면 main 을 쓴다")
    func fallsBackToMain() {
        let html = "<body><div>바깥</div><main><p>\(articleBody)</p></main></body>"

        let body = LinkPageExtractor.page(fromHTML: html).body

        #expect(body.contains("본문 문장입니다."))
        #expect(!body.contains("바깥"))
    }

    @Test("nav·header·footer·script·쿠키 안내 form 을 걷어 낸다")
    func stripsChromeBlocks() {
        let html = """
        <body><header>사이트 머리</header><nav>홈 | 뉴스 | 로그인</nav>
        <script>var tracking = 1;</script><style>.a { color: red }</style>
        <p>\(articleBody)</p>
        <form>쿠키 사용에 동의합니다</form><footer>저작권 안내</footer></body>
        """

        let body = LinkPageExtractor.page(fromHTML: html).body

        #expect(body.contains("본문 문장입니다."))
        for chrome in ["사이트 머리", "로그인", "tracking", "color", "쿠키", "저작권"] {
            #expect(!body.contains(chrome))
        }
    }

    @Test("페이지 전체를 form 으로 감싸도 본문이 사라지지 않는다")
    func keepsBodyWrappedInForm() {
        let html = "<body><form id='aspnetForm'><p>\(articleBody)</p></form></body>"

        let body = LinkPageExtractor.page(fromHTML: html).body

        #expect(body.contains("본문 문장입니다."))
    }

    @Test("og:description 을 meta description 보다 먼저 쓰고, 엔터티를 푼다")
    func extractsDescriptionMeta() {
        let html = """
        <head>
        <meta name="description" content="일반 설명">
        <meta content='Swift &amp; 동시성 정리' property="og:description">
        <meta property="og:title" content="OG 제목">
        </head>
        """

        let page = LinkPageExtractor.page(fromHTML: html)

        #expect(page.summaryDescription == "Swift & 동시성 정리")
        #expect(page.title == "OG 제목")
    }

    @Test("og:description 이 없으면 meta description 을 쓴다")
    func fallsBackToMetaDescription() {
        let page = LinkPageExtractor.page(fromHTML: "<meta name='description' content='설명'>")

        #expect(page.summaryDescription == "설명")
    }

    @Test("meta charset 이 EUC-KR 이면 한글을 풀어 낸다")
    func decodesEUCKRFromMetaCharset() throws {
        let html = "<html><head><meta charset=\"euc-kr\"></head><body>한글 본문</body></html>"
        let eucKR = String.Encoding(rawValue: CFStringConvertEncodingToNSStringEncoding(
            CFStringEncoding(CFStringEncodings.EUC_KR.rawValue)
        ))
        let data = try #require(html.data(using: eucKR))
        #expect(String(data: data, encoding: .utf8) == nil)

        let decoded = LinkPageExtractor.decode(data, textEncodingName: nil)

        #expect(decoded?.contains("한글 본문") == true)
    }

    @Test("응답 헤더 인코딩을 문서 선언보다 먼저 쓴다")
    func prefersResponseEncoding() throws {
        let html = "<meta charset=\"utf-8\"><body>한글 본문</body>"
        let eucKR = try #require(LinkPageExtractor.stringEncoding(ianaName: "euc-kr"))
        let data = try #require(html.data(using: eucKR))

        let decoded = LinkPageExtractor.decode(data, textEncodingName: "euc-kr")

        #expect(decoded?.contains("한글 본문") == true)
    }

    @Test(
        "네이버 블로그는 모바일 주소로 받는다",
        arguments: [
            ("https://blog.naver.com/galpi/223456789",
             "https://m.blog.naver.com/galpi/223456789"),
            ("https://blog.naver.com/PostView.naver?blogId=galpi&logNo=223456789",
             "https://m.blog.naver.com/PostView.naver?blogId=galpi&logNo=223456789"),
        ]
    )
    func rewritesNaverBlog(original: String, expected: String) throws {
        let url = try #require(URL(string: original))

        #expect(LinkPageExtractor.fetchURL(for: url).absoluteString == expected)
    }

    @Test("네이버 블로그가 아니면 주소를 그대로 둔다")
    func keepsOtherHosts() throws {
        let url = try #require(URL(string: "https://m.blog.naver.com/galpi/1"))
        let other = try #require(URL(string: "https://naver.com/blog.naver.com"))

        #expect(LinkPageExtractor.fetchURL(for: url) == url)
        #expect(LinkPageExtractor.fetchURL(for: other) == other)
    }
}

@Suite("요약 근거 판정")
struct LinkSummaryInputTests {

    @Test("본문도 설명도 없으면 요약하지 않는다 — 제목만 보고 지어내지 않는다")
    func rejectsWhenNothingToSummarize() {
        let page = LinkPageContent(title: "제목만 있음", body: "로그인이 필요합니다")

        #expect(LinkPageExtractor.usableInput(page) == nil)
    }

    @Test("본문이 짧아도 설명이 있으면 설명만 근거로 쓴다")
    func keepsDescriptionWithoutBody() throws {
        let page = LinkPageContent(summaryDescription: "설명 메타", body: "짧은 조각")

        let input = try #require(LinkPageExtractor.usableInput(page))

        #expect(input.body.isEmpty)
        #expect(input.summaryDescription == "설명 메타")
    }

    @Test("기준 길이 이상의 본문은 그대로 쓴다")
    func keepsLongBody() throws {
        let page = LinkPageContent(body: articleBody)

        let input = try #require(LinkPageExtractor.usableInput(page))

        #expect(input.body == page.body)
    }
}
