import AppKit
import ServiceManagement
import SwiftUI
import OSLog

@main @MainActor
final class DockLanes: NSObject, NSApplicationDelegate, ObservableObject, NSMenuDelegate {
    @Published var preview = false
    @Published private(set) var desktop = Desktop.current()
    @Published private(set) var choice = UserDefaults.standard.string(forKey: "display") ?? ""
    @Published private(set) var enabled = UserDefaults.standard.bool(forKey: "protect")
    @Published private(set) var automatic = UserDefaults.standard.bool(forKey: "return")
    @Published private(set) var running = false
    @Published private(set) var permission = false
    @Published private(set) var feedback = ""
    @Published private(set) var login = SMAppService.mainApp.status

    private let log = Logger(subsystem: "io.github.liyunpeng84.DockLanes", category: "return")
    private let motion = MotionFilter()
    private let icon = NSStatusBar.system.statusItem(withLength: NSStatusItem.squareLength)
    private var window: NSWindow?
    private var waiting: Task<Void, Never>?
    private var recovery: Task<Void, Never>?
    private var recentMoves: [TimeInterval] = []
    private var asleep = false
    private var away = false
    private var locked = false
    private let lock = Notification.Name("com.apple.screenIsLocked")
    private let unlock = Notification.Name("com.apple.screenIsUnlocked")

    static func main() {
        let app = NSApplication.shared
        if CommandLine.arguments.contains("--check") {
            let desk = Desktop.current()
            print(desk.environment)
            let key = UserDefaults.standard.persistentDomain(forName: "io.github.liyunpeng84.DockLanes")?["display"] as? String
            print(desk.plan(for: key ?? "").report)
            return
        }
        let delegate = DockLanes()
        app.delegate = delegate
        withExtendedLifetime(delegate) { app.run() }
    }

    var plan: Layout { desktop.plan(for: choice) }
    var state: String {
        if desktop.problem(plan) != nil { return tr("Standby", "待机") }
        if !enabled { return tr("Preview", "预览") }
        if !permission { return tr("Permission needed", "需要授权") }
        return running ? tr("Protecting", "保护中") : tr("Inactive", "未启动")
    }

    func applicationDidFinishLaunching(_ notification: Notification) {
        let menu = NSMenu()
        menu.delegate = self
        icon.menu = menu
        let workspace = NSWorkspace.shared.notificationCenter
        for name in [NSWorkspace.willSleepNotification, NSWorkspace.didWakeNotification,
                     NSWorkspace.screensDidSleepNotification, NSWorkspace.screensDidWakeNotification,
                     NSWorkspace.sessionDidBecomeActiveNotification, NSWorkspace.sessionDidResignActiveNotification] {
            workspace.addObserver(self, selector: #selector(session(_:)), name: name, object: nil)
        }
        workspace.addObserver(self, selector: #selector(spaceChanged(_:)),
                              name: NSWorkspace.activeSpaceDidChangeNotification, object: nil)
        motion.onEdge = { [weak self] in self?.checkIfNeeded(.edge) }
        for name in [lock, unlock] {
            DistributedNotificationCenter.default().addObserver(self, selector: #selector(session(_:)),
                name: name, object: nil, suspensionBehavior: .deliverImmediately)
        }
        refresh()
        if !running && login != .enabled { show() }
    }

    func applicationShouldHandleReopen(_ sender: NSApplication, hasVisibleWindows flag: Bool) -> Bool {
        show()
        return true
    }

    @objc private func show() {
        if window == nil {
            let content = NSHostingView(rootView: Inspector(model: self))
            let panel = NSWindow(contentRect: NSRect(origin: .zero, size: content.fittingSize),
                                 styleMask: [.titled, .closable, .miniaturizable], backing: .buffered, defer: false)
            panel.isReleasedWhenClosed = false
            panel.title = "DockLanes"
            panel.contentView = content
            panel.center()
            window = panel
        }
        window?.makeKeyAndOrderFront(nil)
        NSApp.activate(ignoringOtherApps: true)
    }

    func menuNeedsUpdate(_ menu: NSMenu) {
        if enabled && (!motion.running || !AXIsProcessTrusted()) { refresh() }
        login = SMAppService.mainApp.status
        menu.removeAllItems()
        func add(_ title: String, _ action: Selector?, _ key: String = "") {
            menu.addItem(withTitle: title, action: action, keyEquivalent: key).target = self
        }
        add("DockLanes  ·  " + state, nil)
        add(tr("Display map and settings…", "显示器布局与设置…"), #selector(show), ",")
        if enabled { add(tr("Pause protection", "暂停保护"), #selector(toggle)) }
        else { add(tr("Enable protection", "启用保护"), #selector(toggle)) }
        if running {
            add(tr("Return Dock now", "立即归位"), #selector(returnNow))
            add(tr("Hold Option to bypass", "按住 Option 临时放行"), nil)
        }
        menu.addItem(.separator())
        add(tr("Quit DockLanes", "退出 DockLanes"), #selector(quit), "q")
    }

    func applicationDidChangeScreenParameters(_ notification: Notification) { refresh() }

    @objc private func session(_ note: Notification) {
        switch note.name {
        case lock: locked = true
        case unlock: locked = false; asleep = false; away = false
        case NSWorkspace.willSleepNotification, NSWorkspace.screensDidSleepNotification: asleep = true
        case NSWorkspace.didWakeNotification, NSWorkspace.screensDidWakeNotification: asleep = false
        case NSWorkspace.sessionDidResignActiveNotification: away = true
        case NSWorkspace.sessionDidBecomeActiveNotification: away = false
        default: return
        }
        refresh()
    }

    func refresh() {
        recovery?.cancel()
        recovery = nil
        let current = Desktop.current()
        if current != desktop { preview = false; desktop = current }
        let layout = plan
        permission = enabled && AXIsProcessTrusted() && CGPreflightPostEventAccess()
        if permission || !enabled { waiting?.cancel(); waiting = nil }
        let ready = permission && !asleep && !locked && !away && desktop.problem(layout) == nil
        motion.apply(ready ? layout : nil, watchDrags: automatic)
        running = motion.running
        icon.button?.image = NSImage(systemSymbolName: running ? "dock.rectangle" : "display.2",
                                     accessibilityDescription: "DockLanes")
        icon.button?.toolTip = "DockLanes · " + state
        feedback = ready && !running ? tr("Could not start. Recheck access and relaunch.", "启动失败，请检查权限并重新打开。") : ""
        if running && automatic { schedule(.refresh) }
    }

    func select(_ key: String) {
        preview = false
        choice = key
        UserDefaults.standard.set(key, forKey: "display")
        refresh()
    }

    @objc func toggle() {
        guard enabled || desktop.problem(plan) == nil else { show(); return }
        enabled.toggle()
        UserDefaults.standard.set(enabled, forKey: "protect")
        refresh()
        if enabled && !permission { requestAccess() }
    }

    func requestAccess() {
        if AXIsProcessTrusted() && CGPreflightPostEventAccess() { refresh(); return }
        _ = CGRequestPostEventAccess()
        if let url = URL(string: "x-apple.systempreferences:com.apple.preference.security?Privacy_Accessibility"),
           !NSWorkspace.shared.open(url) {
            feedback = tr("Open Privacy & Security in System Settings.", "请在系统设置中打开隐私与安全。")
        }
        waiting?.cancel()
        waiting = Task { [weak self] in
            for _ in 0..<120 {
                try? await Task.sleep(nanoseconds: 1_000_000_000)
                guard !Task.isCancelled else { return }
                if AXIsProcessTrusted() && CGPreflightPostEventAccess() { self?.refresh(); return }
            }
        }
    }

    func setLogin(_ on: Bool) {
        let service = SMAppService.mainApp
        do {
            if on { try service.register() } else { try service.unregister() }
            if service.status == .requiresApproval { SMAppService.openSystemSettingsLoginItems() }
        } catch { feedback = error.localizedDescription }
        login = service.status
    }

    func setAutomatic(_ on: Bool) {
        automatic = on
        UserDefaults.standard.set(on, forKey: "return")
        refresh()
    }

    @objc func returnNow() { schedule(.manual) }

    @objc private func spaceChanged(_ note: Notification) { checkIfNeeded(.space) }

    private func checkIfNeeded(_ trigger: ReturnTrigger) {
        guard recovery == nil, running, automatic else { return }
        schedule(trigger)
    }

    private func schedule(_ trigger: ReturnTrigger) {
        let manual = trigger == .manual
        recovery?.cancel()
        if manual { feedback = tr("Waiting for the pointer to rest…", "等待鼠标空闲…") }
        recovery = Task { [weak self] in
            // A cancelled task must not clear its replacement.
            defer { if !Task.isCancelled { self?.recovery = nil } }
            var elapsed = 0
            for delay in trigger.delays {
                elapsed += delay
                do {
                    try await Task.sleep(nanoseconds: UInt64(delay) * 1_000_000_000)
                    guard let self, !Task.isCancelled, self.running, self.motion.running else { return }
                    // Skip the display scan and Accessibility calls during input.
                    guard manual || DockReturn.idle else { continue }
                    guard DockReturn.unlocked else { continue }
                    if Desktop.current() != self.desktop { self.refresh(); return }
                    let layout = self.plan
                    guard let lane = layout.landing, let host = DockReturn.host(in: layout) else {
                        self.feedback = tr("Dock location unavailable. No move made.", "无法确认程序坞位置，未移动。")
                        continue
                    }
                    if host == layout.target {
                        if manual || trigger == .refresh { self.feedback = tr("Dock on target display.", "程序坞已在目标屏幕。") }
                        if trigger.confirmed(after: elapsed) { return }
                        continue
                    }
                    let now = ProcessInfo.processInfo.systemUptime
                    self.recentMoves.removeAll { now - $0 >= 60 }
                    guard manual || self.recentMoves.count < 3 else { return }
                    guard DockReturn.idle else {
                        self.feedback = tr("Pointer busy. Try again when idle.", "鼠标正在使用，请在空闲时重试。")
                        continue
                    }
                    self.log.notice("Dock off target. Trigger \(trigger.rawValue, privacy: .public)")
                    self.recentMoves.append(now)
                    try await DockReturn.move(to: lane, on: self.desktop, layout: layout)
                    try await Task.sleep(nanoseconds: 350_000_000)
                    guard !Task.isCancelled, DockReturn.unlocked else { return }
                    let arrived = DockReturn.host(in: layout) == layout.target
                    self.feedback = arrived ? tr("Dock returned.", "程序坞已归位。") :
                        tr("Return not confirmed. Use the marked edge.", "未确认归位，请尝试图中标出的底边。")
                    self.log.notice("Return confirmed \(arrived, privacy: .public)")
                    if arrived && trigger.confirmed(after: elapsed) { return }
                } catch { return }
            }
            self?.log.notice("Check window ended. Trigger \(trigger.rawValue, privacy: .public)")
        }
    }

    func applicationWillTerminate(_ notification: Notification) {
        waiting?.cancel()
        recovery?.cancel()
        motion.apply(nil)
    }

    @objc private func quit() { NSApp.terminate(nil) }
}
