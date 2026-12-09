//
//  OpenLinkIntent.swift
//  GalpiKit
//
//  Created by euijjang97 on 12/9/26.
//

import AppIntents
import Foundation

/// 단축어·시리에서 고른 갈피를 앱의 상세 화면으로 연다.
///
/// 앱을 여는 일과 화면 이동을 `OpenURLIntent` 한 번에 맡긴다 — 이동은 `RootView.onOpenURL` →
/// `GalpiDeepLink` 가 이미 하는 일이라 인텐트 전용 라우팅·전역 상태가 필요 없다.
public struct OpenLinkIntent: AppIntent {

    // MARK: - Property

    public static let title: LocalizedStringResource = "갈피 열기"
    public static let description = IntentDescription("저장해 둔 갈피를 앱에서 엽니다.")

    @Parameter(title: "갈피") public var link: LinkEntity

    public static var parameterSummary: some ParameterSummary {
        Summary("\(\.$link) 열기")
    }

    // MARK: - Function

    public init() {}

    public init(link: LinkEntity) {
        self.link = link
    }

    public func perform() async throws -> some IntentResult & OpensIntent {
        .result(opensIntent: OpenURLIntent(Self.deepLink(for: link).url))
    }

    /// 열 목적지. 앱이 받는 형식은 `GalpiDeepLink` 한 곳에서만 만든다.
    static func deepLink(for entity: LinkEntity) -> GalpiDeepLink {
        .link(entity.id)
    }
}
