//
//  OnboardingView.swift
//  Galpi
//
//  Created by euijjang97 on 12/5/26.
//

import GalpiDesignSystem
import GalpiKit
import SwiftUI

fileprivate enum Constants {

    /// 본문 좌우 여백 — 가운데 정렬 문구가 화면 끝에 붙지 않게 한다.
    static let contentInset: CGFloat = 32

    /// 버튼·건너뛰기 좌우 여백 — 저장 시트의 카드 여백과 같은 값.
    static let actionInset: CGFloat = 20
}

/// 첫 실행 온보딩 2화면 — ① 약속 ② 저장·되돌아오는 두 경로.
///
/// 앱이 사용자에게 꼭 받아야 하는 것이 둘뿐이라 두 화면에서 끝낸다. 두 화면 모두 건너뛸 수 있다.
struct OnboardingView: View {

    // MARK: - Property

    let useCases: GalpiUseCases

    @State private var page: Page = .promise

    private enum Page {
        case promise, paths
    }

    // MARK: - Body

    var body: some View {
        Group {
            switch page {
            case .promise:
                promisePage
            case .paths:
                pathsPage
            }
        }
        .safeAreaInset(edge: .top) {
            HStack {
                Spacer()
                GalpiSectionAction("건너뛰기", handler: finish)
            }
            .padding(.horizontal, Constants.actionInset)
        }
        .background(GalpiColor.background)
    }

    // MARK: - 화면

    private var promisePage: some View {
        onboardingPage {
            GalpiMascotIllustration()
                .padding(.bottom, 6)
            Text("저장한 건 다시 돌아온다")
                .galpiFont(21, .bold, relativeTo: .title2)
                .foregroundStyle(GalpiColor.text)
                .accessibilityAddTraits(.isHeader)
            Text("읽을 글을 꽂아두면, 잊기 전에 갈피가 다시 꺼내 드려요.")
                .galpiFont(13, .medium)
                .foregroundStyle(GalpiColor.textSecondary)
        } actions: {
            GalpiPrimaryButton("시작하기") {
                withAnimation { page = .paths }
            }
        }
    }

    private var pathsPage: some View {
        onboardingPage {
            Image(systemName: "square.and.arrow.up")
                .galpiFont(34, .regular, relativeTo: .largeTitle)
                .foregroundStyle(GalpiColor.glyph)
                .accessibilityHidden(true)
            Text("어디서든 공유 시트에서 갈피를 누르면 끝이에요")
                .galpiFont(21, .bold, relativeTo: .title2)
                .foregroundStyle(GalpiColor.text)
                .accessibilityAddTraits(.isHeader)
            Text("안 읽은 갈피는 갈피가 먼저 알려드려요")
                .galpiFont(13, .medium)
                .foregroundStyle(GalpiColor.textSecondary)
        } actions: {
            GalpiPrimaryButton("알림 받고 되돌아오기") {
                Task {
                    // 홈 진입은 권한 프롬프트에 답한 뒤에 — 응답 전에 화면이 바뀌면 이유가 사라진다.
                    _ = await useCases.reminderScheduler.requestAuthorization()
                    finish()
                }
            }
            GalpiSectionAction("나중에", handler: finish)
        }
    }

    /// 본문은 가운데에 두고, 글자가 커져 넘치면 스크롤로 받는다. 버튼은 아래에 고정한다.
    private func onboardingPage(
        @ViewBuilder content: () -> some View,
        @ViewBuilder actions: () -> some View
    ) -> some View {
        ScrollView {
            VStack(spacing: 14) {
                content()
            }
            .multilineTextAlignment(.center)
            .padding(.horizontal, Constants.contentInset)
            .padding(.vertical, 24)
            .frame(maxWidth: .infinity)
        }
        .defaultScrollAnchor(.center, for: .alignment)
        .scrollBounceBehavior(.basedOnSize)
        .safeAreaInset(edge: .bottom) {
            VStack(spacing: 4) {
                actions()
            }
            .padding(.horizontal, Constants.actionInset)
            .padding(.bottom, 12)
        }
    }

    // MARK: - Function

    /// 설정에 남기면 앱 루트가 이 화면을 걷어낸다 — 설정이 `@Observable` 이라 따로 알릴 필요가 없다.
    private func finish() {
        withAnimation { useCases.settings.hasCompletedOnboarding = true }
    }
}

#if DEBUG
#Preview {
    OnboardingView(useCases: .empty())
}
#endif
