import AppKit
import Carbon.HIToolbox
import SwiftUI

struct ShortcutRecorderView: View {
    let currentSpec: HotKeySpec
    let theme: OrcaTheme
    let strings: AppStrings
    var isActive: Bool = true
    let onRecordingChanged: (Bool) -> Void
    let onSelect: (HotKeySpec) -> Void
    let onReset: () -> Void

    @State private var isRecording = false
    @State private var monitor: Any?
    @State private var hintText: String?

    var body: some View {
        HStack(spacing: 6) {
            Button {
                if isRecording {
                    stopRecording()
                } else {
                    startRecording()
                }
            } label: {
                HStack(spacing: 5) {
                    if isRecording {
                        Circle()
                            .fill(theme.accent)
                            .frame(width: 6, height: 6)
                        Text(hintText ?? strings.recordShortcutPrompt)
                            .font(.system(size: 11, weight: .medium))
                            .foregroundStyle(theme.accent)
                    } else {
                        HStack(spacing: 3.5) {
                            ForEach(Array(currentSpec.displayTokens.enumerated()), id: \.offset) { _, token in
                                Text(token)
                                    .font(.system(size: 11, weight: .medium, design: .monospaced))
                                    .foregroundStyle(theme.textPrimary)
                            }
                        }
                    }
                }
                .padding(.horizontal, 9)
                .padding(.vertical, 4)
                .background(
                    RoundedRectangle(cornerRadius: 6, style: .continuous)
                        .fill(isRecording ? theme.accent.opacity(0.12) : theme.elevatedBackground)
                )
                .overlay(
                    RoundedRectangle(cornerRadius: 6, style: .continuous)
                        .strokeBorder(isRecording ? theme.accent.opacity(0.55) : theme.border, lineWidth: 1)
                )
                .contentShape(RoundedRectangle(cornerRadius: 6, style: .continuous))
            }
            .buttonStyle(.plain)
            .help(strings.recordShortcutHelp)

            if currentSpec != .defaultSpec && !isRecording {
                Button {
                    onReset()
                } label: {
                    Image(systemName: "arrow.uturn.backward")
                        .font(.system(size: 10.5, weight: .medium))
                        .foregroundStyle(theme.textSecondary)
                        .frame(width: 22, height: 22)
                        .background(
                            RoundedRectangle(cornerRadius: 6, style: .continuous)
                                .fill(theme.elevatedBackground)
                        )
                        .overlay(
                            RoundedRectangle(cornerRadius: 6, style: .continuous)
                                .strokeBorder(theme.subtleBorder, lineWidth: 1)
                        )
                        .contentShape(RoundedRectangle(cornerRadius: 6, style: .continuous))
                }
                .buttonStyle(.plain)
                .help(strings.resetShortcutHelp)
            }
        }
        .onChange(of: isActive) { _, active in
            if !active {
                stopRecording()
            }
        }
        .onDisappear {
            stopRecording()
        }
    }

    private func startRecording() {
        guard !isRecording else { return }
        isRecording = true
        hintText = nil
        onRecordingChanged(true)

        monitor = NSEvent.addLocalMonitorForEvents(matching: .keyDown) { event in
            if event.keyCode == UInt16(kVK_Escape) {
                stopRecording()
                return nil
            }

            let modifiers = HotKeySpec.carbonModifiers(from: event.modifierFlags)
            let candidate = HotKeySpec(keyCode: UInt32(event.keyCode), carbonModifiers: modifiers)

            guard candidate.hasPrimaryModifier else {
                hintText = strings.modifierRequiredHint
                return nil
            }

            stopRecording()
            onSelect(candidate)
            return nil
        }
    }

    private func stopRecording() {
        if let monitor {
            NSEvent.removeMonitor(monitor)
            self.monitor = nil
        }
        if isRecording {
            isRecording = false
            hintText = nil
            onRecordingChanged(false)
        }
    }
}
