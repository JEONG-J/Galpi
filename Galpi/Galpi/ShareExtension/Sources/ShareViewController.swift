//
//  ShareViewController.swift
//  GalpiShare
//
//  Created by euijjang97 on 9/1/26.
//

import GalpiDesignSystem
import GalpiKit
import LinkBoxPresentation
import SwiftData
import SwiftUI
import UniformTypeIdentifiers

/// 공유 시트에서 뜨는 저장 카드 — 시안 ⑤ 프레임.
///
/// 확장은 앱과 같은 App Group 스토어를 열어 곧바로 쓴다(설계 §7-①: 3초·2탭).
final class ShareViewController: UIViewController {

    // MARK: - Property

    /// 스토어를 메인 스레드 밖에서 미리 연다.
    ///
    /// 확장이 principal class 를 만드는 순간 시작하므로 `viewDidLoad` 보다 먼저 돈다.
    /// `ModelContainer` 는 `@unchecked Sendable` 이라 MainActor 로 넘겨도 된다.
    private let store = Task.detached(priority: .userInitiated) {
        try GalpiModelContainer.make()
    }

    // MARK: - Function

    override func viewDidLoad() {
        super.viewDidLoad()
        // 칠은 SwiftUI 루트가 맡는다. 호스팅 뷰를 첫 프레임 전에 붙여 시스템 시트에
        // 칠하지 않은 프레임이 남지 않게 한다.
        view.backgroundColor = .clear

        let root = ShareRootView(
            load: { [weak self] in
                await self?.loadContent() ?? .failure(message: Constants.storeFailure)
            },
            onFinish: { [weak self] in self?.complete() }
        )
        let hosting = UIHostingController(rootView: root)
        hosting.view.backgroundColor = .clear
        addChild(hosting)
        hosting.view.frame = view.bounds
        hosting.view.autoresizingMask = [.flexibleWidth, .flexibleHeight]
        view.addSubview(hosting.view)
        hosting.didMove(toParent: self)
    }

    /// `store` 가 이미 돌고 있으므로 전체 대기는 `max(URL 추출, 스토어 오픈)` 이다.
    private func loadContent() async -> ShareContent {
        let preprocessed = await extractPreprocessedPage()
        // JS 결과의 URL 은 대체용이다 — 공유 아이템이 넘긴 URL 이 늘 먼저다.
        guard let urlString = await extractURLString() ?? preprocessed?.urlString else {
            return .failure(message: "공유한 내용에서 링크를 찾지 못했어요.")
        }
        do {
            let useCases = GalpiUseCases(container: try await store.value)
            return .save(urlString: urlString, page: preprocessed?.page, useCases: useCases)
        } catch {
            return .failure(message: Constants.storeFailure)
        }
    }

    private var attachments: [NSItemProvider] {
        (extensionContext?.inputItems as? [NSExtensionItem])?
            .compactMap(\.attachments)
            .flatMap { $0 } ?? []
    }

    /// Safari 가 `GalpiSharePreprocessing.js` 를 돌려 넘긴 렌더된 페이지 내용.
    /// 다른 앱의 공유에는 이 첨부가 없어 `nil` 이다.
    private func extractPreprocessedPage() async -> (urlString: String?, page: LinkPageContent)? {
        for provider in attachments
        where provider.hasItemConformingToTypeIdentifier(UTType.propertyList.identifier) {
            guard let item = try? await provider.loadItem(
                forTypeIdentifier: UTType.propertyList.identifier
            ) as? NSDictionary,
                let results = item[NSExtensionJavaScriptPreprocessingResultsKey] as? NSDictionary
            else { continue }

            let value = { (key: String) in results[key] as? String }
            let page = LinkPageContent(
                title: value(PreprocessingKey.title),
                summaryDescription: value(PreprocessingKey.description),
                body: value(PreprocessingKey.body) ?? ""
            )
            return (value(PreprocessingKey.url), page)
        }
        return nil
    }

    /// 공유 아이템에서 URL 을 뽑는다. URL 첨부가 없으면 텍스트 안의 첫 링크를 쓴다.
    private func extractURLString() async -> String? {
        let attachments = attachments

        for provider in attachments
        where provider.hasItemConformingToTypeIdentifier(UTType.url.identifier) {
            if let url = try? await provider.loadItem(
                forTypeIdentifier: UTType.url.identifier
            ) as? URL {
                return url.absoluteString
            }
        }

        for provider in attachments
        where provider.hasItemConformingToTypeIdentifier(UTType.plainText.identifier) {
            guard let text = try? await provider.loadItem(
                forTypeIdentifier: UTType.plainText.identifier
            ) as? String else { continue }
            let detector = try? NSDataDetector(
                types: NSTextCheckingResult.CheckingType.link.rawValue
            )
            let range = NSRange(text.startIndex..., in: text)
            if let match = detector?.firstMatch(in: text, range: range)?.url {
                return match.absoluteString
            }
        }
        return nil
    }

    /// 중복이어도 앱으로 넘기지 않는다 — 공유 확장의 `extensionContext.open` 은 위젯에서만
    /// 동작해, 눌러도 Safari 에 머문다. 저장 카드가 안내와 닫기만 준다(`opensExistingLink`).
    private func complete() {
        extensionContext?.completeRequest(returningItems: [])
    }
}

/// 확장이 띄울 화면 — 저장 카드이거나, 띄울 수 없는 이유.
private enum ShareContent {
    case save(urlString: String, page: LinkPageContent?, useCases: GalpiUseCases)
    case failure(message: String)
}

/// 확장 루트. 시스템이 띄운 시트를 처음부터 카드 배경으로 채운다 — 읽어 오는 동안에도
/// 회색 빈 시트가 보이지 않는다.
private struct ShareRootView: View {

    // MARK: - Property

    let load: @MainActor () async -> ShareContent
    let onFinish: () -> Void

    @State private var content: ShareContent?

    // MARK: - Body

    var body: some View {
        Group {
            switch content {
            case .save(let urlString, let page, let useCases):
                SaveLinkSheetHost(
                    urlString: urlString, page: page, useCases: useCases, onFinish: onFinish
                )
            case .failure(let message):
                ShareFailureView(message: message, onClose: onFinish)
            case nil:
                Color.clear
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
        .background(GalpiColor.surface)
        .task { content = await load() }
    }
}

/// 저장 카드를 띄울 수 없을 때의 안내.
///
/// 확장은 Alert 을 띄워도 곧 사라지는 프로세스라, 저장 카드가 서던 자리에 같은 모양의
/// 빈 상태 카드를 올리고 사용자가 직접 닫게 한다.
private struct ShareFailureView: View {

    // MARK: - Property

    let message: String
    let onClose: () -> Void

    // MARK: - Body

    var body: some View {
        GalpiEmptyState(
            symbol: "exclamationmark.triangle",
            title: "갈피에 저장할 수 없어요",
            message: message,
            action: .init(title: "닫기", handler: onClose)
        )
        .padding(.horizontal, 20)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }
}

/// 저장 카드를 시스템 시트에 바로 놓는 껍데기.
///
/// 확장은 이미 시스템 시트 안에 뜬다 — 여기서 `.sheet` 를 또 올리면 시트 안에 시트가 쌓여
/// 위쪽이 빈 회색으로 남는다. 시트 표면·라운드는 시스템이 그린다.
private struct SaveLinkSheetHost: View {

    let urlString: String
    let page: LinkPageContent?
    let useCases: GalpiUseCases
    let onFinish: () -> Void

    var body: some View {
        // 표시된 시트가 아니라 `dismiss` 는 아무 일도 안 한다 — 저장·닫기는 `onFinish` 가 끝낸다.
        SaveLinkSheet(
            urlString: urlString,
            page: page,
            useCases: useCases,
            opensExistingLink: false
        ) { _ in
            onFinish()
        }
    }
}

/// `GalpiSharePreprocessing.js` 가 `completionFunction` 에 넘기는 키.
fileprivate enum PreprocessingKey {

    static let url = "url"
    static let title = "title"
    static let description = "description"
    static let body = "body"
}

fileprivate enum Constants {

    static let storeFailure = "갈피 저장소를 열지 못했어요. 앱을 한 번 실행한 뒤 다시 시도해 주세요."
}
