import AppKit
import SwiftUI

struct IslandRootView: View {
    @ObservedObject var model: IslandModel

    var body: some View {
        VStack(spacing: 0) {
            header
            if model.expanded {
                Rectangle()
                    .fill(Color.white.opacity(0.08))
                    .frame(height: 1)
                    .padding(.top, 8)
                tabBar
                    .padding(.top, 8)
                ScrollView {
                    tabContent
                        .padding(.top, 10)
                        .padding(.bottom, 8)
                }
                .frame(maxWidth: .infinity, maxHeight: .infinity)
            }
        }
        .padding(.horizontal, 12)
        .padding(.vertical, 8)
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
        .background(background)
        .clipShape(RoundedRectangle(cornerRadius: corner, style: .continuous))
        .overlay(
            RoundedRectangle(cornerRadius: corner, style: .continuous)
                .stroke(Theme.stroke, lineWidth: 1)
        )
        .brightness(model.hovering && !model.expanded ? 0.05 : 0)
        .animation(motion, value: model.expanded)
        .animation(motion, value: model.toast?.id)
        .preferredColorScheme(.dark)
    }

    private var motion: Animation? {
        NSWorkspace.shared.accessibilityDisplayShouldReduceMotion
            ? nil
            : .spring(response: 0.38, dampingFraction: 0.82)
    }

    private var corner: CGFloat {
        if model.windowMode { return Theme.islandCornerExpanded }
        return model.expanded ? Theme.islandCornerExpanded : Theme.islandCornerCompact
    }

    private var background: some View {
        ZStack {
            Theme.ink
            if let toast = model.toast, !model.expanded {
                toastColor(toast.kind).opacity(0.16)
            }
        }
    }

    private var header: some View {
        HStack(spacing: 8) {
            Image(systemName: "line.3.horizontal")
                .font(.system(size: 11, weight: .bold))
                .foregroundStyle(Theme.tertiary)
                .frame(width: 16)
                .help("Raahaa saarta tästä")
                .accessibilityHidden(true)

            Button(action: model.toggleExpanded) {
                HStack(spacing: 8) {
                    HStack(spacing: 4) {
                        PulseDot(active: model.counts.active > 0 || (model.briefing?.running.isEmpty == false))
                            .id((model.counts.active > 0) || (model.briefing?.waitingOnYou.isEmpty == false))
                        Text("\(model.briefing?.waitingOnYou.count ?? model.counts.active)")
                            .font(.system(size: 13, weight: .semibold, design: .rounded))
                            .monospacedDigit()
                    }
                    .accessibilityHidden(true)

                    Text(middleText)
                        .font(.system(size: 12.5, weight: .medium))
                        .lineLimit(1)
                        .truncationMode(.tail)
                        .frame(maxWidth: .infinity, alignment: .leading)

                    if model.toast == nil, model.counts.unreadCompleted > 0 {
                        badge(system: "checkmark", value: model.counts.unreadCompleted, tint: Theme.secondary)
                    }
                    if model.lastError != nil, !model.settings.demoMode, model.toast == nil {
                        Circle()
                            .fill(Theme.red)
                            .frame(width: 7, height: 7)
                            .accessibilityHidden(true)
                    }
                    if model.counts.awaitingApproval > 0 {
                        badge(system: nil, value: model.counts.awaitingApproval, tint: Theme.amber)
                    }
                    if model.expanded || model.windowMode {
                        Text(model.modeLabel)
                            .font(.system(size: 10, weight: .semibold))
                            .foregroundStyle(Theme.secondary)
                            .padding(.horizontal, 6)
                            .padding(.vertical, 2)
                            .background(Capsule().fill(Color.white.opacity(0.1)))
                    }
                    Image(systemName: model.expanded || model.windowMode ? "chevron.up" : "chevron.down")
                        .font(.system(size: 10, weight: .bold))
                        .foregroundStyle(Theme.tertiary)
                }
                .foregroundStyle(Color.white)
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)

            if model.expanded || model.windowMode {
                Button {
                    model.toggleWindowMode()
                } label: {
                    Image(systemName: model.windowMode ? "arrow.down.right.and.arrow.up.left" : "arrow.up.left.and.arrow.down.right")
                        .font(.system(size: 10, weight: .bold))
                        .foregroundStyle(Theme.secondary)
                        .frame(width: 22, height: 22)
                        .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .help(model.windowMode ? "Palaa saareen" : "Avaa isona ikkunana")
            }
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("Leap Island. \(middleText)")
        .accessibilityHint(model.expanded ? "Sulje paneeli" : "Avaa paneeli")
        .accessibilityAddTraits(.isButton)
        .accessibilityAction { model.toggleExpanded() }
    }

    private var middleText: String {
        if let toast = model.toast { return toast.text }
        if let briefing = model.briefing { return briefing.headline }
        if let current = model.currentTask { return current.title }
        return "Ei käynnissä"
    }

    private func badge(system: String?, value: Int, tint: Color) -> some View {
        HStack(spacing: 3) {
            if let system {
                Image(systemName: system)
                    .font(.system(size: 9, weight: .bold))
            } else {
                Circle().fill(tint).frame(width: 7, height: 7)
            }
            Text("\(value)")
                .font(.system(size: 12, weight: .bold, design: .rounded))
                .monospacedDigit()
        }
        .foregroundStyle(tint)
        .accessibilityHidden(true)
    }

    private var tabBar: some View {
        HStack(spacing: 4) {
            ForEach(IslandTab.allCases) { tab in
                Button {
                    model.selectedTab = tab
                } label: {
                    HStack(spacing: 4) {
                        Text(tab.title)
                            .lineLimit(1)
                            .minimumScaleFactor(0.75)
                        if let count = count(for: tab), count > 0 {
                            Text("\(count)")
                                .font(.system(size: 10, weight: .bold, design: .rounded))
                                .padding(.horizontal, 5)
                                .padding(.vertical, 1)
                                .background(
                                    Capsule().fill(tab == .approval ? Theme.amber : Color.white.opacity(0.16))
                                )
                                .foregroundStyle(tab == .approval ? Color.black : Color.white)
                        }
                    }
                    .font(.system(size: 11, weight: model.selectedTab == tab ? .semibold : .medium))
                    .foregroundStyle(model.selectedTab == tab ? Color.white : Theme.secondary)
                    .frame(maxWidth: .infinity)
                    .padding(.vertical, 6)
                    .background(
                        RoundedRectangle(cornerRadius: 8, style: .continuous)
                            .fill(model.selectedTab == tab ? Color.white.opacity(0.12) : Color.clear)
                    )
                }
                .buttonStyle(.plain)
            }
        }
    }

    private var tabContent: some View {
        Group {
            switch model.selectedTab {
            case .briefing:
                BriefingPage(model: model)
            case .working:
                WorkingPage(model: model)
            case .approval:
                ApprovalPage(model: model)
            case .done:
                DonePage(model: model)
            case .summary:
                SummaryPage(model: model, showsHeading: false)
            }
        }
    }

    private func count(for tab: IslandTab) -> Int? {
        switch tab {
        case .briefing: return model.briefing?.waitingOnYou.count
        case .working: return model.counts.active
        case .approval: return model.counts.awaitingApproval
        case .done: return model.counts.unreadCompleted
        case .summary: return nil
        }
    }

    private func toastColor(_ kind: IslandToast.Kind) -> Color {
        switch kind {
        case .success: return Theme.green
        case .approval: return Theme.amber
        case .failure: return Theme.red
        case .info: return Color.white
        }
    }
}
