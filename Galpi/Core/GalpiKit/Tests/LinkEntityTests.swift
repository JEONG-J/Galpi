//
//  LinkEntityTests.swift
//  GalpiKitTests
//
//  Created by euijjang97 on 12/4/26.
//

import CoreSpotlight
import Foundation
import Testing

@testable import GalpiKit

@MainActor
private func sampleLink(
    title: String = "",
    urlString: String = "https://developer.apple.com/wwdc",
    summary: String? = nil,
    memo: String? = nil,
    tagNames: [String] = [],
    folderName: String? = nil,
    createdAt: Date = .now
) -> Link {
    Link(
        urlString: urlString,
        title: title,
        summary: summary,
        memo: memo,
        createdAt: createdAt,
        folder: folderName.map { Folder(name: $0) },
        tags: tagNames.isEmpty ? nil : tagNames.map { Tag(name: $0) }
    )
}

// MARK: - 엔티티 매핑

@Suite("LinkEntity 매핑")
@MainActor
struct LinkEntityMappingTests {

    @Test("링크의 값을 그대로 옮긴다")
    func copiesStoredValues() {
        let created = Date(timeIntervalSince1970: 1_700_000_000)
        let link = sampleLink(
            title: "WWDC 정리",
            summary: "온디바이스 요약",
            memo: "주말에 읽기",
            tagNames: ["SwiftUI", "WWDC"],
            folderName: "개발",
            createdAt: created
        )

        let entity = LinkEntity(link)

        #expect(entity.id == link.id)
        #expect(entity.title == "WWDC 정리")
        #expect(entity.urlString == "https://developer.apple.com/wwdc")
        #expect(entity.createdAt == created)
        #expect(entity.summary == "온디바이스 요약")
        #expect(entity.memo == "주말에 읽기")
        #expect(entity.tagNames == ["swiftui", "wwdc"])
        #expect(entity.folderName == "개발")
        #expect(entity.host == "developer.apple.com")
    }

    @Test("제목이 비어 있으면 호스트를 들고 온다 — 셀 표시 규칙과 같다")
    func fallsBackToHostWhenTitleIsEmpty() {
        let entity = LinkEntity(sampleLink(urlString: "https://blog.naver.com/someone/1"))

        #expect(entity.title.isEmpty)
        #expect(entity.host == "blog.naver.com")
    }

    @Test("폴더가 없으면 folderName 은 nil 이다")
    func unfiledLinkHasNoFolderName() {
        #expect(LinkEntity(sampleLink()).folderName == nil)
    }
}

// MARK: - 색인 속성

@Suite("LinkEntity 색인 속성")
@MainActor
struct LinkEntityAttributeSetTests {

    @Test("요약·태그·날짜·폴더가 색인 속성에 실린다")
    func fillsSearchableAttributes() {
        let created = Date(timeIntervalSince1970: 1_700_000_000)
        let entity = LinkEntity(
            sampleLink(
                title: "WWDC 정리",
                summary: "온디바이스 요약",
                tagNames: ["SwiftUI"],
                folderName: "개발",
                createdAt: created
            )
        )

        let set = entity.attributeSet

        #expect(set.contentURL == URL(string: "https://developer.apple.com/wwdc"))
        #expect(set.contentDescription == "온디바이스 요약")
        #expect(set.keywords == ["swiftui"])
        #expect(set.contentCreationDate == created)
        #expect(set.containerDisplayName == "개발")
        // 폴더명을 `domainIdentifier` 에 덮어쓰면 `deleteAppEntities(ofType:)` 의 기준이
        // 흔들려 '모든 데이터 삭제' 뒤에도 색인에 남는 항목이 생긴다.
        #expect(set.domainIdentifier != "개발")
    }

    @Test("요약이 없으면 메모가 본문 자리를 메운다")
    func fallsBackToMemoForContentDescription() {
        let entity = LinkEntity(sampleLink(memo: "주말에 읽기"))

        #expect(entity.attributeSet.contentDescription == "주말에 읽기")
    }

    @Test("썸네일은 v1 에서 색인하지 않는다 — 외부 저장 파일을 전량 재색인에 끌고 오지 않는다")
    func doesNotIndexThumbnail() {
        let link = sampleLink()
        link.thumbnailData = Data([0x01, 0x02])

        #expect(LinkEntity(link).attributeSet.thumbnailData == nil)
    }
}

// MARK: - 검색어 판정

@Suite("Link.matches(keyword:)")
@MainActor
struct LinkKeywordMatchTests {

    @Test("제목·주소·메모·요약·태그 어디든 걸리면 참이다")
    func matchesAnyField() {
        #expect(sampleLink(title: "WWDC 정리").matches(keyword: "wwdc"))
        #expect(sampleLink(urlString: "https://Apple.com").matches(keyword: "apple"))
        #expect(sampleLink(memo: "Later 읽기").matches(keyword: "later"))
        #expect(sampleLink(summary: "Observation 매크로").matches(keyword: "observation"))
        #expect(sampleLink(tagNames: ["SwiftUI"]).matches(keyword: "swiftui"))
    }

    @Test("어디에도 없으면 안 걸린다")
    func doesNotMatchAbsentKeyword() {
        #expect(!sampleLink(title: "갈피", tagNames: ["독서"]).matches(keyword: "swift"))
    }
}
