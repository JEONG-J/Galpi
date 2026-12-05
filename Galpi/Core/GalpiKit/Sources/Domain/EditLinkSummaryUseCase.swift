//
//  EditLinkSummaryUseCase.swift
//  GalpiKit
//
//  Created by euijjang97 on 12/5/26.
//

import Foundation

/// 상세 화면에서 요약을 직접 쓰고·고치고·지우고·AI 로 다시 만든다.
@MainActor
public protocol EditLinkSummaryUseCase {
    /// 사용자가 쓴 요약을 저장한다. 공백뿐이면 요약을 지운다.
    ///
    /// 쓰든 지우든 사용자 요약으로 표시한다 — 보강 백필이 지운 요약을 되살리지 않는다.
    func update(linkID: UUID, summary: String?) throws

    /// AI 로 다시 만든다. 사용자 요약도 덮어쓰므로 확인은 화면이 먼저 받는다.
    ///
    /// - Returns: 새 요약을 얹었으면 `true`. 모델을 못 쓰거나 근거가 없어 실패하면 `false` —
    ///   기존 요약은 그대로 둔다.
    func regenerate(linkID: UUID) async -> Bool
}

@MainActor
public struct DefaultEditLinkSummaryUseCase: EditLinkSummaryUseCase {

    // MARK: - Property

    private let repository: any LinkRepository
    private let summaryService: any LinkSummaryService

    // MARK: - Function

    public init(repository: any LinkRepository, summaryService: any LinkSummaryService) {
        self.repository = repository
        self.summaryService = summaryService
    }

    public func update(linkID: UUID, summary: String?) throws {
        guard let link = try repository.link(id: linkID) else { return }
        let trimmed = summary?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
        link.summary = trimmed.isEmpty ? nil : trimmed
        link.isSummaryWrittenByUser = true
        try repository.save()
    }

    public func regenerate(linkID: UUID) async -> Bool {
        guard let link = try? repository.link(id: linkID), let url = link.url,
              let generated = await summaryService.summarize(
                  url: url, title: link.title, page: nil
              ) else { return false }

        applyGeneratedSummary(generated, to: link, repository: repository)
        try? repository.save()
        return true
    }
}
