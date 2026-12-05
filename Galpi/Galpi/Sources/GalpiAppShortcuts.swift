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
/// 구문에 `\(.applicationName)` 이 없으면 시스템이 **조용히 무시**한다. 세 구문 모두에 넣는다.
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
    }
}
