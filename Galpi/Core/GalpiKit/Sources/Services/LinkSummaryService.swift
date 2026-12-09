//
//  LinkSummaryService.swift
//  GalpiKit
//
//  Created by euijjang97 on 9/1/26.
//

import Foundation
import FoundationModels
import os

/// 시안의 "AI 요약"과 "추천 태그".
public struct LinkSummary: Equatable, Sendable {
    public let summary: String
    public let tagNames: [String]

    public init(summary: String, tagNames: [String]) {
        self.summary = summary
        self.tagNames = tagNames
    }
}

public protocol LinkSummaryService: Sendable {
    /// 모델을 못 쓰는 기기·지역이면 `nil`. 요약은 부가 기능이라 실패해도 저장 흐름을 막지 않는다.
    /// 근거로 쓸 본문·설명이 없어도 `nil` 이다 — 제목만 보고 지어내지 않는다.
    /// 실패 이유는 `com.app.galpi` 서브시스템의 `summary` 카테고리 로그에 남는다.
    ///
    /// - Parameter page: 이미 받아 둔 페이지 내용(Safari 공유의 렌더된 본문). 있으면 원문을
    ///   다시 받지 않고 이걸로 요약한다. `nil` 이면 원문을 받아 뽑는다.
    func summarize(url: URL, title: String, page: LinkPageContent?) async -> LinkSummary?
    var isAvailable: Bool { get }
}

/// 온디바이스 `SystemLanguageModel` 기반 구현.
///
/// 본문 없이 제목만으로는 쓸 만한 요약이 안 나오고 내용을 지어내기 쉬워서, 원문 HTML 을 한 번
/// 받아 설명 메타와 본문을 뽑아 넣는다(`LinkPageExtractor`). 근거가 없으면 요약하지 않는다.
///
/// 본문 길이는 **문자 수가 아니라 토큰 예산**으로 정한다 — 세션 컨텍스트 윈도가 토큰 단위고
/// 한국어는 대략 1자 = 1토큰이라, 문자 수만 보고 넣으면 한국어 문서에서만 윈도를 넘긴다.
public struct DefaultLinkSummaryService: LinkSummaryService {

    // MARK: - Property

    /// HTML 에서 뽑은 본문을 들고 다니기 전에 한 번 자르는 상한(문자).
    /// 모델에 넣는 양은 아래 토큰 예산이 다시 좁힌다 — 여기서는 문자열 복사 비용만 막는다.
    private let maxBodyLength: Int

    private let session: URLSession

    private static let logger = Logger(subsystem: "com.app.galpi", category: "summary")

    /// 요약 응답(2~3문장 + 태그 3개)과 출력 스키마에 남겨 두는 토큰.
    /// 한국어 2~3문장이면 150~250 토큰이지만, 스키마·태그·토큰화 오차까지 보고 넉넉히 잡는다.
    private static let reservedResponseTokens = 700

    /// 토큰 수를 직접 못 재는 OS(iOS 26.0~26.3) 에서 쓰는 보수적 환산 — 한국어 1자 = 1토큰.
    private static let worstCaseTokensPerCharacter = 1.0

    /// 측정값으로 본문을 줄일 때 넘치는 양에 더 얹는 여유 — 토큰화는 자른 뒤에도 조금 늘 수 있다.
    private static let overflowMargin = 1.1

    /// 줄이고 다시 재는 횟수 상한. 한 번에 넘친 만큼 줄이므로 보통 1~2회에서 끝난다.
    private static let fitAttemptLimit = 3

    private static let instructions = """
    너는 링크 보관함 앱의 요약기다. 문서를 2~3문장 한국어로 요약하고,
    나중에 다시 찾을 때 쓸 검색 키워드를 태그로 3개 뽑는다.
    태그는 '#' 없이 한 단어 또는 짧은 명사구로만 쓴다.
    주어진 설명과 본문에 있는 내용만 쓴다. 본문에 없는 사실·수치·주장은 쓰지 않는다.
    근거가 짧으면 요약도 짧게 쓴다.
    """

    /// 같은 문서면 같은 요약이 나오게 한다 — 무작위 샘플링은 없는 내용을 지어낼 여지를 키운다.
    // shortcut: CI 의 Xcode 26.4 SDK 에는 `sampling:` 만 있다 — 26.x 지원을 접으면 `samplingMode:` 로 바꾼다.
    private static let generationOptions = GenerationOptions(sampling: .greedy)

    // MARK: - Function

    public init(maxBodyLength: Int = 4_000, session: URLSession = .shared) {
        self.maxBodyLength = maxBodyLength
        self.session = session
    }

    public var isAvailable: Bool {
        SystemLanguageModel.default.availability == .available
    }

    public func summarize(url: URL, title: String, page: LinkPageContent?) async -> LinkSummary? {
        let model = SystemLanguageModel.default
        guard case .available = model.availability else {
            Self.logFailure(unavailable: model.availability)
            return nil
        }

        let fetched: LinkPageContent? = if let page { page } else { await self.page(of: url) }
        guard let fetched, let input = LinkPageExtractor.usableInput(fetched) else {
            Self.logger.notice(
                """
                요약 건너뜀 — 근거 부족(본문 \(LinkPageExtractor.minimumBodyLength, privacy: .public)자 \
                미만·설명 메타 없음, 받은 본문 \(fetched?.body.count ?? 0, privacy: .public)자)
                """
            )
            return nil
        }

        let heading = title.isEmpty ? (input.title ?? url.absoluteString) : title
        let description = input.summaryDescription
        let body = await fittedBody(
            String(input.body.prefix(maxBodyLength)),
            heading: heading,
            description: description,
            model: model
        )
        let prompt = Self.prompt(heading: heading, description: description, body: body)

        do {
            let session = LanguageModelSession(instructions: Self.instructions)
            let response = try await session.respond(
                to: prompt,
                generating: GeneratedLinkSummary.self,
                options: Self.generationOptions
            )
            let generated = response.content
            let tags = generated.tags
                .map { Tag.normalized($0) }
                .filter { !$0.isEmpty }

            guard !generated.summary.isEmpty else {
                Self.logger.notice("요약 실패 — 모델이 빈 요약을 돌려줬다")
                return nil
            }
            return LinkSummary(summary: generated.summary, tagNames: Array(tags.prefix(3)))
        } catch {
            Self.logFailure(error)
            return nil
        }
    }

    /// 본문이 비면 설명만 근거로 삼게 한다 — 예전처럼 "제목만 보고 판단"하라고 하면 지어낸다.
    private static func prompt(heading: String, description: String?, body: String) -> String {
        """
        아래 웹 문서를 한국어로 정리해줘. 설명과 본문에 없는 내용은 쓰지 마.

        제목: \(heading)
        설명: \(description ?? "(없음)")
        본문: \(body.isEmpty ? "(없음 — 설명만 근거로 짧게 요약)" : body)
        """
    }

    // MARK: - 토큰 예산

    /// 본문을 컨텍스트 윈도에 맞게 줄인다.
    ///
    /// 지시문·프롬프트 틀·제목·생성될 응답이 먼저 윈도를 먹으므로, 그만큼 뺀 나머지만 본문에
    /// 준다. 토큰을 직접 재는 API(iOS 26.4+)가 있으면 측정값으로 줄이고, 없으면 한국어 최악
    /// (1자 = 1토큰)으로 환산해 보수적으로 자른다.
    private func fittedBody(
        _ body: String,
        heading: String,
        description: String?,
        model: SystemLanguageModel
    ) async -> String {
        let budget = model.contextSize - Self.reservedResponseTokens
        guard budget > 0 else { return "" }

        if #available(iOS 26.4, *) {
            if let fitted = await fittedBodyByTokenCount(
                body, heading: heading, description: description, budget: budget, model: model
            ) {
                return fitted
            }
        }
        return Self.fittedBodyByCharacterBudget(
            body, heading: heading, description: description, budget: budget
        )
    }

    /// 측정한 토큰 수로 줄인다. 측정이 실패하면 `nil` — 호출부가 문자 예산으로 떨어진다.
    @available(iOS 26.4, *)
    private func fittedBodyByTokenCount(
        _ body: String,
        heading: String,
        description: String?,
        budget: Int,
        model: SystemLanguageModel
    ) async -> String? {
        guard let instructionTokens = try? await model.tokenCount(
            for: Instructions(Self.instructions)
        ) else { return nil }

        var fitted = body
        for _ in 0..<Self.fitAttemptLimit {
            let prompt = Self.prompt(heading: heading, description: description, body: fitted)
            guard let promptTokens = try? await model.tokenCount(for: prompt) else { return nil }

            let total = promptTokens + instructionTokens
            if total <= budget || fitted.isEmpty { return fitted }

            fitted = String(fitted.dropLast(Self.overflowDrop(
                promptCharacters: prompt.count,
                promptTokens: promptTokens,
                overflowTokens: total - budget,
                bodyCharacters: fitted.count
            )))
        }

        // 상한까지 줄여도 예산 안에 못 들어왔다. 넘친 본문을 그대로 돌려주면 측정에 쓴
        // 호출 위에 **실패가 확정된 요청**을 한 번 더 얹는다 — `nil` 로 문자 예산 경로에 넘긴다.
        Self.logger.notice(
            """
            요약 본문 축소 미수렴 — \(Self.fitAttemptLimit, privacy: .public)회 뒤에도 \
            예산 초과, 문자 예산으로 되돌린다
            """
        )
        return nil
    }

    /// 넘친 토큰을 이 문서에서 실제로 측정된 "토큰당 문자"로 환산해, 끝에서 덜어낼 문자 수.
    ///
    /// 토큰화는 자른 뒤에도 조금 늘 수 있어 여유(`overflowMargin`)를 얹는다. 최소 1자는
    /// 줄여 루프가 제자리에 머물지 않게 하고, 본문 길이는 넘지 않게 자른다.
    static func overflowDrop(
        promptCharacters: Int,
        promptTokens: Int,
        overflowTokens: Int,
        bodyCharacters: Int
    ) -> Int {
        let charactersPerToken = Double(promptCharacters) / Double(max(promptTokens, 1))
        let overflow = Double(overflowTokens) * overflowMargin
        return min(bodyCharacters, max(1, Int(overflow * charactersPerToken)))
    }

    /// 토큰을 못 재는 OS 용 — 지시문·프롬프트 틀도 1자 = 1토큰으로 보고 남는 몫만 본문에 준다.
    static func fittedBodyByCharacterBudget(
        _ body: String,
        heading: String,
        description: String? = nil,
        budget: Int
    ) -> String {
        let frame = instructions.count
            + prompt(heading: heading, description: description, body: "").count
        let remaining = budget - Int((Double(frame) * worstCaseTokensPerCharacter).rounded(.up))
        guard remaining > 0 else { return "" }

        let allowance = Int(Double(remaining) / worstCaseTokensPerCharacter)
        return String(body.prefix(allowance))
    }

    // MARK: - 실패 기록

    /// 실패를 (a) 컨텍스트 초과 (b) 모델 사용 불가 (c) 기타로 갈라 남긴다.
    ///
    /// 전부 `nil` 하나로 합치면 "이 기기에서는 원래 안 된다"와 "이 문서만 길어서 실패"가
    /// 구분되지 않아, 간헐적 실패를 쫓을 단서가 사라진다.
    private static func logFailure(_ error: any Error) {
        if #available(iOS 27.0, *), let modelError = error as? LanguageModelError {
            switch modelError {
            case .contextSizeExceeded(let exceeded):
                logger.error(
                    """
                    요약 실패 — 컨텍스트 초과(\(exceeded.tokenCount, privacy: .public)/\
                    \(exceeded.contextSize, privacy: .public) 토큰)
                    """
                )
            default:
                logger.error("요약 실패 — \(String(describing: modelError), privacy: .public)")
            }
            return
        }

        if #available(iOS 27.0, *), let assetError = error as? SystemLanguageModel.Error {
            logger.notice("요약 실패 — 모델 사용 불가: \(String(describing: assetError), privacy: .public)")
            return
        }

        if let generationError = error as? LanguageModelSession.GenerationError {
            switch generationError {
            case .exceededContextWindowSize:
                logger.error("요약 실패 — 컨텍스트 초과(토큰 예산을 더 좁혀야 한다)")
            case .assetsUnavailable:
                logger.notice("요약 실패 — 모델 사용 불가(모델 자산을 아직 못 받았다)")
            default:
                logger.error(
                    "요약 실패 — \(String(describing: generationError), privacy: .public)"
                )
            }
            return
        }

        logger.error("요약 실패 — \(String(describing: error), privacy: .public)")
    }

    /// (b) 모델 사용 불가 — 기기 미지원·Apple Intelligence 꺼짐·모델 준비 중을 구분해 남긴다.
    private static func logFailure(unavailable availability: SystemLanguageModel.Availability) {
        logger.notice(
            "요약 건너뜀 — 모델 사용 불가: \(String(describing: availability), privacy: .public)"
        )
    }

    // MARK: - 본문 추출

    /// 원문을 받아 설명 메타·본문을 뽑는다. 못 받으면 `nil`.
    private func page(of url: URL) async -> LinkPageContent? {
        let fetchURL = LinkPageExtractor.fetchURL(for: url)
        guard let (data, response) = try? await session.data(from: fetchURL) else {
            Self.logger.notice("요약 원문 받기 실패")
            return nil
        }
        guard let html = LinkPageExtractor.decode(
            data, textEncodingName: response.textEncodingName
        ) else {
            Self.logger.notice("요약 원문 디코딩 실패")
            return nil
        }
        return LinkPageExtractor.page(fromHTML: html)
    }
}

@Generable
private struct GeneratedLinkSummary {

    @Guide(description: "문서 내용을 한국어 2~3문장으로 요약")
    var summary: String

    @Guide(description: "다시 찾을 때 쓸 한국어 키워드 태그 3개. '#' 없이.")
    var tags: [String]
}
