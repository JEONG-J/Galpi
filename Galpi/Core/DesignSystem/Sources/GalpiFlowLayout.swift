//
//  GalpiFlowLayout.swift
//  GalpiDesignSystem
//
//  Created by euijjang97 on 9/1/26.
//

import SwiftUI

/// 폭이 모자라면 다음 줄로 넘기는 배치 — 시안의 태그 클라우드가 이 형태다.
///
/// SwiftUI 에 대응 레이아웃이 없어 직접 만든다. 태그 수십 개 규모라 단순 순차 배치로 충분하다.
public struct GalpiFlowLayout: Layout {

    /// 측정 캐시 — 서브뷰 크기는 한 번만 재고, 행 분할은 제안 폭이 바뀔 때만 다시 계산한다.
    ///
    /// 캐시가 없으면 `sizeThatFits`·`placeSubviews` 가 패스마다 모든 서브뷰를 다시 measure 한다.
    public struct Cache {
        fileprivate var sizes: [CGSize]
        fileprivate var rowsWidth: CGFloat?
        fileprivate var rows: [Row] = []
    }

    /// 한 줄에 들어간 서브뷰 목록.
    struct Row: Equatable {
        var indices: [Int] = []
        var y: CGFloat = 0
        var width: CGFloat = 0
        var height: CGFloat = 0
    }

    // MARK: - Property

    private let spacing: CGFloat
    private let lineSpacing: CGFloat

    // MARK: - Function

    public init(spacing: CGFloat = 8, lineSpacing: CGFloat = 8) {
        self.spacing = spacing
        self.lineSpacing = lineSpacing
    }

    public func makeCache(subviews: Subviews) -> Cache {
        Cache(sizes: subviews.map { $0.sizeThatFits(.unspecified) })
    }

    /// 서브뷰가 바뀌면 크기·행 분할을 모두 버린다.
    public func updateCache(_ cache: inout Cache, subviews: Subviews) {
        cache = makeCache(subviews: subviews)
    }

    public func sizeThatFits(
        proposal: ProposedViewSize,
        subviews: Subviews,
        cache: inout Cache
    ) -> CGSize {
        let maxWidth = proposal.width ?? .infinity
        let rows = rows(maxWidth: maxWidth, cache: &cache)
        let height = rows.last.map { $0.y + $0.height } ?? 0
        return CGSize(width: maxWidth.isFinite ? maxWidth : rows.map(\.width).max() ?? 0,
                      height: height)
    }

    public func placeSubviews(
        in bounds: CGRect,
        proposal: ProposedViewSize,
        subviews: Subviews,
        cache: inout Cache
    ) {
        for row in rows(maxWidth: bounds.width, cache: &cache) {
            var x = bounds.minX
            for index in row.indices {
                let size = cache.sizes[index]
                subviews[index].place(
                    at: CGPoint(x: x, y: bounds.minY + row.y),
                    proposal: ProposedViewSize(size)
                )
                x += size.width + spacing
            }
        }
    }

    /// 같은 제안 폭이면 캐시한 행 분할을 그대로 돌려준다.
    private func rows(maxWidth: CGFloat, cache: inout Cache) -> [Row] {
        if cache.rowsWidth == maxWidth { return cache.rows }
        let rows = layout(sizes: cache.sizes, maxWidth: maxWidth)
        cache.rowsWidth = maxWidth
        cache.rows = rows
        return rows
    }

    /// 측정해 둔 크기를 순서대로 담아 폭이 모자라면 줄을 넘긴다.
    func layout(sizes: [CGSize], maxWidth: CGFloat) -> [Row] {
        var rows: [Row] = []
        var current = Row()

        for (index, size) in sizes.enumerated() {
            let needed = current.indices.isEmpty ? size.width : current.width + spacing + size.width

            if needed > maxWidth, !current.indices.isEmpty {
                rows.append(current)
                current = Row(y: current.y + current.height + lineSpacing)
                current.indices = [index]
                current.width = size.width
                current.height = size.height
            } else {
                current.indices.append(index)
                current.width = needed
                current.height = max(current.height, size.height)
            }
        }

        if !current.indices.isEmpty { rows.append(current) }
        return rows
    }
}
