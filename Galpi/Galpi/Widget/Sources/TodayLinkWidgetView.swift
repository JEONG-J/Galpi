//
//  TodayLinkWidgetView.swift
//  GalpiWidget
//
//  Created by euijjang97 on 12/9/26.
//

import GalpiDesignSystem
import GalpiKit
import LinkBoxPresentation
import SwiftUI
import WidgetKit

/// '오늘의 갈피' 위젯 화면 — 크기마다 같은 내용을 담고, 넘치면 덜 중요한 줄부터 뺀다.
///
/// 글자는 잘리면 안 된다. 그래서 줄 수를 막지 않고 `ViewThatFits` 로
/// 머리말 → 출처 → 저장 경과 순으로 덜어 내고, 그래도 넘치는 아주 긴 제목만 글자를 줄인다.
struct TodayLinkWidgetView: View {

    // MARK: - Property

    let entry: TodayLinkEntry

    @Environment(\.widgetFamily) private var family

    // MARK: - Body

    var body: some View {
        content
            // 빈 상태는 URL 을 걸지 않는다 — 탭하면 앱이 홈으로 열린다.
            .widgetURL(entry.link.map { GalpiDeepLink.link($0.id).url })
            .containerBackground(for: .widget) { GalpiColor.surface }
    }

    @ViewBuilder
    private var content: some View {
        switch family {
        case .accessoryInline:
            inline
        case .accessoryRectangular:
            TodayLinkCard(entry: entry, titleSize: 15, metaSize: 12, showsHeader: false)
                .frame(maxWidth: .infinity, alignment: .leading)
        case .systemMedium:
            TodayLinkCard(entry: entry, titleSize: 18, metaSize: 13, showsHeader: true)
        default:
            TodayLinkCard(entry: entry, titleSize: 15, metaSize: 12, showsHeader: true)
        }
    }

    /// 한 줄만 허락되는 자리 — 제목이 다 안 들어가면 짧은 안내로 바꾼다(말줄임 금지).
    private var inline: some View {
        ViewThatFits(in: .horizontal) {
            if let link = entry.link {
                Text(link.title)
                Text("오늘의 갈피가 기다려요")
            } else {
                Text("다 읽었어요")
            }
        }
    }
}

/// 홈 화면 small·medium 과 잠금화면 rectangular 가 같이 쓰는 본문.
private struct TodayLinkCard: View {

    // MARK: - Property

    let entry: TodayLinkEntry
    let titleSize: CGFloat
    let metaSize: CGFloat
    let showsHeader: Bool

    @Environment(\.widgetRenderingMode) private var renderingMode

    /// 잠금화면(vibrant)·틴트(accented)에서는 시스템이 색을 다시 칠한다. 브랜드 색을 그대로
    /// 넘기면 밝기 기준으로 흐려지므로 위계만 남긴 시스템 스타일을 쓴다.
    private var isFullColor: Bool { renderingMode == .fullColor }

    private var primaryStyle: AnyShapeStyle {
        isFullColor ? AnyShapeStyle(GalpiColor.text) : AnyShapeStyle(.primary)
    }

    private var secondaryStyle: AnyShapeStyle {
        isFullColor ? AnyShapeStyle(GalpiColor.textSecondary) : AnyShapeStyle(.secondary)
    }

    private var accentStyle: AnyShapeStyle {
        isFullColor ? AnyShapeStyle(GalpiColor.main) : AnyShapeStyle(.primary)
    }

    // MARK: - Body

    var body: some View {
        ViewThatFits(in: .vertical) {
            if let link = entry.link {
                layout(header: showsHeader, link: link, host: true, saved: true)
                layout(header: false, link: link, host: true, saved: true)
                layout(header: false, link: link, host: false, saved: true)
                layout(header: false, link: link, host: false, saved: false)
                // 마지막 수단 — 아주 긴 제목도 끝까지 보이게 글자만 줄인다.
                // `title(_:)` 의 세로 고정 크기를 빼야 줄어들 자리가 생긴다.
                Text(link.title)
                    .galpiFont(titleSize, .bold)
                    .foregroundStyle(primaryStyle)
                    .minimumScaleFactor(Constants.minimumTitleScale)
                    .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
            } else {
                empty(header: showsHeader)
                empty(header: false)
            }
        }
    }

    // MARK: - Function

    private func layout(header: Bool, link: TodayLinkItem, host: Bool, saved: Bool) -> some View {
        VStack(alignment: .leading, spacing: Constants.spacing) {
            if header { self.header }
            title(link.title)
            Spacer(minLength: 0)
            if host { meta(link.host) }
            if saved {
                meta("\(LinkFormat.relativeDay(link.savedAt, now: entry.date)) 저장")
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
    }

    private func empty(header: Bool) -> some View {
        VStack(alignment: .leading, spacing: Constants.spacing) {
            if header { self.header }
            title("다 읽었어요")
            meta("안 읽은 갈피가 하나도 없어요.")
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
    }

    private var header: some View {
        Label("오늘의 갈피", systemImage: "bookmark.fill")
            .galpiFont(metaSize, .semibold)
            .foregroundStyle(accentStyle)
            .widgetAccentable()
    }

    private func title(_ text: String) -> some View {
        Text(text)
            .galpiFont(titleSize, .bold)
            .foregroundStyle(primaryStyle)
            .fixedSize(horizontal: false, vertical: true)
    }

    private func meta(_ text: String) -> some View {
        Text(text)
            .galpiFont(metaSize, .medium)
            .foregroundStyle(secondaryStyle)
            .fixedSize(horizontal: false, vertical: true)
    }
}

fileprivate enum Constants {

    /// 줄 사이 간격.
    static let spacing: CGFloat = 4

    /// 제목을 줄일 수 있는 하한 — 이보다 작으면 위젯에서 읽기 어렵다.
    static let minimumTitleScale: CGFloat = 0.5
}
