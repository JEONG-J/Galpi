//
//  GalpiApp.swift
//  Galpi
//
//  Created by euijjang97 on 9/1/26.
//

import GalpiKit
import SwiftData
import SwiftUI

@main
struct GalpiApp: App {

    // MARK: - Property

    private let modelContainer: ModelContainer

    /// 알림 센터가 델리게이트를 weak 로 들고 있어 앱이 수명 내내 붙잡고 있어야 한다.
    private let notificationRouter: NotificationDeepLinkRouter

    @State private var useCases: GalpiUseCases
    @State private var isSplashFinished = false

    // MARK: - Body

    var body: some Scene {
        WindowGroup {
            ZStack {
                RootView(useCases: useCases, notificationRouter: notificationRouter)
                    .modelContainer(modelContainer)

                if !isSplashFinished {
                    SplashView { isSplashFinished = true }
                        .zIndex(1)
                }
            }
            // 시안이 고정 높이(54·44·34·30·26pt)를 많이 쓰는 레이아웃이라 accessibility3
            // 이상에서는 글자가 잘린다. 배율 상한을 두고 그 안에서 전부 늘어나게 한다.
            .dynamicTypeSize(...DynamicTypeSize.accessibility2)
        }
    }

    // MARK: - Function

    init() {
        do {
            modelContainer = try GalpiModelContainer.make()
        } catch {
            // iCloud/App Group 이 안 잡히는 개발 환경에서도 앱은 떠야 한다.
            // 로컬 전용으로 열고, 다음 실행에서 다시 CloudKit 을 시도한다.
            modelContainer = try! GalpiModelContainer.makeInMemory()
        }

        // 알림 탭은 델리게이트로만 오므로 첫 화면이 뜨기 전에 걸어 둬야 콜드 스타트 탭도 받는다.
        notificationRouter = NotificationDeepLinkRouter()
        notificationRouter.start()

        let useCases = GalpiUseCases(container: modelContainer)
        useCases.settings.observeCloudKitSync()
        #if DEBUG
        try? GalpiSampleData.seedIfEmpty(repository: useCases.repository)
        #endif
        _useCases = State(initialValue: useCases)
    }
}

