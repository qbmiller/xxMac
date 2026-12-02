import AppKit
import Carbon
import HotKey
import OSLog

final class CarbonHotKeyRegistration {
    private static let logger = Logger(subsystem: Bundle.main.bundleIdentifier ?? "xxMac", category: "CarbonHotKey")
    private static let eventTarget = GetApplicationEventTarget()

    private struct TapRegistration {
        let configuration: HotKeyConfiguration
        let keyCode: Int64
        let modifiers: CGEventFlags
        let name: String
        let consumesKeyDown: Bool
        let handler: () -> Void
    }

    private struct PendingModifierRelease {
        let token: UUID
        let modifiers: CGEventFlags
        let name: String
        let handler: () -> Void
    }

    private static var recordingSession: (id: UUID, handler: (HotKeyConfiguration) -> Void, didEnd: () -> Void)?

    static func beginRecording(_ handler: @escaping (HotKeyConfiguration) -> Void, didEnd: @escaping () -> Void = {}) -> UUID {
        let previous = recordingSession
        recordingSession = nil
        previous?.didEnd()
        let id = UUID()
        pendingModifierReleases.removeAll()
        recordingSession = (id, handler, didEnd)
        return id
    }

    static func endRecording(_ id: UUID?) {
        guard let id, let session = recordingSession, session.id == id else { return }
        recordingSession = nil
        session.didEnd()
    }

    private static var nextID: UInt32 = 1
    private static var handlers: [UInt32: () -> Void] = [:]
    private static var tapRegistrations: [UInt32: TapRegistration] = [:]
    private static var lastHandledAt: [UInt32: Date] = [:]
    private static var pendingModifierReleases: [UInt32: PendingModifierRelease] = [:]
    private static var eventHandler: EventHandlerRef?
    private static var eventTap: CFMachPort?
    private static var eventTapRunLoopSource: CFRunLoopSource?
    private static let signature: FourCharCode = {
        var result: FourCharCode = 0
        for character in "XxHK".utf16 {
            result = (result << 8) + FourCharCode(character)
        }
        return result
    }()

    private let id: UInt32
    private let name: String
    private var eventHotKey: EventHotKeyRef?

    init?(
        configuration: HotKeyConfiguration,
        name: String = "unnamed",
        consumesKeyDown: Bool = false,
        handler: @escaping () -> Void
    ) {
        Self.installEventHandlerIfNeeded()

        id = Self.nextID
        Self.nextID += 1
        self.name = name

        Self.handlers[id] = handler
        Self.tapRegistrations[id] = TapRegistration(
            configuration: configuration,
            keyCode: Int64(configuration.key.carbonKeyCode),
            modifiers: Self.cgEventFlags(from: configuration.modifiers),
            name: name,
            consumesKeyDown: consumesKeyDown,
            handler: handler
        )
        Self.installEventTapIfNeeded()

        var registeredHotKey: EventHotKeyRef?
        let hotKeyID = EventHotKeyID(signature: Self.signature, id: id)
        var status = RegisterEventHotKey(
            configuration.key.carbonKeyCode,
            configuration.modifiers.carbonFlags,
            hotKeyID,
            Self.eventTarget,
            UInt32(kEventHotKeyExclusive),
            &registeredHotKey
        )
        var registrationMode = "exclusive"

        if status != noErr {
            status = RegisterEventHotKey(
                configuration.key.carbonKeyCode,
                configuration.modifiers.carbonFlags,
                hotKeyID,
                Self.eventTarget,
                UInt32(kEventHotKeyNoOptions),
                &registeredHotKey
            )
            registrationMode = "shared"
        }

        if status == noErr, let registeredHotKey {
            eventHotKey = registeredHotKey
            Self.logger.notice("registered name=\(name, privacy: .public) mode=\(registrationMode, privacy: .public) target=application key=\(configuration.displayString, privacy: .public) id=\(self.id)")
        } else {
            Self.logger.error("register failed name=\(name, privacy: .public) target=application key=\(configuration.displayString, privacy: .public) status=\(status)")
        }
    }

    deinit {
        Self.handlers.removeValue(forKey: id)
        Self.tapRegistrations.removeValue(forKey: id)
        Self.lastHandledAt.removeValue(forKey: id)
        Self.pendingModifierReleases.removeValue(forKey: id)
        if let eventHotKey {
            UnregisterEventHotKey(eventHotKey)
        }
        Self.stopEventTapIfUnused()
    }

    private static func installEventHandlerIfNeeded() {
        guard eventHandler == nil else { return }

        let eventSpecs = [
            EventTypeSpec(eventClass: OSType(kEventClassKeyboard), eventKind: UInt32(kEventHotKeyPressed)),
            EventTypeSpec(eventClass: OSType(kEventClassKeyboard), eventKind: UInt32(kEventHotKeyReleased))
        ]
        let status = eventSpecs.withUnsafeBufferPointer { buffer in
            InstallEventHandler(
                eventTarget,
                carbonHotKeyEventHandler,
                buffer.count,
                buffer.baseAddress,
                nil,
                &eventHandler
            )
        }
        if status != noErr {
            logger.error("install handler failed status=\(status)")
        } else {
            logger.notice("event handler installed target=application")
        }
    }

    static func handle(_ event: EventRef?) -> OSStatus {
        guard let event else { return OSStatus(eventNotHandledErr) }

        var hotKeyID = EventHotKeyID()
        let status = GetEventParameter(
            event,
            UInt32(kEventParamDirectObject),
            UInt32(typeEventHotKeyID),
            nil,
            MemoryLayout<EventHotKeyID>.size,
            nil,
            &hotKeyID
        )
        guard status == noErr else { return status }
        guard hotKeyID.signature == signature, let handler = handlers[hotKeyID.id] else {
            return OSStatus(eventNotHandledErr)
        }

        guard GetEventKind(event) == UInt32(kEventHotKeyPressed) else {
            return noErr
        }

        fire(id: hotKeyID.id, source: "carbon", handler: handler)
        return noErr
    }

    private static func installEventTapIfNeeded() {
        guard eventTap == nil else { return }

        guard AccessibilityManager.shared.checkAccessibilityPermissions() else {
            logger.warning("event tap fallback disabled: accessibility permission missing")
            return
        }

        let eventMask = (1 << CGEventType.keyDown.rawValue) | (1 << CGEventType.flagsChanged.rawValue)
        func createTap(options: CGEventTapOptions) -> CFMachPort? {
            CGEvent.tapCreate(
                tap: .cgSessionEventTap,
                place: .headInsertEventTap,
                options: options,
                eventsOfInterest: CGEventMask(eventMask),
                callback: carbonHotKeyEventTapCallback,
                userInfo: nil
            )
        }
        let activeTap = createTap(options: .defaultTap)
        guard let tap = activeTap ?? createTap(options: .listenOnly) else {
            logger.error("event tap fallback creation failed")
            return
        }

        eventTap = tap
        eventTapRunLoopSource = CFMachPortCreateRunLoopSource(kCFAllocatorDefault, tap, 0)
        if let eventTapRunLoopSource {
            CFRunLoopAddSource(CFRunLoopGetMain(), eventTapRunLoopSource, .commonModes)
        }
        CGEvent.tapEnable(tap: tap, enable: true)
        logger.notice("event tap fallback started canConsume=\(activeTap != nil)")
    }

    private static func stopEventTapIfUnused() {
        guard tapRegistrations.isEmpty else { return }

        if let eventTap {
            CGEvent.tapEnable(tap: eventTap, enable: false)
        }
        if let eventTapRunLoopSource {
            CFRunLoopRemoveSource(CFRunLoopGetMain(), eventTapRunLoopSource, .commonModes)
        }
        eventTap = nil
        eventTapRunLoopSource = nil
    }

    static func handleTap(type: CGEventType, event: CGEvent) -> Unmanaged<CGEvent>? {
        if type == .tapDisabledByTimeout || type == .tapDisabledByUserInput {
            if let eventTap {
                CGEvent.tapEnable(tap: eventTap, enable: true)
            }
            return Unmanaged.passUnretained(event)
        }

        if type == .flagsChanged {
            dispatchPendingHandlersIfModifiersReleased()
            return Unmanaged.passUnretained(event)
        }

        guard type == .keyDown else {
            return Unmanaged.passUnretained(event)
        }

        let keyCode = event.getIntegerValueField(.keyboardEventKeycode)
        let modifiers = event.flags.intersection([.maskCommand, .maskControl, .maskAlternate, .maskShift])

        for (id, registration) in tapRegistrations
        where registration.keyCode == keyCode && registration.modifiers == modifiers {
            if registration.consumesKeyDown {
                if event.getIntegerValueField(.keyboardEventAutorepeat) == 0 {
                    // Return to the event tap before opening or activating the target app.
                    DispatchQueue.main.async {
                        guard let current = tapRegistrations[id] else { return }
                        fire(id: id, source: "tap", name: current.name, handler: current.handler)
                    }
                }
                return nil
            }
            fire(id: id, source: "tap", name: registration.name, handler: registration.handler)
            break
        }

        return Unmanaged.passUnretained(event)
    }

    private static func fire(id: UInt32, source: String, name: String? = nil, handler: @escaping () -> Void) {
        let now = Date()
        if let last = lastHandledAt[id], now.timeIntervalSince(last) < 0.5 {
            return
        }
        lastHandledAt[id] = now
        if let recordingSession, let registration = tapRegistrations[id] {
            executeOnMain { recordingSession.handler(registration.configuration) }
            return
        }
        let registrationName = name ?? tapRegistrations[id]?.name ?? "unknown"
        logger.notice("fired name=\(registrationName, privacy: .public) source=\(source, privacy: .public) id=\(id)")
        if source == "carbon", let registration = tapRegistrations[id] {
            scheduleAfterModifierRelease(
                id: id,
                modifiers: registration.modifiers,
                name: registrationName,
                handler: handler
            )
        } else {
            executeOnMain(handler)
        }
    }

    private static func scheduleAfterModifierRelease(
        id: UInt32,
        modifiers: CGEventFlags,
        name: String,
        handler: @escaping () -> Void
    ) {
        let trackedModifiers = modifiers.intersection([.maskCommand, .maskControl, .maskAlternate, .maskShift])
        guard !trackedModifiers.isEmpty, areAnyModifiersActive(trackedModifiers) else {
            logger.notice("dispatching name=\(name, privacy: .public) after modifier release")
            executeOnMain(handler)
            return
        }

        let pending = PendingModifierRelease(
            token: UUID(),
            modifiers: trackedModifiers,
            name: name,
            handler: handler
        )
        pendingModifierReleases[id] = pending
        pollPendingModifierRelease(id: id, token: pending.token, attemptsRemaining: 60)
    }

    private static func pollPendingModifierRelease(id: UInt32, token: UUID, attemptsRemaining: Int) {
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.01) {
            guard let pending = pendingModifierReleases[id], pending.token == token else { return }

            if !areAnyModifiersActive(pending.modifiers) || attemptsRemaining <= 0 {
                dispatchPendingHandler(id: id, pending: pending)
                return
            }

            pollPendingModifierRelease(id: id, token: token, attemptsRemaining: attemptsRemaining - 1)
        }
    }

    private static func dispatchPendingHandlersIfModifiersReleased() {
        for (id, pending) in pendingModifierReleases where !areAnyModifiersActive(pending.modifiers) {
            dispatchPendingHandler(id: id, pending: pending)
        }
    }

    private static func dispatchPendingHandler(id: UInt32, pending: PendingModifierRelease) {
        guard pendingModifierReleases[id]?.token == pending.token else { return }
        pendingModifierReleases.removeValue(forKey: id)
        logger.notice("dispatching name=\(pending.name, privacy: .public) after modifier release")
        executeOnMain(pending.handler)
    }

    private static func areAnyModifiersActive(_ modifiers: CGEventFlags) -> Bool {
        let activeModifiers = CGEventSource.flagsState(.combinedSessionState)
            .intersection([.maskCommand, .maskControl, .maskAlternate, .maskShift])
        return !activeModifiers.intersection(modifiers).isEmpty
    }

    private static func executeOnMain(_ handler: @escaping () -> Void) {
        if Thread.isMainThread {
            handler()
        } else {
            DispatchQueue.main.async(execute: handler)
        }
    }

    private static func cgEventFlags(from modifiers: NSEvent.ModifierFlags) -> CGEventFlags {
        var flags: CGEventFlags = []
        if modifiers.contains(.command) { flags.insert(.maskCommand) }
        if modifiers.contains(.control) { flags.insert(.maskControl) }
        if modifiers.contains(.option) { flags.insert(.maskAlternate) }
        if modifiers.contains(.shift) { flags.insert(.maskShift) }
        return flags
    }
}

private func carbonHotKeyEventHandler(
    eventHandlerCall: EventHandlerCallRef?,
    event: EventRef?,
    userData: UnsafeMutableRawPointer?
) -> OSStatus {
    CarbonHotKeyRegistration.handle(event)
}

private func carbonHotKeyEventTapCallback(
    proxy: CGEventTapProxy,
    type: CGEventType,
    event: CGEvent,
    userInfo: UnsafeMutableRawPointer?
) -> Unmanaged<CGEvent>? {
    CarbonHotKeyRegistration.handleTap(type: type, event: event)
}

private extension HotKeyConfiguration {
    var displayString: String {
        modifiers.displayString + key.displayString
    }
}
