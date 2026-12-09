//
//  LinkReminderCenter.swift
//  GalpiKit
//
//  Created by euijjang97 on 12/9/26.
//

import Foundation
import UserNotifications

/// 링크별 알림이 쓰는 알림 센터 창구. 테스트는 가짜로 바꿔 끼운다.
@MainActor
public protocol LinkReminderCenter {
    func authorizationStatus() async -> UNAuthorizationStatus
    func requestAuthorization() async -> Bool
    /// 같은 `identifier` 의 기존 예약은 덮어쓴다.
    func add(identifier: String, message: ReminderMessage, at date: Date) async throws
    func removePending(identifiers: [String])
    func pendingIdentifiers() async -> Set<String>
}

/// `UNUserNotificationCenter` 를 감싼 실제 구현.
///
/// 호스트 앱 없는 유닛 테스트에서 `.current()` 를 만지면 죽으므로(`ReminderScheduler` 참고)
/// 실제로 쓰는 시점까지 생성을 미룬다.
@MainActor
public final class SystemLinkReminderCenter: LinkReminderCenter {

    // MARK: - Property

    private lazy var center = UNUserNotificationCenter.current()
    private let calendar: Calendar

    // MARK: - Function

    public init(calendar: Calendar = .current) {
        self.calendar = calendar
    }

    public func authorizationStatus() async -> UNAuthorizationStatus {
        await center.notificationSettings().authorizationStatus
    }

    public func requestAuthorization() async -> Bool {
        (try? await center.requestAuthorization(options: [.alert, .sound, .badge])) ?? false
    }

    public func add(identifier: String, message: ReminderMessage, at date: Date) async throws {
        let content = UNMutableNotificationContent()
        content.title = message.title
        content.body = message.body
        content.sound = .default
        content.userInfo = message.deepLink.notificationUserInfo

        let components = calendar.dateComponents(
            [.year, .month, .day, .hour, .minute], from: date
        )
        let request = UNNotificationRequest(
            identifier: identifier,
            content: content,
            trigger: UNCalendarNotificationTrigger(dateMatching: components, repeats: false)
        )
        try await center.add(request)
    }

    public func removePending(identifiers: [String]) {
        center.removePendingNotificationRequests(withIdentifiers: identifiers)
    }

    public func pendingIdentifiers() async -> Set<String> {
        Set(await center.pendingNotificationRequests().map(\.identifier))
    }
}
