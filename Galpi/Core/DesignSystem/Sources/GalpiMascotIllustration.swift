//
//  GalpiMascotIllustration.swift
//  GalpiDesignSystem
//
//  Created by euijjang97 on 12/5/26.
//

import SwiftUI

/// 일러스트 내부 기하 — 색 토큰과 달리 이 일러스트만의 비율이라 토큰으로 올리지 않는다.
fileprivate enum Constants {
    static let width: CGFloat = 56
    static let height: CGFloat = 70
    static let topRadius: CGFloat = 16
    static let bottomRadius: CGFloat = 8
    static let eyeSize: CGFloat = 8
    static let mouthWidth: CGFloat = 12
    static let mouthHeight: CGFloat = 7
    static let sparkleSize: CGFloat = 10
}

/// 갈피 마스코트 — 시안 ③ 56×70 책갈피. 내 정보 프로필 카드와 온보딩이 함께 쓴다.
///
/// 색은 `GalpiMascot` 토큰, 기하 값은 파일 안 `Constants`. 장식이라 VoiceOver 에서 숨긴다.
public struct GalpiMascotIllustration: View {

    // MARK: - Function

    public init() {}

    // MARK: - Body

    public var body: some View {
        UnevenRoundedRectangle(
            topLeadingRadius: Constants.topRadius,
            bottomLeadingRadius: Constants.bottomRadius,
            bottomTrailingRadius: Constants.bottomRadius,
            topTrailingRadius: Constants.topRadius
        )
        .fill(
            LinearGradient(
                stops: [
                    .init(color: GalpiMascot.gradientTop, location: 0),
                    .init(color: GalpiMascot.gradientMiddle, location: 0.5),
                    .init(color: GalpiMascot.gradientBottom, location: 1),
                ],
                startPoint: .top, endPoint: .bottom
            )
        )
        .frame(width: Constants.width, height: Constants.height)
        .galpiShadow(.mascot)
        .overlay(alignment: .top) {
            VStack(spacing: 5) {
                HStack(spacing: 14) {
                    eye
                    eye
                }
                UnevenRoundedRectangle(bottomLeadingRadius: 3.5, bottomTrailingRadius: 3.5)
                    .fill(GalpiColor.surface)
                    .frame(width: Constants.mouthWidth, height: Constants.mouthHeight)
            }
            .padding(.top, 22)
        }
        .overlay(alignment: .top) {
            HStack {
                blush
                Spacer()
                blush
            }
            .padding(.horizontal, 5)
            .padding(.top, 33)
        }
        .overlay(alignment: .topTrailing) {
            // 시안의 반짝임은 마스코트 안쪽에 있다. 밖으로 빼면 흰 카드 위라 보이지 않는다.
            Image(systemName: "sparkle")
                .font(.system(size: Constants.sparkleSize, weight: .semibold))
                .foregroundStyle(GalpiMascot.highlight)
                .padding(.top, 8)
                .padding(.trailing, 8)
        }
        .accessibilityHidden(true)
    }

    // MARK: - Function

    private var eye: some View {
        Circle()
            .fill(GalpiColor.surface)
            .frame(width: Constants.eyeSize, height: Constants.eyeSize)
    }

    private var blush: some View {
        Ellipse()
            .fill(GalpiMascot.blush)
            .frame(width: 7, height: 5)
    }
}

#if DEBUG
#Preview {
    GalpiMascotIllustration()
        .padding()
}
#endif
