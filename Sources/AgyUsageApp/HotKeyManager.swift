import AppKit
import ApplicationServices
import Carbon.HIToolbox
import Foundation

public enum HotKeyMode: Equatable, Sendable {
    case eventTap
    case carbonFallback
    case unavailable
}

public struct HotKeyRegistrationError: Equatable, Sendable {
    public let spec: HotKeySpec
    public let status: OSStatus
}

public struct HotKeySpec: Codable, Equatable, Sendable {
    public let keyCode: UInt32
    public let carbonModifiers: UInt32

    public static let defaultSpec = HotKeySpec(
        keyCode: UInt32(kVK_ANSI_U),
        carbonModifiers: UInt32(controlKey | optionKey)
    )

    public init(keyCode: UInt32, carbonModifiers: UInt32) {
        self.keyCode = keyCode
        self.carbonModifiers = carbonModifiers
    }

    public static func carbonModifiers(from flags: NSEvent.ModifierFlags) -> UInt32 {
        var result: UInt32 = 0
        if flags.contains(.control) { result |= UInt32(controlKey) }
        if flags.contains(.option) { result |= UInt32(optionKey) }
        if flags.contains(.shift) { result |= UInt32(shiftKey) }
        if flags.contains(.command) { result |= UInt32(cmdKey) }
        return result
    }

    public var cgEventFlags: CGEventFlags {
        var result: CGEventFlags = []
        if (carbonModifiers & UInt32(controlKey)) != 0 { result.insert(.maskControl) }
        if (carbonModifiers & UInt32(optionKey)) != 0 { result.insert(.maskAlternate) }
        if (carbonModifiers & UInt32(shiftKey)) != 0 { result.insert(.maskShift) }
        if (carbonModifiers & UInt32(cmdKey)) != 0 { result.insert(.maskCommand) }
        return result
    }

    public var hasPrimaryModifier: Bool {
        let mask = UInt32(controlKey | optionKey | cmdKey)
        return (carbonModifiers & mask) != 0
    }

    public var displayTokens: [String] {
        var tokens: [String] = []
        if (carbonModifiers & UInt32(controlKey)) != 0 { tokens.append("⌃") }
        if (carbonModifiers & UInt32(optionKey)) != 0 { tokens.append("⌥") }
        if (carbonModifiers & UInt32(shiftKey)) != 0 { tokens.append("⇧") }
        if (carbonModifiers & UInt32(cmdKey)) != 0 { tokens.append("⌘") }
        tokens.append(Self.keyDisplayName(for: keyCode))
        return tokens
    }

    public var displayString: String {
        displayTokens.joined(separator: " ")
    }

    public static func keyDisplayName(for keyCode: UInt32) -> String {
        switch Int(keyCode) {
        case kVK_ANSI_A: return "A"
        case kVK_ANSI_B: return "B"
        case kVK_ANSI_C: return "C"
        case kVK_ANSI_D: return "D"
        case kVK_ANSI_E: return "E"
        case kVK_ANSI_F: return "F"
        case kVK_ANSI_G: return "G"
        case kVK_ANSI_H: return "H"
        case kVK_ANSI_I: return "I"
        case kVK_ANSI_J: return "J"
        case kVK_ANSI_K: return "K"
        case kVK_ANSI_L: return "L"
        case kVK_ANSI_M: return "M"
        case kVK_ANSI_N: return "N"
        case kVK_ANSI_O: return "O"
        case kVK_ANSI_P: return "P"
        case kVK_ANSI_Q: return "Q"
        case kVK_ANSI_R: return "R"
        case kVK_ANSI_S: return "S"
        case kVK_ANSI_T: return "T"
        case kVK_ANSI_U: return "U"
        case kVK_ANSI_V: return "V"
        case kVK_ANSI_W: return "W"
        case kVK_ANSI_X: return "X"
        case kVK_ANSI_Y: return "Y"
        case kVK_ANSI_Z: return "Z"
        case kVK_ANSI_0: return "0"
        case kVK_ANSI_1: return "1"
        case kVK_ANSI_2: return "2"
        case kVK_ANSI_3: return "3"
        case kVK_ANSI_4: return "4"
        case kVK_ANSI_5: return "5"
        case kVK_ANSI_6: return "6"
        case kVK_ANSI_7: return "7"
        case kVK_ANSI_8: return "8"
        case kVK_ANSI_9: return "9"
        case kVK_ANSI_Minus: return "-"
        case kVK_ANSI_Equal: return "="
        case kVK_ANSI_LeftBracket: return "["
        case kVK_ANSI_RightBracket: return "]"
        case kVK_ANSI_Backslash: return "\\"
        case kVK_ANSI_Semicolon: return ";"
        case kVK_ANSI_Quote: return "'"
        case kVK_ANSI_Comma: return ","
        case kVK_ANSI_Period: return "."
        case kVK_ANSI_Slash: return "/"
        case kVK_ANSI_Grave: return "`"
        case kVK_Space: return "Space"
        case kVK_Return: return "↩"
        case kVK_Tab: return "⇥"
        case kVK_Delete: return "⌫"
        case kVK_ForwardDelete: return "⌦"
        case kVK_Escape: return "⎋"
        case kVK_UpArrow: return "↑"
        case kVK_DownArrow: return "↓"
        case kVK_LeftArrow: return "←"
        case kVK_RightArrow: return "→"
        case kVK_F1: return "F1"
        case kVK_F2: return "F2"
        case kVK_F3: return "F3"
        case kVK_F4: return "F4"
        case kVK_F5: return "F5"
        case kVK_F6: return "F6"
        case kVK_F7: return "F7"
        case kVK_F8: return "F8"
        case kVK_F9: return "F9"
        case kVK_F10: return "F10"
        case kVK_F11: return "F11"
        case kVK_F12: return "F12"
        default: return "#\(keyCode)"
        }
    }
}

private final class HotKeyTapState: @unchecked Sendable {
    static let shared = HotKeyTapState()

    private static let relevantMask: CGEventFlags = [
        .maskControl,
        .maskAlternate,
        .maskShift,
        .maskCommand,
    ]

    private let lock = NSLock()
    private var keyCode: Int64 = Int64(kVK_ANSI_U)
    private var modifierFlags: CGEventFlags = [.maskControl, .maskAlternate]
    private var isPaused = false
    private var swallowedKeyCode: Int64?
    private var eventTap: CFMachPort?

    func configure(spec: HotKeySpec) {
        lock.lock()
        keyCode = Int64(spec.keyCode)
        modifierFlags = spec.cgEventFlags
        swallowedKeyCode = nil
        lock.unlock()
    }

    func setPaused(_ paused: Bool) {
        lock.lock()
        isPaused = paused
        swallowedKeyCode = nil
        lock.unlock()
    }

    func setEventTap(_ tap: CFMachPort?) {
        lock.lock()
        eventTap = tap
        lock.unlock()
    }

    func handleEvent(type: CGEventType, event: CGEvent) -> Unmanaged<CGEvent>? {
        if type == .tapDisabledByTimeout || type == .tapDisabledByUserInput {
            lock.lock()
            let tap = eventTap
            lock.unlock()
            if let tap {
                CGEvent.tapEnable(tap: tap, enable: true)
            }
            return Unmanaged.passUnretained(event)
        }

        let incomingKeyCode = event.getIntegerValueField(.keyboardEventKeycode)

        if type == .keyUp {
            lock.lock()
            let shouldSwallow = (swallowedKeyCode == incomingKeyCode)
            if shouldSwallow {
                swallowedKeyCode = nil
            }
            lock.unlock()
            return shouldSwallow ? nil : Unmanaged.passUnretained(event)
        }

        guard type == .keyDown else {
            return Unmanaged.passUnretained(event)
        }

        let currentFlags = event.flags.intersection(Self.relevantMask)

        lock.lock()
        let matches = !isPaused && incomingKeyCode == keyCode && currentFlags == modifierFlags
        if matches {
            swallowedKeyCode = incomingKeyCode
        }
        lock.unlock()

        guard matches else {
            return Unmanaged.passUnretained(event)
        }

        if event.getIntegerValueField(.keyboardEventAutorepeat) == 0 {
            Task { @MainActor in
                HotKeyManager.handleTriggered()
            }
        }
        // Return nil so the keystroke is consumed before Raycast or any frontmost app sees it.
        return nil
    }
}

@MainActor
final class HotKeyManager {
    private static let hotKeySignature: OSType = 0x4147_5955 // 'AGYU'
    private static let hotKeyIDValue: UInt32 = 1
    private static let userDefaultsKey = "AgyUsage.HotKeySpec"

    private static weak var activeDispatcher: HotKeyManager?

    private var eventTapRunLoopSource: CFRunLoopSource?
    private var eventTapPort: CFMachPort?
    private var eventHandlerRef: EventHandlerRef?
    private var hotKeyRef: EventHotKeyRef?
    private var permissionPollTimer: Timer?
    private var isPaused = false

    private(set) var currentSpec: HotKeySpec
    private(set) var mode: HotKeyMode = .unavailable {
        didSet {
            if mode != oldValue {
                onModeChanged?(mode)
            }
        }
    }

    var onTrigger: (() -> Void)?
    var onModeChanged: ((HotKeyMode) -> Void)?

    init() {
        self.currentSpec = Self.loadSavedSpec()
        Self.activeDispatcher = self
    }

    static func loadSavedSpec() -> HotKeySpec {
        guard let data = UserDefaults.standard.data(forKey: userDefaultsKey),
              let decoded = try? JSONDecoder().decode(HotKeySpec.self, from: data)
        else {
            return .defaultSpec
        }
        return decoded
    }

    static func saveSpec(_ spec: HotKeySpec) {
        if let data = try? JSONEncoder().encode(spec) {
            UserDefaults.standard.set(data, forKey: userDefaultsKey)
        }
    }

    @discardableResult
    static func requestAccessibilityPermission(prompt: Bool) -> Bool {
        let options = ["AXTrustedCheckOptionPrompt": prompt] as CFDictionary
        return AXIsProcessTrustedWithOptions(options)
    }

    static func openAccessibilitySettings() {
        guard let url = URL(string: "x-apple.systempreferences:com.apple.preference.security?Privacy_Accessibility") else {
            return
        }
        NSWorkspace.shared.open(url)
    }

    @discardableResult
    func register(spec: HotKeySpec) -> HotKeyRegistrationError? {
        currentSpec = spec
        Self.saveSpec(spec)
        Self.activeDispatcher = self

        HotKeyTapState.shared.configure(spec: spec)

        guard !isPaused else {
            unregisterCarbonHotKeyOnly()
            return nil
        }

        if installEventTapIfPossible() {
            stopPermissionPollTimer()
            unregisterCarbonHotKeyOnly()
            mode = .eventTap
            return nil
        }

        let carbonError = registerCarbonFallback(spec: spec)
        mode = (carbonError == nil) ? .carbonFallback : .unavailable
        startPermissionPollTimer()
        return carbonError
    }

    func pause() {
        isPaused = true
        HotKeyTapState.shared.setPaused(true)
        unregisterCarbonHotKeyOnly()
        stopPermissionPollTimer()
    }

    @discardableResult
    func resume() -> HotKeyRegistrationError? {
        isPaused = false
        HotKeyTapState.shared.setPaused(false)
        return register(spec: currentSpec)
    }

    func unregister() {
        stopPermissionPollTimer()
        teardownEventTap()
        unregisterCarbonHotKeyOnly()
        if let handler = eventHandlerRef {
            RemoveEventHandler(handler)
            eventHandlerRef = nil
        }
        mode = .unavailable
    }

    private func installEventTapIfPossible() -> Bool {
        if let tap = eventTapPort {
            CGEvent.tapEnable(tap: tap, enable: true)
            if CGEvent.tapIsEnabled(tap: tap) {
                return true
            }
            teardownEventTap()
        }

        let eventMask = CGEventMask(1) << CGEventType.keyDown.rawValue
            | CGEventMask(1) << CGEventType.keyUp.rawValue

        guard let tap = CGEvent.tapCreate(
            tap: .cgSessionEventTap,
            place: .headInsertEventTap,
            options: .defaultTap,
            eventsOfInterest: eventMask,
            callback: cgEventTapCallback,
            userInfo: nil
        ) else {
            return false
        }

        guard let source = CFMachPortCreateRunLoopSource(kCFAllocatorDefault, tap, 0) else {
            CFMachPortInvalidate(tap)
            return false
        }

        eventTapPort = tap
        eventTapRunLoopSource = source
        HotKeyTapState.shared.setEventTap(tap)

        CFRunLoopAddSource(CFRunLoopGetMain(), source, .commonModes)
        CGEvent.tapEnable(tap: tap, enable: true)
        return true
    }

    private func teardownEventTap() {
        HotKeyTapState.shared.setEventTap(nil)
        if let source = eventTapRunLoopSource {
            CFRunLoopRemoveSource(CFRunLoopGetMain(), source, .commonModes)
            eventTapRunLoopSource = nil
        }
        if let tap = eventTapPort {
            CGEvent.tapEnable(tap: tap, enable: false)
            CFMachPortInvalidate(tap)
            eventTapPort = nil
        }
    }

    private func registerCarbonFallback(spec: HotKeySpec) -> HotKeyRegistrationError? {
        installCarbonHandlerIfNeeded()
        unregisterCarbonHotKeyOnly()

        let hotKeyID = EventHotKeyID(signature: Self.hotKeySignature, id: Self.hotKeyIDValue)
        var newRef: EventHotKeyRef?
        let status = RegisterEventHotKey(
            spec.keyCode,
            spec.carbonModifiers,
            hotKeyID,
            GetEventDispatcherTarget(),
            0,
            &newRef
        )

        if status == noErr, let newRef {
            hotKeyRef = newRef
            return nil
        }

        return HotKeyRegistrationError(spec: spec, status: status)
    }

    private func unregisterCarbonHotKeyOnly() {
        if let ref = hotKeyRef {
            UnregisterEventHotKey(ref)
            hotKeyRef = nil
        }
    }

    private func installCarbonHandlerIfNeeded() {
        guard eventHandlerRef == nil else { return }

        var eventSpec = EventTypeSpec(
            eventClass: OSType(kEventClassKeyboard),
            eventKind: UInt32(kEventHotKeyPressed)
        )

        var newHandler: EventHandlerRef?
        let status = InstallEventHandler(
            GetEventDispatcherTarget(),
            carbonHotKeyCallback,
            1,
            &eventSpec,
            nil,
            &newHandler
        )
        if status == noErr {
            eventHandlerRef = newHandler
        }
    }

    private func startPermissionPollTimer() {
        guard permissionPollTimer == nil else { return }
        // Accessibility-check-only timer while waiting for user permission; never invokes `agy`.
        permissionPollTimer = Timer.scheduledTimer(withTimeInterval: 2, repeats: true) { [weak self] _ in
            Task { @MainActor in
                guard let self, !self.isPaused else { return }
                if AXIsProcessTrusted() {
                    _ = self.register(spec: self.currentSpec)
                }
            }
        }
    }

    private func stopPermissionPollTimer() {
        permissionPollTimer?.invalidate()
        permissionPollTimer = nil
    }

    fileprivate static func handleTriggered() {
        activeDispatcher?.onTrigger?()
    }

    fileprivate static func handleCarbonHotKeyEvent(id: UInt32) {
        guard id == hotKeyIDValue else { return }
        handleTriggered()
    }
}

private func cgEventTapCallback(
    _ proxy: CGEventTapProxy,
    _ type: CGEventType,
    _ event: CGEvent,
    _ userInfo: UnsafeMutableRawPointer?
) -> Unmanaged<CGEvent>? {
    HotKeyTapState.shared.handleEvent(type: type, event: event)
}

private func carbonHotKeyCallback(
    _ nextHandler: EventHandlerCallRef?,
    _ event: EventRef?,
    _ userData: UnsafeMutableRawPointer?
) -> OSStatus {
    guard let event else { return OSStatus(eventNotHandledErr) }

    var hotKeyID = EventHotKeyID()
    let status = GetEventParameter(
        event,
        EventParamName(kEventParamDirectObject),
        EventParamType(typeEventHotKeyID),
        nil,
        MemoryLayout<EventHotKeyID>.size,
        nil,
        &hotKeyID
    )

    guard status == noErr, hotKeyID.signature == 0x4147_5955 else {
        return OSStatus(eventNotHandledErr)
    }

    let id = hotKeyID.id
    Task { @MainActor in
        HotKeyManager.handleCarbonHotKeyEvent(id: id)
    }
    return noErr
}
