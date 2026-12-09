//
//  GalpiConstants.swift
//  GalpiKit
//
//  Created by euijjang97 on 9/1/26.
//

import Foundation

/// 앱·공유 확장·위젯 세 타겟이 공유하는 식별자 모음.
///
/// 세 타겟은 서로 다른 프로세스에서 같은 SwiftData 스토어를 연다. 아래 값이 하나라도
/// 어긋나면 저장은 성공하는데 다른 타겟에서 안 보이는 형태로 조용히 깨지므로,
/// 문자열을 각 타겟에 복제하지 않고 이곳 한 곳에서만 정의한다.
public enum GalpiConstants {

    // MARK: - Property

    /// App Group 컨테이너 — `Galpi.entitlements` 의 값과 동일해야 한다.
    public static let appGroupIdentifier = "group.com.app.galpi"

    /// CloudKit 컨테이너 — `Galpi.entitlements` 의 값과 동일해야 한다.
    public static let cloudKitContainerIdentifier = "iCloud.com.app.galpi"

    /// App Group 안의 SwiftData 스토어 파일명.
    public static let storeFileName = "Galpi.store"

    #if DEBUG
    /// 촬영 모드 스토어 파일명 — 실제 스토어와 분리돼 있고 CloudKit 에 올라가지 않는다.
    public static let demoStoreFileName = "Galpi.demo.store"

    /// 촬영 모드 플래그 키 — launch argument 이름이자 App Group defaults 키.
    public static let demoStoreKey = "GalpiDemoStore"
    #endif

    /// 딥링크 스킴 — `galpi://unread`, `galpi://link/{id}`
    public static let urlScheme = "galpi"

    /// 미열람 리마인드 재등록용 백그라운드 태스크 — Info.plist 의
    /// `BGTaskSchedulerPermittedIdentifiers` 와 동일해야 한다.
    public static let reminderRefreshTaskIdentifier = "com.app.galpi.reminder.refresh"

    /// 미열람 리마인드 알림 식별자. 항상 한 건만 예약하므로 고정값을 재사용한다.
    public static let reminderNotificationIdentifier = "galpi.reminder.unread"

    /// 링크별 "나중에 알림" 식별자 접두사 — 뒤에 링크 id 가 붙는다.
    /// 미열람 리마인드(`reminderNotificationIdentifier`)와 겹치지 않는다.
    public static let linkReminderIdentifierPrefix = "galpi.reminder.link."

    /// 알림 `userInfo` 에 딥링크를 싣는 키 — 예약하는 쪽과 탭을 받는 쪽이 같은 값을 봐야 한다.
    public static let notificationDeepLinkKey = "deepLink"
}

/// 위젯·알림에서 앱으로 들어오는 딥링크.
public enum GalpiDeepLink: Equatable, Sendable {

    /// 미열람 목록으로 이동 (`galpi://unread`)
    case unread

    /// 특정 링크 상세로 이동 (`galpi://link/{id}`)
    case link(UUID)

    // MARK: - Function

    public init?(url: URL) {
        guard url.scheme == GalpiConstants.urlScheme else { return nil }

        switch url.host() {
        case "unread":
            self = .unread
        case "link":
            guard let id = url.pathComponents.last.flatMap(UUID.init(uuidString:)) else {
                return nil
            }
            self = .link(id)
        default:
            return nil
        }
    }

    public var url: URL {
        switch self {
        case .unread:
            URL(string: "\(GalpiConstants.urlScheme)://unread")!
        case .link(let id):
            URL(string: "\(GalpiConstants.urlScheme)://link/\(id.uuidString)")!
        }
    }

    /// 알림 `userInfo` 에 실린 딥링크. 키나 형식이 어긋나면 `nil`.
    ///
    /// 알림 탭은 `onOpenURL` 로 오지 않고 `UNUserNotificationCenterDelegate` 로만 오므로,
    /// 싣는 쪽(`ReminderScheduler`)과 꺼내는 쪽이 어긋나지 않게 두 방향을 같이 둔다.
    public init?(userInfo: [AnyHashable: Any]) {
        guard let string = userInfo[GalpiConstants.notificationDeepLinkKey] as? String,
              let url = URL(string: string) else { return nil }
        self.init(url: url)
    }

    /// 알림에 실어 보낼 `userInfo`.
    public var notificationUserInfo: [String: String] {
        [GalpiConstants.notificationDeepLinkKey: url.absoluteString]
    }
}
