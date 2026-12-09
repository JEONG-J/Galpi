//
//  ReadingTime.swift
//  GalpiKit
//
//  Created by euijjang97 on 12/9/26.
//

import Foundation

/// 본문 글자 수로 재는 예상 읽기 시간과, 남는 시간에 맞춰 고르는 '안 읽은 갈피'.
public enum ReadingTime {

    // MARK: - Property

    /// 분당 읽는 글자 수(공백 포함). 한국어 성인 묵독은 분당 500~600자 안팎이라 느린 쪽을 쓴다 —
    /// "5분이면 읽어요"가 실제보다 짧게 나오면 약속을 어기게 된다.
    public static let charactersPerMinute = 500

    /// 원문은 받았지만 본문이 없어 잴 수 없었다는 표시(`Link.readingMinutes`). 화면에는 안 나온다.
    public static let unmeasurable = 0

    /// 홈 '아직 안 읽은 갈피'의 시간 칩 — "N분 안에 읽기".
    public static let budgets = [3, 5, 10]

    // MARK: - Function

    /// 글자 수 → 분. 0.5분 이상은 올리고 미만은 버리며(반올림), 최소 1분이다.
    ///
    /// `LinkPageExtractor.minimumBodyLength` 보다 짧으면 메뉴 조각·안내 문구일 확률이 높아
    /// 본문으로 치지 않고 `nil` 을 돌려준다.
    public static func minutes(characterCount: Int) -> Int? {
        guard characterCount >= LinkPageExtractor.minimumBodyLength else { return nil }
        let exact = Double(characterCount) / Double(charactersPerMinute)
        return max(1, Int(exact.rounded(.toNearestOrAwayFromZero)))
    }

    /// 페이지 본문으로 잰 읽기 시간. 본문을 못 뽑았으면 `nil`.
    public static func minutes(for page: LinkPageContent) -> Int? {
        minutes(characterCount: page.body.count)
    }

    /// 안 읽은 갈피 중 `budget` 분 안에 읽을 수 있는 것만 — 순서는 그대로 둔다.
    /// 읽기 시간을 모르는 갈피는 빠진다.
    public static func unreadLinks(_ links: [Link], readableWithin budget: Int) -> [Link] {
        links.filter { link in
            guard link.isUnread, let minutes = link.estimatedReadingMinutes else { return false }
            return minutes <= budget
        }
    }
}
