//
//  ImportMessageTests.swift
//  SettingsPresentationTests
//
//  Created by euijjang97 on 12/9/26.
//

import GalpiKit
import Testing

@testable import SettingsPresentation

@MainActor
@Suite("링크 가져오기 결과 문구")
struct ImportMessageTests {

    @Test("0인 항목은 생략한다")
    func omitsZeroParts() {
        let result = ImportLinksResult(added: 3, duplicated: 0, invalid: 2)
        #expect(ProfileViewModel.message(for: result) == "3개를 가져왔어요 · 가져올 수 없는 2개")
    }

    @Test("모두 0이면 찾지 못했다고 알린다")
    func emptyResult() {
        let result = ImportLinksResult(added: 0, duplicated: 0, invalid: 0)
        #expect(ProfileViewModel.message(for: result) == "가져올 링크를 찾지 못했어요")
    }
}
