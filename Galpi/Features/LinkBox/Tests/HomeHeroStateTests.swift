//
//  HomeHeroStateTests.swift
//  LinkBoxPresentationTests
//
//  Created by euijjang97 on 12/5/26.
//

import Testing

@testable import LinkBoxPresentation

@Suite("홈 히어로 상태")
struct HomeHeroStateTests {

    @Test(
        "미열람이 있으면 저장 여부와 상관없이 돌아온 갈피, 없으면 저장 여부로 가른다",
        arguments: [
            (false, 0, HomeHeroState.empty),
            (true, 0, HomeHeroState.caughtUp),
            (true, 3, HomeHeroState.returning(count: 3)),
            // 보관(archive)된 갈피만 남아 '최근 저장'이 비어도 미열람이 있으면 숫자를 세운다.
            (false, 2, HomeHeroState.returning(count: 2)),
        ]
    )
    func resolvesState(hasSavedLinks: Bool, unreadCount: Int, expected: HomeHeroState) {
        #expect(HomeHeroState(hasSavedLinks: hasSavedLinks, unreadCount: unreadCount) == expected)
    }
}
