//
//  LinkReminderUseCase.swift
//  GalpiKit
//
//  Created by euijjang97 on 12/9/26.
//

import Foundation

public enum LinkReminderError: LocalizedError, Equatable {
    /// 알림 권한이 꺼져 있다 — 설정에서 켜야 한다.
    case notificationsDenied
    case pastDate
    case linkNotFound
    case scheduleFailed

    public var errorDescription: String? {
        switch self {
        case .notificationsDenied:
            "알림이 꺼져 있어요. 설정에서 갈피 알림을 켜 주세요."
        case .pastDate:
            "이미 지난 시각이에요. 앞으로의 시각을 골라 주세요."
        case .linkNotFound:
            "갈피를 찾을 수 없어요."
        case .scheduleFailed:
            "알림을 예약하지 못했어요. 잠시 뒤 다시 시도해 주세요."
        }
    }
}

/// 링크마다 하나씩 거는 "나중에 알림". 전체 주기 리마인드(`ReminderScheduler`)와 별개다.
@MainActor
public protocol LinkReminderUseCase {
    /// 예약을 건다(이미 있으면 교체). 권한이 미결정이면 요청하고, 거부면 `notificationsDenied`.
    func schedule(linkID: UUID, at date: Date, now: Date) async throws
    /// 대기 알림을 지우고 `remindAt` 을 비운다. 읽음·삭제·취소가 함께 쓴다.
    func cancel(linkID: UUID)
    /// 알림만 지운다 — 링크가 이미 사라졌을 때(`remindAt` 을 비울 대상이 없다).
    func cancelNotification(linkID: UUID)
    /// `remindAt` 과 대기 알림을 맞춘다. 다른 기기에서 바뀐 예약 반영, 지난 예약 정리.
    func sync(now: Date) async
}

@MainActor
public struct DefaultLinkReminderUseCase: LinkReminderUseCase {

    // MARK: - Property

    private let repository: any LinkRepository
    private let center: any LinkReminderCenter

    // MARK: - Function

    public init(repository: any LinkRepository, center: any LinkReminderCenter) {
        self.repository = repository
        self.center = center
    }

    public static func identifier(for linkID: UUID) -> String {
        GalpiConstants.linkReminderIdentifierPrefix + linkID.uuidString
    }

    public func schedule(linkID: UUID, at date: Date, now: Date) async throws {
        guard let link = try repository.link(id: linkID) else {
            throw LinkReminderError.linkNotFound
        }
        guard date > now else { throw LinkReminderError.pastDate }

        switch await center.authorizationStatus() {
        case .denied:
            throw LinkReminderError.notificationsDenied
        case .notDetermined:
            guard await center.requestAuthorization() else {
                throw LinkReminderError.notificationsDenied
            }
        default:
            break
        }

        do {
            try await center.add(
                identifier: Self.identifier(for: linkID),
                message: ReminderMessage(remindingAbout: link),
                at: date
            )
        } catch {
            throw LinkReminderError.scheduleFailed
        }
        link.remindAt = date
        try repository.save()
    }

    public func cancel(linkID: UUID) {
        cancelNotification(linkID: linkID)
        guard let link = try? repository.link(id: linkID), link.remindAt != nil else { return }
        link.remindAt = nil
        try? repository.save()
    }

    public func cancelNotification(linkID: UUID) {
        center.removePending(identifiers: [Self.identifier(for: linkID)])
    }

    public func sync(now: Date) async {
        let links = (try? repository.links(
            matching: .all, includeArchived: true, limit: nil
        )) ?? []
        let pending = await center.pendingIdentifiers()
        let canSchedule = await center.authorizationStatus() != .denied
        var wanted: Set<String> = []
        var didClear = false

        for link in links {
            guard let remindAt = link.remindAt else { continue }
            guard remindAt > now else {
                // 이미 울렸거나 놓친 예약 — 값만 비운다.
                link.remindAt = nil
                didClear = true
                continue
            }
            let identifier = Self.identifier(for: link.id)
            wanted.insert(identifier)
            if canSchedule, !pending.contains(identifier) {
                try? await center.add(
                    identifier: identifier,
                    message: ReminderMessage(remindingAbout: link),
                    at: remindAt
                )
            }
        }
        if didClear { try? repository.save() }

        // 예약이 사라진 링크(다른 기기에서 취소·삭제)의 남은 알림.
        let stale = pending.filter {
            $0.hasPrefix(GalpiConstants.linkReminderIdentifierPrefix) && !wanted.contains($0)
        }
        if !stale.isEmpty { center.removePending(identifiers: Array(stale)) }
    }
}
