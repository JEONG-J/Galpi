//
//  NotificationDeepLinkRouter.swift
//  Galpi
//
//  Created by euijjang97 on 12/3/26.
//

import GalpiKit
import Observation
import UserNotifications

/// 알림 탭을 딥링크로 옮기는 전달자.
///
/// `ReminderScheduler` 는 알림 `userInfo` 에 `galpi://unread` 나 `galpi://link/{id}` 를 싣지만, 알림 탭은
/// `onOpenURL` 로 오지 않고 `UNUserNotificationCenterDelegate` 로만 온다 — 델리게이트가
/// 없으면 탭이 그대로 버려진다. 라우팅은 기존 `GalpiDeepLink` 경로가 하고 여기서는
/// 목적지만 넘긴다.
@MainActor
@Observable
final class NotificationDeepLinkRouter: NSObject, UNUserNotificationCenterDelegate {

    // MARK: - Property

    /// 알림을 탭해 들어온 목적지. 라우팅을 끝낸 화면이 `nil` 로 되돌린다.
    var pending: GalpiDeepLink?

    // MARK: - Function

    /// 앱이 뜨는 즉시 걸어야 한다 — 알림으로 콜드 스타트한 탭도 받아야 한다.
    /// 알림 센터가 델리게이트를 weak 로 들고 있어 호출부가 이 객체를 계속 붙잡고 있어야 한다.
    func start() {
        UNUserNotificationCenter.current().delegate = self
    }

    /// 알림 탭.
    nonisolated func userNotificationCenter(
        _ center: UNUserNotificationCenter,
        didReceive response: UNNotificationResponse
    ) async {
        let userInfo = response.notification.request.content.userInfo
        guard let link = GalpiDeepLink(userInfo: userInfo) else { return }
        await MainActor.run { pending = link }
    }

    /// 포그라운드 도착. 미열람 리마인드는 앱을 보고 있는 동안 새로 알려 줄 게 없고
    /// (홈 '아직 안 읽은 갈피' 카드가 같은 숫자를 띄운다) 배너로 화면을 가릴 이유도 없다.
    /// 델리게이트가 없던 지금까지도 포그라운드 알림은 표시되지 않았으므로 그 동작을 유지한다.
    nonisolated func userNotificationCenter(
        _ center: UNUserNotificationCenter,
        willPresent notification: UNNotification
    ) async -> UNNotificationPresentationOptions {
        []
    }
}
