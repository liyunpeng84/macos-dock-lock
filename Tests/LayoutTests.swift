import AppKit

@main
enum Tests {
    @MainActor static func main() {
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

        for kind in [CGEventType.mouseMoved, .leftMouseDown, .leftMouseDragged, .rightMouseDragged, .scrollWheel] {
            for bypass in [false, true] {
                let event = CGEvent(source: nil)!
                event.type = kind
                event.location = CGPoint(x: 40, y: 799)
                event.flags = bypass ? .maskAlternate : []
                event.setIntegerValueField(.mouseEventDeltaX, value: -17)
                let originalDX = event.getIntegerValueField(.mouseEventDeltaX)
                split.filter(event)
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
}
