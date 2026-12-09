//
//  LinkReminderTime.swift
//  GalpiKit
//
//  Created by euijjang97 on 12/9/26.
//

import Foundation

/// "나중에 알림"의 빠른 선택지.
public enum LinkReminderPreset: CaseIterable, Sendable {
    case tonight
    case tomorrowMorning
    case weekend

    public var title: String {
        switch self {
        case .tonight: "오늘 저녁"
        case .tomorrowMorning: "내일 아침"
        case .weekend: "주말"
        }
    }

    public var symbol: String {
        switch self {
        case .tonight: "moon"
        case .tomorrowMorning: "sunrise"
        case .weekend: "calendar"
        }
    }
}

/// 빠른 선택지가 가리키는 시각 계산. 알림 센터·현재 시각을 건드리지 않는 순수 함수다.
public enum LinkReminderTime {

    // MARK: - Property

    public static let eveningHour = 19
    public static let morningHour = 8
    public static let weekendHour = 10

    // MARK: - Function

    public static func date(
        for preset: LinkReminderPreset,
        now: Date,
        calendar: Calendar = .current
    ) -> Date? {
        switch preset {
        case .tonight: tonight(now: now, calendar: calendar)
        case .tomorrowMorning: tomorrowMorning(now: now, calendar: calendar)
        case .weekend: weekend(now: now, calendar: calendar)
        }
    }

    /// 오늘 19시. 이미 지났거나 같으면 내일 19시.
    public static func tonight(now: Date, calendar: Calendar) -> Date? {
        guard let today = calendar.date(
            bySettingHour: eveningHour, minute: 0, second: 0, of: now
        ) else { return nil }
        if today > now { return today }
        return calendar.date(byAdding: .day, value: 1, to: today)
    }

    /// 내일 8시.
    public static func tomorrowMorning(now: Date, calendar: Calendar) -> Date? {
        guard let tomorrow = calendar.date(byAdding: .day, value: 1, to: now) else { return nil }
        return calendar.date(bySettingHour: morningHour, minute: 0, second: 0, of: tomorrow)
    }

    /// 지금 이후 가장 가까운 토요일 10시 — 토요일 10시 전이면 오늘, 지났으면 다음 주 토요일.
    public static func weekend(now: Date, calendar: Calendar) -> Date? {
        calendar.nextDate(
            after: now,
            matching: DateComponents(hour: weekendHour, minute: 0, second: 0, weekday: 7),
            matchingPolicy: .nextTime
        )
    }
}
