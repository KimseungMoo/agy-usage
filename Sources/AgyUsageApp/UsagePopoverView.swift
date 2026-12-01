import AgyUsageCore
import AppKit
import SwiftUI

struct UsagePopoverView: View {
    private static let antigravityIcon: NSImage? = {
        let appPath = "/Applications/Antigravity.app"
        guard FileManager.default.fileExists(atPath: appPath) else { return nil }
        return NSWorkspace.shared.icon(forFile: appPath)
    }()

    private enum CopiedTarget: Equatable {
        case command
        case detail
    }

    @ObservedObject var store: UsageStore
    @Environment(\.colorScheme) private var colorScheme
    @State private var showErrorDetails: Bool = false
    @State private var copiedTarget: CopiedTarget?

    let onQuit: () -> Void

    private var theme: OrcaTheme {
        OrcaTheme(colorScheme: colorScheme)
    }

    private var strings: AppStrings {
        store.strings
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 11) {
            headerSection

            providerTabBar

            ZStack(alignment: .top) {
                usageBody
                    .opacity(store.showSettings ? 0 : 1)
                    .allowsHitTesting(!store.showSettings)
                    .disabled(store.showSettings)
                    .accessibilityHidden(store.showSettings)

                settingsSection
                    .opacity(store.showSettings ? 1 : 0)
                    .allowsHitTesting(store.showSettings)
                    .disabled(!store.showSettings)
                    .accessibilityHidden(!store.showSettings)
            }
            .frame(minHeight: 248, alignment: .top)

            footerSection
        }
        .padding(14)
        .frame(width: 320)
        .fixedSize(horizontal: false, vertical: true)
        .background(theme.popoverBackground)
        .onChange(of: store.selectedProvider) { _, _ in
            showErrorDetails = false
            copiedTarget = nil
        }
        .onChange(of: store.errorPresentation) { _, _ in
            showErrorDetails = false
            copiedTarget = nil
        }
    }

    private var usageBody: some View {
        VStack(alignment: .leading, spacing: 11) {
            if let hotKeyError = store.hotKeyError {
                noticeBanner(text: hotKeyError, tone: .warning)
            } else if store.needsAccessibilityPermission {
                accessibilityPermissionBanner
            }

            if let error = store.errorPresentation {
                if store.snapshot == nil {
                    failureCard(error)
                } else {
                    failureBanner(error)
                }
            }

            contentSection
        }
    }

    private var headerSection: some View {
        HStack(spacing: 8) {
            HStack(spacing: 6) {
                ZStack(alignment: .bottomTrailing) {
                    providerHeaderIcon

                    Circle()
                        .fill(statusDotColor)
                        .frame(width: 6, height: 6)
                        .overlay(
                            Circle()
                                .stroke(theme.popoverBackground, lineWidth: 1.2)
                        )
                        .offset(x: 1, y: 1)
                }

                Text(store.selectedProvider.headerTitle)
                    .font(.system(size: 12.5, weight: .semibold))
                    .foregroundStyle(theme.textPrimary)
                    .lineLimit(1)
                    .fixedSize(horizontal: true, vertical: false)
            }

            HStack(spacing: 3.5) {
                ForEach(Array(store.hotKey.displayTokens.enumerated()), id: \.offset) { _, token in
                    Text(token)
                        .font(.system(size: 10.5, weight: .medium, design: .monospaced))
                        .foregroundStyle(theme.textSecondary)
                }
            }
            .padding(.horizontal, 7)
            .padding(.vertical, 2.5)
            .background(
                RoundedRectangle(cornerRadius: 5, style: .continuous)
                    .fill(theme.elevatedBackground)
            )
            .overlay(
                RoundedRectangle(cornerRadius: 5, style: .continuous)
                    .strokeBorder(theme.subtleBorder, lineWidth: 1)
            )
            .fixedSize(horizontal: true, vertical: false)
            .padding(.leading, 2)

            Spacer(minLength: 4)

            Button {
                store.handleTrigger(.manual)
            } label: {
                Group {
                    if store.isLoading {
                        ProgressView()
                            .controlSize(.small)
                            .scaleEffect(0.68)
                    } else {
                        Image(systemName: "arrow.clockwise")
                            .font(.system(size: 11.5, weight: .medium))
                    }
                }
                .foregroundStyle(store.canManualRefresh ? theme.textPrimary : theme.textMuted)
                .frame(width: 26, height: 26)
                .background(
                    RoundedRectangle(cornerRadius: 7, style: .continuous)
                        .fill(theme.cardBackground)
                )
                .overlay(
                    RoundedRectangle(cornerRadius: 7, style: .continuous)
                        .strokeBorder(theme.border, lineWidth: 1)
                )
                .contentShape(RoundedRectangle(cornerRadius: 7, style: .continuous))
            }
            .buttonStyle(.plain)
            .disabled(store.isLoading || !store.canManualRefresh)
            .help(strings.refreshHelp(canRefresh: store.canManualRefresh))

            Button {
                store.showSettings.toggle()
            } label: {
                Image(systemName: "gearshape")
                    .font(.system(size: 11.5, weight: .medium))
                    .foregroundStyle(store.showSettings ? theme.textPrimary : theme.textSecondary)
                    .frame(width: 26, height: 26)
                    .background(
                        RoundedRectangle(cornerRadius: 7, style: .continuous)
                            .fill(store.showSettings ? theme.elevatedBackground : theme.cardBackground)
                    )
                    .overlay(
                        RoundedRectangle(cornerRadius: 7, style: .continuous)
                            .strokeBorder(theme.border, lineWidth: 1)
                    )
                    .contentShape(RoundedRectangle(cornerRadius: 7, style: .continuous))
            }
            .buttonStyle(.plain)
            .help(strings.settingsHelp)
        }
    }

    @ViewBuilder
    private var providerHeaderIcon: some View {
        switch store.selectedProvider {
        case .antigravity:
            if let icon = Self.antigravityIcon {
                Image(nsImage: icon)
                    .resizable()
                    .interpolation(.high)
                    .aspectRatio(contentMode: .fit)
                    .frame(width: 19, height: 19)
            } else {
                Image(systemName: "sparkles")
                    .font(.system(size: 13, weight: .semibold))
                    .foregroundStyle(theme.textPrimary)
                    .frame(width: 19, height: 19)
            }
        case .codex:
            ZStack {
                RoundedRectangle(cornerRadius: 5, style: .continuous)
                    .fill(theme.elevatedBackground)
                RoundedRectangle(cornerRadius: 5, style: .continuous)
                    .strokeBorder(theme.border, lineWidth: 1)
                Image(systemName: "terminal")
                    .font(.system(size: 10, weight: .semibold))
                    .foregroundStyle(theme.textPrimary)
            }
            .frame(width: 19, height: 19)
        }
    }

    private var providerTabBar: some View {
        HStack(spacing: 4) {
            ForEach(UsageProvider.allCases) { provider in
                let isSelected = (store.selectedProvider == provider)
                Button {
                    store.selectProvider(provider)
                } label: {
                    HStack(spacing: 5) {
                        Text(provider.displayName)
                            .font(.system(size: 11.5, weight: isSelected ? .semibold : .medium))
                            .foregroundStyle(isSelected ? theme.textPrimary : theme.textSecondary)

                        if store.isLoading(provider: provider) {
                            ProgressView()
                                .controlSize(.small)
                                .scaleEffect(0.45)
                                .frame(width: 8, height: 8)
                        }
                    }
                    .frame(maxWidth: .infinity)
                    .padding(.vertical, 5)
                    .background(
                        RoundedRectangle(cornerRadius: 6, style: .continuous)
                            .fill(isSelected ? theme.cardBackground : Color.clear)
                    )
                    .overlay(
                        RoundedRectangle(cornerRadius: 6, style: .continuous)
                            .strokeBorder(isSelected ? theme.border : Color.clear, lineWidth: 1)
                    )
                    .contentShape(RoundedRectangle(cornerRadius: 6, style: .continuous))
                }
                .buttonStyle(.plain)
            }
        }
        .padding(3)
        .background(
            RoundedRectangle(cornerRadius: 8, style: .continuous)
                .fill(theme.elevatedBackground)
        )
        .overlay(
            RoundedRectangle(cornerRadius: 8, style: .continuous)
                .strokeBorder(theme.subtleBorder, lineWidth: 1)
        )
    }

    @ViewBuilder
    private var contentSection: some View {
        if let snapshot = store.snapshot {
            if !snapshot.groups.isEmpty {
                VStack(spacing: 8) {
                    ForEach(snapshot.groups) { group in
                        quotaGroupCard(group)
                    }
                }
            } else if !snapshot.rawOutput.isEmpty {
                rawOutputCard(snapshot.rawOutput)
            }
        } else if store.isLoading {
            loadingCard
        } else if store.errorPresentation == nil {
            emptyInitialCard
        }
    }

    private func quotaGroupCard(_ group: QuotaGroup) -> some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack(spacing: 6) {
                Text(group.name)
                    .font(.system(size: 12, weight: .semibold))
                    .foregroundStyle(theme.textPrimary)

                Spacer()

                Text(group.shortCode)
                    .font(.system(size: 10, weight: .semibold, design: .monospaced))
                    .foregroundStyle(theme.textSecondary)
                    .padding(.horizontal, 5.5)
                    .padding(.vertical, 1.5)
                    .background(
                        RoundedRectangle(cornerRadius: 4, style: .continuous)
                            .fill(theme.elevatedBackground)
                    )
                    .overlay(
                        RoundedRectangle(cornerRadius: 4, style: .continuous)
                            .strokeBorder(theme.subtleBorder, lineWidth: 1)
                    )
            }

            VStack(alignment: .leading, spacing: 9) {
                ForEach(group.entries) { entry in
                    quotaEntryRow(entry)
                }
            }
        }
        .padding(12)
        .background(
            RoundedRectangle(cornerRadius: 10, style: .continuous)
                .fill(theme.cardBackground)
        )
        .overlay(
            RoundedRectangle(cornerRadius: 10, style: .continuous)
                .strokeBorder(theme.border, lineWidth: 1)
        )
    }

    private func quotaEntryRow(_ entry: QuotaEntry) -> some View {
        VStack(alignment: .leading, spacing: 5) {
            HStack(alignment: .firstTextBaseline) {
                Text(entry.windowType.shortLabel(rawLabel: entry.limitLabel, language: store.language))
                    .font(.system(size: 11.5, weight: .medium))
                    .foregroundStyle(theme.textSecondary)

                Spacer()

                Text("\(entry.remainingPercent)%")
                    .font(.system(size: 12, weight: .semibold, design: .monospaced))
                    .monospacedDigit()
                    .foregroundStyle(theme.textPrimary)
            }

            GeometryReader { geometry in
                let ratio = CGFloat(entry.remainingPercent) / 100.0
                let fillWidth = max(ratio > 0 ? 4 : 0, geometry.size.width * ratio)
                ZStack(alignment: .leading) {
                    Capsule()
                        .fill(theme.track)
                        .frame(height: 5)
                    Capsule()
                        .fill(theme.quotaBarColor(for: entry.remainingPercent))
                        .frame(width: fillWidth, height: 5)
                }
            }
            .frame(height: 5)

            if let resetText = UsageParser.formatResetDescription(
                entry: entry,
                now: store.now,
                language: store.language
            ) {
                Text(resetText)
                    .font(.system(size: 10.5, weight: .regular, design: .monospaced))
                    .foregroundStyle(theme.textMuted)
                    .lineLimit(1)
            }
        }
    }

    private var loadingCard: some View {
        HStack(spacing: 10) {
            ProgressView()
                .controlSize(.small)
            VStack(alignment: .leading, spacing: 2) {
                Text(strings.loadingTitle(for: store.selectedProvider))
                    .font(.system(size: 12, weight: .medium))
                    .foregroundStyle(theme.textPrimary)
                Text(strings.loadingSubtitle(for: store.selectedProvider))
                    .font(.system(size: 10.5))
                    .foregroundStyle(theme.textMuted)
            }
            Spacer()
        }
        .padding(12)
        .background(
            RoundedRectangle(cornerRadius: 10, style: .continuous)
                .fill(theme.cardBackground)
        )
        .overlay(
            RoundedRectangle(cornerRadius: 10, style: .continuous)
                .strokeBorder(theme.border, lineWidth: 1)
        )
    }

    private var emptyInitialCard: some View {
        VStack(alignment: .leading, spacing: 10) {
            Text(strings.emptyTitle)
                .font(.system(size: 12, weight: .semibold))
                .foregroundStyle(theme.textPrimary)

            Text(strings.emptyDescription(provider: store.selectedProvider, hotKey: store.hotKey.displayString))
                .font(.system(size: 11))
                .foregroundStyle(theme.textSecondary)
                .fixedSize(horizontal: false, vertical: true)

            Button {
                store.handleTrigger(.manual)
            } label: {
                HStack(spacing: 6) {
                    Image(systemName: "arrow.clockwise")
                        .font(.system(size: 11, weight: .semibold))
                    Text(strings.checkUsageNow)
                        .font(.system(size: 11.5, weight: .semibold))
                }
                .foregroundStyle(.white)
                .frame(maxWidth: .infinity)
                .padding(.vertical, 7)
                .background(
                    RoundedRectangle(cornerRadius: 7, style: .continuous)
                        .fill(theme.accent)
                )
                .contentShape(RoundedRectangle(cornerRadius: 7, style: .continuous))
            }
            .buttonStyle(.plain)
        }
        .padding(12)
        .background(
            RoundedRectangle(cornerRadius: 10, style: .continuous)
                .fill(theme.cardBackground)
        )
        .overlay(
            RoundedRectangle(cornerRadius: 10, style: .continuous)
                .strokeBorder(theme.border, lineWidth: 1)
        )
    }

    private func failureIconName(for kind: UsageFailureKind) -> String {
        switch kind {
        case .authenticationRequired:
            return "person.crop.circle.badge.exclamationmark"
        case .cliNotFound:
            return "terminal.fill"
        case .timedOut:
            return "clock.badge.exclamationmark"
        case .unrecognizedOutput:
            return "doc.text.magnifyingglass"
        case .commandFailed:
            return "exclamationmark.triangle.fill"
        }
    }

    private func failureTint(for error: UsageErrorPresentation) -> Color {
        error.isWarningTone ? theme.warning : theme.danger
    }

    private func triggerCopy(_ text: String, target: CopiedTarget) {
        store.copyToPasteboard(text)
        copiedTarget = target
    }

    private func failureCommandStrip(_ command: String, showTerminalShortcut: Bool) -> some View {
        let isCopied = (copiedTarget == .command)
        return HStack(spacing: 6) {
            Text("$ \(command)")
                .font(.system(size: 11, weight: .medium, design: .monospaced))
                .foregroundStyle(theme.textPrimary)
                .textSelection(.enabled)
                .lineLimit(1)

            Spacer(minLength: 4)

            Button {
                triggerCopy(command, target: .command)
            } label: {
                HStack(spacing: 3) {
                    Image(systemName: isCopied ? "checkmark" : "doc.on.doc")
                        .font(.system(size: 9.5, weight: .medium))
                    Text(isCopied ? strings.copiedBadge : strings.copyCommandButton)
                        .font(.system(size: 10, weight: .medium))
                }
                .foregroundStyle(isCopied ? theme.healthy : theme.textSecondary)
                .padding(.horizontal, 6)
                .padding(.vertical, 3)
                .background(
                    RoundedRectangle(cornerRadius: 5, style: .continuous)
                        .fill(theme.cardBackground)
                )
                .overlay(
                    RoundedRectangle(cornerRadius: 5, style: .continuous)
                        .strokeBorder(theme.border, lineWidth: 1)
                )
                .contentShape(RoundedRectangle(cornerRadius: 5, style: .continuous))
            }
            .buttonStyle(.plain)

            if showTerminalShortcut {
                Button {
                    store.openTerminalApp()
                } label: {
                    Text(strings.openTerminalShort)
                        .font(.system(size: 10, weight: .semibold))
                        .foregroundStyle(theme.textPrimary)
                        .padding(.horizontal, 7)
                        .padding(.vertical, 3)
                        .background(
                            RoundedRectangle(cornerRadius: 5, style: .continuous)
                                .fill(theme.cardBackground)
                        )
                        .overlay(
                            RoundedRectangle(cornerRadius: 5, style: .continuous)
                                .strokeBorder(theme.border, lineWidth: 1)
                        )
                        .contentShape(RoundedRectangle(cornerRadius: 5, style: .continuous))
                }
                .buttonStyle(.plain)
            }
        }
        .padding(.horizontal, 8)
        .padding(.vertical, 6)
        .background(
            RoundedRectangle(cornerRadius: 7, style: .continuous)
                .fill(theme.elevatedBackground)
        )
        .overlay(
            RoundedRectangle(cornerRadius: 7, style: .continuous)
                .strokeBorder(theme.subtleBorder, lineWidth: 1)
        )
    }

    private func failureDetailBox(_ detail: String, maxHeight: CGFloat) -> some View {
        let isCopied = (copiedTarget == .detail)
        return VStack(alignment: .trailing, spacing: 4) {
            ScrollView {
                Text(detail)
                    .font(.system(size: 10, design: .monospaced))
                    .foregroundStyle(theme.textSecondary)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .textSelection(.enabled)
            }
            .frame(maxHeight: maxHeight)
            .padding(8)
            .background(
                RoundedRectangle(cornerRadius: 7, style: .continuous)
                    .fill(theme.elevatedBackground)
            )
            .overlay(
                RoundedRectangle(cornerRadius: 7, style: .continuous)
                    .strokeBorder(theme.subtleBorder, lineWidth: 1)
            )

            Button {
                triggerCopy(detail, target: .detail)
            } label: {
                HStack(spacing: 3) {
                    Image(systemName: isCopied ? "checkmark" : "doc.on.doc")
                        .font(.system(size: 9.5))
                    Text(isCopied ? strings.copiedBadge : strings.copyCommandButton)
                        .font(.system(size: 10, weight: .medium))
                }
                .foregroundStyle(isCopied ? theme.healthy : theme.textMuted)
                .padding(.horizontal, 4)
                .padding(.vertical, 2)
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
        }
    }

    private func failureCard(_ error: UsageErrorPresentation) -> some View {
        let tint = failureTint(for: error)
        let retryDisabled = store.isLoading || !store.canManualRefresh

        return VStack(alignment: .leading, spacing: 9) {
            HStack(spacing: 8) {
                ZStack {
                    RoundedRectangle(cornerRadius: 7, style: .continuous)
                        .fill(tint.opacity(0.14))
                    Image(systemName: failureIconName(for: error.kind))
                        .font(.system(size: 12, weight: .semibold))
                        .foregroundStyle(tint)
                }
                .frame(width: 26, height: 26)

                VStack(alignment: .leading, spacing: 1) {
                    Text(error.title)
                        .font(.system(size: 12, weight: .semibold))
                        .foregroundStyle(theme.textPrimary)

                    Text(error.provider.displayName)
                        .font(.system(size: 10, weight: .medium))
                        .foregroundStyle(theme.textMuted)
                }

                Spacer()
            }

            Text(error.summary)
                .font(.system(size: 11))
                .foregroundStyle(theme.textSecondary)
                .fixedSize(horizontal: false, vertical: true)

            if let command = error.suggestedCommand {
                failureCommandStrip(command, showTerminalShortcut: false)
            }

            if let detail = error.technicalDetail, !detail.isEmpty {
                Button {
                    showErrorDetails.toggle()
                } label: {
                    HStack(spacing: 4) {
                        Image(systemName: showErrorDetails ? "chevron.down" : "chevron.right")
                            .font(.system(size: 9, weight: .semibold))
                        Text(showErrorDetails ? strings.hideDetailsLabel : strings.showDetailsLabel)
                            .font(.system(size: 10.5, weight: .medium))
                    }
                    .foregroundStyle(theme.textSecondary)
                    .padding(.vertical, 2)
                    .contentShape(Rectangle())
                }
                .buttonStyle(.plain)

                if showErrorDetails {
                    failureDetailBox(detail, maxHeight: 88)
                }
            }

            HStack(spacing: 7) {
                if error.kind == .authenticationRequired {
                    Button {
                        store.openTerminalApp()
                    } label: {
                        HStack(spacing: 5) {
                            Image(systemName: "terminal")
                                .font(.system(size: 10.5, weight: .medium))
                            Text(strings.openTerminalButton)
                                .font(.system(size: 11.5, weight: .medium))
                        }
                        .foregroundStyle(theme.textPrimary)
                        .frame(maxWidth: .infinity)
                        .padding(.vertical, 6.5)
                        .background(
                            RoundedRectangle(cornerRadius: 7, style: .continuous)
                                .fill(theme.elevatedBackground)
                        )
                        .overlay(
                            RoundedRectangle(cornerRadius: 7, style: .continuous)
                                .strokeBorder(theme.border, lineWidth: 1)
                        )
                        .contentShape(RoundedRectangle(cornerRadius: 7, style: .continuous))
                    }
                    .buttonStyle(.plain)
                }

                Button {
                    store.handleTrigger(.manual)
                } label: {
                    HStack(spacing: 5) {
                        Image(systemName: "arrow.clockwise")
                            .font(.system(size: 10.5, weight: .semibold))
                        Text(strings.retryButton)
                            .font(.system(size: 11.5, weight: .semibold))
                    }
                    .foregroundStyle(.white)
                    .frame(maxWidth: .infinity)
                    .padding(.vertical, 6.5)
                    .background(
                        RoundedRectangle(cornerRadius: 7, style: .continuous)
                            .fill(theme.accent)
                    )
                    .contentShape(RoundedRectangle(cornerRadius: 7, style: .continuous))
                }
                .buttonStyle(.plain)
                .disabled(retryDisabled)
                .opacity(retryDisabled ? 0.55 : 1)
            }
        }
        .padding(12)
        .background(
            RoundedRectangle(cornerRadius: 10, style: .continuous)
                .fill(theme.cardBackground)
        )
        .overlay(
            RoundedRectangle(cornerRadius: 10, style: .continuous)
                .strokeBorder(tint.opacity(0.42), lineWidth: 1)
        )
    }

    private func failureBanner(_ error: UsageErrorPresentation) -> some View {
        let tint = failureTint(for: error)
        let retryDisabled = store.isLoading || !store.canManualRefresh

        return VStack(alignment: .leading, spacing: 7) {
            HStack(spacing: 6) {
                Image(systemName: failureIconName(for: error.kind))
                    .font(.system(size: 11, weight: .semibold))
                    .foregroundStyle(tint)

                Text(error.title)
                    .font(.system(size: 11.5, weight: .semibold))
                    .foregroundStyle(theme.textPrimary)
                    .lineLimit(1)

                Spacer(minLength: 4)

                if let detail = error.technicalDetail, !detail.isEmpty {
                    Button {
                        showErrorDetails.toggle()
                    } label: {
                        HStack(spacing: 2.5) {
                            Text(showErrorDetails ? strings.hideDetailsLabel : strings.showDetailsLabel)
                                .font(.system(size: 10, weight: .medium))
                            Image(systemName: showErrorDetails ? "chevron.up" : "chevron.down")
                                .font(.system(size: 8.5, weight: .semibold))
                        }
                        .foregroundStyle(theme.textSecondary)
                        .padding(.horizontal, 5)
                        .padding(.vertical, 2)
                        .contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)
                }

                Button {
                    store.handleTrigger(.manual)
                } label: {
                    Image(systemName: "arrow.clockwise")
                        .font(.system(size: 10, weight: .medium))
                        .foregroundStyle(retryDisabled ? theme.textMuted : theme.textSecondary)
                        .frame(width: 20, height: 20)
                        .background(
                            RoundedRectangle(cornerRadius: 5, style: .continuous)
                                .fill(theme.elevatedBackground)
                        )
                        .contentShape(RoundedRectangle(cornerRadius: 5, style: .continuous))
                }
                .buttonStyle(.plain)
                .disabled(retryDisabled)

                Button {
                    store.dismissError()
                } label: {
                    Image(systemName: "xmark")
                        .font(.system(size: 9.5, weight: .semibold))
                        .foregroundStyle(theme.textMuted)
                        .frame(width: 20, height: 20)
                        .background(
                            RoundedRectangle(cornerRadius: 5, style: .continuous)
                                .fill(theme.elevatedBackground)
                        )
                        .contentShape(RoundedRectangle(cornerRadius: 5, style: .continuous))
                }
                .buttonStyle(.plain)
                .help(strings.dismissErrorHelp)
            }

            VStack(alignment: .leading, spacing: 2.5) {
                Text(strings.cachedFallbackBadge)
                    .font(.system(size: 9.5, weight: .semibold))
                    .foregroundStyle(tint)

                Text(error.summary)
                    .font(.system(size: 10.5))
                    .foregroundStyle(theme.textSecondary)
                    .fixedSize(horizontal: false, vertical: true)
            }

            if let command = error.suggestedCommand {
                failureCommandStrip(command, showTerminalShortcut: true)
            }

            if showErrorDetails, let detail = error.technicalDetail, !detail.isEmpty {
                failureDetailBox(detail, maxHeight: 72)
            }
        }
        .padding(10)
        .background(
            RoundedRectangle(cornerRadius: 9, style: .continuous)
                .fill(theme.cardBackground)
        )
        .overlay(
            RoundedRectangle(cornerRadius: 9, style: .continuous)
                .strokeBorder(tint.opacity(0.42), lineWidth: 1)
        )
    }

    private func rawOutputCard(_ text: String) -> some View {
        ScrollView {
            Text(text)
                .font(.system(size: 10.5, design: .monospaced))
                .foregroundStyle(theme.textSecondary)
                .frame(maxWidth: .infinity, alignment: .leading)
                .textSelection(.enabled)
        }
        .frame(maxHeight: 150)
        .padding(10)
        .background(
            RoundedRectangle(cornerRadius: 10, style: .continuous)
                .fill(theme.cardBackground)
        )
        .overlay(
            RoundedRectangle(cornerRadius: 10, style: .continuous)
                .strokeBorder(theme.border, lineWidth: 1)
        )
    }

    private var settingsSection: some View {
        VStack(alignment: .leading, spacing: 10) {
            settingsTabControl

            ZStack(alignment: .top) {
                generalSettingsBody
                    .opacity(store.settingsTab == .general ? 1 : 0)
                    .allowsHitTesting(store.settingsTab == .general)
                    .disabled(store.settingsTab != .general)
                    .accessibilityHidden(store.settingsTab != .general)

                menuBarSettingsBody
                    .opacity(store.settingsTab == .menuBar ? 1 : 0)
                    .allowsHitTesting(store.settingsTab == .menuBar)
                    .disabled(store.settingsTab != .menuBar)
                    .accessibilityHidden(store.settingsTab != .menuBar)
            }
        }
        .padding(11)
        .background(
            RoundedRectangle(cornerRadius: 10, style: .continuous)
                .fill(theme.cardBackground)
        )
        .overlay(
            RoundedRectangle(cornerRadius: 10, style: .continuous)
                .strokeBorder(theme.border, lineWidth: 1)
        )
    }

    private var settingsTabControl: some View {
        HStack(spacing: 3) {
            ForEach(SettingsTab.allCases, id: \.self) { tab in
                let isSelected = (store.settingsTab == tab)
                let title = (tab == .general) ? strings.generalTab : strings.menuBarTab
                Button {
                    store.settingsTab = tab
                } label: {
                    Text(title)
                        .font(.system(size: 11, weight: isSelected ? .semibold : .medium))
                        .foregroundStyle(isSelected ? theme.textPrimary : theme.textSecondary)
                        .frame(maxWidth: .infinity)
                        .padding(.vertical, 4)
                        .background(
                            RoundedRectangle(cornerRadius: 5.5, style: .continuous)
                                .fill(isSelected ? theme.cardBackground : Color.clear)
                        )
                        .overlay(
                            RoundedRectangle(cornerRadius: 5.5, style: .continuous)
                                .strokeBorder(isSelected ? theme.border : Color.clear, lineWidth: 1)
                        )
                        .contentShape(RoundedRectangle(cornerRadius: 5.5, style: .continuous))
                }
                .buttonStyle(.plain)
            }
        }
        .padding(2.5)
        .background(
            RoundedRectangle(cornerRadius: 7.5, style: .continuous)
                .fill(theme.elevatedBackground)
        )
        .overlay(
            RoundedRectangle(cornerRadius: 7.5, style: .continuous)
                .strokeBorder(theme.subtleBorder, lineWidth: 1)
        )
    }

    private var generalSettingsBody: some View {
        VStack(alignment: .leading, spacing: 9) {
            VStack(alignment: .leading, spacing: 5) {
                HStack {
                    Text(strings.shortcutLabel)
                        .font(.system(size: 11.5, weight: .medium))
                        .foregroundStyle(theme.textSecondary)
                    Spacer()
                    ShortcutRecorderView(
                        currentSpec: store.hotKey,
                        theme: theme,
                        strings: strings,
                        isActive: store.showSettings && store.settingsTab == .general,
                        onRecordingChanged: { store.setRecordingShortcut($0) },
                        onSelect: { store.updateHotKey($0) },
                        onReset: { store.resetHotKeyToDefault() }
                    )
                }

                HStack(spacing: 6) {
                    Circle()
                        .fill(store.hotKeyMode == .eventTap ? theme.healthy : theme.warning)
                        .frame(width: 5, height: 5)
                    if store.hotKeyMode == .eventTap {
                        Text(strings.topPriorityActive)
                            .font(.system(size: 10))
                            .foregroundStyle(theme.healthy)
                    } else {
                        Text(strings.fallbackModePermissionNeeded)
                            .font(.system(size: 10))
                            .foregroundStyle(theme.warning)
                        Spacer()
                        Button {
                            store.openAccessibilitySettings()
                        } label: {
                            Text(strings.openPermissionButton)
                                .font(.system(size: 10, weight: .medium))
                                .foregroundStyle(theme.accent)
                                .padding(.horizontal, 4)
                                .padding(.vertical, 2)
                                .contentShape(Rectangle())
                        }
                        .buttonStyle(.plain)
                    }
                }
            }

            HStack {
                Text(strings.launchAtLoginLabel)
                    .font(.system(size: 11.5, weight: .medium))
                    .foregroundStyle(theme.textSecondary)
                Spacer()
                Toggle(
                    "",
                    isOn: Binding(
                        get: { store.launchAtLogin },
                        set: { store.setLaunchAtLogin($0) }
                    )
                )
                .toggleStyle(.switch)
                .controlSize(.mini)
                .labelsHidden()
            }

            HStack {
                Text(strings.languageLabel)
                    .font(.system(size: 11.5, weight: .medium))
                    .foregroundStyle(theme.textSecondary)
                Spacer()
                languageSegmentedControl
            }

            Divider()
                .overlay(theme.subtleBorder)

            HStack {
                Spacer()
                Button(action: onQuit) {
                    HStack(spacing: 4) {
                        Text(strings.quitAppLabel)
                        Text("⌘ Q")
                            .font(.system(size: 10, design: .monospaced))
                            .foregroundStyle(theme.textMuted)
                    }
                    .font(.system(size: 11, weight: .medium))
                    .foregroundStyle(theme.textSecondary)
                    .padding(.horizontal, 4)
                    .padding(.vertical, 2)
                    .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
            }
        }
    }

    private var menuBarSettingsBody: some View {
        let provider = store.selectedProvider
        let currentMode = store.menuBarCustomization.displayMode(for: provider)
        let isIconOnly = (currentMode == .iconOnly)

        return VStack(alignment: .leading, spacing: 8) {
            HStack {
                Text(strings.displayModeLabel)
                    .font(.system(size: 11.5, weight: .medium))
                    .foregroundStyle(theme.textSecondary)
                Spacer()
                displayModeSegmentedControl(for: provider, currentMode: currentMode)
            }

            HStack {
                Text(strings.metricsLabel)
                    .font(.system(size: 11.5, weight: .medium))
                    .foregroundStyle(theme.textSecondary)
                Spacer()
                metricChips(for: provider)
                    .disabled(isIconOnly)
                    .opacity(isIconOnly ? 0.45 : 1)
            }

            HStack {
                Text(strings.showPercentSignLabel)
                    .font(.system(size: 11.5, weight: .medium))
                    .foregroundStyle(theme.textSecondary)
                Spacer()
                Toggle(
                    "",
                    isOn: Binding(
                        get: { store.menuBarCustomization.showPercentSign(for: provider) },
                        set: { store.menuBarCustomization.setShowPercentSign($0, for: provider) }
                    )
                )
                .toggleStyle(.switch)
                .controlSize(.mini)
                .labelsHidden()
                .disabled(isIconOnly)
                .opacity(isIconOnly ? 0.45 : 1)
            }

            Divider()
                .overlay(theme.subtleBorder)

            VStack(alignment: .leading, spacing: 5) {
                Text(strings.baseColorLabel)
                    .font(.system(size: 11.5, weight: .medium))
                    .foregroundStyle(theme.textSecondary)

                baseColorSegmentedControl
            }

            VStack(alignment: .leading, spacing: 3) {
                HStack {
                    Text(strings.warningHighlightLabel)
                        .font(.system(size: 11.5, weight: .medium))
                        .foregroundStyle(theme.textSecondary)
                    Spacer()
                    Toggle(
                        "",
                        isOn: Binding(
                            get: { store.menuBarCustomization.highlightWarningEnabled },
                            set: { store.menuBarCustomization.highlightWarningEnabled = $0 }
                        )
                    )
                    .toggleStyle(.switch)
                    .controlSize(.mini)
                    .labelsHidden()
                }
                Text(strings.warningHighlightCaption)
                    .font(.system(size: 10))
                    .foregroundStyle(theme.textMuted)
            }
        }
    }

    private func displayModeSegmentedControl(
        for provider: UsageProvider,
        currentMode: MenuBarDisplayMode
    ) -> some View {
        HStack(spacing: 2) {
            ForEach(MenuBarDisplayMode.allCases, id: \.self) { mode in
                let isSelected = (currentMode == mode)
                Button {
                    store.menuBarCustomization.setDisplayMode(mode, for: provider)
                } label: {
                    Text(strings.modeLabel(mode))
                        .font(.system(size: 10.5, weight: isSelected ? .semibold : .medium))
                        .foregroundStyle(isSelected ? theme.textPrimary : theme.textSecondary)
                        .padding(.horizontal, 7)
                        .padding(.vertical, 3.5)
                        .background(
                            RoundedRectangle(cornerRadius: 5, style: .continuous)
                                .fill(isSelected ? theme.cardBackground : Color.clear)
                        )
                        .overlay(
                            RoundedRectangle(cornerRadius: 5, style: .continuous)
                                .strokeBorder(isSelected ? theme.border : Color.clear, lineWidth: 1)
                        )
                        .contentShape(RoundedRectangle(cornerRadius: 5, style: .continuous))
                }
                .buttonStyle(.plain)
            }
        }
        .padding(2)
        .background(
            RoundedRectangle(cornerRadius: 7, style: .continuous)
                .fill(theme.elevatedBackground)
        )
        .overlay(
            RoundedRectangle(cornerRadius: 7, style: .continuous)
                .strokeBorder(theme.subtleBorder, lineWidth: 1)
        )
    }

    private var baseColorSegmentedControl: some View {
        let currentPreset = store.menuBarCustomization.baseColorPreset
        return HStack(spacing: 2) {
            ForEach(MenuBarBaseColorPreset.allCases, id: \.self) { preset in
                let isSelected = (currentPreset == preset)
                Button {
                    store.menuBarCustomization.baseColorPreset = preset
                } label: {
                    HStack(spacing: 3.5) {
                        Circle()
                            .fill(baseColorSwatch(preset))
                            .frame(width: 6, height: 6)
                        Text(strings.baseColorPresetLabel(preset))
                            .font(.system(size: 10.5, weight: isSelected ? .semibold : .medium))
                            .foregroundStyle(isSelected ? theme.textPrimary : theme.textSecondary)
                            .lineLimit(1)
                            .minimumScaleFactor(0.85)
                    }
                    .frame(maxWidth: .infinity)
                    .padding(.vertical, 4)
                    .padding(.horizontal, 3)
                    .background(
                        RoundedRectangle(cornerRadius: 5, style: .continuous)
                            .fill(isSelected ? theme.cardBackground : Color.clear)
                    )
                    .overlay(
                        RoundedRectangle(cornerRadius: 5, style: .continuous)
                            .strokeBorder(isSelected ? theme.border : Color.clear, lineWidth: 1)
                    )
                    .contentShape(RoundedRectangle(cornerRadius: 5, style: .continuous))
                }
                .buttonStyle(.plain)
            }
        }
        .padding(2)
        .background(
            RoundedRectangle(cornerRadius: 7, style: .continuous)
                .fill(theme.elevatedBackground)
        )
        .overlay(
            RoundedRectangle(cornerRadius: 7, style: .continuous)
                .strokeBorder(theme.subtleBorder, lineWidth: 1)
        )
    }

    private func baseColorSwatch(_ preset: MenuBarBaseColorPreset) -> Color {
        let isDark = (colorScheme == .dark)
        switch preset {
        case .system:
            return theme.textSecondary
        case .highContrast:
            return isDark ? .white : .black
        case .emerald:
            return isDark
                ? Color(red: 0.204, green: 0.827, blue: 0.600) // #34D399
                : Color(red: 0.016, green: 0.471, blue: 0.341) // #047857
        case .cyan:
            return isDark
                ? Color(red: 0.220, green: 0.741, blue: 0.973) // #38BDF8
                : Color(red: 0.012, green: 0.412, blue: 0.631) // #0369A1
        }
    }

    @ViewBuilder
    private func metricChips(for provider: UsageProvider) -> some View {
        switch provider {
        case .antigravity:
            HStack(spacing: 5) {
                metricChip(
                    label: strings.geminiMetricChip,
                    isOn: Binding(
                        get: { store.menuBarCustomization.antigravity.showGemini },
                        set: { store.menuBarCustomization.antigravity.showGemini = $0 }
                    )
                )
                metricChip(
                    label: strings.claudeMetricChip,
                    isOn: Binding(
                        get: { store.menuBarCustomization.antigravity.showClaude },
                        set: { store.menuBarCustomization.antigravity.showClaude = $0 }
                    )
                )
            }
        case .codex:
            HStack(spacing: 5) {
                metricChip(
                    label: strings.fiveHourMetricChip,
                    isOn: Binding(
                        get: { store.menuBarCustomization.codex.showFiveHour },
                        set: { store.menuBarCustomization.codex.showFiveHour = $0 }
                    )
                )
                metricChip(
                    label: strings.weeklyMetricChip,
                    isOn: Binding(
                        get: { store.menuBarCustomization.codex.showWeekly },
                        set: { store.menuBarCustomization.codex.showWeekly = $0 }
                    )
                )
            }
        }
    }

    private func metricChip(label: String, isOn: Binding<Bool>) -> some View {
        let active = isOn.wrappedValue
        return Button {
            isOn.wrappedValue.toggle()
        } label: {
            Text(label)
                .font(.system(size: 10.5, weight: active ? .semibold : .medium, design: .monospaced))
                .foregroundStyle(active ? theme.textPrimary : theme.textMuted)
                .padding(.horizontal, 7)
                .padding(.vertical, 3.5)
                .background(
                    RoundedRectangle(cornerRadius: 6, style: .continuous)
                        .fill(active ? theme.elevatedBackground : Color.clear)
                )
                .overlay(
                    RoundedRectangle(cornerRadius: 6, style: .continuous)
                        .strokeBorder(active ? theme.accent.opacity(0.6) : theme.subtleBorder, lineWidth: 1)
                )
                .contentShape(RoundedRectangle(cornerRadius: 6, style: .continuous))
        }
        .buttonStyle(.plain)
    }

    private var languageSegmentedControl: some View {
        HStack(spacing: 2) {
            ForEach(AppLanguage.allCases, id: \.self) { option in
                let isSelected = (store.language == option)
                Button {
                    store.language = option
                } label: {
                    Text(option.displayName)
                        .font(.system(size: 10.5, weight: isSelected ? .semibold : .medium))
                        .foregroundStyle(isSelected ? theme.textPrimary : theme.textSecondary)
                        .padding(.horizontal, 8)
                        .padding(.vertical, 3.5)
                        .background(
                            RoundedRectangle(cornerRadius: 5, style: .continuous)
                                .fill(isSelected ? theme.cardBackground : Color.clear)
                        )
                        .overlay(
                            RoundedRectangle(cornerRadius: 5, style: .continuous)
                                .strokeBorder(isSelected ? theme.border : Color.clear, lineWidth: 1)
                        )
                        .contentShape(RoundedRectangle(cornerRadius: 5, style: .continuous))
                }
                .buttonStyle(.plain)
            }
        }
        .padding(2)
        .background(
            RoundedRectangle(cornerRadius: 7, style: .continuous)
                .fill(theme.elevatedBackground)
        )
        .overlay(
            RoundedRectangle(cornerRadius: 7, style: .continuous)
                .strokeBorder(theme.subtleBorder, lineWidth: 1)
        )
    }

    private var footerSection: some View {
        HStack(spacing: 6) {
            if store.isLoading {
                Text(strings.footerRefreshing(for: store.selectedProvider))
                    .font(.system(size: 10.5))
                    .foregroundStyle(theme.textMuted)
            } else if let statusNotice = store.statusNotice {
                Text(statusNotice)
                    .font(.system(size: 10.5))
                    .foregroundStyle(theme.textSecondary)
                    .lineLimit(1)
                    .truncationMode(.tail)
            } else if let snapshot = store.snapshot {
                let age = UsageParser.formatRelativeAge(
                    since: snapshot.fetchedAt,
                    now: store.now,
                    language: store.language
                )
                Text(strings.footerAgeManualOnly(age: age))
                    .font(.system(size: 10.5))
                    .foregroundStyle(theme.textMuted)
            } else {
                Text(strings.footerManualOnly)
                    .font(.system(size: 10.5))
                    .foregroundStyle(theme.textMuted)
            }

            Spacer()

            Text(strings.footerRefreshHint)
                .font(.system(size: 10, design: .monospaced))
                .foregroundStyle(theme.textMuted)
        }
        .padding(.horizontal, 2)
    }

    private enum NoticeTone {
        case neutral
        case warning
        case danger
    }

    private var accessibilityPermissionBanner: some View {
        HStack(spacing: 8) {
            Image(systemName: "hand.raised.fill")
                .font(.system(size: 10.5))
                .foregroundStyle(theme.warning)
            Text(strings.accessibilityBannerText(hotKey: store.hotKey.displayString))
                .font(.system(size: 10.5))
                .foregroundStyle(theme.warning)
                .fixedSize(horizontal: false, vertical: true)
            Spacer(minLength: 4)
            Button {
                store.openAccessibilitySettings()
            } label: {
                Text(strings.permissionSettingsButton)
                    .font(.system(size: 10.5, weight: .semibold))
                    .foregroundStyle(theme.textPrimary)
                    .padding(.horizontal, 8)
                    .padding(.vertical, 4)
                    .background(
                        RoundedRectangle(cornerRadius: 6, style: .continuous)
                            .fill(theme.elevatedBackground)
                    )
                    .overlay(
                        RoundedRectangle(cornerRadius: 6, style: .continuous)
                            .strokeBorder(theme.border, lineWidth: 1)
                    )
                    .contentShape(RoundedRectangle(cornerRadius: 6, style: .continuous))
            }
            .buttonStyle(.plain)
        }
        .padding(.horizontal, 9)
        .padding(.vertical, 7)
        .background(
            RoundedRectangle(cornerRadius: 7, style: .continuous)
                .fill(theme.cardBackground)
        )
        .overlay(
            RoundedRectangle(cornerRadius: 7, style: .continuous)
                .strokeBorder(theme.warning.opacity(0.4), lineWidth: 1)
        )
    }

    private func noticeBanner(text: String, tone: NoticeTone) -> some View {
        let tint: Color = switch tone {
        case .neutral: theme.textSecondary
        case .warning: theme.warning
        case .danger: theme.danger
        }
        let borderColor: Color = switch tone {
        case .neutral: theme.subtleBorder
        case .warning: theme.warning.opacity(0.4)
        case .danger: theme.danger.opacity(0.4)
        }

        return HStack(spacing: 6) {
            if tone != .neutral {
                Image(systemName: "exclamationmark.circle")
                    .font(.system(size: 10.5))
                    .foregroundStyle(tint)
            }
            Text(text)
                .font(.system(size: 10.5))
                .foregroundStyle(tint)
                .lineLimit(2)
            Spacer(minLength: 0)
        }
        .padding(.horizontal, 9)
        .padding(.vertical, 6)
        .background(
            RoundedRectangle(cornerRadius: 7, style: .continuous)
                .fill(theme.cardBackground)
        )
        .overlay(
            RoundedRectangle(cornerRadius: 7, style: .continuous)
                .strokeBorder(borderColor, lineWidth: 1)
        )
    }

    private var statusDotColor: Color {
        if let error = store.errorPresentation {
            return failureTint(for: error)
        }
        if store.isLoading {
            return theme.accent
        }
        guard let snapshot = store.snapshot else {
            return theme.textMuted
        }
        let minPercent = snapshot.groups
            .flatMap(\.entries)
            .map(\.remainingPercent)
            .min() ?? 100
        return theme.quotaBarColor(for: minPercent)
    }
}
