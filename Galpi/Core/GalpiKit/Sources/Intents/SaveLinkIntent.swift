//
//  SaveLinkIntent.swift
//  GalpiKit
//
//  Created by euijjang97 on 12/4/26.
//

import AppIntents
import Foundation

/// 단축어·시리에서 링크 하나를 갈피에 꽂는다.
///
/// 폴더 파라미터는 **일부러 두지 않았다.** `settings.defaultFolderID` 가 이미 "공유 시트에서
/// 미리 선택되는 폴더"라는 뜻으로 있어서, 같은 값을 따르면 새 엔티티·중의성 해소 UI 없이
/// 폴더 지정이 된다. 바꾸고 싶으면 설정 화면에서 바꾼다.
///
/// 제목·요약 보강은 여기서 기다리지 않는다 — intent 프로세스도 `perform()` 반환 직후 멈출 수
/// 있어 공유 확장과 같은 문제를 갖는다. 보강은 앱 포그라운드 진입의 백필이 맡는다.
public struct SaveLinkIntent: AppIntent {

    // MARK: - Property

    public static let title: LocalizedStringResource = "갈피에 저장"
    public static let description = IntentDescription("링크를 갈피에 꽂아 둡니다.")

    /// 앱을 열지 않는다 — 공유 확장과 같은 "3초·2탭" 계약.
    public static let openAppWhenRun = false

    @Parameter(title: "링크") public var url: URL

    public static var parameterSummary: some ParameterSummary {
        Summary("\(\.$url) 을 갈피에 저장")
    }

    // MARK: - Function

    public init() {}

    public func perform() async throws -> some IntentResult & ProvidesDialog {
        let outcome: SaveLinkOutcome
        do {
            // `MainActor.run` 의 결과는 `Sendable` 값이어야 해서 결과 컨테이너가 아니라
            // `SaveLinkOutcome` 만 경계 밖으로 꺼낸다.
            outcome = try await MainActor.run {
                let useCases = try GalpiStore.useCases()
                return try useCases.saveLink.execute(
                    urlString: url.absoluteString,
                    folderID: useCases.settings.defaultFolderID,
                    tagNames: [],
                    memo: nil
                )
            }
        } catch {
            throw SaveLinkIntentError(underlying: error)
        }

        switch outcome {
        case .saved:
            return .result(dialog: "갈피에 꽂아 뒀어요.")
        case .duplicate:
            return .result(dialog: "이미 꽂아둔 갈피예요.")
        }
    }
}

/// 단축어·시리에 보여줄 저장 실패.
///
/// `LocalizedError` 를 그대로 던지면 사유가 사라진다 — Shortcuts·Siri 는
/// `CustomLocalizedStringResourceConvertible` 만 읽어서, 그게 없으면 "작업을 완료할 수
/// 없습니다" 한 줄만 뜬다. 저장소 오픈 실패·링크 형식 오류·저장 실패가 모두 이 자리를 지난다.
public struct SaveLinkIntentError: Error, CustomLocalizedStringResourceConvertible {

    // MARK: - Property

    private let reason: String

    public var localizedStringResource: LocalizedStringResource {
        "갈피에 저장하지 못했어요. \(reason)"
    }

    // MARK: - Function

    /// `LocalizedError` 는 `localizedDescription` 이 곧 `errorDescription` 이라 한국어 사유가
    /// 그대로 실린다. 그 밖의 에러(저장소 오류 등)는 시스템 설명을 그대로 붙인다.
    init(underlying error: any Error) {
        reason = error.localizedDescription
    }
}
