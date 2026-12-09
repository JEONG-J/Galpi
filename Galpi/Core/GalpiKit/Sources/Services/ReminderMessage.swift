//
//  ReminderMessage.swift
//  GalpiKit
//
//  Created by euijjang97 on 12/9/26.
//

import Foundation

/// 미열람 리마인드 알림의 문구와 탭했을 때 갈 곳.
///
/// 예약(`ReminderScheduler`)과 떼어 둔 순수 값이다 — 문구 규칙은 알림 센터 없이 테스트한다.
public struct ReminderMessage: Equatable, Sendable {

    // MARK: - Property

    public let title: String
    public let body: String
    public let deepLink: GalpiDeepLink

    // MARK: - Function

    public init(title: String, body: String, deepLink: GalpiDeepLink) {
        self.title = title
        self.body = body
        self.deepLink = deepLink
    }

    /// 안 읽은 갈피로 문구를 고른다. 안 읽은 갈피가 없으면 `nil` — 알림을 잡지 않는다.
    ///
    /// 읽기 시간을 아는 갈피가 있으면 그중 **가장 오래된 것** 하나를 "N분이면 읽어요"로 권하고
    /// 그 갈피 상세로 연다. 잊기 전에 꺼내 본다는 목적에 맞춰 홈 캐러셀과 같은 기준이다.
    /// 하나도 모르면 예전 문구("안 읽은 갈피 N개")로 미열람 목록을 연다.
    public init?(unreadLinks: [Link]) {
        let unread = unreadLinks.filter(\.isUnread)
        guard !unread.isEmpty else { return nil }

        let suggested = unread
            .filter { $0.estimatedReadingMinutes != nil }
            .min { ($0.createdAt, $0.id.uuidString) < ($1.createdAt, $1.id.uuidString) }

        if let suggested, let minutes = suggested.estimatedReadingMinutes {
            self.init(
                title: "잠깐 시간 있으세요?",
                body: "\(minutes)분이면 읽어요 — \(suggested.displayTitle)",
                deepLink: .link(suggested.id)
            )
        } else {
            self.init(
                title: "아직 안 읽은 갈피 \(unread.count)개",
                body: "잊기 전에 하나만 꺼내 볼까요?",
                deepLink: .unread
            )
        }
    }
}

extension ReminderMessage {

    /// 링크별 "나중에 알림" 문구 — 갈피 제목과, 읽기 시간을 알면 "약 N분". 탭하면 그 갈피 상세로 연다.
    public init(remindingAbout link: Link) {
        let body = link.estimatedReadingMinutes
            .map { "\(link.displayTitle) · 약 \($0)분" } ?? link.displayTitle
        self.init(title: "다시 볼 시간이에요", body: body, deepLink: .link(link.id))
    }
}
