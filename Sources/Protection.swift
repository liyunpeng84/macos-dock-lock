import AppKit
import ApplicationServices

// The event tap and configuration changes share the main run loop.
final class MotionFilter {
    private var port: CFMachPort?
    private var layout: Layout?

    var running: Bool {
        guard let port else { return false }
        return CGEvent.tapIsEnabled(tap: port)
    }

    func apply(_ plan: Layout?) {
        layout = plan
        if plan != nil && running { return }
        if let port { CFMachPortInvalidate(port) }
        port = nil
        guard plan != nil else { return }
        let input = CGEvent.tapCreate(
            tap: .cgSessionEventTap, place: .headInsertEventTap, options: .defaultTap,
            eventsOfInterest: 1 << CGEventType.mouseMoved.rawValue,
            callback: { _, kind, event, context in
                let filter = Unmanaged<MotionFilter>.fromOpaque(context!).takeUnretainedValue()
                if kind == .tapDisabledByTimeout, let port = filter.port {
                    CGEvent.tapEnable(tap: port, enable: true)
                } else if kind == .mouseMoved {
                    filter.layout?.filter(event)
                }
                return Unmanaged.passUnretained(event)
            }, userInfo: Unmanaged.passUnretained(self).toOpaque())
        guard let input else { return }
        guard let source = CFMachPortCreateRunLoopSource(nil, input, 0) else {
            CFMachPortInvalidate(input)
            return
        }
        port = input
        CFRunLoopAddSource(CFRunLoopGetMain(), source, .commonModes)
        CGEvent.tapEnable(tap: input, enable: true)
    }

    deinit { if let port { CFMachPortInvalidate(port) } }
}

extension Layout {
    func filter(_ event: CGEvent) {
        guard let corrected = adjusted(event.location), event.type == .mouseMoved,
              !event.flags.contains(.maskAlternate) else { return }
        event.location = corrected
    }
}

@MainActor
enum DockReturn {
    static var unlocked: Bool {
        guard let session = CGSessionCopyCurrentDictionary() as? [String: Any] else { return false }
        return session["kCGSSessionOnConsoleKey"] as? Bool == true &&
            session["kCGSessionLoginDoneKey"] as? Bool == true &&
            session["CGSSessionScreenIsLocked"] as? Bool != true
    }

    static var idle: Bool {
        handsOff && [CGEventType.mouseMoved, .leftMouseUp, .rightMouseUp, .scrollWheel, .keyDown]
            .allSatisfy { CGEventSource.secondsSinceLastEventType(.hidSystemState, eventType: $0) > 0.8 }
    }

    private static var handsOff: Bool {
        NSEvent.pressedMouseButtons == 0 &&
            NSEvent.modifierFlags.intersection([.command, .shift, .option, .control]).isEmpty
    }

    static func host(in layout: Layout) -> Int? {
        guard let pid = NSRunningApplication.runningApplications(withBundleIdentifier: "com.apple.dock")
            .first?.processIdentifier else { return nil }
        let dock = AXUIElementCreateApplication(pid)
        AXUIElementSetMessagingTimeout(dock, 0.12)
        func attribute(_ element: AXUIElement, _ name: String) -> CFTypeRef? {
            var value: CFTypeRef?
            guard AXUIElementCopyAttributeValue(element, name as CFString, &value) == .success else { return nil }
            return value
        }
        // The Dock can have no AXWindows. Only trust the position of its actual icon list.
        let items = attribute(dock, kAXChildrenAttribute) as? [AXUIElement] ?? []
        for item in items where attribute(item, kAXRoleAttribute) as? String == kAXListRole {
            var point = CGPoint.zero
            guard let value = attribute(item, kAXPositionAttribute),
                  CFGetTypeID(value) == AXValueGetTypeID(),
                  AXValueGetValue(value as! AXValue, .cgPoint, &point) else { continue }
            return layout.frames.firstIndex { $0.contains(point) }
        }
        return nil
    }

    static func move(to landing: Lane, on desktop: Desktop, layout: Layout) async throws {
        guard unlocked, idle, CGPreflightPostEventAccess(), Desktop.current() == desktop,
              let source = CGEventSource(stateID: .privateState),
              let origin = CGEvent(source: nil)?.location else { return }
        source.localEventsSuppressionInterval = 0
        var last = origin
        defer {
            // Never pull the cursor back after real input or a change in topology.
            if last != origin, handsOff, unlocked, CGEvent(source: nil)?.location == last,
               Desktop.current() == desktop, CGWarpMouseCursorPosition(origin) == .success {
                CGAssociateMouseAndMouseCursorPosition(1)
            }
        }
        for tick in 0..<70 {
            try Task.checkCancellation()
            guard handsOff, unlocked, CGEvent(source: nil)?.location == last else { return }
            var point = landing.center
            point.y -= CGFloat(max(0, 10 - tick) * 4)
            guard let motion = CGEvent(mouseEventSource: source, mouseType: .mouseMoved,
                                       mouseCursorPosition: point, mouseButton: .left) else { return }
            motion.setIntegerValueField(.mouseEventDeltaY, value: tick < 10 ? 4 : 30)
            motion.post(tap: .cghidEventTap)
            last = point
            try await Task.sleep(nanoseconds: 10_000_000)
            if tick >= 14 && tick % 5 == 4 && host(in: layout) == layout.target { return }
        }
    }
}
