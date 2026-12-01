import AgyUsageCore
import AppKit
import Carbon.HIToolbox
import Combine
import SwiftUI

@MainActor
final class AppDelegate: NSObject, NSApplicationDelegate, NSPopoverDelegate {
    private var statusItem: NSStatusItem?
    private var popover: NSPopover?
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
    private var lastRenderedButtonKey: String?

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
        setupPopover(store: usageStore)
        setupContextMenu(store: usageStore)
        bindStoreUpdates(store: usageStore)
    }

    func applicationWillTerminate(_ notification: Notification) {
        stopUiRefreshTimer()
        removeMonitors()
        appearanceObservation?.invalidate()
        appearanceObservation = nil
        hotKeyManager?.unregister()
    }

    private func setupStatusItem(store: UsageStore) {
        let item = NSStatusBar.system.statusItem(withLength: NSStatusItem.variableLength)
        self.statusItem = item

        guard let button = item.button else { return }
        button.font = .monospacedDigitSystemFont(ofSize: 12, weight: .medium)
        button.target = self
        button.action = #selector(handleStatusItemClick(_:))
        button.sendAction(on: [.leftMouseUp, .rightMouseUp])

        appearanceObservation = button.observe(\.effectiveAppearance, options: [.new]) { [weak self] _, _ in
            Task { @MainActor in
                guard let self, let store = self.store else { return }
                self.updateStatusButton(store: store)
            }
        }

        updateStatusButton(store: store)
    }

    private func makeStatusIcon(highlightLevel: QuotaHighlightLevel, isDark: Bool) -> NSImage {
        let strokeColor = highlightColor(for: highlightLevel, isDark: isDark) ?? .black
        let image = NSImage(size: NSSize(width: 18, height: 18), flipped: false) { _ in
            let center = NSPoint(x: 9.0, y: 8.5)
            strokeColor.setStroke()
            strokeColor.setFill()

            let outer = NSBezierPath()
            outer.appendArc(withCenter: center, radius: 6.7, startAngle: 225, endAngle: -45, clockwise: true)
            outer.lineWidth = 1.6
            outer.lineCapStyle = .round
            outer.stroke()

            let inner = NSBezierPath()
            inner.appendArc(withCenter: center, radius: 3.7, startAngle: 225, endAngle: 12, clockwise: true)
            inner.lineWidth = 1.55
            inner.lineCapStyle = .round
            inner.stroke()

            let dotRect = NSRect(x: center.x - 1.15, y: center.y - 1.15, width: 2.3, height: 2.3)
            NSBezierPath(ovalIn: dotRect).fill()
            return true
        }
        image.isTemplate = (highlightLevel == .normal)
        return image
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

    private func setupPopover(store: UsageStore) {
        let popover = NSPopover()
        popover.behavior = .applicationDefined
        popover.animates = true
        popover.delegate = self

        let rootView = UsagePopoverView(store: store) {
            NSApp.terminate(nil)
        }
        let hostingController = NSHostingController(rootView: rootView)
        hostingController.sizingOptions = .preferredContentSize
        popover.contentViewController = hostingController
        self.popover = popover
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

    private func updateStatusButton(store: UsageStore) {
        guard let button = statusItem?.button else { return }
        let presentation = store.menuBarPresentation
        let isDark = button.effectiveAppearance.bestMatch(from: [.darkAqua, .aqua]) == .darkAqua
        let tooltip = store.menuBarTooltip

        let segmentSignature = presentation.segments
            .map { "\($0.text)#\($0.highlightLevel.rawValue)" }
            .joined(separator: "|")
        let renderKey = "\(isDark)|\(presentation.iconHighlightLevel.rawValue)|\(presentation.isIconOnly)|\(presentation.plainTitle)|\(segmentSignature)|\(tooltip)"
        guard renderKey != lastRenderedButtonKey else { return }
        lastRenderedButtonKey = renderKey

        button.image = makeStatusIcon(highlightLevel: presentation.iconHighlightLevel, isDark: isDark)

        if presentation.isIconOnly {
            button.title = ""
            button.imagePosition = .imageOnly
        } else if presentation.hasHighlightedSegment {
            let font = NSFont.monospacedDigitSystemFont(ofSize: 12, weight: .medium)
            let attributed = NSMutableAttributedString(string: " ", attributes: [.font: font])

            for (index, segment) in presentation.segments.enumerated() {
                if index > 0 {
                    attributed.append(NSAttributedString(string: " ", attributes: [.font: font]))
                }
                let color = highlightColor(for: segment.highlightLevel, isDark: isDark) ?? .labelColor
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

            if presentation.isLoadingSuffix {
                attributed.append(
                    NSAttributedString(
                        string: " …",
                        attributes: [
                            .font: font,
                            .foregroundColor: NSColor.secondaryLabelColor,
                        ]
                    )
                )
            }

            button.attributedTitle = attributed
            button.imagePosition = .imageLeading
        } else {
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
        guard let popover else { return }
        if popover.isShown {
            closePopover()
        } else {
            showPopover(trigger: .menuClick)
        }
    }

    private func togglePopoverFromShortcut() {
        guard let popover else { return }
        if popover.isShown {
            closePopover()
        } else {
            showPopover(trigger: .shortcut)
        }
    }

    private func showPopover(trigger: RefreshTrigger) {
        guard let popover, let button = statusItem?.button else { return }
        NSApp.activate(ignoringOtherApps: true)
        if !popover.isShown {
            popover.show(relativeTo: button.bounds, of: button, preferredEdge: .maxY)
        }
        store?.handleTrigger(trigger)
    }

    private func closePopover() {
        popover?.performClose(nil)
    }

    func popoverDidShow(_ notification: Notification) {
        store?.tickNow()
        installMonitors()
        startUiRefreshTimer()
    }

    func popoverDidClose(_ notification: Notification) {
        stopUiRefreshTimer()
        removeMonitors()
        store?.showSettings = false
        store?.settingsTab = .general
    }

    private func installMonitors() {
        removeMonitors()

        globalMouseMonitor = NSEvent.addGlobalMonitorForEvents(
            matching: [.leftMouseDown, .rightMouseDown]
        ) { [weak self] _ in
            Task { @MainActor in
                self?.closePopover()
            }
        }

        localKeyMonitor = NSEvent.addLocalMonitorForEvents(matching: .keyDown) { [weak self] event in
            guard let self, let store = self.store else { return event }
            if store.isRecordingShortcut {
                return event
            }

            if event.keyCode == UInt16(kVK_Escape) {
                self.closePopover()
                return nil
            }

            let modifiers = event.modifierFlags.intersection(.deviceIndependentFlagsMask)
            if modifiers == .command {
                if event.charactersIgnoringModifiers?.lowercased() == "r" {
                    store.handleTrigger(.manual)
                    return nil
                }
                if event.charactersIgnoringModifiers?.lowercased() == "q" {
                    NSApp.terminate(nil)
                    return nil
                }
            }
            return event
        }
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
