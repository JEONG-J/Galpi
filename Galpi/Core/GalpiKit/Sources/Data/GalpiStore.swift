//
//  GalpiStore.swift
//  GalpiKit
//
//  Created by euijjang97 on 12/4/26.
//

import Foundation

/// 프로세스 안에서 `ModelContainer`·`GalpiUseCases` 를 **한 벌만** 들고 있는 자리.
///
/// App Intents·Spotlight 질의는 앱 프로세스 안에서(화면 없이도) 호출될 수 있는데, 그때
/// 컨테이너를 새로 열면 CloudKit 미러링 스택이 두 벌 돌고 질의마다 스토어 오픈 비용을 문다.
/// 앱 루트가 먼저 열었으면 그걸 그대로 쓰고, 아직 없으면(= intent 로 앱이 깨어난 경우)
/// 여기서 한 번 열어 캐시한다.
///
/// `@MainActor` 인 이유는 소비자가 전부 MainActor 이기 때문이다 —
/// `GalpiUseCases` · `SwiftDataLinkRepository`.
@MainActor
public enum GalpiStore {

    // MARK: - Property

    private static var cached: GalpiUseCases?

    /// 이미 등록된 묶음. 앱 루트가 컨테이너를 열기 **전에** 들여다봐, 열려 있는 것이 있으면
    /// 그걸 그대로 쓰게 한다.
    public static var adopted: GalpiUseCases? { cached }

    // MARK: - Function

    /// 앱 루트가 만든 묶음을 공유 지점에 등록한다. `GalpiApp.init` 에서 한 번 부른다.
    ///
    /// 인메모리 폴백으로 열린 컨테이너도 여기 등록되므로, 폴백 상태에서 intent 가 별도 디스크
    /// 스토어를 열어 데이터가 갈라지는 일이 없다.
    ///
    /// 먼저 캐시된 것이 있으면 **그걸 유지하고 그대로 돌려준다**(first-wins). 덮어쓰면
    /// intent 가 이미 열어 둔 컨테이너 대신 새 컨테이너가 쓰여, 이 타입이 막으려던 "두 벌"이
    /// 실제로 생긴다(인메모리 폴백이면 데이터까지 갈라진다).
    @discardableResult
    public static func adopt(_ useCases: GalpiUseCases) -> GalpiUseCases {
        if let cached { return cached }
        cached = useCases
        return useCases
    }

    /// intent·query 의 유일한 진입점. 앱 루트보다 먼저 불릴 수 있다.
    public static func useCases() throws -> GalpiUseCases {
        if let cached { return cached }
        let made = GalpiUseCases(container: try GalpiModelContainer.make())
        cached = made
        return made
    }
}
