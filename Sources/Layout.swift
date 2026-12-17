import CoreGraphics
import Foundation

// Global logical points, with y increasing downwards. Every range is half-open.
struct Lane: Equatable {
    let display: Int
    let x: Range<CGFloat>
    let bottom: CGFloat
    let crossing: Bool

    var width: CGFloat { x.upperBound - x.lowerBound }
    var center: CGPoint { CGPoint(x: floor(x.lowerBound + width / 2), y: bottom - 1) }
}

struct Shift: Equatable {
    let display: Int
    let dx: CGFloat
}

struct Layout: Equatable {
    static let landingWidth: CGFloat = 32
    let frames: [CGRect]
    let target: Int?
    let lanes: [Lane]
    let landing: Lane?
    let protected: [Lane]
    let overlaps: Bool

    init(_ frames: [CGRect], target: Int?) {
        self.frames = frames
        self.target = target.flatMap { frames.indices.contains($0) ? $0 : nil }
        overlaps = frames.indices.contains { i in
            frames[i].isEmpty || frames[..<i].contains { !$0.intersection(frames[i]).isEmpty }
        }
        let all = overlaps ? [] : frames.indices.flatMap { Self.partition($0, in: frames) }
        lanes = all
        let selected = self.target
        landing = all.filter { $0.display == selected && !$0.crossing && $0.width >= Self.landingWidth }
            .max { $0.width < $1.width }
        protected = landing == nil ? [] : all.filter { $0.display != selected && !$0.crossing }
    }

    // A bottom edge can change from a passage to a ledge only at a neighbour's endpoint.
    private static func partition(_ i: Int, in frames: [CGRect]) -> [Lane] {
        let panel = frames[i]
        let below = frames.filter { $0.minY == panel.maxY && $0.maxX > panel.minX && $0.minX < panel.maxX }
        var cuts: Set<CGFloat> = [panel.minX, panel.maxX]
        for next in below {
            cuts.insert(max(panel.minX, next.minX))
            cuts.insert(min(panel.maxX, next.maxX))
        }
        let points = cuts.sorted()
        return zip(points, points.dropFirst()).map { left, right in
            Lane(display: i, x: left..<right, bottom: panel.maxY,
                 crossing: below.contains { $0.minX <= left && left < $0.maxX })
        }
    }

    func adjusted(_ p: CGPoint) -> CGPoint? {
        for lane in protected where p.y > lane.bottom - 2 && p.y < lane.bottom && lane.x.contains(p.x) {
            return CGPoint(x: p.x, y: lane.bottom - 2)
        }
        return nil
    }

    func preview(_ change: Shift) -> Layout {
        var copy = frames
        copy[change.display].origin.x += change.dx
        return Layout(copy, target: target)
    }

    // Try sliding one neighbour or the target. An idea is useful only if the
    // entire desktop stays connected by real passages, not just corner contact.
    func suggestion() -> Shift? {
        guard let target, !overlaps, landing == nil else { return nil }
        let base = frames[target]
        let below = frames.indices.filter { frames[$0].minY == base.maxY &&
            frames[$0].maxX > base.minX && frames[$0].minX < base.maxX }
        let row = below + [target]
        var best: Shift?
        for moving in row {
            let rect = frames[moving]
            let edges = row.filter { $0 != moving }.flatMap { [frames[$0].minX, frames[$0].maxX] }
            for edge in edges {
                // Align one endpoint of the moving panel with a landing-size gap.
                let options = [edge - Self.landingWidth - rect.maxX, edge + Self.landingWidth - rect.minX,
                               edge - Self.landingWidth - rect.minX, edge + Self.landingWidth - rect.maxX]
                for dx in options where dx != 0 && abs(dx) < (best.map { abs($0.dx) } ?? .infinity) {
                    let change = Shift(display: moving, dx: dx)
                    let trial = preview(change)
                    if trial.landing != nil && trial.connected { best = change }
                }
            }
        }
        return best
    }

    private var connected: Bool {
        var seen: Set<Int> = [0]
        var visit = [0]
        while let i = visit.popLast() {
            let a = frames[i]
            for j in frames.indices where !seen.contains(j) {
                let b = frames[j]
                let vertical = (a.minY == b.maxY || a.maxY == b.minY) && a.minX < b.maxX && b.minX < a.maxX
                let horizontal = (a.minX == b.maxX || a.maxX == b.minX) && a.minY < b.maxY && b.minY < a.maxY
                if vertical || horizontal { seen.insert(j); visit.append(j) }
            }
        }
        return seen.count == frames.count
    }

    var report: String {
        var lines = ["DockLanes | bottom | logical points | target: " + (target.map { "#\($0 + 1)" } ?? "unavailable")]
        for (i, frame) in frames.enumerated() {
            let parts = lanes.filter { $0.display == i }.map { lane in
                let role = lane.crossing ? "pass" : i == target ? "open" : "outer"
                return "\(role) \(Int(lane.x.lowerBound - frame.minX))..<\(Int(lane.x.upperBound - frame.minX))"
            }
            lines.append("#\(i + 1) \(Int(frame.width))x\(Int(frame.height)) @ (\(Int(frame.minX)),\(Int(frame.minY)))  " + parts.joined(separator: ", "))
        }
        if overlaps { lines.append("Overlapping or mirrored displays. Protection unavailable.") }
        else if let landing {
            lines.append("Landing point (global): (\(Int(landing.center.x)),\(Int(landing.center.y)))")
        } else if let change = suggestion() {
            lines.append("Try moving #\(change.display + 1) by \(Int(change.dx)) pt horizontally. Preview only.")
        } else { lines.append("No usable landing. Select a different display or check the arrangement.") }
        return lines.joined(separator: "\n")
    }
}
