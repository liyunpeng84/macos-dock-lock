**Recover a hidden bottom Dock after unlocking** · macOS 13+

Check **Apple menu → About This Mac**. Choose **arm64** for Apple silicon or **x86_64** for Intel. Use the DMG to drag DockLanes into Applications, or extract the ZIP. Both formats contain the same app for your processor.

The app now recognizes a hidden Dock exactly on a display boundary, including stacked screens. Fractional vertical rounding under one point no longer interrupts a return. Horizontal changes still stop it.

Enable **Return Dock when idle** to recheck after Space changes and protected edge touches, including drags. Busy checks back off for up to about a minute. No continuous polling. Quit the previous copy before replacing it. These builds are ad hoc signed and have not been notarized by Apple. The layout map needs no Accessibility permission. Edge protection may need approval again after an update.

[English installation and troubleshooting](https://github.com/liyunpeng84/macos-dock-lock/blob/main/README.md#install)

---

**修复解锁后全屏空间隐藏程序坞时无法归位的问题** · macOS 13 及以上

打开「苹果菜单 → 关于本机」，M 系列芯片选 **arm64**，Intel 选 **x86_64**。下载一个文件即可。打开 DMG 将 DockLanes 拖到「应用程序」，或解压 ZIP 后移入该目录。

新版可识别隐藏在屏幕底边的程序坞，包括上下两屏交界处。系统回报的纵向坐标误差小于 1 点时，归位可以继续。横向位置改变仍立即停止。

开启「空闲时自动归位」后，切换桌面、移动或拖动到受保护底边都会触发复查。操作期间延后检查，约一分钟后停止重试。没有常驻轮询。升级前请先退出旧版。测试版使用临时签名，未经 Apple 公证。查看布局图无需辅助功能权限，使用边缘保护时可能需要重新授权。

[中文安装与排查说明](https://github.com/liyunpeng84/macos-dock-lock/blob/main/README.zh-CN.md#安装)
