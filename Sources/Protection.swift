import AppKit
import ApplicationServices

// The event tap and configuration changes share the main run loop.
final class MotionFilter {
    private var port: CFMachPort?
    private var layout: Layout?
    private var watchesDrags = false
    var onEdge: (() -> Void)?

    var running: Bool {
        guard let port else { return false }
        return CGEvent.tapIsEnabled(tap: port)
    }

    func apply(_ plan: Layout?, watchDrags: Bool = false) {
        layout = plan
        if plan != nil && running && watchesDrags == watchDrags { return }
        watchesDrags = watchDrags
        if let port { CFMachPortInvalidate(port) }
        port = nil
        guard plan != nil else { return }
        var mask: CGEventMask = 1 << CGEventType.mouseMoved.rawValue
        if watchDrags {
            for kind in [CGEventType.leftMouseDragged, .rightMouseDragged, .otherMouseDragged] {
                mask |= 1 << kind.rawValue
            }
        }
        let input = CGEvent.tapCreate(
            tap: .cgSessionEventTap, place: .headInsertEventTap, options: .defaultTap,
            eventsOfInterest: mask,
            callback: { _, kind, event, context in
                let filter = Unmanaged<MotionFilter>.fromOpaque(context!).takeUnretainedValue()
                if kind == .tapDisabledByTimeout, let port = filter.port {
                    CGEvent.tapEnable(tap: port, enable: true)
                } else if kind != .tapDisabledByUserInput, filter.layout?.filter(event) == true {
                    filter.onEdge?()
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
    // A drag can prompt a later check, but its coordinates must never change.
    @discardableResult
    func filter(_ event: CGEvent) -> Bool {
        guard let corrected = adjusted(event.location), !event.flags.contains(.maskAlternate) else { return false }
        switch event.type {
        case .mouseMoved: event.location = corrected
        case .leftMouseDragged, .rightMouseDragged, .otherMouseDragged: break
        default: return false
        }
        return true
    }
}

enum ReturnTrigger: String {
    case manual, refresh, space, edge

    // Allow a late display to settle even if the first check succeeds.
    var delays: [Int] {
        switch self {
        case .manual: return [1, 2, 4]
        case .refresh: return [1, 2, 5, 8, 8, 8, 8, 8, 8]
        case .space, .edge: return [1, 2, 4, 8, 8, 8, 8, 8, 8]
        }
    }

    func confirmed(after seconds: Int) -> Bool {
        self != .refresh || seconds >= 16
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

    // A hidden bottom Dock reports its top-left at maxY. On a shared seam
    // this belongs to the upper display, even if the lower one is listed first.
    static func host(at point: CGPoint, in layout: Layout) -> Int? {
        layout.frames.firstIndex {
            point.x >= $0.minX && point.x < $0.maxX && point.y > $0.minY && point.y <= $0.maxY
        }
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
            return host(at: point, in: layout)
        }
        return nil
    }

    // macOS can round a posted vertical step to a fractional point near the Dock.
    static func matches(_ actual: CGPoint?, expected: CGPoint) -> Bool {
        guard let actual else { return false }
        return actual.x == expected.x && abs(actual.y - expected.y) < 1
    }

    static func move(to landing: Lane, on desktop: Desktop, layout: Layout) async throws {
        guard unlocked, idle, CGPreflightPostEventAccess(), Desktop.current() == desktop,
              let source = CGEventSource(stateID: .privateState),
              let origin = CGEvent(source: nil)?.location else { return }
        source.localEventsSuppressionInterval = 0
        var last = origin
        defer {
            // Never pull the cursor back after real input or a change in topology.
            if last != origin, handsOff, unlocked, matches(CGEvent(source: nil)?.location, expected: last),
               Desktop.current() == desktop, CGWarpMouseCursorPosition(origin) == .success {
                CGAssociateMouseAndMouseCursorPosition(1)
            }
        }
        for tick in 0..<70 {
            try Task.checkCancellation()
            guard handsOff, unlocked, matches(CGEvent(source: nil)?.location, expected: last) else { return }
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
