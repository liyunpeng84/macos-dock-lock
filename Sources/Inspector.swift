import SwiftUI
import ServiceManagement

struct EdgeMap: View {
    let layout: Layout
    let select: (Int) -> Void
    static let open = Color(red: 0.27, green: 0.94, blue: 0.68)
    static let guardColor = Color(red: 1, green: 0.72, blue: 0.37)
    static let pass = Color(red: 0.49, green: 0.78, blue: 1)
    private let ink = Color(red: 0.06, green: 0.10, blue: 0.17)

    var body: some View {
        GeometryReader { proxy in
            let box = layout.frames.reduce(CGRect.null) { $0.union($1) }
            let scale = min((proxy.size.width - 48) / max(1, box.width),
                            (proxy.size.height - 46) / max(1, box.height))
            let x0 = proxy.size.width / 2 - (box.isNull ? 0 : box.midX) * scale
            let y0 = proxy.size.height / 2 - (box.isNull ? 0 : box.midY) * scale
            ZStack(alignment: .topLeading) {
                ink
                ForEach(layout.frames.indices, id: \.self) { i in
                    let frame = layout.frames[i]
                    let selected = i == layout.target
                    let width = max(1, frame.width * scale - 5)
                    let height = max(1, frame.height * scale - 5)
                    Button { select(i) } label: {
                        ZStack {
                            RoundedRectangle(cornerRadius: 6)
                                .fill(selected ? Self.open.opacity(0.18) : .white.opacity(0.08))
                            RoundedRectangle(cornerRadius: 6)
                                .strokeBorder(selected ? Self.open.opacity(0.85) : .white.opacity(0.28), lineWidth: 1)
                            VStack(spacing: 4) {
                                Text("#\(i + 1)").font(.system(size: 17, weight: .semibold, design: .rounded))
                                if height > 52 && width > 96 {
                                    Text("\(Int(frame.width)) × \(Int(frame.height))")
                                        .font(.system(size: 10, design: .monospaced))
                                        .foregroundStyle(.white.opacity(0.72))
                                }
                            }.foregroundStyle(selected ? Self.open : .white)
                        }.frame(width: width, height: height).clipped()
                    }.buttonStyle(.plain)
                        .accessibilityLabel(tr("Display", "显示器") + " \(i + 1)")
                        .position(x: x0 + frame.midX * scale, y: y0 + frame.midY * scale)
                }
                ForEach(layout.lanes.indices, id: \.self) { index in
                    let lane = layout.lanes[index]
                    let color = lane.crossing ? Self.pass : lane.display == layout.target ? Self.open : Self.guardColor
                    Path { path in
                        let y = y0 + lane.bottom * scale - 2
                        path.move(to: CGPoint(x: x0 + lane.x.lowerBound * scale, y: y))
                        path.addLine(to: CGPoint(x: x0 + lane.x.upperBound * scale, y: y))
                    }
                    .stroke(color, style: StrokeStyle(lineWidth: lane.crossing ? 2 : 4, dash: lane.crossing ? [5, 3] : []))
                    .allowsHitTesting(false)
                }
                if let point = layout.landing?.center {
                    Circle().fill(Self.open).overlay(Circle().stroke(ink, lineWidth: 2))
                        .frame(width: 12, height: 12)
                        .position(x: x0 + point.x * scale, y: y0 + point.y * scale - 2)
                        .allowsHitTesting(false)
                }
            }.clipShape(RoundedRectangle(cornerRadius: 12))
        }
    }
}

struct Inspector: View {
    @ObservedObject var model: DockLanes
    private var preview: Bool { model.preview }

    private var selection: Binding<String> {
        Binding(get: { model.choice }, set: { key in model.select(key) })
    }

    var body: some View {
        let desk = model.desktop
        let plan = model.plan
        let shift = plan.suggestion()
        let drawn = preview ? shift.map { plan.preview($0) } ?? plan : plan
        VStack(alignment: .leading, spacing: 14) {
            HStack {
                Text(tr("Dock display", "程序坞所在屏幕")).font(.title2.bold())
                Spacer()
                Text(model.state).font(.callout.weight(.semibold))
                    .foregroundStyle(model.running ? Color.green : .secondary)
            }
            Picker(tr("Keep on", "固定到"), selection: selection) {
                Text(tr("Follow main display", "跟随主显示器")).tag("")
                if !model.choice.isEmpty && plan.target == nil {
                    Text(tr("Unavailable display", "显示器不可用")).tag(model.choice)
                }
                ForEach(desk.displays.indices, id: \.self) { i in
                    let item = desk.displays[i]
                    if !item.key.isEmpty && desk.index(for: item.key) == i {
                        Text("#\(i + 1)   " + item.name).tag(item.key)
                    }
                }
            }
            EdgeMap(layout: drawn) { i in
                let key = desk.displays[i].key
                if !key.isEmpty && desk.index(for: key) == i { selection.wrappedValue = key }
            }
            .frame(height: 238)
            .overlay(alignment: .topLeading) {
                if preview && shift != nil {
                    Text(tr("PREVIEW", "调整预览")).font(.caption.bold()).padding(8)
                        .background(.ultraThinMaterial, in: Capsule()).padding(10)
                }
            }
            HStack(spacing: 18) {
                Label(tr("Dock landing", "归位点"), systemImage: "circle.fill").foregroundColor(.green)
                Label(tr("Crossing", "跨屏通道"), systemImage: "arrow.up.arrow.down").foregroundColor(.blue)
                Label(tr("Guard edge", "防误触边缘"), systemImage: "minus").foregroundColor(.orange)
                Spacer()
                Button(tr("Copy layout", "复制布局")) {
                    let pasteboard = NSPasteboard.general
                    pasteboard.clearContents()
                    pasteboard.setString(desk.environment + "\n" + plan.report, forType: .string)
                }.help(tr("Copies dimensions and coordinates only, without display identifiers.", "仅复制尺寸、坐标和布局状态，不含显示器标识。"))
            }.font(.callout)
            HStack {
                VStack(alignment: .leading, spacing: 3) {
                    if let change = shift, !desk.mirrored, desk.bottom, desk.separateSpaces {
                        let way = change.dx < 0 ? tr("left", "向左") : tr("right", "向右")
                        let size = Int(abs(change.dx))
                        Text(tr("Try sliding #\(change.display + 1) \(size) pt \(way).",
                                "建议将 #\(change.display + 1) \(way)移动 \(size) 点。")).bold()
                        Text(tr("Preview only. Apply manually in Displays → Arrange.", "这里只预览。可在「显示器 → 排列」中手动调整。"))
                    } else if let reason = desk.problem(plan) {
                        Text(reason)
                    } else if let landing = plan.landing, let target = plan.target {
                        let left = Int(landing.x.lowerBound - plan.frames[target].minX)
                        let right = left + Int(landing.width)
                        Text(tr("Use #\(target + 1) from \(left) to \(right) pt along the bottom edge.",
                                "使用 #\(target + 1) 底边从左起 \(left) 至 \(right) 点的区域。")).bold()
                        Text(tr("Push down at the green dot. Hold Option to bypass the guard.", "在绿点处向下推。按住 Option 临时放行。"))
                    }
                }.fixedSize(horizontal: false, vertical: true)
                Spacer()
                if shift != nil && !desk.mirrored && desk.bottom && desk.separateSpaces {
                    Button(preview ? tr("Actual layout", "实际布局") : tr("Preview shift", "预览调整")) {
                        model.preview.toggle()
                    }
                }
            }.frame(height: 46)
            Divider()
            HStack {
                Toggle(tr("Protect edges", "边缘保护"), isOn: Binding(get: { model.enabled }, set: { _ in model.toggle() }))
                    .disabled(!model.enabled && desk.problem(plan) != nil)
                Spacer()
                if model.enabled && !model.permission {
                    Button(tr("Open permission settings", "打开权限设置"), action: model.requestAccess)
                } else {
                    Button(tr("Return Dock now", "立即归位"), action: model.returnNow).disabled(!model.running)
                }
            }
            HStack {
                Toggle(tr("Return after wake or display changes", "唤醒或显示器变化后自动归位"),
                       isOn: Binding(get: { model.automatic }, set: model.setAutomatic)).disabled(!model.enabled)
                Spacer()
                Toggle(tr("Launch at login", "登录时启动"),
                       isOn: Binding(get: { model.login == .enabled }, set: model.setLogin))
            }
            Text(tr("Protection needs Accessibility. Return may briefly move the idle pointer. No clicks.",
                    "保护需要辅助功能权限。归位可能短暂移动空闲指针，不会点击。"))
                .font(.caption).foregroundStyle(.secondary)
            HStack {
                Text(model.feedback).font(.callout).lineLimit(1).help(model.feedback)
                Spacer()
                Button(tr("Recheck", "重新检测")) { model.preview = false; model.refresh() }
            }
        }
        .padding(20).frame(width: 600)
    }
}
