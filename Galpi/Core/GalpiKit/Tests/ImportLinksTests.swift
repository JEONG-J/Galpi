//
//  ImportLinksTests.swift
//  GalpiKitTests
//
//  Created by euijjang97 on 12/9/26.
//

import Foundation
import Testing

@testable import GalpiKit

@Suite("북마크 HTML 파서")
struct BookmarkHTMLParserTests {

    @Test("중첩 폴더는 가장 안쪽 이름, 폴더 밖은 nil")
    func nestedFolders() {
        let html = """
        <DL><p>
        <DT><A HREF="https://root.test/">밖</A>
        <DT><H3>바깥</H3>
        <DL><p>
          <DT><A HREF="https://outer.test/">바깥 링크</A>
          <DT><H3>안쪽</H3>
          <DL><p><DT><A HREF="https://inner.test/">안쪽 링크</A></DL><p>
          <DT><A HREF="https://outer2.test/">다시 바깥</A>
        </DL><p>
        </DL>
        """
        let names = BookmarkHTMLParser.parse(html).bookmarks.map(\.folderName)
        #expect(names == [nil, "바깥", "안쪽", "바깥"])
    }

    @Test("http 가 아닌 주소는 제외하고 개수를 센다")
    func skipsNonHTTP() {
        let html = """
        <A HREF="javascript:void(0)">a</A><A HREF="place:x">b</A><A HREF="">c</A>
        <A HREF="file:///x">d</A><A HREF="https://ok.test">e</A>
        """
        let result = BookmarkHTMLParser.parse(html)
        #expect(result.bookmarks.count == 1)
        #expect(result.skippedCount == 4)
    }

    @Test("엔티티와 안쪽 태그를 정리한다")
    func decodesEntities() {
        let html = #"<A HREF="https://a.test/?x=1&amp;y=2">  A &amp; B &lt;&#39;&#x41;&quot; <b>굵게</b> </A>"#
        let bookmark = BookmarkHTMLParser.parse(html).bookmarks[0]
        #expect(bookmark.url == "https://a.test/?x=1&y=2")
        #expect(bookmark.title == "A & B <'A\" 굵게")
    }

    @Test("ADD_DATE 는 초·밀리초·없음을 구분한다")
    func addDate() {
        let html = """
        <A HREF="https://a.test" ADD_DATE="1700000000">a</A>
        <A HREF="https://b.test" ADD_DATE="1700000000000">b</A>
        <A HREF="https://c.test">c</A>
        <A HREF="https://d.test" ADD_DATE="0">d</A>
        """
        let dates = BookmarkHTMLParser.parse(html).bookmarks.map(\.addedAt)
        let expected = Date(timeIntervalSince1970: 1_700_000_000)
        #expect(dates == [expected, expected, nil, nil])
    }

    @Test("속성 순서·대소문자·작은따옴표를 가리지 않는다")
    func attributeVariants() {
        let html = "<a add_date='1700000000' Href='https://a.test/p'>제목</a>"
        let bookmark = BookmarkHTMLParser.parse(html).bookmarks[0]
        #expect(bookmark.url == "https://a.test/p")
        #expect(bookmark.addedAt != nil)
    }

    @Test("빈 문자열과 깨진 HTML 은 빈 결과")
    func brokenInput() {
        #expect(BookmarkHTMLParser.parse("").bookmarks.isEmpty)
        #expect(BookmarkHTMLParser.parse("<DL><A HREF=<<>").bookmarks.isEmpty)
        #expect(BookmarkHTMLParser.parse("그냥 글").skippedCount == 0)
    }
}

@MainActor
private func makeUseCases() throws -> GalpiUseCases {
    let suiteName = "galpi.tests.\(UUID().uuidString)"
    let defaults = UserDefaults(suiteName: suiteName)!
    defaults.removePersistentDomain(forName: suiteName)
    return GalpiUseCases(
        repository: SwiftDataLinkRepository(container: try GalpiModelContainer.makeInMemory()),
        settings: GalpiSettings(defaults: defaults)
    )
}

@Suite("링크 가져오기 UseCase")
@MainActor
struct ImportLinksUseCaseTests {

    @Test("새 링크를 미열람으로 넣고 ADD_DATE 를 createdAt 으로 쓴다")
    func addsUnreadWithDate() async throws {
        let useCases = try makeUseCases()
        let html = #"<A HREF="https://a.test/x" ADD_DATE="1700000000">제목</A>"#
        let result = try await useCases.importLinks.execute(html: html)

        #expect(result == ImportLinksResult(added: 1, duplicated: 0, invalid: 0))
        let link = try #require(try useCases.repository.link(urlString: "https://a.test/x"))
        #expect(link.title == "제목")
        #expect(link.lastViewedAt == nil)
        #expect(link.createdAt == Date(timeIntervalSince1970: 1_700_000_000))
    }

    @Test("보관함·파일 안 중복과 정규화 중복을 건너뛴다")
    func skipsDuplicates() async throws {
        let useCases = try makeUseCases()
        _ = try useCases.saveLink.execute(
            urlString: "https://a.test/x", folderID: nil, tagNames: [], memo: nil
        )
        let html = """
        <A HREF="https://www.a.test/x?utm_source=z">보관함과 중복</A>
        <A HREF="https://b.test/">새로움</A>
        <A HREF="https://b.test">파일 안 중복</A>
        <A HREF="javascript:void(0)">무효</A>
        """
        let result = try await useCases.importLinks.execute(html: html)
        #expect(result == ImportLinksResult(added: 1, duplicated: 2, invalid: 1))
    }

    @Test("대소문자·공백만 다른 폴더는 재사용하고 없으면 만든다")
    func reusesFolders() async throws {
        let useCases = try makeUseCases()
        _ = try useCases.manageFolder.create(name: "Dev Notes", color: .blue, iconName: "folder")
        let html = """
        <DL><DT><H3>  dev   notes </H3><DL>
        <DT><A HREF="https://a.test">a</A></DL>
        <DT><H3>새 폴더</H3><DL><DT><A HREF="https://b.test">b</A></DL></DL>
        """
        _ = try await useCases.importLinks.execute(html: html)

        let folders = try useCases.repository.folders()
        #expect(folders.count == 2)
        let linkA = try #require(try useCases.repository.link(urlString: "https://a.test"))
        #expect(linkA.folder?.name == "Dev Notes")
        let linkB = try #require(try useCases.repository.link(urlString: "https://b.test"))
        #expect(linkB.folder?.name == "새 폴더")
    }
}
