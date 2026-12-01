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
    private var globalMouseMonitor: Any?
    private var localKeyMonitor: Any?
    private var uiRefreshTimer: Timer?
    private var contextMenu: NSMenu?
    private var openMenuItem: NSMenuItem?
    private var refreshMenuItem: NSMenuItem?
    private var quitMenuItem: NSMenuItem?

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
        hotKeyManager?.unregister()
    }

    private func setupStatusItem(store: UsageStore) {
        let item = NSStatusBar.system.statusItem(withLength: NSStatusItem.variableLength)
        self.statusItem = item

        guard let button = item.button else { return }
        button.image = makeStatusIcon()
        button.imagePosition = .imageLeading
        button.font = .monospacedDigitSystemFont(ofSize: 12, weight: .medium)
        button.target = self
        button.action = #selector(handleStatusItemClick(_:))
        button.sendAction(on: [.leftMouseUp, .rightMouseUp])
        updateStatusButton(store: store)
    }

    private func makeStatusIcon() -> NSImage? {
        let image = NSImage(size: NSSize(width: 18, height: 18), flipped: false) { _ in
            let center = NSPoint(x: 9.0, y: 8.5)
            NSColor.black.setStroke()
            NSColor.black.setFill()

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
        image.isTemplate = true
        return image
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
        let title = store.menuBarTitle
        let formattedTitle = title.isEmpty ? "" : " \(title)"
        let targetPosition: NSControl.ImagePosition = title.isEmpty ? .imageOnly : .imageLeading
        let targetTooltip = store.menuBarTooltip

        if button.title != formattedTitle {
            button.title = formattedTitle
        }
        if button.imagePosition != targetPosition {
            button.imagePosition = targetPosition
        }
        if button.toolTip != targetTooltip {
            button.toolTip = targetTooltip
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
        // UI-only timer while popover is open to refresh relative timestamps; never invokes `agy`.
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
