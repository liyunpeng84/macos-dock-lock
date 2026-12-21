import AppKit

@main
enum Tests {
    @MainActor static func main() {
        let args = Array(CommandLine.arguments.dropFirst())
        if !args.isEmpty {
            guard args == ["--live"] || args == ["--live", "--stress"] else {
                print("Usage: ./build.sh test [--live [--stress]]")
                exit(2)
            }
            exit(LiveCheck.run(stress: args.contains("--stress")))
        }
        fourDisplays()
        let upperPanel = CGRect(x: 0, y: 0, width: 1920, height: 1280)
        let below = CGRect(x: 0, y: 1280, width: 1728, height: 1117)
        let stack = Layout([below, upperPanel], target: 1)
        let hidden = CGPoint(x: 145, y: 2397)
        precondition(!below.contains(hidden))
        precondition(DockReturn.host(at: hidden, in: stack) == 0)
        precondition(DockReturn.host(at: CGPoint(x: 241, y: 1280), in: stack) == 1)
        precondition(DockReturn.host(at: CGPoint(x: 241, y: 1186), in: stack) == 1)
        precondition(DockReturn.host(at: CGPoint(x: 145, y: 2398), in: stack) == nil)
        precondition(DockReturn.host(at: CGPoint(x: 1728, y: 2397), in: stack) == nil)
        let step = CGPoint(x: 1824, y: 1275)
        precondition(DockReturn.matches(CGPoint(x: 1824, y: 1274.75390625), expected: step))
        precondition(!DockReturn.matches(CGPoint(x: 1824.1, y: 1275), expected: step))
        precondition(!DockReturn.matches(CGPoint(x: 1824, y: 1274), expected: step))
        precondition(!DockReturn.matches(nil, expected: step))
        print("PASS: hidden bottom Dock, shared seam, fractional vertical steps and takeover")
        for trigger in [ReturnTrigger.refresh, .edge, .space] {
            let checks = trigger.delays.reduce([0]) { $0 + [$0.last! + $1] }.dropFirst()
            precondition(checks.count <= 10 && checks.last! <= 60)
            precondition(checks.contains { $0 > 30 && trigger.confirmed(after: $0) })
            let first = checks.first { trigger.confirmed(after: $0) }
            precondition(first == (trigger == .refresh ? 16 : 1))
        }
        print("PASS: bounded recovery, delayed display and 30 seconds of input")
        func screen(_ x: Int, _ y: Int, _ w: Int = 1200, _ h: Int = 800) -> CGRect {
            CGRect(x: x, y: y, width: w, height: h)
        }
        let upper = screen(0, 0)
        let lower = screen(0, 800)
        let blocked = Layout([upper, lower], target: 0)
        precondition(blocked.landing == nil && blocked.protected.isEmpty)
        let shift = blocked.suggestion()!
        precondition(shift.display == 1 && abs(shift.dx) == 32)
        let proposal = blocked.preview(shift)
        precondition(proposal.landing?.width == 32 && !proposal.overlaps)
        precondition(proposal.lanes.contains { $0.crossing && $0.width == 1168 })
        precondition(blocked.frames == [upper, lower])
        let almost = Layout([upper, screen(17, 800)], target: 0)
        precondition(abs(almost.suggestion()!.dx) == 15)
        let wider = Layout([upper, screen(-150, 800, 1500)], target: 0)
        precondition(abs(wider.suggestion()!.dx) == 182)
        let lockedIn = Layout([upper, lower, screen(-1200, 0), screen(1200, 0),
                               screen(-1200, 800), screen(1200, 800)], target: 0)
        precondition(lockedIn.suggestion() == nil)
        let multiple = Layout([upper, screen(0, 800, 600), screen(600, 800, 600)], target: 0)
        precondition(multiple.preview(multiple.suggestion()!).landing?.width == 32)

        let side = screen(-800, -200, 800, 1200)
        let split = Layout([upper, screen(120, 800, 850), side], target: 1)
        precondition(split.lanes.filter { $0.display == 0 }.map(\.width) == [120, 850, 230])
        precondition(split.adjusted(CGPoint(x: -1, y: 999)) == CGPoint(x: -1, y: 998))
        precondition(split.adjusted(CGPoint(x: -1, y: 1000)) == nil)
        precondition(split.adjusted(CGPoint(x: 900, y: 1599)) == nil)
        precondition(split.adjusted(CGPoint(x: 119.5, y: 798.5)) == CGPoint(x: 119.5, y: 798))
        precondition(split.adjusted(CGPoint(x: 120, y: 799)) == nil)
        precondition(split.adjusted(CGPoint(x: 970, y: 799))?.x == 970)
        precondition(split.adjusted(CGPoint(x: 1200, y: 799)) == nil)
        precondition(split.adjusted(CGPoint(x: 80, y: 798)) == nil)
        let above = Layout([screen(0, -800), screen(250, 0, 710)], target: 1)
        precondition(above.adjusted(CGPoint(x: 120, y: -1))?.y == -2)
        precondition(above.adjusted(CGPoint(x: 260, y: -1)) == nil)
        for bad in [Layout([], target: nil), Layout([upper], target: 0),
                    Layout([upper, lower], target: 2), Layout([upper, upper], target: 0),
                    Layout([upper, screen(0, 799)], target: 0)] {
            precondition(bad.protected.isEmpty && bad.suggestion() == nil)
        }
        let twins = [Display(name: "Same", key: "one", frame: upper),
                     Display(name: "Same", key: "two", frame: lower)]
        let desk = Desktop(displays: twins, main: 0, bottom: true, separateSpaces: true, mirrored: false)
        precondition(desk.index(for: "two") == 1 && desk.index(for: "") == 0)
        precondition(desk.plan(for: "unplugged").protected.isEmpty)
        precondition(!desk.plan(for: "two").report.contains("Same"))
        let duplicate = Desktop(displays: [twins[0], twins[0]], main: 0, bottom: true, separateSpaces: true, mirrored: true)
        precondition(duplicate.index(for: "one") == nil && duplicate.problem(duplicate.plan(for: "")) != nil)
        for (bottom, spaces, mirror) in [(true, false, false), (false, true, false), (true, true, true)] {
            let bad = Desktop(displays: twins, main: 0, bottom: bottom, separateSpaces: spaces, mirrored: mirror)
            precondition(bad.problem(bad.plan(for: "two")) != nil)
        }

        for kind in [CGEventType.mouseMoved, .leftMouseDown, .leftMouseUp, .rightMouseDown, .rightMouseUp,
                     .leftMouseDragged, .rightMouseDragged, .otherMouseDragged, .scrollWheel] {
            for bypass in [false, true] {
                let event = CGEvent(source: nil)!
                event.type = kind
                event.location = CGPoint(x: 40, y: 799)
                event.flags = bypass ? .maskAlternate : []
                event.setIntegerValueField(.mouseEventDeltaX, value: -17)
                let originalDX = event.getIntegerValueField(.mouseEventDeltaX)
                let hit = split.filter(event)
                let movement: [CGEventType] = [.mouseMoved, .leftMouseDragged, .rightMouseDragged, .otherMouseDragged]
                precondition(hit == (!bypass && movement.contains(kind)))
                let clamp = kind == .mouseMoved && !bypass
                precondition(event.location == CGPoint(x: 40, y: clamp ? 798 : 799))
                precondition(event.getIntegerValueField(.mouseEventDeltaX) == originalDX)
            }
        }
        let gliding = CGEvent(source: nil)!
        gliding.type = .mouseMoved
        gliding.flags = []
        for dx in [-9, -1, 0, 1, 9] {
            for dy in [0, 1, 4, 60] {
                for step in 0..<100 {
                    let x = CGFloat(50 + step * dx % 40)
                    gliding.location = CGPoint(x: x, y: 799)
                    gliding.setIntegerValueField(.mouseEventDeltaX, value: Int64(dx))
                    gliding.setIntegerValueField(.mouseEventDeltaY, value: Int64(dy))
                    split.filter(gliding)
                    precondition(gliding.getIntegerValueField(.mouseEventDeltaX) == Int64(dx))
                    precondition(gliding.location == CGPoint(x: x, y: 798))
                }
            }
        }
        print("PASS: Option, clicks, drags, scrolling and 2000 edge slides and pushes")

        // Exhaustive small stacked layouts against an independent point-by-point oracle.
        var count = 0
        for width in stride(from: 40, through: 160, by: 8) {
            for start in -36...76 {
                let frames = [screen(0, 0, 80, 60), screen(start, 60, width, 60)]
                let top = Layout(frames, target: 0)
                let bottom = Layout(frames, target: 1)
                for x in 0..<80 {
                    let pass = start <= x && x < start + width
                    let p = CGPoint(x: x, y: 59)
                    precondition(bottom.adjusted(p) == (pass ? nil : CGPoint(x: x, y: 58)))
                    count += 1
                }
                if let adjustment = top.suggestion() {
                    let next = top.preview(adjustment)
                    precondition(next.landing != nil && !next.overlaps && next.lanes.contains(where: \.crossing))
                }
            }
        }
        print("PASS: layouts, safe suggestions, target persistence, and \(count) boundary checks")
    }

    // A laptop below the target and a portrait panel on each side.
    static func fourDisplays() {
        let top = CGRect(x: 0, y: 0, width: 1920, height: 1080)
        let lower = CGRect(x: 0, y: 1080, width: 1728, height: 960)
        let left = CGRect(x: -1080, y: 0, width: 1080, height: 1920)
        let right = CGRect(x: 1920, y: 0, width: 1080, height: 1920)
        let panels = [top, lower, left, right].enumerated().map {
            Display(name: "Screen", key: String($0.offset), frame: $0.element)
        }
        func desktop(_ displays: [Display]) -> Desktop {
            Desktop(displays: displays, main: 0, bottom: true, separateSpaces: true, mirrored: false)
        }
        let plan = desktop(panels).plan(for: "0")
        precondition(plan.protected.map(\.display) == [1, 2, 3])
        precondition(plan.landing?.x == 1728..<1920 && plan.landing?.center == CGPoint(x: 1824, y: 1079))
        precondition(desktop(Array(panels.dropFirst())).plan(for: "0").protected.isEmpty)
        precondition(desktop(panels.reversed()).plan(for: "0").landing?.center == plan.landing?.center)
        precondition(Layout([top, left], target: 0).landing?.center == CGPoint(x: 960, y: 1079))
        for gap in [31, 32] {
            let covered = Layout([top, CGRect(x: 0, y: 1080, width: 1920 - gap, height: 960)], target: 0)
            precondition(covered.protected.isEmpty == (gap < 32))
        }
        let shifted = Layout(plan.frames.map { $0.offsetBy(dx: -2000, dy: -1200) }, target: 0)
        precondition(shifted.landing?.center == CGPoint(x: -176, y: -121))
        for (i, frame) in plan.frames.enumerated() {
            for x in Int(frame.minX)..<Int(frame.maxX) {
                for row in 0...7 {
                    let p = CGPoint(x: CGFloat(x), y: frame.maxY - CGFloat(row))
                    let safe = plan.adjusted(p)
                    if i != 0 && row == 1 {
                        precondition(safe == CGPoint(x: p.x, y: frame.maxY - 2))
                        precondition(plan.adjusted(safe!) == nil)
                    } else { precondition(safe == nil) }
                }
            }
        }

        // Check the exact trajectories used for live tests without posting any events.
        let event = CGEvent(source: nil)!
        event.type = .mouseMoved
        event.flags = []
        for stress in [false, true] {
            let paths = Replay.paths(in: plan, stress: stress)
            precondition(paths.count == 3)
            for path in paths {
                let frame = plan.frames[path.display]
                precondition(path.samples.count == (stress ? 293 : 90))
                for sample in path.samples {
                    precondition(frame.contains(sample.input))
                    event.location = sample.input
                    event.setIntegerValueField(.mouseEventDeltaX, value: sample.dx)
                    event.setIntegerValueField(.mouseEventDeltaY, value: sample.dy)
                    plan.filter(event)
                    precondition(event.location == sample.expected)
                    precondition(event.getIntegerValueField(.mouseEventDeltaX) == sample.dx)
                    precondition(sample.input.y - event.location.y <= 1)
                }
            }
        }
        // Never test a crossing or a corner, even if the centre of a display is blocked.
        let partial = Layout([top, lower], target: 1)
        precondition(Replay.paths(in: partial, stress: true).isEmpty)
        let offset = Layout([top, lower.offsetBy(dx: 384, dy: 0)], target: 1)
        let paths = Replay.paths(in: offset, stress: true)
        precondition(paths.count == 1 && paths[0].samples.allSatisfy { (32..<352).contains($0.input.x) })
        print("PASS: four displays, target reconnect, edge rows and 1149 replay samples")
    }
}
