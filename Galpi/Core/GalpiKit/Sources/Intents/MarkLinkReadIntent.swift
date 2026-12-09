//
//  MarkLinkReadIntent.swift
//  GalpiKit
//
//  Created by euijjang97 on 12/9/26.
//

import AppIntents
import Foundation

/// 앱을 열지 않고 갈피 하나를 읽음으로 돌린다.
///
/// 읽음 = `lastViewedAt` 이 채워진 상태(`Link.isUnread`). 원문을 연 것이 아니므로
/// `viewCount` 는 올리지 않는다 — 그래서 `RecordLinkVisitUseCase` 를 쓰지 않는다.
public struct MarkLinkReadIntent: AppIntent {

    // MARK: - Property

    public static let title: LocalizedStringResource = "읽음으로 표시"
    public static let description = IntentDescription("갈피를 앱을 열지 않고 읽음으로 표시합니다.")

    public static let openAppWhenRun = false

    @Parameter(title: "갈피") public var link: LinkEntity

    public static var parameterSummary: some ParameterSummary {
        Summary("\(\.$link) 읽음으로 표시")
    }

    // MARK: - Function

    public init() {}

    public init(link: LinkEntity) {
        self.link = link
    }

    public func perform() async throws -> some IntentResult & ProvidesDialog {
        let id = link.id
        try await MainActor.run {
            try Self.markRead(id: id, using: GalpiStore.useCases())
        }
        return .result(dialog: "읽음으로 표시했어요.")
    }

    /// 대상 하나만 읽음으로 돌린다. 이미 읽은 갈피는 읽은 시각을 덮어쓰지 않는다.
    @MainActor
    static func markRead(id: UUID, using useCases: GalpiUseCases, at date: Date = .now) throws {
        let found: Link?
        do {
            found = try useCases.repository.link(id: id)
        } catch {
            throw MarkLinkReadIntentError.failed(error.localizedDescription)
        }
        guard let target = found else { throw MarkLinkReadIntentError.notFound }
        guard target.isUnread else { return }

        target.lastViewedAt = date
        do {
            try useCases.repository.save()
        } catch {
            throw MarkLinkReadIntentError.failed(error.localizedDescription)
        }
    }
}

/// 단축어·시리에 보여줄 읽음 처리 실패 — `SaveLinkIntentError` 와 같은 이유로 직접 문구를 준다.
public enum MarkLinkReadIntentError: Error, CustomLocalizedStringResourceConvertible {

    case notFound
    case failed(String)

    public var localizedStringResource: LocalizedStringResource {
        switch self {
        case .notFound:
            "갈피를 찾을 수 없어요. 이미 삭제했을 수 있어요."
        case .failed(let reason):
            "읽음으로 표시하지 못했어요. \(reason)"
        }
    }
}
