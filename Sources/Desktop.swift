import AppKit

func tr(_ english: String, _ chinese: String) -> String {
    Locale.preferredLanguages.first?.hasPrefix("zh") == true ? chinese : english
}

struct Display: Equatable {
    let name: String
    let key: String
    let frame: CGRect
}

struct Desktop: Equatable {
    let displays: [Display]
    let main: Int?
    let bottom: Bool
    let separateSpaces: Bool
    let mirrored: Bool

    @MainActor static func current() -> Desktop {
        let screens = NSScreen.screens
        var primary: Int?
        var mirrors = false
        var list: [Display] = []
        for screen in screens {
            guard let id = screen.deviceDescription[NSDeviceDescriptionKey("NSScreenNumber")] as? CGDirectDisplayID
            else { continue }
            if id == CGMainDisplayID() { primary = list.count }
            if CGDisplayIsInMirrorSet(id) != 0 { mirrors = true }
            let uuid = CGDisplayCreateUUIDFromDisplayID(id)?.takeRetainedValue()
            let key = uuid.map { CFUUIDCreateString(nil, $0) as String } ?? ""
            list.append(Display(name: screen.localizedName, key: key, frame: CGDisplayBounds(id)))
        }
        let dock = CFPreferencesCopyAppValue("orientation" as CFString, "com.apple.dock" as CFString)
        return Desktop(displays: list, main: primary,
                       bottom: (dock as? String ?? "bottom") == "bottom",
                       separateSpaces: NSScreen.screensHaveSeparateSpaces,
                       mirrored: mirrors || list.count != screens.count)
    }

    func index(for key: String) -> Int? {
        if key.isEmpty { return main }
        let matches = displays.indices.filter { displays[$0].key == key }
        return matches.count == 1 ? matches.first : nil
    }

    func plan(for key: String) -> Layout {
        Layout(displays.map(\.frame), target: index(for: key))
    }

    func problem(_ plan: Layout) -> String? {
        if mirrored || plan.overlaps { return tr("Use extended displays. Mirrored or overlapping screens are paused.", "请使用扩展显示。镜像或重叠时已暂停。") }
        if displays.count < 2 { return tr("Connect another display to start.", "接入另一台显示器后即可启用。") }
        if !bottom { return tr("Set the Dock position to Bottom in System Settings.", "请在系统设置中将程序坞位置设为底部。") }
        if !separateSpaces { return tr("Requires “Displays have separate Spaces”.", "需要开启「显示器具有单独的空间」。") }
        if plan.target == nil { return tr("Saved display missing or ambiguous. Choose a display.", "未连接已保存的显示器或标识重复，请重新选择。") }
        if plan.landing == nil { return tr("No clear landing. Try the preview or another display.", "底边空间不够。请预览调整方案或换一块屏幕。") }
        return nil
    }

    var environment: String {
        "bottomDock=\(bottom) separateSpaces=\(separateSpaces) mirroredOrIncomplete=\(mirrored)"
    }
}
