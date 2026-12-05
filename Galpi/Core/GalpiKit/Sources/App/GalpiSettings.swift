//
//  GalpiSettings.swift
//  GalpiKit
//
//  Created by euijjang97 on 9/1/26.
//

import CoreData
import Foundation
import Observation

/// 환경설정 값 저장소.
///
/// 앱·공유 확장·위젯이 같은 값을 읽어야 해서(기본 저장 폴더 등) 표준 `UserDefaults` 가 아니라
/// App Group suite 를 쓴다. suite 를 못 열면(엔타이틀먼트 미설정) 표준 저장소로 떨어진다.
@MainActor
@Observable
public final class GalpiSettings {

    // MARK: - Property

    private let defaults: UserDefaults

    /// 미열람 리마인드 주기(설정 화면 '미열람 리마인더').
    public var reminderCadence: ReminderCadence {
        didSet { defaults.set(reminderCadence.rawValue, forKey: Key.reminderCadence) }
    }

    /// 리마인드 발송 시각(시).
    public var reminderHour: Int {
        didSet { defaults.set(reminderHour, forKey: Key.reminderHour) }
    }

    /// 'AI 자동 정리' — 저장 직후 요약·태그를 자동 생성할지.
    public var isAIOrganizeEnabled: Bool {
        didSet { defaults.set(isAIOrganizeEnabled, forKey: Key.aiOrganize) }
    }

    /// 공유 시트에서 미리 선택되는 폴더. `nil` 이면 미분류.
    public var defaultFolderID: UUID? {
        didSet { defaults.set(defaultFolderID?.uuidString, forKey: Key.defaultFolder) }
    }

    public var lastReminderNotifiedAt: Date? {
        didSet { defaults.set(lastReminderNotifiedAt, forKey: Key.lastReminderNotifiedAt) }
    }

    public var lastSyncedAt: Date? {
        didSet { defaults.set(lastSyncedAt, forKey: Key.lastSyncedAt) }
    }

    /// Spotlight 전량 재색인을 마친 시각. 포그라운드 따라잡기가 너무 자주 돌지 않게 하는 기준.
    public var lastIndexedAt: Date? {
        didSet { defaults.set(lastIndexedAt, forKey: Key.lastIndexedAt) }
    }

    /// 지난 재색인에서 Spotlight 에 올린 갈피 id(`uuidString`).
    ///
    /// 전량 재색인이 "색인 먼저, 삭제는 사라진 id 만" 순서로 돌기 위한 유일한 기준점이다.
    /// 이 목록이 없으면 지금 없는 항목을 골라낼 수 없어 전량 삭제 → 재색인으로 돌아가고,
    /// 그 사이에서 중단되면 Spotlight 가 텅 빈 상태로 남는다.
    public var indexedLinkIDs: [String] {
        didSet { defaults.set(indexedLinkIDs, forKey: Key.indexedLinkIDs) }
    }

    /// `observeCloudKitSync()` 가 등록한 알림 토큰. 두 번 등록하지 않으려고 들고 있는다.
    @ObservationIgnored private var syncObserver: (any NSObjectProtocol)?

    public var nickname: String {
        didSet { defaults.set(nickname, forKey: Key.nickname) }
    }

    /// 검색 화면 '최근 검색' 기록 — 최신순. 변경은 아래 세 함수만 거친다.
    public private(set) var recentSearches: [String] {
        didSet { defaults.set(recentSearches, forKey: Key.recentSearches) }
    }

    /// 첫 실행 온보딩(2화면)을 끝냈거나 건너뛰었는지.
    ///
    /// `reset()` 이 되돌리지 않는 유일한 값이라 `Default` 에 두지 않는다 — 기본값은 `Bool` 의 `false`.
    public var hasCompletedOnboarding: Bool {
        didSet { defaults.set(hasCompletedOnboarding, forKey: Key.hasCompletedOnboarding) }
    }

    /// 프로필의 '갈피와 함께한 지 N일째' 기준일. 첫 실행 때 한 번 박힌다.
    public private(set) var installedAt: Date

    // MARK: - Function

    public init(defaults: UserDefaults? = nil) {
        let store = defaults
            ?? UserDefaults(suiteName: GalpiConstants.appGroupIdentifier)
            ?? .standard
        self.defaults = store

        reminderCadence = (store.string(forKey: Key.reminderCadence))
            .flatMap(ReminderCadence.init(rawValue:)) ?? Default.reminderCadence
        reminderHour = store.object(forKey: Key.reminderHour) as? Int ?? Default.reminderHour
        isAIOrganizeEnabled = store.object(forKey: Key.aiOrganize) as? Bool
            ?? Default.isAIOrganizeEnabled
        defaultFolderID = store.string(forKey: Key.defaultFolder).flatMap(UUID.init(uuidString:))
        lastReminderNotifiedAt = store.object(forKey: Key.lastReminderNotifiedAt) as? Date
        lastSyncedAt = store.object(forKey: Key.lastSyncedAt) as? Date
        lastIndexedAt = store.object(forKey: Key.lastIndexedAt) as? Date
        indexedLinkIDs = store.stringArray(forKey: Key.indexedLinkIDs) ?? []
        nickname = store.string(forKey: Key.nickname) ?? Default.nickname
        recentSearches = store.stringArray(forKey: Key.recentSearches) ?? []
        hasCompletedOnboarding = store.bool(forKey: Key.hasCompletedOnboarding)

        if let stored = store.object(forKey: Key.installedAt) as? Date {
            installedAt = stored
        } else {
            installedAt = .now
            store.set(installedAt, forKey: Key.installedAt)
        }
    }

    /// '모든 데이터 삭제' — 저장된 환경설정을 첫 실행 값으로 되돌린다.
    ///
    /// `installedAt` 도 다시 찍는다. 저장·읽음 수가 0으로 돌아간 프로필에 '함께한 지 47일째'만
    /// 남아 있으면 지운 기록이 어딘가 살아 있는 것처럼 읽히기 때문이다.
    public func reset(now: Date = .now) {
        reminderCadence = Default.reminderCadence
        reminderHour = Default.reminderHour
        isAIOrganizeEnabled = Default.isAIOrganizeEnabled
        defaultFolderID = nil
        lastReminderNotifiedAt = nil
        lastSyncedAt = nil
        // 되돌리지 않으면 '모든 데이터 삭제' 뒤 첫 포그라운드에서 재색인이 건너뛰어진다.
        lastIndexedAt = nil
        // 색인에 남은 것이 없으니 기록도 비운다 — 안 비우면 다음 재색인이 이미 지워진
        // id 를 또 지우려 든다.
        indexedLinkIDs = []
        nickname = Default.nickname
        recentSearches = []
        // 온보딩 완료는 되돌리지 않는다 — 데이터를 지운 사용자에게 다시 보여줄 이유가 없다.

        installedAt = now
        defaults.set(installedAt, forKey: Key.installedAt)
    }

    /// 검색어를 기록 맨 위에 올린다.
    ///
    /// 같은 말을 다시 검색하면 새 줄이 생기지 않고 원래 줄이 맨 위로 올라온다 — 대소문자만
    /// 다른 것도 같은 말로 본다. 넘치는 꼬리는 잘라 `recentSearchLimit` 개까지만 남긴다.
    public func addRecentSearch(_ keyword: String) {
        let trimmed = keyword.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return }

        var updated = recentSearches.filter {
            $0.caseInsensitiveCompare(trimmed) != .orderedSame
        }
        updated.insert(trimmed, at: 0)
        recentSearches = Array(updated.prefix(Default.recentSearchLimit))
    }

    public func removeRecentSearch(_ keyword: String) {
        recentSearches.removeAll { $0 == keyword }
    }

    public func clearRecentSearches() {
        recentSearches = []
    }

    /// CloudKit 미러링 이벤트를 받아 '마지막 동기화' 시각을 찍는다. 앱 시작 때 한 번 부른다.
    ///
    /// SwiftData 는 내부적으로 `NSPersistentCloudKitContainer` 로 미러링하므로 그 이벤트 알림이
    /// 그대로 올라온다. 공식 SwiftData API 는 아니라 OS 업데이트로 끊길 수 있는데, 그때는 값이
    /// 안 찍혀 '대기 중' 으로 남을 뿐 저장·동기화 자체는 영향받지 않는다.
    public func observeCloudKitSync() {
        guard syncObserver == nil else { return }
        syncObserver = NotificationCenter.default.addObserver(
            forName: NSPersistentCloudKitContainer.eventChangedNotification,
            object: nil,
            queue: .main
        ) { [weak self] notification in
            let event = notification.userInfo?[
                NSPersistentCloudKitContainer.eventNotificationUserInfoKey
            ] as? NSPersistentCloudKitContainer.Event
            guard let event,
                  let stamp = Self.syncStamp(
                      type: event.type, succeeded: event.succeeded, endDate: event.endDate
                  ) else { return }
            Task { @MainActor in self?.lastSyncedAt = stamp }
        }
    }

    /// 이벤트가 '마지막 동기화' 로 찍을 만한지 판정한다.
    ///
    /// `setup` 은 스키마·구독 준비일 뿐 데이터가 오간 게 아니라서 뺀다. 진행 중인 이벤트는
    /// `endDate` 가 없고, 실패한 이벤트는 찍으면 안 된다.
    /// (`Event` 를 테스트에서 만들 수 없어 판정만 값으로 떼어 둔다.)
    /// 상태를 안 건드리는 순수 판정이라 알림 콜백(비격리)에서 바로 부를 수 있게 격리를 푼다.
    nonisolated static func syncStamp(
        type: NSPersistentCloudKitContainer.EventType, succeeded: Bool, endDate: Date?
    ) -> Date? {
        guard succeeded, type == .import || type == .export else { return nil }
        return endDate
    }

    /// 프로필의 '함께한 지 N일째'. 설치 당일이 1일째다.
    public func daysSinceInstall(now: Date = .now, calendar: Calendar = .current) -> Int {
        let days = calendar.dateComponents(
            [.day],
            from: calendar.startOfDay(for: installedAt),
            to: calendar.startOfDay(for: now)
        ).day ?? 0
        return max(days, 0) + 1
    }

    /// 첫 실행 값 — 초기 로드와 `reset()` 이 같은 값을 봐야 해서 한 곳에 모은다.
    private enum Default {
        static let reminderCadence = ReminderCadence.everyThreeDays
        static let reminderHour = 9
        static let isAIOrganizeEnabled = true
        static let nickname = "부지런한 갈피 수집가"

        /// '최근 검색'이 검색 화면을 잡아먹지 않을 만큼만 남긴다.
        static let recentSearchLimit = 10
    }

    private enum Key {
        static let reminderCadence = "galpi.reminder.cadence"
        static let reminderHour = "galpi.reminder.hour"
        static let aiOrganize = "galpi.ai.organize"
        static let defaultFolder = "galpi.folder.default"
        static let lastReminderNotifiedAt = "galpi.reminder.lastNotifiedAt"
        static let lastSyncedAt = "galpi.sync.lastAt"
        static let lastIndexedAt = "galpi.spotlight.lastIndexedAt"
        static let indexedLinkIDs = "galpi.spotlight.indexedLinkIDs"
        static let nickname = "galpi.profile.nickname"
        static let installedAt = "galpi.profile.installedAt"
        static let recentSearches = "galpi.search.recent"
        static let hasCompletedOnboarding = "galpi.onboarding.completed"
    }
}
