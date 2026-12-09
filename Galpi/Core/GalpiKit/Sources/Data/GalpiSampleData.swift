//
//  GalpiSampleData.swift
//  GalpiKit
//
//  Created by euijjang97 on 9/1/26.
//

#if DEBUG
import Foundation

/// 시안(`Galpi.pen`)에 그려진 내용을 그대로 넣어 두는 개발용 시드.
///
/// 릴리스 빌드에는 포함되지 않는다. 실제 첫 실행은 비어 있는 게 맞고, 그 상태의 빈 화면도
/// 화면마다 따로 그려 두었다.
public enum GalpiSampleData {

    // MARK: - Function

    /// 스토어가 비어 있을 때만 채운다. 두 번 실행해도 중복되지 않는다.
    @MainActor
    public static func seedIfEmpty(repository: any LinkRepository, now: Date = .now) throws {
        guard try repository.links(matching: .all, includeArchived: true, limit: 1).isEmpty else {
            return
        }

        let folders = [
            Folder(name: "요리", color: .green, iconName: "fork.knife", sortOrder: 0),
            Folder(name: "여행", color: .orange, iconName: "airplane", sortOrder: 1),
            Folder(name: "쇼핑", color: .pink, iconName: "bag.fill", sortOrder: 2),
            Folder(name: "건강", color: .blue, iconName: "figure.run", sortOrder: 3),
        ]
        folders.forEach(repository.insert)
        let (cooking, travel, shopping, health) = (folders[0], folders[1], folders[2], folders[3])

        func daysAgo(_ days: Int) -> Date { now.addingTimeInterval(-Double(days) * 86_400) }
        // 이번 주 저장·읽음으로 잡히도록 오늘 안의 시각을 쓴다.
        func minutesAgo(_ minutes: Int) -> Date { now.addingTimeInterval(-Double(minutes) * 60) }
        func tags(_ names: String...) throws -> [Tag] {
            try names.map { try repository.tag(named: $0) }
        }

        // 미열람 캐러셀 — 오래 묵은 순서가 그대로 보인다.
        let unread = [
            Link(
                urlString: "https://tripnote-magazine.com/jeju-east-course",
                title: "제주 동쪽 2박 3일 여행 코스",
                summary: "성산일출봉에서 시작해 우도와 세화 해변까지 동쪽 해안을 따라 도는 일정. "
                    + "이동 거리가 짧아 버스만으로도 충분히 다닐 수 있다.",
                createdAt: daysAgo(21),
                folder: travel,
                tags: try tags("제주여행")
            ),
            Link(
                urlString: "https://homefit-daily.net/beginner-20min",
                title: "홈트 초보 20분 전신 루틴",
                createdAt: daysAgo(4),
                folder: health,
                tags: try tags("홈트")
            ),
            Link(
                urlString: "https://moneybasic-letter.com/first-salary",
                title: "사회초년생 첫 월급 관리법",
                createdAt: daysAgo(3),
                tags: try tags("재테크기초")
            ),
            Link(
                urlString: "https://roomlog-mag.com/living-room-items",
                title: "거실 셀프 인테리어 소품 추천",
                createdAt: minutesAgo(20),
                folder: shopping,
                tags: try tags("인테리어", "가성비")
            ),
        ]

        // 최근 저장 — 이미 읽은 링크들.
        let read = [
            Link(
                urlString: "https://weekendtable-recipe.com/french-toast",
                title: "주말 브런치 프렌치토스트 레시피",
                summary: "식빵을 달걀물에 충분히 적신 뒤 버터를 두른 팬에 약불로 굽는 게 핵심이다. "
                    + "우유와 설탕 비율부터 시나몬 토핑까지 10분 안에 끝나는 순서로 정리했다.",
                memo: "토요일 아침에 해 먹기 — 식빵이랑 메이플 시럽 미리 사 두기",
                createdAt: minutesAgo(40),
                viewCount: 2,
                lastViewedAt: minutesAgo(10),
                isFavorite: true,
                folder: cooking,
                tags: try tags("주말요리")
            ),
            Link(
                urlString: "https://tripnote-magazine.com/jeju-stay-best7",
                title: "제주 감성 숙소 BEST 7",
                createdAt: minutesAgo(90),
                viewCount: 1,
                lastViewedAt: minutesAgo(60),
                folder: travel,
                tags: try tags("제주여행")
            ),
            Link(
                urlString: "https://smartbuy-review.net/cordless-vacuum",
                title: "가성비 무선 청소기 비교",
                createdAt: minutesAgo(150),
                viewCount: 1,
                lastViewedAt: minutesAgo(120),
                folder: shopping,
                tags: try tags("가성비")
            ),
            Link(
                urlString: "https://weekendtable-recipe.com/kimchi-stew",
                title: "실패 없는 김치찌개 황금 레시피",
                createdAt: daysAgo(5),
                viewCount: 3,
                lastViewedAt: daysAgo(1),
                isFavorite: true,
                folder: cooking,
                tags: try tags("주말요리")
            ),
            // 폴더 미지정 = 미분류.
            Link(
                urlString: "https://lifetip-note.com/closet-organizing",
                title: "옷장 정리 꿀팁 모음",
                createdAt: daysAgo(9),
                viewCount: 1,
                lastViewedAt: daysAgo(2),
                tags: try tags("생활팁")
            ),
            Link(
                urlString: "https://tripnote-magazine.com/jeju-food-map",
                title: "제주 흑돼지 맛집 지도",
                createdAt: daysAgo(11),
                viewCount: 2,
                lastViewedAt: daysAgo(9),
                folder: travel,
                tags: try tags("제주여행", "맛집")
            ),
            Link(
                urlString: "https://cinema-letter.net/must-watch-10",
                title: "올해 꼭 볼 영화 10편",
                createdAt: daysAgo(12),
                viewCount: 1,
                lastViewedAt: daysAgo(10),
                tags: try tags("영화추천")
            ),
        ]

        (unread + read).forEach(repository.insert)
        try repository.save()
    }
}
#endif
