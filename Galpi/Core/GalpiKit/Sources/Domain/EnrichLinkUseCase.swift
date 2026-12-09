//
//  EnrichLinkUseCase.swift
//  GalpiKit
//
//  Created by euijjang97 on 9/1/26.
//

import Foundation

/// 저장 직후 링크를 채워 넣는다 — 제목·썸네일·읽기 시간(항상), AI 요약·태그(설정이 켜져 있을 때).
///
/// 저장 흐름은 이걸 기다리지 않는다(설계 §7-①: 3초·2탭). 저장이 끝난 뒤 백그라운드로 돌리고,
/// 값이 들어오면 화면이 알아서 갱신된다.
@MainActor
public protocol EnrichLinkUseCase {
    func execute(linkID: UUID, includeSummary: Bool) async
}

@MainActor
public struct DefaultEnrichLinkUseCase: EnrichLinkUseCase {

    // MARK: - Property

    private let repository: any LinkRepository
    private let metadataService: any LinkMetadataService
    private let summaryService: any LinkSummaryService
    private let pageFetcher: any LinkPageFetcher

    // MARK: - Function

    public init(
        repository: any LinkRepository,
        metadataService: any LinkMetadataService,
        summaryService: any LinkSummaryService,
        pageFetcher: any LinkPageFetcher = DefaultLinkPageFetcher()
    ) {
        self.repository = repository
        self.metadataService = metadataService
        self.summaryService = summaryService
        self.pageFetcher = pageFetcher
    }

    public func execute(linkID: UUID, includeSummary: Bool) async {
        guard let link = try? repository.link(id: linkID), let url = link.url else { return }

        // 제목·썸네일이 이미 다 있으면 받아올 게 없다 — 저장 시트가 채워 둔 경우거나 지난
        // enrich 가 끝낸 경우다. 안 걸러내면 저장 한 번에 원문을 두 번 받는다.
        if link.title.isEmpty || link.thumbnailData == nil,
           let metadata = try? await metadataService.fetch(for: url) {
            // 사용자가 그 사이 제목을 고쳤을 수 있으니 비어 있을 때만 채운다.
            if link.title.isEmpty, let title = metadata.title { link.title = title }
            if link.thumbnailData == nil { link.thumbnailData = metadata.thumbnailData }
            try? repository.save()
        }

        // 읽기 시간과 요약은 같은 원문을 본다 — 한 번 받은 페이지를 요약에도 넘긴다.
        // 본문 텍스트는 저장하지 않는다. 길이만 재고 버린다.
        var page: LinkPageContent?
        if link.readingMinutes == nil {
            page = await pageFetcher.page(of: url)
            // 못 받았으면 `nil` 로 두어 다음 백필이 다시 받는다. 받았는데 본문이 없으면
            // 잴 수 없다고 남겨 매번 다시 받지 않게 한다.
            if let page, link.readingMinutes == nil {
                link.readingMinutes = ReadingTime.minutes(for: page) ?? ReadingTime.unmeasurable
                try? repository.save()
            }
        }

        // 사용자가 쓰거나 지운 요약은 AI 가 덮어쓰지 않는다.
        guard includeSummary, link.summary == nil, !link.isSummaryWrittenByUser else { return }

        guard let generated = await summaryService.summarize(
            url: url, title: link.title, page: page
        ) else { return }

        // 요약을 받는 동안 사용자가 직접 썼을 수 있다 — 기다린 뒤 한 번 더 본다.
        guard link.summary == nil, !link.isSummaryWrittenByUser else { return }
        applyGeneratedSummary(generated, to: link, repository: repository)
        try? repository.save()
    }
}

/// AI 요약을 링크에 얹는다 — 요약은 AI 것으로 표시하고, 추천 태그는 없는 것만 더한다.
///
/// 저장 직후 보강(`DefaultEnrichLinkUseCase`)과 상세의 다시 요약(`DefaultEditLinkSummaryUseCase`)이
/// 같이 쓴다. 저장(`save()`)은 호출부가 한다.
@MainActor
func applyGeneratedSummary(
    _ generated: LinkSummary,
    to link: Link,
    repository: any LinkRepository
) {
    link.summary = generated.summary
    link.isSummaryWrittenByUser = false

    let existing = Set((link.tags ?? []).map(\.name))
    let added = generated.tagNames
        .filter { !existing.contains($0) }
        .compactMap { try? repository.tag(named: $0) }
    if !added.isEmpty { link.tags = (link.tags ?? []) + added }
}
