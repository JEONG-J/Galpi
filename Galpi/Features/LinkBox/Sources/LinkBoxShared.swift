//
//  LinkBoxShared.swift
//  LinkBoxPresentation
//
//  Created by euijjang97 on 9/1/26.
//

import GalpiDesignSystem
import GalpiKit
import SwiftUI

/// `SwiftUI.Link` 와 이름이 겹쳐 매번 모듈 한정이 필요하다. 현재 모듈 선언이 우선하므로
/// 여기 한 줄로 모듈 전체에서 `Link` 를 도메인 모델로 고정한다.
typealias Link = GalpiKit.Link

// MARK: - 상수

fileprivate enum Constants {

    /// 링크 행 썸네일 한 변 — Dynamic Type 배율이 얹힌다.
    static let thumbnailSize: CGFloat = 44

    /// 링크 행 썸네일 반경 — 소형 썸네일 규칙 `floor(size / 3)`.
    static let thumbnailRadius: CGFloat = 14

    /// 미열람 카드 폭·썸네일 높이 — 배율이 얹히고 상한에서 멈춘다.
    /// SE(콘텐츠 폭 343)에서 첫 카드 196 + 간격 12 뒤로 다음 카드가 135 보여 스크롤 단서가 된다.
    static let unreadCardWidth: CGFloat = 196
    static let unreadThumbnailHeight: CGFloat = 104

    /// 도형에 허용하는 배율 상한(×1.6). 글자는 상한 없이 끝까지 커지지만, 카드·썸네일에
    /// ×2.35 를 그대로 먹이면 캐러셀에 한 장도 들어오지 않는다.
    static let unreadCardWidthLimit: CGFloat = 314
    static let unreadThumbnailHeightLimit: CGFloat = 166

    /// '돌아온 갈피' 점 표식 지름 — 장식이라 배율을 얹지 않는다.
    static let returnMarkSize: CGFloat = 7

    /// 썸네일과 제목 사이 간격.
    static let thumbnailSpacing: CGFloat = 12

    /// 링크 행의 좌우 여백 — `List` 의 `listRowInsets` 가 쓴다.
    static let rowHorizontalInset: CGFloat = 14

    /// 링크 행의 상하 여백.
    static let rowVerticalInset: CGFloat = 11
}

// MARK: - 표시 형식

/// 위젯(`GalpiWidget`)도 앱과 같은 표기를 쓰도록 공개한다.
public enum LinkFormat {

    /// 시안의 '3일 전' · '1주 전' 표기.
    public static func relativeDay(
        _ date: Date,
        now: Date = .now,
        calendar: Calendar = .current
    ) -> String {
        let days = calendar.dateComponents(
            [.day],
            from: calendar.startOfDay(for: date),
            to: calendar.startOfDay(for: now)
        ).day ?? 0

        return switch days {
        case ..<0: "예정"
        case 0: "오늘"
        case 1..<7: "\(days)일 전"
        case 7..<30: "\(days / 7)주 전"
        case 30..<365: "\(days / 30)개월 전"
        default: "\(days / 365)년 전"
        }
    }

    /// 시안의 출처 표기 — `www.` 를 뗀 호스트.
    public static func host(_ link: GalpiKit.Link) -> String {
        guard var host = link.url?.host() else { return link.urlString }
        if host.hasPrefix("www.") { host.removeFirst(4) }
        return host
    }

    /// 도메인은 한 단어라 감기면 'apple.co/m' 처럼 가운데서 쪼개진다. 점 뒤에 폭 없는 공백을
    /// 끼워 폭을 넘을 때만 'example.' / 'com' 처럼 점에서 감기게 한다. 화면 표시 전용 —
    /// VoiceOver 라벨에는 원래 호스트를 쓴다.
    public static func wrappable(host: String) -> String {
        host.replacingOccurrences(of: ".", with: ".\u{200B}")
    }

    /// 제목이 비어 대신 띄우는 호스트도 점에서 감기게 한 표시 전용 제목.
    public static func title(_ link: GalpiKit.Link) -> String {
        link.title.isEmpty ? wrappable(host: link.displayTitle) : link.title
    }

    /// 메타 줄의 '약 N분'. 읽기 시간을 모르면 `nil` — 자리째 그리지 않는다.
    static func readingTime(_ link: Link) -> String? {
        link.estimatedReadingMinutes.map { "약 \($0)분" }
    }

    /// VoiceOver 라벨 뒤에 붙이는 읽기 시간. 모르면 빈 문자열.
    static func spokenReadingTime(_ link: Link) -> String {
        link.estimatedReadingMinutes.map { ", 읽는 데 약 \($0)분" } ?? ""
    }

    /// 시안의 폴더 라벨 — 폴더가 없으면 '미분류'.
    static func folderName(_ link: Link) -> String {
        link.folder?.name ?? Folder.unfiledName
    }
}

extension Folder {
    var pastel: GalpiPastel { GalpiPastel(name: colorName) }
}

extension Link {
    /// 썸네일 자리에 얹을 글리프. 폴더 아이콘이 있으면 그걸, 없으면 출처 심볼을 쓴다.
    var glyphSymbol: String { folder?.iconName ?? sourceApp.symbolName }

    var pastel: GalpiPastel { folder.map(\.pastel) ?? .gray }
}

// MARK: - 미열람 카드

/// 홈 상단 캐러셀 카드 — 기본 배율에서 196pt 폭, 폴더색 썸네일 띠 104pt, 반경 20.
struct UnreadLinkCard: View {

    // MARK: - Property

    let link: Link

    // 카드 폭·썸네일 높이는 글자가 아니라 도형이라 배율에 상한을 둔다.
    @ScaledMetric(relativeTo: .body) private var cardWidth = Constants.unreadCardWidth
    @ScaledMetric(relativeTo: .body) private var thumbnailHeight = Constants.unreadThumbnailHeight

    // MARK: - Body

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            // 썸네일은 자기 모서리를 깎지 않는다 — 위 두 모서리는 카드의 `clipShape` 가
            // 함께 깎고, 아래 두 모서리는 각진 채로 텍스트 블록과 붙어야 한다.
            GalpiThumbnail(
                imageData: link.thumbnailData,
                symbol: link.glyphSymbol,
                cornerRadius: 0,
                glyphSize: 30,
                pastel: link.pastel
            )
            .frame(height: min(thumbnailHeight, Constants.unreadThumbnailHeightLimit))

            VStack(alignment: .leading, spacing: 7) {
                // 제목은 전부 보이게 감는다. 카드 높이는 캐러셀이 가장 긴 카드에 맞춰 통일한다.
                Text(LinkFormat.title(link))
                    .galpiFont(15, .bold)
                    .foregroundStyle(GalpiColor.text)
                    .frame(maxWidth: .infinity, alignment: .leading)

                Text(LinkFormat.wrappable(host: LinkFormat.host(link)))
                    .galpiFont(12, .medium)
                    .foregroundStyle(GalpiColor.textSecondary)

                HStack(spacing: 6) {
                    // '돌아온 갈피' 표식 — 코랄은 이 점과 홈 히어로 리본에만 쓴다.
                    // 뜻은 카드 라벨의 '안 읽음'이 전하므로 점은 VoiceOver 에서 숨긴다.
                    Circle()
                        .fill(GalpiColor.returnAccent)
                        .frame(width: Constants.returnMarkSize, height: Constants.returnMarkSize)
                        .accessibilityHidden(true)

                    // 폭이 모자라면 '약 N분'이 다음 줄로 감긴다 — 말줄임하지 않는다.
                    Text(
                        [LinkFormat.relativeDay(link.createdAt), LinkFormat.readingTime(link)]
                            .compactMap { $0 }
                            .joined(separator: " · ")
                    )
                        .galpiFont(12, .medium)
                        .foregroundStyle(GalpiColor.textSecondary)
                        .fixedSize(horizontal: false, vertical: true)
                }
            }
            .padding(12)
        }
        .frame(width: min(cardWidth, Constants.unreadCardWidthLimit), alignment: .topLeading)
        // 캐러셀이 높이를 고정해 주면 그 높이까지 늘어나 이웃 카드와 아랫단을 맞춘다.
        .frame(maxHeight: .infinity, alignment: .top)
        // 카드 배경만으로는 썸네일의 채워진 배경이 위 두 모서리를 사각으로 덮는다.
        // 폴더색 띠의 위 두 모서리도 이 클립이 카드 반경대로 둥글게 깎는다.
        .clipShape(.rect(cornerRadius: GalpiRadius.prominent))
        .galpiCard(cornerRadius: GalpiRadius.prominent, shadow: .tinted(link.pastel))
        .accessibilityElement(children: .combine)
        .accessibilityLabel(
            "\(link.displayTitle), \(LinkFormat.host(link)), "
                + "\(LinkFormat.relativeDay(link.createdAt)) 저장, 안 읽음"
                + LinkFormat.spokenReadingTime(link)
        )
    }
}

// MARK: - 링크 행

/// '최근 저장' 리스트와 검색 결과가 함께 쓰는 `List` 행 본문.
///
/// 좌우·상하 여백은 행이 직접 갖지 않는다 — `List` 가 `listRowInsets` 로 잡아야
/// 구분선 inset 과 스와이프 영역이 행 크기와 어긋나지 않는다.
struct LinkRow: View {

    // MARK: - Property

    let link: Link

    // 최대 배율에서 제목 두 줄이 썸네일보다 커지면 행이 어긋난다. 썸네일도 같이 키운다.
    @ScaledMetric(relativeTo: .body) private var thumbnailSize = Constants.thumbnailSize
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize

    // MARK: - Body

    var body: some View {
        Group {
            // 접근성 글자 크기에서는 커진 썸네일이 행 폭의 1/3 을 먹어 'apple.c/om' 처럼
            // 단어 가운데서 감긴다. 썸네일·표시를 윗줄에 두고 글자에 행 폭을 다 준다.
            if dynamicTypeSize.isAccessibilitySize {
                VStack(alignment: .leading, spacing: Constants.thumbnailSpacing) {
                    HStack(spacing: Constants.thumbnailSpacing) {
                        thumbnail
                        Spacer(minLength: 0)
                        statusMarks
                    }
                    details
                }
            } else {
                HStack(spacing: Constants.thumbnailSpacing) {
                    thumbnail
                    details
                    statusMarks
                }
            }
        }
        .accessibilityElement(children: .combine)
        .accessibilityLabel(
            "\(link.displayTitle), \(LinkFormat.host(link)), \(LinkFormat.folderName(link))"
                + (link.isPinned ? ", 상단 고정됨" : "")
                + (link.isUnread ? ", 안 읽음" : "")
                + (link.remindAt != nil ? ", 알림 예약됨" : "")
                + LinkFormat.spokenReadingTime(link)
        )
    }

    // MARK: - Function

    private var thumbnail: some View {
        GalpiThumbnail(
            imageData: link.thumbnailData,
            symbol: link.glyphSymbol,
            cornerRadius: Constants.thumbnailRadius,
            glyphSize: 20,
            pastel: link.pastel
        )
        .frame(width: thumbnailSize, height: thumbnailSize)
    }

    private var details: some View {
        VStack(alignment: .leading, spacing: 3) {
            Text(LinkFormat.title(link))
                .galpiFont(14, .semibold)
                .foregroundStyle(GalpiColor.text)

            // 한 줄에 안 들어가면 점을 빼고 두 줄로 내린다 — 어느 쪽도 말줄임하지 않는다.
            ViewThatFits(in: .horizontal) {
                HStack(spacing: 5) {
                    Text(LinkFormat.host(link))
                    Circle()
                        .fill(GalpiColor.textTertiary)
                        .frame(width: 3, height: 3)
                    Text(LinkFormat.folderName(link))
                    if let readingTime = LinkFormat.readingTime(link) {
                        Circle()
                            .fill(GalpiColor.textTertiary)
                            .frame(width: 3, height: 3)
                        Text(readingTime)
                    }
                }
                .fixedSize()

                VStack(alignment: .leading, spacing: 2) {
                    Text(LinkFormat.wrappable(host: LinkFormat.host(link)))
                    Text(LinkFormat.folderName(link))
                    if let readingTime = LinkFormat.readingTime(link) {
                        Text(readingTime)
                    }
                }
                // `ViewThatFits` 가 마지막 후보에 한 줄 높이만 주면 말줄임이 생긴다 — 높이는
                // 글자가 원하는 만큼 받는다.
                .fixedSize(horizontal: false, vertical: true)
            }
            .galpiFont(12, .medium)
            .foregroundStyle(GalpiColor.textSecondary)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    @ViewBuilder
    private var statusMarks: some View {
        if link.isPinned {
            Image(systemName: "pin.fill")
                .galpiFont(11, .semibold)
                .foregroundStyle(GalpiPastel.orange.foreground)
                .accessibilityHidden(true)
        }

        if link.remindAt != nil {
            Image(systemName: "bell.fill")
                .galpiFont(11, .semibold)
                .foregroundStyle(GalpiColor.textSecondary)
                .accessibilityHidden(true)
        }

        if link.isUnread {
            Image(systemName: "bookmark.fill")
                .galpiFont(11, .semibold)
                .foregroundStyle(GalpiColor.main)
                .accessibilityHidden(true)
        }
    }
}

// MARK: - 링크 목록 행

/// `List` 안의 링크 한 줄 — 탭하면 상세, 오른→왼쪽 스와이프에 상단 고정·삭제가 함께 열린다.
///
/// 스와이프는 VoiceOver 로 닿지 않으므로 같은 두 동작을 커스텀 액션으로도 연다.
struct LinkListRow: View {

    // MARK: - Property

    let link: Link
    let useCases: GalpiUseCases
    let onTogglePin: (Link) -> Void
    let onDelete: (Link) -> Void

    // 구분선은 썸네일 오른쪽에서 시작한다 — `LinkRow` 의 썸네일과 같은 배율을 얹어야
    // 큰 글자에서 선이 썸네일 안쪽으로 파고들지 않는다.
    @ScaledMetric(relativeTo: .body) private var thumbnailSize = Constants.thumbnailSize
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize

    // MARK: - Body

    var body: some View {
        NavigationLink(value: LinkRoute.detail(link.id)) {
            LinkRow(link: link)
        }
        .linkReminderContextMenu(link: link, useCases: useCases)
        .listRowBackground(GalpiColor.surface)
        .listRowInsets(
            EdgeInsets(
                top: Constants.rowVerticalInset,
                leading: Constants.rowHorizontalInset,
                bottom: Constants.rowVerticalInset,
                trailing: Constants.rowHorizontalInset
            )
        )
        // 시안의 `GalpiSeparator(leadingInset: 70)` 자리 — 썸네일 오른쪽에서 선이 시작한다.
        // 접근성 글자 크기에서는 글자가 썸네일 아래 행 앞에서 시작하므로 선도 앞에서 긋는다.
        .alignmentGuide(.listRowSeparatorLeading) { _ in
            dynamicTypeSize.isAccessibilitySize ? 0 : thumbnailSize + Constants.thumbnailSpacing
        }
        // 먼저 선언한 버튼이 가장 바깥이자 풀 스와이프 대상이다. 삭제를 앞에 둬야
        // 화면에는 `[고정][삭제]` 로 놓이고, 끝까지 밀면 삭제 확인 다이얼로그로 이어진다.
        .swipeActions(edge: .trailing) {
            Button(role: .destructive) { onDelete(link) } label: {
                Label("삭제", systemImage: "trash")
            }
            .linkSwipeTint(.destructive)

            Button { onTogglePin(link) } label: {
                Label(pinActionTitle, systemImage: link.isPinned ? "pin.slash" : "pin.fill")
            }
            .linkSwipeTint(.pin)
        }
        .accessibilityAction(named: pinActionTitle) { onTogglePin(link) }
        .accessibilityAction(named: "삭제") { onDelete(link) }
    }

    // MARK: - Function

    private var pinActionTitle: String { link.isPinned ? "고정 해제" : "상단 고정" }
}

// MARK: - 스와이프 버튼 색

/// 스와이프 버튼의 역할별 색.
///
/// 루트 `.tint(GalpiColor.main)` 이 환경을 타고 내려와 `role: .destructive` 의 빨강까지
/// 덮으므로 스와이프 버튼은 각자 색을 명시해야 한다. 그 우회가 화면마다 복사되면 같은
/// 동작이 화면별로 다른 색이 되므로 역할 이름 하나로 모은다.
enum LinkSwipeRole {

    case destructive
    case pin

    var tint: Color {
        switch self {
        case .destructive: GalpiPastel.red.foreground
        // 목록 행의 고정 글리프와 같은 주황 — 주황은 '상단 고정' 하나만 뜻한다.
        case .pin: GalpiPastel.orange.foreground
        }
    }
}

extension View {

    /// 스와이프 버튼 색 — 루트 tint 를 역할 색으로 덮는다.
    func linkSwipeTint(_ role: LinkSwipeRole) -> some View {
        tint(role.tint)
    }
}

// MARK: - 행 동작

@MainActor
extension GalpiUseCases {

    /// 상단 고정 토글 — 링크 목록을 띄우는 화면들이 함께 쓴다.
    func togglePin(_ link: Link) {
        link.isPinned.toggle()
        try? repository.save()
    }
}

@MainActor
extension View {

    /// 스와이프 삭제가 부르는 확인 다이얼로그. 지운 뒤 `onDeleted` 로 목록 갱신을 알린다.
    ///
    /// 문구·형태는 상세 화면(`LinkDetailView`)의 삭제 확인과 같다.
    func linkDeleteConfirmation(
        target: Binding<Link?>,
        useCases: GalpiUseCases,
        onDeleted: @escaping () -> Void
    ) -> some View {
        confirmationDialog(
            "이 갈피를 삭제할까요?",
            isPresented: Binding(
                get: { target.wrappedValue != nil },
                set: { if !$0 { target.wrappedValue = nil } }
            ),
            titleVisibility: .visible
        ) {
            Button("삭제", role: .destructive) {
                guard let link = target.wrappedValue else { return }
                useCases.delete([link])
                target.wrappedValue = nil
                onDeleted()
            }
            Button("취소", role: .cancel) { target.wrappedValue = nil }
        }
    }
}
