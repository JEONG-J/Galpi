import ProjectDescription
import ProjectDescriptionHelpers

let project = Project(
    name: "Galpi",
    // App Store 가 읽는 앱의 기본 언어. 없으면 Xcode 기본값 `en` 이라 스토어에
    // "영어"로 표기된다. 번들 CFBundleDevelopmentRegion 도 아래에서 함께 못박는다.
    options: .options(developmentRegion: "ko"),
    settings: recommendedProjectSettings,
    targets: [
        .target(
            name: "Galpi",
            destinations: [.iPhone],
            product: .app,
            // App Store 앱 레코드와 동일해야 한다. 이 값이 바뀌면 별개 앱이 되어
            // App Group·iCloud 컨테이너 식별자까지 전부 무효화된다.
            bundleId: "com.app.galpi",
            deploymentTargets: .iOS("26.0"),
            infoPlist: .extendingDefault(
                with: [
                    "CFBundleDisplayName": "갈피",
                    "CFBundleDevelopmentRegion": "ko",
                    // App Store 카테고리. 링크를 모아 두고 읽어 치우는 도구라 생산성.
                    "LSApplicationCategoryType": "public.app-category.productivity",
                    "CFBundleShortVersionString": "$(MARKETING_VERSION)",
                    "CFBundleVersion": "$(CURRENT_PROJECT_VERSION)",
                    // 첫 프레임은 파란 스플래시다. 비워 두면 그 앞이 흰 화면으로 깜빡인다 —
                    // 스플래시 그라디언트의 화면 한가운데 색으로 이어 붙인다.
                    "UILaunchScreen": [
                        "UIColorName": "LaunchBackground",
                        "UIImageName": "",
                    ],
                    // 위젯·알림 딥링크 (`galpi://unread`, `galpi://link/{id}`) — 설계 문서 §7-③·④
                    "CFBundleURLTypes": [
                        [
                            "CFBundleURLName": "com.app.galpi.deeplink",
                            "CFBundleURLSchemes": ["galpi"],
                        ],
                    ],
                    // 미열람 리마인드 재등록을 백그라운드에서 보정한다(best effort).
                    // 식별자는 ReminderScheduler.backgroundRefreshTaskIdentifier 와 같아야 한다.
                    // remote-notification 은 CloudKit 이 보내는 조용한 푸시를 받기 위한 것 —
                    // 없으면 다른 기기의 변경이 앱 재실행 전까지 반영되지 않는다.
                    "UIBackgroundModes": ["fetch", "remote-notification"],
                    // HTTPS 외 암호화를 쓰지 않는다. 없으면 업로드마다 수출규정 질문이 뜬다.
                    "ITSAppUsesNonExemptEncryption": false,
                    // 시안이 라이트 전용이라 다크 팔레트가 없다. 다크 시안이 나오기 전까지 고정.
                    "UIUserInterfaceStyle": "Light",
                    "BGTaskSchedulerPermittedIdentifiers": [
                        "com.app.galpi.reminder.refresh",
                    ],
                ]
            ),
            // Icon Composer 번들. 내부 파일이 개별 복사되지 않도록 `.icon` 디렉터리를
            // 통째로 한 리소스로 넘긴다 — actool 이 이 번들을 읽어 아이콘을 컴파일한다.
            resources: [
                "Galpi/Resources/Galpi.icon",
                // 스플래시 리본 — 아이콘 포그라운드와 같은 그림. `.icon` 번들은 actool 이
                // 컴파일해 버려 안의 png 를 런타임에 못 읽으므로 따로 한 벌 둔다.
                "Galpi/Resources/SplashRibbon.png",
                // 런치 스크린 배경색(`LaunchBackground`) — Info.plist 는 카탈로그 색 이름만 받는다.
                "Galpi/Resources/Assets.xcassets",
            ],
            buildableFolders: [
                "Galpi/Sources",
            ],
            entitlements: .file(path: "Galpi.entitlements"),
            dependencies: [
                .target(name: "GalpiShare"),
                .target(name: "GalpiWidget"),
                .project(target: "GalpiKit", path: .relativeToRoot("Core/GalpiKit")),
                .project(
                    target: "GalpiDesignSystem",
                    path: .relativeToRoot("Core/DesignSystem")
                ),
                .project(
                    target: "LinkBoxPresentation",
                    path: .relativeToRoot("Features/LinkBox")
                ),
                .project(
                    target: "SettingsPresentation",
                    path: .relativeToRoot("Features/Settings")
                ),
            ],
            // 앱 타깃에만 건다 — Share Extension 은 자체 앱 아이콘이 없다.
            settings: .settings(
                base: [
                    "ASSETCATALOG_COMPILER_APPICON_NAME": "Galpi",
                    // Tuist 기본값 `AccentColor` 를 비운다. 이 레포엔 에셋 카탈로그가 없고
                    // (아이콘은 Icon Composer 번들, 색은 GalpiTheme 토큰) 전역 틴트는
                    // RootView 의 `.tint(GalpiColor.main)` 이 잡으므로 참조할 컬러셋이 없다.
                    "ASSETCATALOG_COMPILER_GLOBAL_ACCENT_COLOR_NAME": "",
                ]
            )
        ),
        .target(
            name: "GalpiShare",
            destinations: [.iPhone],
            product: .appExtension,
            // 앱 번들 ID 접두사를 그대로 따라야 확장으로 인정된다.
            bundleId: "com.app.galpi.share",
            deploymentTargets: .iOS("26.0"),
            infoPlist: .extendingDefault(
                with: [
                    "CFBundleDisplayName": "갈피에 저장",
                    "CFBundleDevelopmentRegion": "ko",
                    "CFBundleShortVersionString": "$(MARKETING_VERSION)",
                    "CFBundleVersion": "$(CURRENT_PROJECT_VERSION)",
                    "UIUserInterfaceStyle": "Light",
                    "NSExtension": [
                        "NSExtensionPointIdentifier": "com.apple.share-services",
                        "NSExtensionPrincipalClass":
                            "$(PRODUCT_MODULE_NAME).ShareViewController",
                        "NSExtensionAttributes": [
                            // 링크 하나만 받는다. 여러 개 저장은 설계 범위 밖.
                            "NSExtensionActivationRule": [
                                "NSExtensionActivationSupportsWebURLWithMaxCount": 1,
                                "NSExtensionActivationSupportsWebPageWithMaxCount": 1,
                                "NSExtensionActivationSupportsText": true,
                            ],
                            // Safari 공유 때 렌더된 본문을 받아 요약 근거로 쓴다(확장자 없이 적는다).
                            // 다른 앱의 공유에는 돌지 않아 그때는 URL 만 온다.
                            "NSExtensionJavaScriptPreprocessingFile": "GalpiSharePreprocessing",
                        ],
                    ],
                ]
            ),
            resources: [
                "Galpi/ShareExtension/Resources/GalpiSharePreprocessing.js",
            ],
            buildableFolders: [
                "Galpi/ShareExtension/Sources",
            ],
            entitlements: .file(path: "GalpiShare.entitlements"),
            dependencies: [
                .project(target: "GalpiKit", path: .relativeToRoot("Core/GalpiKit")),
                .project(
                    target: "GalpiDesignSystem",
                    path: .relativeToRoot("Core/DesignSystem")
                ),
                .project(
                    target: "LinkBoxPresentation",
                    path: .relativeToRoot("Features/LinkBox")
                ),
            ]
        ),
        // 홈·잠금화면 '오늘의 갈피' 위젯. 공유 확장과 같은 방식으로 앱 프로젝트 안에 둔다 —
        // `widgetExtensionProject` 헬퍼는 별도 프로젝트를 만들어 이 배치와 맞지 않는다.
        .target(
            name: "GalpiWidget",
            destinations: [.iPhone],
            product: .appExtension,
            bundleId: "com.app.galpi.widget",
            deploymentTargets: .iOS("26.0"),
            infoPlist: .extendingDefault(
                with: [
                    // 앱 익스텐션은 이 키가 없으면 App Store Connect 업로드가 거부된다(ITMS-90360).
                    "CFBundleDisplayName": "갈피",
                    "CFBundleDevelopmentRegion": "ko",
                    "CFBundleShortVersionString": "$(MARKETING_VERSION)",
                    "CFBundleVersion": "$(CURRENT_PROJECT_VERSION)",
                    "NSExtension": [
                        "NSExtensionPointIdentifier": "com.apple.widgetkit-extension",
                    ],
                ]
            ),
            buildableFolders: [
                "Galpi/Widget/Sources",
            ],
            // App Group 스토어를 읽기만 한다 — CloudKit 미러링은 앱이 맡으므로 iCloud 항목이 없다.
            entitlements: .file(path: "GalpiWidget.entitlements"),
            dependencies: [
                .project(target: "GalpiKit", path: .relativeToRoot("Core/GalpiKit")),
                .project(
                    target: "GalpiDesignSystem",
                    path: .relativeToRoot("Core/DesignSystem")
                ),
                .project(
                    target: "LinkBoxPresentation",
                    path: .relativeToRoot("Features/LinkBox")
                ),
            ]
        ),
    ]
)
