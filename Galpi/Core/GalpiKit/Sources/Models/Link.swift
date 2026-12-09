//
//  Link.swift
//  GalpiKit
//
//  Created by euijjang97 on 9/1/26.
//

import Foundation
import SwiftData

/// 사용자가 꽂아둔 링크 한 건.
///
/// CloudKit 미러링 제약 때문에 **모든 저장 프로퍼티는 기본값이 있거나 옵셔널**이어야 하고,
/// `@Attribute(.unique)` 는 쓸 수 없다. 중복 URL 은 저장 시점에
/// `LinkRepository.link(matching:)` 로 직접 막는다.
@Model
public final class Link {

    // MARK: - Property

    public var id: UUID = UUID()

    /// 정규화된 원본 URL 문자열. 중복 판정의 기준값이다.
    public var urlString: String = ""

    /// 메타데이터를 아직 못 받았으면 빈 문자열 — 이때 화면은 호스트명을 대신 보여준다.
    public var title: String = ""

    /// 이 링크가 무슨 내용인지 2~3문장. AI 가 만들거나 사용자가 직접 쓴다. 없으면 nil.
    public var summary: String?

    /// 요약을 사용자가 쓰거나 고쳤는지. `true` 면 AI 가 다시 덮어쓰지 않는다.
    ///
    /// 사용자가 요약을 지웠을 때도 `true` 로 남겨 둔다 — 백필이 지운 요약을 되살리지 않게 한다.
    /// 다시 AI 로 만들기는 사용자가 직접 고를 때만(`EditLinkSummaryUseCase.regenerate`).
    public var isSummaryWrittenByUser: Bool = false

    /// 예상 읽기 시간(분). 아직 못 쟀으면 `nil`, 원문은 받았지만 본문이 없어 잴 수 없었으면
    /// `ReadingTime.unmeasurable` — 포그라운드 백필이 같은 링크를 매번 다시 받지 않게 남겨 둔다.
    /// 화면·필터·알림은 `estimatedReadingMinutes` 만 본다.
    public var readingMinutes: Int?

    /// 이 링크만 따로 "나중에 알림"을 예약한 시각. 없으면 `nil`.
    /// 알림 하나가 이 값과 짝이며, 읽음·삭제·취소 때 함께 비운다(`LinkReminderUseCase`).
    public var remindAt: Date?

    /// 다운샘플된 썸네일. 원본 이미지는 저장하지 않는다(CloudKit 용량).
    @Attribute(.externalStorage)
    public var thumbnailData: Data?

    /// `SourceApp.rawValue`. SwiftData 는 enum 을 그대로 술어에 못 쓰므로 String 으로 저장한다.
    public var sourceAppRawValue: String = SourceApp.web.rawValue

    public var memo: String?

    public var createdAt: Date = Date.now

    public var viewCount: Int = 0

    /// `nil` 이면 아직 한 번도 열지 않은 링크(= 미열람).
    public var lastViewedAt: Date?

    public var isFavorite: Bool = false

    public var isArchived: Bool = false

    /// 목록 맨 위에 붙잡아 두는 갈피. 즐겨찾기(`isFavorite`)는 보관함 스마트 리스트라
    /// 의미가 달라 플래그를 따로 둔다.
    public var isPinned: Bool = false

    /// `nil` 이면 "미분류"(폴더 미지정) 이다 — 미분류는 별도 레코드가 아니다.
    public var folder: Folder?

    @Relationship(inverse: \Tag.links)
    public var tags: [Tag]?

    // MARK: - Function

    public init(
        id: UUID = UUID(),
        urlString: String,
        title: String = "",
        summary: String? = nil,
        isSummaryWrittenByUser: Bool = false,
        readingMinutes: Int? = nil,
        remindAt: Date? = nil,
        thumbnailData: Data? = nil,
        sourceApp: SourceApp = .web,
        memo: String? = nil,
        createdAt: Date = .now,
        viewCount: Int = 0,
        lastViewedAt: Date? = nil,
        isFavorite: Bool = false,
        isArchived: Bool = false,
        isPinned: Bool = false,
        folder: Folder? = nil,
        tags: [Tag]? = nil
    ) {
        self.id = id
        self.urlString = urlString
        self.title = title
        self.summary = summary
        self.isSummaryWrittenByUser = isSummaryWrittenByUser
        self.readingMinutes = readingMinutes
        self.remindAt = remindAt
        self.thumbnailData = thumbnailData
        self.sourceAppRawValue = sourceApp.rawValue
        self.memo = memo
        self.createdAt = createdAt
        self.viewCount = viewCount
        self.lastViewedAt = lastViewedAt
        self.isFavorite = isFavorite
        self.isArchived = isArchived
        self.isPinned = isPinned
        self.folder = folder
        self.tags = tags
    }

    public var sourceApp: SourceApp {
        get { SourceApp(rawValue: sourceAppRawValue) ?? .web }
        set { sourceAppRawValue = newValue.rawValue }
    }

    public var isUnread: Bool { lastViewedAt == nil }

    public var url: URL? { URL(string: urlString) }

    /// 보여 줄 수 있는 읽기 시간(분). 못 쟀거나 잴 수 없었으면 `nil`.
    public var estimatedReadingMinutes: Int? {
        guard let readingMinutes, readingMinutes > ReadingTime.unmeasurable else { return nil }
        return readingMinutes
    }

    /// 제목이 비어 있을 때 셀에 대신 띄울 표시 문자열.
    public var displayTitle: String {
        title.isEmpty ? (url?.host() ?? urlString) : title
    }
}
