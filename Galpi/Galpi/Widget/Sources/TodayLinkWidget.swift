//
//  TodayLinkWidget.swift
//  GalpiWidget
//
//  Created by euijjang97 on 12/9/26.
//

import GalpiKit
import LinkBoxPresentation
import SwiftData
import SwiftUI
import WidgetKit

/// 홈·잠금화면의 '오늘의 갈피' — 안 읽은 갈피 하나를 하루 동안 꺼내 보여준다.
@main
struct TodayLinkWidget: Widget {

    // MARK: - Body

    var body: some WidgetConfiguration {
        StaticConfiguration(kind: Constants.kind, provider: TodayLinkProvider()) { entry in
            TodayLinkWidgetView(entry: entry)
        }
        .configurationDisplayName("오늘의 갈피")
        .description("안 읽은 갈피 하나를 매일 꺼내 보여줘요.")
        .supportedFamilies([
            .systemSmall,
            .systemMedium,
            .accessoryRectangular,
            .accessoryInline,
        ])
    }
}

/// 위젯이 그리는 한 시점. 모델 객체는 프로세스 밖으로 못 넘기므로 값만 담는다.
struct TodayLinkEntry: TimelineEntry {

    // MARK: - Property

    let date: Date

    /// 안 읽은 갈피가 없으면 `nil` — 빈 상태를 그린다.
    let link: TodayLinkItem?
}

struct TodayLinkItem: Sendable {

    // MARK: - Property

    let id: UUID
    let title: String
    let host: String
    let savedAt: Date
}

struct TodayLinkProvider: TimelineProvider {

    // MARK: - Function

    func placeholder(in context: Context) -> TodayLinkEntry {
        TodayLinkEntry(
            date: .now,
            link: TodayLinkItem(
                id: UUID(),
                title: "저장한 건 다시 돌아온다",
                host: "galpi.app",
                savedAt: .now
            )
        )
    }

    func getSnapshot(in context: Context, completion: @escaping (TodayLinkEntry) -> Void) {
        let entry = Self.loadEntry(at: .now)
        completion(entry)
    }

    func getTimeline(
        in context: Context,
        completion: @escaping (Timeline<TodayLinkEntry>) -> Void
    ) {
        let now = Date.now
        let calendar = Calendar.current
        // 하루에 한 번만 바뀌는 위젯이라 다음 자정에 다시 고른다. 앱 안의 변화는
        // 앱이 백그라운드로 갈 때 `reloadAllTimelines` 로 따로 반영한다.
        let midnight = calendar.date(
            byAdding: .day,
            value: 1,
            to: calendar.startOfDay(for: now)
        ) ?? now.addingTimeInterval(Constants.dayInterval)
        completion(Timeline(entries: [Self.loadEntry(at: now)], policy: .after(midnight)))
    }

    /// App Group 스토어를 CloudKit 미러링 없이 열어 읽기만 한다 — 미러링은 앱 몫이고,
    /// 위젯 프로세스에서 켜면 짧은 수명 안에 동기화 스택만 띄웠다 내린다.
    private static func loadEntry(at date: Date) -> TodayLinkEntry {
        guard let container = try? GalpiModelContainer.make(cloudKitEnabled: false) else {
            return TodayLinkEntry(date: date, link: nil)
        }
        let context = ModelContext(container)
        let candidates = (try? context.fetch(
            FetchDescriptor<GalpiKit.Link>(predicate: #Predicate { $0.lastViewedAt == nil })
        )) ?? []
        let link = TodayLinkPicker.pick(from: candidates, on: date).map {
            TodayLinkItem(
                id: $0.id,
                title: LinkFormat.title($0),
                host: LinkFormat.wrappable(host: LinkFormat.host($0)),
                savedAt: $0.createdAt
            )
        }
        return TodayLinkEntry(date: date, link: link)
    }
}

fileprivate enum Constants {

    /// 위젯 종류 식별자 — 바꾸면 사용자가 이미 올려 둔 위젯이 사라진다.
    static let kind = "com.app.galpi.widget.today"

    /// 달력 계산이 실패했을 때만 쓰는 하루 길이.
    static let dayInterval: TimeInterval = 86_400
}
