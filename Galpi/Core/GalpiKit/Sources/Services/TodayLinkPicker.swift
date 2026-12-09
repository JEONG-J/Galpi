//
//  TodayLinkPicker.swift
//  GalpiKit
//
//  Created by euijjang97 on 12/9/26.
//

import Foundation

/// 위젯의 '오늘의 갈피' 한 건을 고른다.
///
/// 같은 날에는 몇 번을 다시 그려도 같은 갈피가 나와야 한다 — 타임라인이 하루에도 여러 번
/// 새로 고쳐지므로 무작위로 고르면 볼 때마다 바뀐다. 날짜 순번을 시드로 써서 날이 바뀔 때마다
/// 안 읽은 갈피를 오래된 것부터 한 칸씩 돌려 보여준다.
public enum TodayLinkPicker {

    // MARK: - Function

    /// 안 읽은 갈피 중 `date` 가 속한 날의 한 건. 후보가 없으면 `nil`.
    ///
    /// 미열람 기준은 홈의 '아직 안 읽은 갈피'와 같다 — 한 번도 열지 않았고 보관 처리되지 않은 것.
    public static func pick(
        from candidates: [Link],
        on date: Date,
        calendar: Calendar = .current
    ) -> Link? {
        // 저장 순서(같으면 id)로 못 박아야 가져온 순서가 달라도 같은 날 같은 갈피가 나온다.
        let unread = candidates
            .filter { $0.isUnread && !$0.isArchived }
            .sorted { ($0.createdAt, $0.id.uuidString) < ($1.createdAt, $1.id.uuidString) }
        guard !unread.isEmpty else { return nil }

        let day = calendar.ordinality(of: .day, in: .era, for: date) ?? 0
        return unread[day % unread.count]
    }
}
