import AppKit

struct Replay {
    struct Sample {
        let input, expected: CGPoint
        let dx, dy: Int64
    }

    let display: Int
    let samples: [Sample]

    static func paths(in layout: Layout, stress: Bool) -> [Replay] {
        // Down, across, shallow diagonal, 45 degrees, fast diagonal, then away.
        let steps: [(Int, Int64, Int64)] = stress
            ? [(8, 0, 32), (80, 3, 0), (80, -3, 1), (80, 3, 3), (40, -6, 40), (4, 0, -4)]
            : [(3, 0, 32), (24, 5, 0), (24, -5, 1), (24, 5, 5), (10, -9, 24), (4, 0, -4)]
        return layout.frames.indices.compactMap { i in
            let edges = layout.protected.filter { $0.display == i }
            guard let edge = edges.max(by: { $0.width < $1.width }) else { return nil }
            var p = CGPoint(x: edge.center.x - (stress ? 120 : 60), y: edge.bottom - 31)
            var points = [Sample(input: p, expected: p, dx: 0, dy: 0)]
            for (count, dx, dy) in steps {
                for _ in 0..<count {
                    let raw = CGPoint(x: p.x + CGFloat(dx), y: min(edge.bottom - 1, p.y + CGFloat(dy)))
                    p = CGPoint(x: raw.x, y: min(edge.bottom - 2, raw.y))
                    points.append(Sample(input: raw, expected: p, dx: dx, dy: dy))
                }
            }
            // Leave room for hot corners, narrower openings and adjacent passages.
            guard points.allSatisfy({ layout.frames[i].contains($0.input) &&
                $0.input.x >= edge.x.lowerBound + 32 && $0.input.x < edge.x.upperBound - 32
            }) else { return nil }
            return Replay(display: i, samples: points)
        }
    }
}

// The session tap can take longer than a fixed sampling delay. Observe the
// tagged move downstream and stop on unrelated motion instead of guessing.
private final class Delivery {
    var tag = Int64.random(in: 1...Int64.max / 2)
    var point: CGPoint?
    var interrupted = false

    func observe() -> CFMachPort? {
        guard let port = CGEvent.tapCreate(
            tap: .cgAnnotatedSessionEventTap, place: .tailAppendEventTap, options: .listenOnly,
            eventsOfInterest: 1 << CGEventType.mouseMoved.rawValue,
            callback: { _, type, event, context in
                let receipt = Unmanaged<Delivery>.fromOpaque(context!).takeUnretainedValue()
                if type == .mouseMoved && event.getIntegerValueField(.eventSourceUserData) == receipt.tag {
                    receipt.point = event.location
                } else {
                    receipt.interrupted = true
                }
                return Unmanaged.passUnretained(event)
            }, userInfo: Unmanaged.passUnretained(self).toOpaque()) else { return nil }
        guard let source = CFMachPortCreateRunLoopSource(nil, port, 0) else {
            CFMachPortInvalidate(port)
            return nil
        }
        CFRunLoopAddSource(CFRunLoopGetCurrent(), source, .defaultMode)
        CGEvent.tapEnable(tap: port, enable: true)
        return port
    }

    func send(_ sample: Replay.Sample, from source: CGEventSource, interval: TimeInterval) -> CGPoint? {
        guard let event = CGEvent(mouseEventSource: source, mouseType: .mouseMoved,
                                  mouseCursorPosition: sample.input, mouseButton: .left) else { return nil }
        tag += 1
        point = nil
        event.setIntegerValueField(.eventSourceUserData, value: tag)
        event.setIntegerValueField(.mouseEventDeltaX, value: sample.dx)
        event.setIntegerValueField(.mouseEventDeltaY, value: sample.dy)
        let start = ProcessInfo.processInfo.systemUptime
        event.post(tap: .cghidEventTap)
        while point == nil && !interrupted && ProcessInfo.processInfo.systemUptime - start < 0.25 {
            CFRunLoopRunInMode(.defaultMode, 0.002, true)
        }
        let remaining = start + interval - ProcessInfo.processInfo.systemUptime
        if remaining > 0 { usleep(useconds_t(remaining * 1_000_000)) }
        return interrupted ? nil : point
    }
}

@MainActor
enum LiveCheck {
    private static let bundleID = "io.github.liyunpeng84.DockLanes"

    private static func targetKey() -> String {
        UserDefaults.standard.persistentDomain(forName: bundleID)?["display"] as? String ?? ""
    }

    private static func protecting() -> Bool {
        let apps = NSRunningApplication.runningApplications(withBundleIdentifier: bundleID)
        var count: UInt32 = 0
        var taps = [CGEventTapInformation](repeating: CGEventTapInformation(), count: 256)
        guard apps.count == 1, CGGetEventTapList(256, &taps, &count) == .success, count <= 256 else { return false }
        return taps.prefix(Int(count)).filter {
            $0.tappingProcess == apps[0].processIdentifier && $0.enabled && $0.options == .defaultTap &&
                $0.eventsOfInterest & (1 << CGEventType.mouseMoved.rawValue) != 0
        }.count == 1
    }

    static func run(stress: Bool) -> Int32 {
        _ = NSApplication.shared
        let desk = Desktop.current()
        let key = targetKey()
        let layout = desk.plan(for: key)
        let paths = Replay.paths(in: layout, stress: stress)
        guard desk.problem(layout) == nil, !paths.isEmpty, AXIsProcessTrusted(), CGPreflightPostEventAccess(),
              DockReturn.unlocked, protecting(), DockReturn.host(in: layout) == layout.target,
              let source = CGEventSource(stateID: .privateState) else {
            print("Requires a protected edge with enough space, the Dock on target, and existing test permissions.")
            return 2
        }
        source.localEventsSuppressionInterval = 0
        let delivery = Delivery()
        func clear() -> Bool {
            !delivery.interrupted && DockReturn.unlocked && NSEvent.pressedMouseButtons == 0 &&
                NSEvent.modifierFlags.intersection([.command, .shift, .option, .control]).isEmpty &&
                [CGEventType.keyDown, .leftMouseUp, .rightMouseUp, .scrollWheel].allSatisfy {
                    CGEventSource.secondsSinceLastEventType(.hidSystemState, eventType: $0) > 0.8
                }
        }
        func position() -> CGPoint? { CGEvent(source: nil)?.location }
        print("Live replay moves the pointer. Leave the keyboard and mouse idle.")
        for _ in 0..<100 where !DockReturn.idle { usleep(100_000) }
        guard DockReturn.idle, clear(), let original = position(), let port = delivery.observe() else {
            print("Input busy or event observation unavailable. Skipping.")
            return 2
        }
        var last = original
        defer {
            CFMachPortInvalidate(port)
            if last != original, clear(), position() == last, Desktop.current() == desk,
               CGWarpMouseCursorPosition(original) == .success {
                CGAssociateMouseAndMouseCursorPosition(1)
            }
        }
        for path in paths {
            guard DockReturn.host(in: layout) == layout.target else { return 3 }
            var maxCorrection: CGFloat = 0
            for (index, sample) in path.samples.enumerated() {
                guard clear(), position() == last, Desktop.current() == desk, targetKey() == key,
                      protecting(), CGEvent.tapIsEnabled(tap: port),
                      let received = delivery.send(sample, from: source, interval: stress ? 0.008 : 0.012),
                      clear(), position() == received else {
                    print("Stopped at display #\(path.display + 1), sample \(index + 1). Check input, delivery or layout.")
                    return 4
                }
                last = received
                guard received == sample.expected else {
                    print("FAIL: expected \(sample.expected), received \(received)")
                    return 1
                }
                maxCorrection = max(maxCorrection, sample.input.y - received.y)
            }
            usleep(180_000)
            guard DockReturn.host(in: layout) == layout.target else {
                print("FAIL: Dock moved or its position is unavailable.")
                return 3
            }
            print("PASS: #\(path.display + 1), \(path.samples.count) moves, max correction \(maxCorrection) pt, no horizontal drift")
        }
        return 0
    }
}
