//
//  LinkPageFetcher.swift
//  GalpiKit
//
//  Created by euijjang97 on 12/9/26.
//

import Foundation
import os

/// 원문 HTML 을 받아 설명 메타·본문 평문을 뽑는다(`LinkPageExtractor`).
///
/// 저장 직후 보강이 읽기 시간과 요약에 같은 원문을 쓰도록 한 번만 받는 자리다.
public protocol LinkPageFetcher: Sendable {
    /// 못 받거나 못 풀면 `nil`.
    func page(of url: URL) async -> LinkPageContent?
}

public struct DefaultLinkPageFetcher: LinkPageFetcher {

    // MARK: - Property

    private let session: URLSession

    private static let logger = Logger(subsystem: "com.app.galpi", category: "page")

    // MARK: - Function

    public init(session: URLSession = .shared) {
        self.session = session
    }

    public func page(of url: URL) async -> LinkPageContent? {
        let fetchURL = LinkPageExtractor.fetchURL(for: url)
        guard let (data, response) = try? await session.data(from: fetchURL) else {
            Self.logger.notice("원문 받기 실패")
            return nil
        }
        guard let html = LinkPageExtractor.decode(
            data, textEncodingName: response.textEncodingName
        ) else {
            Self.logger.notice("원문 디코딩 실패")
            return nil
        }
        return LinkPageExtractor.page(fromHTML: html)
    }
}
