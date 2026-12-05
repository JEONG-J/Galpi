//
//  LinkEntity.swift
//  GalpiKit
//
//  Created by euijjang97 on 12/4/26.
//

import AppIntents
import CoreSpotlight
import Foundation

/// 저장한 갈피 한 건을 단축어·Spotlight·Apple Intelligence 에 내보내는 값.
///
/// `Link`(`@Model`)를 그대로 넘기지 않는 이유는 `@Model` 이 `Sendable` 이 아니고 MainActor 에
/// 묶인 `ModelContext` 에 매여 있기 때문이다. 격리 경계는 이 값 타입에서 끊는다.
public struct LinkEntity: AppEntity, IndexedEntity, Sendable {

    // MARK: - Property

    public static var typeDisplayRepresentation: TypeDisplayRepresentation {
        TypeDisplayRepresentation(name: "갈피", numericFormat: "갈피 \(placeholder: .int)개")
    }

    public static var defaultQuery = LinkEntityQuery()

    public let id: UUID

    @Property(title: "제목") public var title: String
    @Property(title: "링크") public var urlString: String
    @Property(title: "저장한 날") public var createdAt: Date

    /// 단축어 파라미터로 낼 필요가 없고 `attributeSet` 만 쓰는 값들.
    public let summary: String?
    public let memo: String?
    public let tagNames: [String]
    public let folderName: String?
    public let host: String

    public var displayRepresentation: DisplayRepresentation {
        DisplayRepresentation(
            // `Link.displayTitle` 과 같은 규칙 — 제목이 비면 호스트로 대신한다.
            title: "\(title.isEmpty ? host : title)",
            subtitle: "\(folderName ?? Folder.unfiledName)"
        )
    }

    /// `@Property(indexingKey:)` 를 쓰지 않고 직접 채운다 — `PartialKeyPath` 는 옵셔널 여부를
    /// 컴파일 시점에 맞춰 주지 못해(`contentURL` 은 `URL?`) 런타임에 어긋날 수 있다.
    ///
    /// `thumbnailData` 는 v1 에서 **일부러** 색인하지 않는다. `Link.thumbnailData` 는
    /// `@Attribute(.externalStorage)` 라 읽을 때마다 별 파일을 타고, 전량 재색인이 1,000건을
    /// 돌면 썸네일 1,000개를 메모리에 올린다. 후속 작업에서 청크로 나눠 넣는다.
    public var attributeSet: CSSearchableItemAttributeSet {
        let set = defaultAttributeSet
        set.contentURL = URL(string: urlString)
        set.contentDescription = summary ?? memo
        set.keywords = tagNames
        set.contentCreationDate = createdAt
        // 사용자에게 보이는 '묶음 이름'만 폴더명으로 채운다. `domainIdentifier` 는
        // `deleteAppEntities(ofType:)` 가 기준으로 삼는 값이라 폴더명으로 덮어쓰면
        // '모든 데이터 삭제' 뒤에도 색인에 남는 항목이 생길 수 있다 — 시스템 값을 그대로 둔다.
        set.containerDisplayName = folderName
        return set
    }

    // MARK: - Function

    /// MainActor 에서만 부른다 — `Link`(`@Model`)를 읽기 때문이다.
    @MainActor
    public init(_ link: Link) {
        id = link.id
        summary = link.summary
        memo = link.memo
        tagNames = (link.tags ?? []).map(\.name)
        folderName = link.folder?.name
        host = link.url?.host() ?? link.urlString

        title = link.title
        urlString = link.urlString
        createdAt = link.createdAt
    }
}

extension LinkEntity: URLRepresentableEntity {

    /// Spotlight 결과를 누르면 앱이 이미 들고 있는 딥링크 경로로 들어온다 —
    /// `RootView.onOpenURL` → `GalpiDeepLink` → 홈 탭 상세. 라우팅 코드가 새로 필요하지 않다.
    public static var urlRepresentation: URLRepresentation {
        "galpi://link/\(.id)"
    }
}
