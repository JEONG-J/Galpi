//
//  ShareViewController.swift
//  GalpiShare
//
//  Created by euijjang97 on 9/1/26.
//

import GalpiDesignSystem
import GalpiKit
import LinkBoxPresentation
import SwiftUI
import UniformTypeIdentifiers

/// 공유 시트에서 뜨는 저장 카드 — 시안 ⑤ 프레임.
///
/// 확장은 앱과 같은 App Group 스토어를 열어 곧바로 쓴다(설계 §7-①: 3초·2탭).
final class ShareViewController: UIViewController {

    // MARK: - Property

    /// "기존 갈피 열기" 를 눌렀을 때의 대상. 시트가 닫힌 뒤(`complete`)에 앱으로 넘긴다.
    private var duplicateLinkID: UUID?

    // MARK: - Function

    override func viewDidLoad() {
        super.viewDidLoad()
        view.backgroundColor = .clear

        Task {
            guard let urlString = await extractURLString() else {
                presentFailure(message: "공유한 내용에서 링크를 찾지 못했어요.")
                return
            }
            present(urlString: urlString)
        }
    }

    private func present(urlString: String) {
        let useCases: GalpiUseCases
        do {
            useCases = GalpiUseCases(container: try GalpiModelContainer.make())
        } catch {
            presentFailure(
                message: "갈피 저장소를 열지 못했어요. 앱을 한 번 실행한 뒤 다시 시도해 주세요."
            )
            return
        }

        embed(
            SaveLinkSheetHost(
                urlString: urlString,
                useCases: useCases,
                onOutcome: { [weak self] outcome in
                    if case .duplicate(let id) = outcome { self?.duplicateLinkID = id }
                },
                onFinish: { [weak self] in self?.complete() }
            )
        )
    }

    /// 조용히 닫으면 사용자는 저장된 줄 안다. 왜 안 됐는지와 닫을 길을 같이 보여준다.
    private func presentFailure(message: String) {
        embed(ShareFailureView(message: message) { [weak self] in self?.complete() })
    }

    /// SwiftUI 루트를 확장 뷰에 꽂는다 — 저장 카드와 실패 안내가 같은 자리를 쓴다.
    private func embed(_ root: some View) {
        let hosting = UIHostingController(rootView: root)
        hosting.view.backgroundColor = .clear
        addChild(hosting)
        hosting.view.frame = view.bounds
        hosting.view.autoresizingMask = [.flexibleWidth, .flexibleHeight]
        view.addSubview(hosting.view)
        hosting.didMove(toParent: self)
    }

    /// 공유 아이템에서 URL 을 뽑는다. URL 첨부가 없으면 텍스트 안의 첫 링크를 쓴다.
    private func extractURLString() async -> String? {
        let attachments = (extensionContext?.inputItems as? [NSExtensionItem])?
            .compactMap(\.attachments)
            .flatMap { $0 } ?? []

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
            let detector = try? NSDataDetector(types: NSTextCheckingResult.CheckingType.link.rawValue)
            let range = NSRange(text.startIndex..., in: text)
            if let match = detector?.firstMatch(in: text, range: range)?.url {
                return match.absoluteString
            }
        }
        return nil
    }

    private func complete() {
        guard let duplicateLinkID else {
            extensionContext?.completeRequest(returningItems: [])
            return
        }
        // 열기에 실패해도 확장은 닫아야 한다 — 결과와 무관하게 completion 에서 닫는다.
        extensionContext?.open(GalpiDeepLink.link(duplicateLinkID).url) { [weak self] _ in
            self?.extensionContext?.completeRequest(returningItems: [])
        }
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
        ZStack {
            Color.black.opacity(0.35)
                .ignoresSafeArea()

            GalpiEmptyState(
                symbol: "exclamationmark.triangle",
                title: "갈피에 저장할 수 없어요",
                message: message,
                action: .init(title: "닫기", handler: onClose)
            )
            .padding(.horizontal, 20)
        }
        // 앱 루트와 같은 배율 상한.
        .dynamicTypeSize(...DynamicTypeSize.accessibility2)
    }
}

/// 저장 카드를 시트로 띄우는 껍데기. 시안의 반투명 배경·라운드 38은 시스템 시트가 그린다.
private struct SaveLinkSheetHost: View {

    let urlString: String
    let useCases: GalpiUseCases
    let onOutcome: (SaveLinkOutcome?) -> Void
    let onFinish: () -> Void

    @State private var isPresented = true

    var body: some View {
        Color.black.opacity(0.35)
            .ignoresSafeArea()
            .sheet(isPresented: $isPresented, onDismiss: onFinish) {
                SaveLinkSheet(urlString: urlString, useCases: useCases, onFinish: onOutcome)
                    .interactiveDismissDisabled(false)
                    // 앱 루트와 같은 배율 상한 — 저장 카드도 고정 높이가 많다.
                    .dynamicTypeSize(...DynamicTypeSize.accessibility2)
            }
    }
}
