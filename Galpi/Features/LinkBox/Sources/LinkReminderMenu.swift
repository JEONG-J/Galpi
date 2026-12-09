//
//  LinkReminderMenu.swift
//  LinkBoxPresentation
//
//  Created by euijjang97 on 12/9/26.
//

import GalpiDesignSystem
import GalpiKit
import SwiftUI
import UIKit

@MainActor
@Observable
final class LinkReminderViewModel {

    // MARK: - Property

    private let useCases: GalpiUseCases

    /// 예약 실패 사유. `nil` 이 아니면 Alert 으로 뜬다.
    var failure: String?
    /// 실패 사유가 "알림 꺼짐" 일 때 — Alert 에 설정 열기를 함께 준다.
    private(set) var needsSettings = false
    /// 직접 선택 시트를 띄울 대상.
    var pickerTarget: Link?

    // MARK: - Function

    init(useCases: GalpiUseCases) {
        self.useCases = useCases
    }

    func schedule(_ link: Link, preset: LinkReminderPreset) {
        guard let date = LinkReminderTime.date(for: preset, now: .now) else { return }
        schedule(link, at: date)
    }

    func schedule(_ link: Link, at date: Date) {
        let linkID = link.id
        Task {
            do {
                try await useCases.linkReminder.schedule(linkID: linkID, at: date, now: .now)
            } catch {
                needsSettings = (error as? LinkReminderError) == .notificationsDenied
                failure = FolderFailureMessage.text(for: error)
            }
        }
    }

    func cancel(_ link: Link) {
        useCases.linkReminder.cancel(linkID: link.id)
    }
}

// MARK: - 메뉴

/// 상세 더보기 메뉴와 목록 행 컨텍스트 메뉴가 함께 쓰는 "나중에 알림" 항목.
struct LinkReminderMenu: View {

    // MARK: - Property

    let link: Link
    let viewModel: LinkReminderViewModel

    // MARK: - Body

    var body: some View {
        Menu {
            if let remindAt = link.remindAt {
                Section("\(LinkReminderMenu.format(remindAt))에 알려 드려요") {
                    Button(role: .destructive) {
                        viewModel.cancel(link)
                    } label: {
                        Label("알림 취소", systemImage: "bell.slash")
                    }
                    .linkSwipeTint(.destructive)
                }
            }

            ForEach(LinkReminderPreset.allCases, id: \.self) { preset in
                Button {
                    viewModel.schedule(link, preset: preset)
                } label: {
                    Label(preset.title, systemImage: preset.symbol)
                }
            }
            Button {
                viewModel.pickerTarget = link
            } label: {
                Label("직접 선택", systemImage: "calendar.badge.clock")
            }
        } label: {
            Label(
                link.remindAt == nil ? "나중에 알림" : "알림 변경",
                systemImage: link.remindAt == nil ? "bell" : "bell.fill"
            )
        }
    }

    static func format(_ date: Date) -> String {
        date.formatted(.dateTime.month().day().weekday().hour().minute())
    }
}

// MARK: - 시트·알림

/// 직접 선택 시트와 실패 Alert. 메뉴를 쓰는 화면이 한 번만 붙인다.
private struct LinkReminderPresentation: ViewModifier {

    // MARK: - Property

    let viewModel: LinkReminderViewModel
    @Environment(\.openURL) private var openURL

    // MARK: - Body

    func body(content: Content) -> some View {
        @Bindable var viewModel = viewModel
        content
            .sheet(item: $viewModel.pickerTarget) { link in
                LinkReminderPickerSheet { date in
                    viewModel.schedule(link, at: date)
                }
            }
            .alert(
                "알림을 예약하지 못했어요",
                isPresented: Binding(
                    get: { viewModel.failure != nil },
                    set: { if !$0 { viewModel.failure = nil } }
                )
            ) {
                if viewModel.needsSettings,
                   let settings = URL(string: UIApplication.openSettingsURLString) {
                    Button("설정 열기") { openURL(settings) }
                }
                Button("확인", role: .cancel) {}
            } message: {
                Text(viewModel.failure ?? "")
            }
    }
}

/// 목록 행이 자기 컨텍스트 메뉴와 시트를 스스로 갖게 한다.
private struct LinkReminderRowMenu: ViewModifier {

    // MARK: - Property

    let link: Link
    @State private var viewModel: LinkReminderViewModel

    // MARK: - Function

    init(link: Link, useCases: GalpiUseCases) {
        self.link = link
        _viewModel = State(initialValue: LinkReminderViewModel(useCases: useCases))
    }

    // MARK: - Body

    func body(content: Content) -> some View {
        content
            .contextMenu { LinkReminderMenu(link: link, viewModel: viewModel) }
            .linkReminderPresentation(viewModel)
    }
}

extension View {

    func linkReminderPresentation(_ viewModel: LinkReminderViewModel) -> some View {
        modifier(LinkReminderPresentation(viewModel: viewModel))
    }

    func linkReminderContextMenu(link: Link, useCases: GalpiUseCases) -> some View {
        modifier(LinkReminderRowMenu(link: link, useCases: useCases))
    }
}

// MARK: - 직접 선택

private struct LinkReminderPickerSheet: View {

    // MARK: - Property

    let onConfirm: (Date) -> Void

    @State private var date = LinkReminderPickerSheet.defaultDate()
    @Environment(\.dismiss) private var dismiss

    // MARK: - Body

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 16) {
                Text("언제 다시 볼까요?")
                    .galpiFont(18, .bold, relativeTo: .title3)
                    .foregroundStyle(GalpiColor.text)
                    .accessibilityAddTraits(.isHeader)

                DatePicker(
                    "알림 시각",
                    selection: $date,
                    in: Date.now...,
                    displayedComponents: [.date, .hourAndMinute]
                )
                .datePickerStyle(.graphical)
                .labelsHidden()
                .padding(8)
                .background(GalpiColor.background, in: .rect(cornerRadius: GalpiRadius.card))

                GalpiPrimaryButton("알림 예약", symbol: "bell") {
                    onConfirm(date)
                    dismiss()
                }
            }
            .padding(.horizontal, 20)
            .padding(.top, 24)
            .padding(.bottom, 26)
        }
        .scrollBounceBehavior(.basedOnSize)
        .presentationDetents([.large])
        .presentationDragIndicator(.visible)
        .presentationCornerRadius(38)
        .presentationBackground(GalpiColor.surface)
    }

    /// 한 시간 뒤 정각 — 지난 시각으로 시작하지 않게.
    private static func defaultDate() -> Date {
        let next = Calendar.current.date(byAdding: .hour, value: 1, to: .now) ?? .now
        return Calendar.current.date(
            bySettingHour: Calendar.current.component(.hour, from: next),
            minute: 0, second: 0, of: next
        ) ?? next
    }
}
