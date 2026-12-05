//
//  LinkSearchMatch.swift
//  GalpiKit
//
//  Created by euijjang97 on 12/4/26.
//

import Foundation

public extension Link {

    /// 검색어가 링크의 어디에든 걸리는지. 대소문자는 가리지 않는다.
    ///
    /// 검색 탭과 Spotlight·단축어 질의(`LinkEntityQuery`)가 **같은 규칙**을 봐야 해서
    /// 화면 쪽 자유 함수였던 판정을 도메인으로 끌어올렸다.
    func matches(keyword: String) -> Bool {
        title.localizedCaseInsensitiveContains(keyword)
            || urlString.localizedCaseInsensitiveContains(keyword)
            || memo?.localizedCaseInsensitiveContains(keyword) == true
            || summary?.localizedCaseInsensitiveContains(keyword) == true
            || (tags ?? []).contains { $0.name.localizedCaseInsensitiveContains(keyword) }
    }
}
