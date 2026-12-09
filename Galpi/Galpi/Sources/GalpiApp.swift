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
                RootView(
                    useCases: useCases,
                    notificationRouter: notificationRouter,
                    isRevealed: isSplashFinished && useCases.settings.hasCompletedOnboarding
                )
                    .modelContainer(modelContainer)

                // 순서는 스플래시 → 온보딩 → 루트. 스플래시가 걷히면 그 아래 온보딩이 드러난다.
                if !useCases.settings.hasCompletedOnboarding {
                    OnboardingView(useCases: useCases)
                        .zIndex(1)
                }

                if !isSplashFinished {
                    SplashView { isSplashFinished = true }
                        .zIndex(2)
                }
            }
        }
    }

    // MARK: - Function

    init() {
        #if DEBUG
        GalpiModelContainer.applyDemoStoreLaunchArgument()
        #endif
        // 단축어·Spotlight 질의가 이 프로세스를 먼저 깨웠으면 그때 열린 컨테이너·묶음을
        // 그대로 쓴다. 여기서 또 열면 CloudKit 미러링 스택이 두 벌 돌고, 인메모리 폴백
        // 상태에서는 두 컨테이너가 서로 다른 데이터를 본다.
        let adopted = GalpiStore.adopted
        let container = adopted?.container ?? Self.openContainer()
        modelContainer = container

        // 알림 탭은 델리게이트로만 오므로 첫 화면이 뜨기 전에 걸어 둬야 콜드 스타트 탭도 받는다.
        notificationRouter = NotificationDeepLinkRouter()
        notificationRouter.start()

        let useCases = adopted ?? GalpiStore.adopt(GalpiUseCases(container: container))
        useCases.settings.observeCloudKitSync()
        #if DEBUG
        try? GalpiSampleData.seedIfEmpty(repository: useCases.repository)
        #endif
        _useCases = State(initialValue: useCases)
    }

    /// iCloud/App Group 이 안 잡히는 개발 환경에서도 앱은 떠야 한다.
    /// 로컬 전용으로 열고, 다음 실행에서 다시 CloudKit 을 시도한다.
    private static func openContainer() -> ModelContainer {
        do {
            return try GalpiModelContainer.make()
        } catch {
            return try! GalpiModelContainer.makeInMemory()
        }
    }
}

