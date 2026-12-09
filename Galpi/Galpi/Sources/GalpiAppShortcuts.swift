//
//  GalpiAppShortcuts.swift
//  Galpi
//
//  Created by euijjang97 on 12/4/26.
//

import AppIntents
import GalpiKit

/// 시리·단축어에 고정으로 뜨는 구문.
///
/// 구문에 `\(.applicationName)` 이 없으면 시스템이 **조용히 무시**한다. 모든 구문에 넣는다.
/// `AppShortcutsProvider` 는 앱당 하나여야 하고 시스템이 **앱 번들의** 메타데이터에서 읽으므로
/// `GalpiKit`(staticFramework) 이 아니라 앱 타깃에 둔다 — 확장 번들까지 구문을 광고하지 않게.
struct GalpiAppShortcuts: AppShortcutsProvider {

    static var appShortcuts: [AppShortcut] {
        AppShortcut(
            intent: SaveLinkIntent(),
            phrases: [
                "\(.applicationName)에 저장",
                "\(.applicationName)에 꽂아줘",
                "\(.applicationName) 저장",
            ],
            shortTitle: "갈피에 저장",
            systemImageName: "bookmark.fill"
        )
        AppShortcut(
            intent: OpenUnreadIntent(),
            phrases: [
                "\(.applicationName) 안 읽은 갈피 열기",
                "\(.applicationName)에서 안 읽은 갈피 보여줘",
                "\(.applicationName) 안 읽은 거",
            ],
            shortTitle: "안 읽은 갈피",
            systemImageName: "tray.full.fill"
        )
        AppShortcut(
            intent: OpenLinkIntent(),
            phrases: [
                "\(.applicationName)에서 갈피 열기",
                "\(.applicationName) 갈피 열어줘",
            ],
            shortTitle: "갈피 열기",
            systemImageName: "bookmark"
        )
        AppShortcut(
            intent: MarkLinkReadIntent(),
            phrases: [
                "\(.applicationName)에서 갈피 읽음 처리",
                "\(.applicationName) 읽음으로 표시",
            ],
            shortTitle: "읽음으로 표시",
            systemImageName: "checkmark.circle"
        )
    }
}
