import AgyUsageCore
import AppKit
import Carbon.HIToolbox
import Combine
import SwiftUI

@MainActor
final class AppDelegate: NSObject, NSApplicationDelegate {
    private var statusItem: NSStatusItem?
    private var panel: PopoverPanel?
    private var hostingController: NSHostingController<UsagePopoverView>?
    private var lockedPanelOriginX: CGFloat?
    private var lockedPanelTopY: CGFloat?
    private var lockedScreenVisibleFrame: NSRect?
    private var isUpdatingPanelFrame = false
    private var hotKeyManager: HotKeyManager?
    private var store: UsageStore?
    private var cancellables = Set<AnyCancellable>()
    private var appearanceObservation: NSKeyValueObservation?
    private var globalMouseMonitor: Any?
    private var localKeyMonitor: Any?
    private var uiRefreshTimer: Timer?
    private var contextMenu: NSMenu?
    private var openMenuItem: NSMenuItem?
    private var refreshMenuItem: NSMenuItem?
    private var quitMenuItem: NSMenuItem?
    private var lastRenderedIconKey: String?
    private var lastRenderedTitleKey: String?
    private var loadingSpinnerTimer: Timer?
    private var loadingSpinnerFrame: Int = 0
    private var lastDismissedByGlobalClickAt: Date?

    func applicationDidFinishLaunching(_ notification: Notification) {
        if let bundleID = Bundle.main.bundleIdentifier {
            let running = NSRunningApplication.runningApplications(withBundleIdentifier: bundleID)
            if running.count > 1 {
                NSApp.terminate(nil)
                return
            }
        }

        NSApp.setActivationPolicy(.accessory)

        let manager = HotKeyManager()
        let usageStore = UsageStore(hotKeyManager: manager)
        self.hotKeyManager = manager
        self.store = usageStore

        manager.onTrigger = { [weak self] in
            self?.togglePopoverFromShortcut()
        }
        usageStore.applyInitialHotKeyRegistration()
        if usageStore.needsAccessibilityPermission {
            HotKeyManager.requestAccessibilityPermission(prompt: true)
        }

        setupStatusItem(store: usageStore)
        setupPanel(store: usageStore)
        setupContextMenu(store: usageStore)
        bindStoreUpdates(store: usageStore)
    }

    func applicationWillTerminate(_ notification: Notification) {
        stopLoadingSpinner()
        stopUiRefreshTimer()
        removeMonitors()
        appearanceObservation?.invalidate()
        appearanceObservation = nil
        panel?.orderOut(nil)
        panel = nil
        hostingController = nil
        hotKeyManager?.unregister()
    }

    private func setupStatusItem(store: UsageStore) {
        let item = NSStatusBar.system.statusItem(withLength: NSStatusItem.variableLength)
        self.statusItem = item

        guard let button = item.button else { return }
        button.font = .monospacedDigitSystemFont(ofSize: 12, weight: .medium)
        button.target = self
        button.action = #selector(handleStatusItemClick(_:))
        button.sendAction(on: [.leftMouseDown, .rightMouseUp])

        appearanceObservation = button.observe(\.effectiveAppearance, options: [.new]) { [weak self] _, _ in
            Task { @MainActor in
                guard let self, let store = self.store else { return }
                self.updateStatusButton(store: store)
            }
        }

        updateStatusButton(store: store)
    }

    private func makeStatusIcon(
        highlightLevel: QuotaHighlightLevel,
        baseColorPreset: MenuBarBaseColorPreset,
        isLoading: Bool,
        spinnerFrame: Int,
        isDark: Bool
    ) -> NSImage {
        let resolvedColor = highlightColor(for: highlightLevel, isDark: isDark)
            ?? baseColor(for: baseColorPreset, isDark: isDark)
        let strokeColor = resolvedColor ?? .black
        let outerWidth: CGFloat = (baseColorPreset == .highContrast) ? 1.85 : 1.6
        let innerWidth: CGFloat = (baseColorPreset == .highContrast) ? 1.8 : 1.55
        let dotRadius: CGFloat = (baseColorPreset == .highContrast) ? 1.3 : 1.15

        let image = NSImage(size: NSSize(width: 18, height: 18), flipped: false) { _ in
            let center = NSPoint(x: 9.0, y: 8.5)

            if isLoading {
                let track = NSBezierPath()
                track.appendArc(withCenter: center, radius: 6.5, startAngle: 0, endAngle: 360, clockwise: false)
                track.lineWidth = outerWidth
                strokeColor.withAlphaComponent(0.24).setStroke()
                track.stroke()

                let headAngle = 90.0 - CGFloat(spinnerFrame) * 30.0
                let tailAngle = headAngle - 120.0
                let spinnerArc = NSBezierPath()
                spinnerArc.appendArc(
                    withCenter: center,
                    radius: 6.5,
                    startAngle: headAngle,
                    endAngle: tailAngle,
                    clockwise: true
                )
                spinnerArc.lineWidth = outerWidth
                spinnerArc.lineCapStyle = .round
                strokeColor.setStroke()
                spinnerArc.stroke()

                let dotRect = NSRect(
                    x: center.x - dotRadius,
                    y: center.y - dotRadius,
                    width: dotRadius * 2,
                    height: dotRadius * 2
                )
                strokeColor.withAlphaComponent(0.75).setFill()
                NSBezierPath(ovalIn: dotRect).fill()
                return true
            }

            strokeColor.setStroke()
            strokeColor.setFill()

            let outer = NSBezierPath()
            outer.appendArc(withCenter: center, radius: 6.7, startAngle: 225, endAngle: -45, clockwise: true)
            outer.lineWidth = outerWidth
            outer.lineCapStyle = .round
            outer.stroke()

            let inner = NSBezierPath()
            inner.appendArc(withCenter: center, radius: 3.7, startAngle: 225, endAngle: 12, clockwise: true)
            inner.lineWidth = innerWidth
            inner.lineCapStyle = .round
            inner.stroke()

            let dotRect = NSRect(
                x: center.x - dotRadius,
                y: center.y - dotRadius,
                width: dotRadius * 2,
                height: dotRadius * 2
            )
            NSBezierPath(ovalIn: dotRect).fill()
            return true
        }
        image.isTemplate = (resolvedColor == nil)
        return image
    }

    private func baseColor(for preset: MenuBarBaseColorPreset, isDark: Bool) -> NSColor? {
        switch preset {
        case .system:
            return nil
        case .highContrast:
            return isDark ? .white : .black
        case .emerald:
            return isDark
                ? NSColor(srgbRed: 0.204, green: 0.827, blue: 0.600, alpha: 1) // #34D399
                : NSColor(srgbRed: 0.016, green: 0.471, blue: 0.341, alpha: 1) // #047857
        case .cyan:
            return isDark
                ? NSColor(srgbRed: 0.220, green: 0.741, blue: 0.973, alpha: 1) // #38BDF8
                : NSColor(srgbRed: 0.012, green: 0.412, blue: 0.631, alpha: 1) // #0369A1
        }
    }

    private func highlightColor(for level: QuotaHighlightLevel, isDark: Bool) -> NSColor? {
        switch level {
        case .normal:
            return nil
        case .warning:
            return isDark
                ? NSColor(srgbRed: 0.984, green: 0.749, blue: 0.141, alpha: 1) // #FBBF24
                : NSColor(srgbRed: 0.706, green: 0.325, blue: 0.035, alpha: 1) // #B45309
        case .danger:
            return isDark
                ? NSColor(srgbRed: 0.973, green: 0.443, blue: 0.443, alpha: 1) // #F87171
                : NSColor(srgbRed: 0.863, green: 0.149, blue: 0.149, alpha: 1) // #DC2626
        }
    }

    private func measuredPanelSize() -> NSSize {
        guard let hostingController else { return NSSize(width: 320, height: 380) }
        let fitted = hostingController.sizeThatFits(
            in: CGSize(width: 320, height: CGFloat.greatestFiniteMagnitude)
        )
        return NSSize(
            width: max(320, ceil(fitted.width)),
            height: max(280, ceil(fitted.height))
        )
    }

    private func setupPanel(store: UsageStore) {
        let rootView = UsagePopoverView(
            store: store,
            onPreferredSizeChanged: { [weak self] size in
                self?.schedulePanelResize(to: size)
            }
        ) {
            NSApp.terminate(nil)
        }
        let hostingController = NSHostingController(rootView: rootView)
        hostingController.sizingOptions = []
        hostingController.view.wantsLayer = true
        hostingController.view.layer?.backgroundColor = NSColor.clear.cgColor

        let panel = PopoverPanel(
            contentRect: NSRect(x: 0, y: 0, width: 320, height: 380),
            styleMask: [.borderless],
            backing: .buffered,
            defer: false
        )
        panel.isFloatingPanel = true
        panel.level = .floating
        panel.isOpaque = false
        panel.backgroundColor = .clear
        panel.hasShadow = true
        panel.hidesOnDeactivate = false
        panel.isMovable = false
        panel.isReleasedWhenClosed = false
        panel.sharingType = .readOnly
        panel.collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary, .ignoresCycle]
        panel.contentViewController = hostingController
        panel.onKeyEquivalent = { [weak self] event in
            self?.handlePanelKeyEvent(event) ?? false
        }

        self.hostingController = hostingController
        self.panel = panel
        panel.setContentSize(measuredPanelSize())
    }

    private func setupContextMenu(store: UsageStore) {
        let menu = NSMenu()
        let openItem = NSMenuItem(title: store.strings.contextMenuOpen, action: #selector(menuOpenPopover), keyEquivalent: "")
        openItem.target = self
        menu.addItem(openItem)

        let refreshItem = NSMenuItem(title: store.strings.contextMenuRefresh, action: #selector(menuRefreshNow), keyEquivalent: "r")
        refreshItem.target = self
        menu.addItem(refreshItem)

        menu.addItem(.separator())

        let quitItem = NSMenuItem(title: store.strings.contextMenuQuit, action: #selector(menuQuit), keyEquivalent: "q")
        quitItem.target = self
        menu.addItem(quitItem)

        self.openMenuItem = openItem
        self.refreshMenuItem = refreshItem
        self.quitMenuItem = quitItem
        self.contextMenu = menu
    }

    private func bindStoreUpdates(store: UsageStore) {
        store.objectWillChange
            .receive(on: DispatchQueue.main)
            .sink { [weak self, weak store] _ in
                Task { @MainActor in
                    guard let self, let store else { return }
                    self.updateStatusButton(store: store)
                    self.updateMenuTitles(store: store)
                }
            }
            .store(in: &cancellables)
    }

    private func updateMenuTitles(store: UsageStore) {
        let strings = store.strings
        if openMenuItem?.title != strings.contextMenuOpen {
            openMenuItem?.title = strings.contextMenuOpen
        }
        if refreshMenuItem?.title != strings.contextMenuRefresh {
            refreshMenuItem?.title = strings.contextMenuRefresh
        }
        if quitMenuItem?.title != strings.contextMenuQuit {
            quitMenuItem?.title = strings.contextMenuQuit
        }
    }

    private func syncLoadingSpinner(isLoading: Bool) {
        if isLoading {
            guard loadingSpinnerTimer == nil else { return }
            loadingSpinnerFrame = 0
            let timer = Timer(timeInterval: 0.075, repeats: true) { [weak self] _ in
                Task { @MainActor in
                    guard let self, let store = self.store else { return }
                    self.loadingSpinnerFrame = (self.loadingSpinnerFrame + 1) % 12
                    self.updateStatusButton(store: store)
                }
            }
            RunLoop.main.add(timer, forMode: .common)
            loadingSpinnerTimer = timer
        } else {
            stopLoadingSpinner()
        }
    }

    private func stopLoadingSpinner() {
        loadingSpinnerTimer?.invalidate()
        loadingSpinnerTimer = nil
        loadingSpinnerFrame = 0
    }

    private func updateStatusButton(store: UsageStore) {
        guard let button = statusItem?.button else { return }
        let presentation = store.menuBarPresentation
        syncLoadingSpinner(isLoading: presentation.isLoading)

        let isDark = button.effectiveAppearance.bestMatch(from: [.darkAqua, .aqua]) == .darkAqua
        let iconKey = "\(isDark)|\(presentation.baseColorPreset.rawValue)|\(presentation.iconHighlightLevel.rawValue)|\(presentation.isLoading)|\(presentation.isLoading ? loadingSpinnerFrame : -1)"
        if iconKey != lastRenderedIconKey {
            lastRenderedIconKey = iconKey
            button.image = makeStatusIcon(
                highlightLevel: presentation.iconHighlightLevel,
                baseColorPreset: presentation.baseColorPreset,
                isLoading: presentation.isLoading,
                spinnerFrame: loadingSpinnerFrame,
                isDark: isDark
            )
        }

        let tooltip = store.menuBarTooltip
        let segmentSignature = presentation.segments
            .map { "\($0.text)#\($0.highlightLevel.rawValue)" }
            .joined(separator: "|")
        let titleKey = "\(isDark)|\(presentation.baseColorPreset.rawValue)|\(presentation.isIconOnly)|\(presentation.isLoading)|\(presentation.plainTitle)|\(segmentSignature)|\(tooltip)"
        guard titleKey != lastRenderedTitleKey else { return }
        lastRenderedTitleKey = titleKey

        if presentation.isIconOnly {
            button.title = ""
            button.imagePosition = .imageOnly
        } else if presentation.baseColorPreset != .system || presentation.hasHighlightedSegment || presentation.isLoading {
            let weight: NSFont.Weight = (presentation.baseColorPreset == .highContrast) ? .semibold : .medium
            let font = NSFont.monospacedDigitSystemFont(ofSize: 12, weight: weight)
            let attributed = NSMutableAttributedString(string: " ", attributes: [.font: font])
            let resolvedBase = baseColor(for: presentation.baseColorPreset, isDark: isDark)

            if !presentation.segments.isEmpty {
                for (index, segment) in presentation.segments.enumerated() {
                    if index > 0 {
                        attributed.append(NSAttributedString(string: " ", attributes: [.font: font]))
                    }
                    let baseSegColor = highlightColor(for: segment.highlightLevel, isDark: isDark)
                        ?? resolvedBase
                        ?? .labelColor
                    let color: NSColor
                    if presentation.isLoading {
                        color = (resolvedBase == nil && segment.highlightLevel == .normal)
                            ? .secondaryLabelColor
                            : baseSegColor.withAlphaComponent(0.62)
                    } else {
                        color = baseSegColor
                    }
                    attributed.append(
                        NSAttributedString(
                            string: segment.text,
                            attributes: [
                                .font: font,
                                .foregroundColor: color,
                            ]
                        )
                    )
                }
            } else {
                let fallbackColor: NSColor = if let resolvedBase {
                    presentation.isLoading ? resolvedBase.withAlphaComponent(0.85) : resolvedBase
                } else {
                    presentation.isLoading ? .secondaryLabelColor : .labelColor
                }
                attributed.append(
                    NSAttributedString(
                        string: presentation.plainTitle,
                        attributes: [
                            .font: font,
                            .foregroundColor: fallbackColor,
                        ]
                    )
                )
            }

            button.attributedTitle = attributed
            button.imagePosition = .imageLeading
        } else {
            button.font = .monospacedDigitSystemFont(ofSize: 12, weight: .medium)
            button.title = " \(presentation.plainTitle)"
            button.imagePosition = .imageLeading
        }

        if button.toolTip != tooltip {
            button.toolTip = tooltip
        }
    }

    @objc private func handleStatusItemClick(_ sender: NSStatusBarButton) {
        guard let event = NSApp.currentEvent else {
            togglePopoverFromMenuClick()
            return
        }

        if event.type == .rightMouseUp {
            if let menu = contextMenu, let item = statusItem {
                item.menu = menu
                item.button?.performClick(nil)
                item.menu = nil
            }
            return
        }

        if panel?.isVisible != true,
           let dismissedAt = lastDismissedByGlobalClickAt,
           Date().timeIntervalSince(dismissedAt) < 0.25
        {
            lastDismissedByGlobalClickAt = nil
            return
        }
        lastDismissedByGlobalClickAt = nil

        togglePopoverFromMenuClick()
    }

    @objc private func menuOpenPopover() {
        showPopover(trigger: .menuClick)
    }

    @objc private func menuRefreshNow() {
        showPopover(trigger: .manual)
    }

    @objc private func menuQuit() {
        NSApp.terminate(nil)
    }

    private func togglePopoverFromMenuClick() {
        guard let panel else { return }
        if panel.isVisible {
            closePopover()
        } else {
            showPopover(trigger: .menuClick)
        }
    }

    private func togglePopoverFromShortcut() {
        guard let panel else { return }
        if panel.isVisible {
            closePopover()
        } else {
            showPopover(trigger: .shortcut)
        }
    }

    private func showPopover(trigger: RefreshTrigger) {
        guard let panel, let button = statusItem?.button else { return }
        lastDismissedByGlobalClickAt = nil

        if !panel.isVisible {
            let size = measuredPanelSize()
            let width = size.width
            let height = size.height

            if let buttonWindow = button.window {
                let windowRect = button.convert(button.bounds, to: nil)
                let screenRect = buttonWindow.convertToScreen(windowRect)
                let targetScreen = NSScreen.screens.first(where: {
                    $0.frame.contains(NSPoint(x: screenRect.midX, y: screenRect.midY))
                }) ?? buttonWindow.screen ?? NSScreen.main ?? NSScreen.screens.first
                let visible = targetScreen?.visibleFrame ?? NSRect(x: 0, y: 0, width: 1440, height: 900)
                let rawX = round(screenRect.midX - width / 2)
                let originX = min(max(rawX, visible.minX + 8), max(visible.minX + 8, visible.maxX - width - 8))
                let topY = round(screenRect.minY - 6)
                let maxHeight = max(280, topY - (visible.minY + 8))
                let finalHeight = min(height, maxHeight)
                let originY = topY - finalHeight

                lockedPanelOriginX = originX
                lockedPanelTopY = topY
                lockedScreenVisibleFrame = visible
                panel.setFrame(NSRect(x: originX, y: originY, width: width, height: finalHeight), display: true)
            } else if let visible = (NSScreen.main ?? NSScreen.screens.first)?.visibleFrame {
                let originX = max(visible.minX + 8, visible.maxX - width - 16)
                let topY = visible.maxY - 6
                let maxHeight = max(280, topY - (visible.minY + 8))
                let finalHeight = min(height, maxHeight)
                let originY = topY - finalHeight

                lockedPanelOriginX = originX
                lockedPanelTopY = topY
                lockedScreenVisibleFrame = visible
                panel.setFrame(NSRect(x: originX, y: originY, width: width, height: finalHeight), display: true)
            }

            panel.invalidateShadow()
            NSApp.activate(ignoringOtherApps: true)
            panel.makeKeyAndOrderFront(nil)
            panel.makeKey()
            store?.tickNow()
            installMonitors()
            startUiRefreshTimer()
        }

        store?.handleTrigger(trigger)
    }

    private func schedulePanelResize(to rawSize: CGSize) {
        guard let panel, panel.isVisible, !isUpdatingPanelFrame else { return }
        guard rawSize.width >= 300, rawSize.height >= 240 else { return }

        let originX = lockedPanelOriginX ?? panel.frame.origin.x
        let topY = lockedPanelTopY ?? panel.frame.maxY
        let minY = (lockedScreenVisibleFrame?.minY ?? 0) + 8
        let targetWidth = max(320, ceil(rawSize.width))
        let maxHeight = max(280, topY - minY)
        let targetHeight = min(max(280, ceil(rawSize.height)), maxHeight)

        guard abs(panel.frame.width - targetWidth) > 0.5 || abs(panel.frame.height - targetHeight) > 0.5 else {
            return
        }

        DispatchQueue.main.async { [weak self] in
            guard let self, let panel = self.panel, panel.isVisible else { return }
            guard abs(panel.frame.width - targetWidth) > 0.5 || abs(panel.frame.height - targetHeight) > 0.5 else {
                return
            }
            self.isUpdatingPanelFrame = true
            defer { self.isUpdatingPanelFrame = false }
            let originY = topY - targetHeight
            panel.setFrame(NSRect(x: originX, y: originY, width: targetWidth, height: targetHeight), display: true)
            panel.invalidateShadow()
        }
    }

    private func closePopover() {
        guard let panel, panel.isVisible else { return }
        panel.orderOut(nil)
        stopUiRefreshTimer()
        removeMonitors()
        lockedPanelOriginX = nil
        lockedPanelTopY = nil
        lockedScreenVisibleFrame = nil
        if store?.isRecordingShortcut == true {
            store?.setRecordingShortcut(false)
        }
        store?.showSettings = false
        store?.settingsTab = .general
    }

    private func installMonitors() {
        removeMonitors()

        globalMouseMonitor = NSEvent.addGlobalMonitorForEvents(
            matching: [.leftMouseDown, .rightMouseDown]
        ) { [weak self] _ in
            Task { @MainActor in
                guard let self, let panel = self.panel, panel.isVisible else { return }
                let mouseLocation = NSEvent.mouseLocation
                // Do not dismiss when a screenshot tool (e.g. screencaptureui) clicks inside the panel.
                if panel.frame.contains(mouseLocation) {
                    return
                }
                // Let status item button's own action handle clicks inside the status item bounds.
                if let button = self.statusItem?.button, let buttonWindow = button.window {
                    let buttonScreenRect = buttonWindow.convertToScreen(button.convert(button.bounds, to: nil))
                    if buttonScreenRect.insetBy(dx: -4, dy: -4).contains(mouseLocation) {
                        return
                    }
                }
                self.lastDismissedByGlobalClickAt = Date()
                self.closePopover()
            }
        }

        localKeyMonitor = NSEvent.addLocalMonitorForEvents(matching: .keyDown) { [weak self] event in
            guard let self else { return event }
            return self.handlePanelKeyEvent(event) ? nil : event
        }
    }

    @discardableResult
    private func handlePanelKeyEvent(_ event: NSEvent) -> Bool {
        guard let store, let panel, panel.isVisible else { return false }
        if store.isRecordingShortcut {
            return false
        }

        let modifiers = event.modifierFlags.intersection([.command, .option, .control, .shift])
        if modifiers.isEmpty && event.keyCode == UInt16(kVK_Escape) {
            closePopover()
            return true
        }

        if modifiers == .command {
            let chars = event.charactersIgnoringModifiers?.lowercased()
            if event.keyCode == UInt16(kVK_ANSI_R) || chars == "r" {
                store.handleTrigger(.manual)
                return true
            }
            if event.keyCode == UInt16(kVK_ANSI_Q) || chars == "q" {
                NSApp.terminate(nil)
                return true
            }
        }
        return false
    }

    private func removeMonitors() {
        if let globalMouseMonitor {
            NSEvent.removeMonitor(globalMouseMonitor)
            self.globalMouseMonitor = nil
        }
        if let localKeyMonitor {
            NSEvent.removeMonitor(localKeyMonitor)
            self.localKeyMonitor = nil
        }
    }

    private func startUiRefreshTimer() {
        stopUiRefreshTimer()
        // UI-only timer while popover is open to refresh relative timestamps; never invokes CLI tools.
        uiRefreshTimer = Timer.scheduledTimer(withTimeInterval: 5, repeats: true) { [weak self] _ in
            Task { @MainActor in
                self?.store?.tickNow()
            }
        }
    }

    private func stopUiRefreshTimer() {
        uiRefreshTimer?.invalidate()
        uiRefreshTimer = nil
    }
}

private final class PopoverPanel: NSPanel {
    var onKeyEquivalent: ((NSEvent) -> Bool)?

    override var canBecomeKey: Bool { true }
    override var canBecomeMain: Bool { false }

    override func performKeyEquivalent(with event: NSEvent) -> Bool {
        if onKeyEquivalent?(event) == true {
            return true
        }
        return super.performKeyEquivalent(with: event)
    }
}
