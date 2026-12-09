//
//  OpenUnreadIntent.swift
//  GalpiKit
//
//  Created by euijjang97 on 12/9/26.
//

import AppIntents
import Foundation

/// "안 읽은 갈피"로 앱을 연다 — 리마인드 알림 탭과 같은 목적지(`galpi://unread`).
public struct OpenUnreadIntent: AppIntent {

    // MARK: - Property

    public static let title: LocalizedStringResource = "안 읽은 갈피 열기"
    public static let description = IntentDescription("아직 읽지 않은 갈피 목록을 앱에서 엽니다.")

    // MARK: - Function

    public init() {}

    public func perform() async throws -> some IntentResult & OpensIntent {
        .result(opensIntent: OpenURLIntent(GalpiDeepLink.unread.url))
    }
}
