//
//  GalpiUseCases.swift
//  GalpiKit
//
//  Created by euijjang97 on 9/1/26.
//

import AppIntents
import CoreSpotlight
import Foundation
import SwiftData

/// Presentation 이 의존하는 UseCase 묶음. 구현체 조립은 여기 한 곳에서만 한다.
///
/// 컨테이너 프레임워크를 따로 두지 않는 이유는 주입 지점이 앱 루트 하나뿐이기 때문이다.
/// 화면은 이 타입을 이니셜라이저로 받아 ViewModel 에 그대로 넘긴다.
@MainActor
public final class GalpiUseCases {

    // MARK: - Property

    public let repository: any LinkRepository
    public let settings: GalpiSettings

    /// 화면 계층에 `.modelContainer(_:)` 로 꽂을 컨테이너. repository 를 직접 넣은
    /// 테스트·프리뷰에서는 `nil` 이다. 앱 루트가 이미 열린 묶음을 받아 쓸 때
    /// 같은 컨테이너를 환경에도 꽂으려고 들고 있는다(`GalpiStore` 참고).
    public let container: ModelContainer?

    public let saveLink: any SaveLinkUseCase
    public let recordVisit: any RecordLinkVisitUseCase
    public let fetchUnread: any FetchUnreadLinksUseCase
    public let manageFolder: any ManageFolderUseCase
    public let weeklyReport: any WeeklyReportUseCase
    public let enrichLink: any EnrichLinkUseCase
    public let editSummary: any EditLinkSummaryUseCase
    public let importLinks: any ImportLinksUseCase
    public let spotlightIndex: any SpotlightIndexUseCase
    public let linkReminder: any LinkReminderUseCase

    public let metadataService: any LinkMetadataService
    public let summaryService: any LinkSummaryService
    public let pageFetcher: any LinkPageFetcher
    public let reminderScheduler: ReminderScheduler

    /// 돌고 있는 포그라운드 따라잡기. 재진입이 겹치지 않게 같은 작업을 돌려준다.
    private var catchUpTask: Task<Void, Never>?

    // MARK: - Function

    public init(
        repository: any LinkRepository,
        container: ModelContainer? = nil,
        settings: GalpiSettings? = nil,
        metadataService: any LinkMetadataService = DefaultLinkMetadataService(),
        summaryService: any LinkSummaryService = DefaultLinkSummaryService(),
        pageFetcher: any LinkPageFetcher = DefaultLinkPageFetcher(),
        reminderCenter: (any LinkReminderCenter)? = nil,
        spotlightIndex: (any SpotlightIndexUseCase)? = nil
    ) {
        self.repository = repository
        self.container = container
        let settings = settings ?? GalpiSettings()
        self.settings = settings
        self.metadataService = metadataService
        self.summaryService = summaryService
        self.pageFetcher = pageFetcher

        saveLink = DefaultSaveLinkUseCase(repository: repository)
        let linkReminder = DefaultLinkReminderUseCase(
            repository: repository, center: reminderCenter ?? SystemLinkReminderCenter()
        )
        self.linkReminder = linkReminder
        recordVisit = DefaultRecordLinkVisitUseCase(
            repository: repository, reminders: linkReminder
        )
        fetchUnread = DefaultFetchUnreadLinksUseCase(repository: repository)
        manageFolder = DefaultManageFolderUseCase(repository: repository, settings: settings)
        weeklyReport = DefaultWeeklyReportUseCase(repository: repository)
        enrichLink = DefaultEnrichLinkUseCase(
            repository: repository,
            metadataService: metadataService,
            summaryService: summaryService,
            pageFetcher: pageFetcher
        )
        editSummary = DefaultEditLinkSummaryUseCase(
            repository: repository,
            summaryService: summaryService
        )
        importLinks = DefaultImportLinksUseCase(
            repository: repository,
            manageFolder: manageFolder
        )
        self.spotlightIndex = spotlightIndex
            ?? DefaultSpotlightIndexUseCase(repository: repository, settings: settings)
        reminderScheduler = ReminderScheduler(hour: settings.reminderHour)
    }

    public convenience init(container: ModelContainer) {
        self.init(
            repository: SwiftDataLinkRepository(container: container),
            container: container
        )
    }

    /// 갈피를 지우면서 걸려 있던 "나중에 알림"도 함께 거둔다. 삭제 화면들이 공유한다.
    public func delete(_ links: [Link]) {
        let ids = links.map(\.id)
        for link in links { repository.delete(link) }
        try? repository.save()
        for id in ids { linkReminder.cancelNotification(linkID: id) }
    }

    /// 내 정보의 '모든 데이터 삭제' — 저장소와 환경설정을 첫 실행 상태로 되돌린다.
    ///
    /// 예약된 리마인드를 따로 취소하지 않는 이유는 `refreshReminder()` 가 미열람 0을 보고
    /// 남은 예약을 걷어낸 뒤 아무것도 다시 잡지 않기 때문이다.
    public func eraseAllData(now: Date = .now) async throws {
        try repository.deleteAll()
        await linkReminder.sync(now: now)
        settings.reset(now: now)
        // 저장소를 비웠으니 Spotlight 색인도 함께 비운다 — '모든 데이터 삭제'의 단일 진입점이라
        // 색인 정리 호출부도 여기 한 곳이면 된다.
        try? await CSSearchableIndex.default().deleteAppEntities(ofType: LinkEntity.self)
        await refreshReminder(now: now)
    }

    /// 앱이 백그라운드로 갈 때 다음 리마인드 한 건을 다시 잡는다.
    public func refreshReminder(now: Date = .now) async {
        reminderScheduler.hour = settings.reminderHour
        let unreadLinks = (try? fetchUnread.execute(limit: nil)) ?? []
        _ = await reminderScheduler.reschedule(
            cadence: settings.reminderCadence,
            message: ReminderMessage(unreadLinks: unreadLinks),
            lastNotifiedAt: settings.lastReminderNotifiedAt,
            now: now
        )
    }

    /// 포그라운드 진입 때 못 끝낸 일을 따라잡는다 — Spotlight 전량 재색인과 보강 백필.
    ///
    /// 공유 확장은 `completeRequest` 직후, 인텐트는 `perform()` 반환 직후 프로세스가 멈춰
    /// 제목·요약을 채우는 비동기 작업이 잘린다. 그 뒤처리를 여기서 마무리한다.
    ///
    /// 최소 간격을 두는 이유는 탭 전환·알림 확인으로 잠깐 들어왔다 나가는 흐름마다 전량
    /// 재색인이 돌면 포그라운드 진입이 막히기 때문이다.
    ///
    /// 돌고 있는 따라잡기가 있으면 새로 띄우지 않고 그 작업을 기다린다. 간격 기준 시각도
    /// **시작할 때** 찍는다 — 끝에 찍으면 실행 중에는 간격이 작동하지 않아
    /// `inactive → active` 왕복마다 재색인과 보강이 겹치고, 같은 링크에 enrich 가 두 번
    /// 걸려 같은 URL 의 메타데이터·요약을 두 번 받는다.
    /// (`GalpiUseCases` 는 MainActor 라 아래 검사와 대입 사이에 다른 호출이 끼어들지 않는다.)
    public func catchUpAfterForeground(now: Date = .now) async {
        if let catchUpTask {
            await catchUpTask.value
            return
        }
        if let last = settings.lastIndexedAt,
           now.timeIntervalSince(last) < CatchUp.minimumInterval { return }

        let previousStamp = settings.lastIndexedAt
        settings.lastIndexedAt = now

        let task = Task { @MainActor in
            let didIndex = await spotlightIndex.reindexAll()
            await backfillEnrichment()
            // 재색인이 실패했으면 찍어 둔 시각을 되돌린다 — 다음 진입이 다시 시도해야 한다.
            if !didIndex { settings.lastIndexedAt = previousStamp }
        }
        catchUpTask = task
        await task.value
        catchUpTask = nil
    }

    /// 제목이 비었거나·읽기 시간을 아직 못 쟀거나(항상) 요약이 없는(AI 자동 정리가 켜져 있을 때)
    /// 갈피를 다시 채운다. 사용자가 지운 요약(`isSummaryWrittenByUser`)은 비어 있어도 고르지 않는다.
    ///
    /// `DefaultEnrichLinkUseCase` 가 값이 이미 있으면 받아오지 않아 멱등하다. 한 번에 처리할
    /// 건수에 상한을 두어 포그라운드 진입을 붙잡지 않는다 — 남은 건은 다음 진입이 맡는다.
    ///
    /// 요약 조건을 설정과 묶는 이유: AI 자동 정리가 꺼져 있으면 `enrichLink` 가 요약을
    /// 건너뛰므로, `summary == nil` 만으로 고른 건은 아무것도 채우지 못하고 예산만 쓴다.
    func backfillEnrichment() async {
        let includeSummary = settings.isAIOrganizeEnabled
        let targets = ((try? repository.links(
            matching: .all, includeArchived: false, limit: nil
        )) ?? [])
            .filter {
                $0.title.isEmpty
                    || $0.readingMinutes == nil
                    || (includeSummary && $0.summary == nil && !$0.isSummaryWrittenByUser)
            }
            .prefix(CatchUp.backfillLimit)
            .map(\.id)

        for id in targets {
            await enrichLink.execute(linkID: id, includeSummary: includeSummary)
        }
    }

    /// 포그라운드 따라잡기의 규모 상한 — 두 값이 같은 흐름을 제한하므로 한곳에 둔다.
    private enum CatchUp {
        static let minimumInterval: TimeInterval = 10 * 60
        static let backfillLimit = 20
    }
}

#if DEBUG
public extension GalpiUseCases {

    /// 프리뷰용 — 디스크에 아무것도 남기지 않는 **빈** 스토어. 빈 상태 화면을 그대로 볼 수 있다.
    static func empty() -> GalpiUseCases {
        GalpiUseCases(container: try! GalpiModelContainer.makeInMemory())
    }
}
#endif
