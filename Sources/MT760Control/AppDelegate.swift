import AppKit
import SwiftUI

@MainActor
final class AppDelegate: NSObject, NSApplicationDelegate, NSWindowDelegate {
    private let hardware = ControlModel()
    private let systemMouse = SystemMouseModel()
    private var window: NSWindow?
    private let popover = NSPopover()
    private var statusItem: NSStatusItem?

    func applicationDidFinishLaunching(_ notification: Notification) {
        configureMenu()
        let content = ContentView(model: hardware, systemMouse: systemMouse)
        let window = NSWindow(contentViewController: NSHostingController(rootView: content))
        window.styleMask = [.titled, .closable, .miniaturizable, .resizable]
        window.title = "MT760Control"
        window.setContentSize(NSSize(width: 580, height: 650))
        window.center()
        window.delegate = self
        self.window = window

        popover.behavior = .transient
        popover.contentViewController = NSHostingController(rootView: QuickSettingsView(
            hardware: hardware, systemMouse: systemMouse, openSettings: { [weak self] in self?.showSettings() }
        ))
        let item = NSStatusBar.system.statusItem(withLength: NSStatusItem.squareLength)
        item.button?.image = Self.statusIcon
        item.button?.toolTip = "MT760Control"
        item.button?.setAccessibilityLabel("MT760Control 快速设置")
        item.button?.target = self
        item.button?.action = #selector(toggleQuickSettings)
        statusItem = item

        showSettings()
    }

    func applicationShouldTerminateAfterLastWindowClosed(_ sender: NSApplication) -> Bool { false }

    func applicationShouldHandleReopen(_ sender: NSApplication, hasVisibleWindows flag: Bool) -> Bool {
        showSettings()
        return false
    }

    func applicationDidBecomeActive(_ notification: Notification) {
        systemMouse.reload()
        if window?.isVisible == false, !popover.isShown {
            showSettings()
        } else {
            Task { await hardware.checkPermission() }
        }
    }

    func windowShouldClose(_ sender: NSWindow) -> Bool {
        sender.orderOut(nil)
        NSApp.setActivationPolicy(.accessory)
        return false
    }

    private func showSettings() {
        popover.performClose(nil)
        systemMouse.reload()
        Task { await hardware.checkPermission() }
        NSApp.setActivationPolicy(.regular)
        window?.deminiaturize(nil)
        window?.makeKeyAndOrderFront(nil)
        NSApp.activate()
    }

    @objc private func toggleQuickSettings() {
        if popover.isShown {
            popover.performClose(nil)
        } else if let button = statusItem?.button {
            systemMouse.reload()
            Task { await hardware.checkPermission() }
            popover.show(relativeTo: button.bounds, of: button, preferredEdge: .minY)
        }
    }

    private func configureMenu() {
        let menu = NSMenu()
        let app = NSMenu()
        app.addItem(withTitle: "关于 MT760Control", action: #selector(NSApplication.orderFrontStandardAboutPanel(_:)), keyEquivalent: "")
        app.addItem(.separator())
        app.addItem(withTitle: "退出 MT760Control", action: #selector(NSApplication.terminate(_:)), keyEquivalent: "q")
        let appItem = menu.addItem(withTitle: "MT760Control", action: nil, keyEquivalent: "")
        appItem.submenu = app

        let edit = NSMenu(title: "编辑")
        edit.addItem(withTitle: "撤销", action: Selector(("undo:")), keyEquivalent: "z")
        let redo = edit.addItem(withTitle: "重做", action: Selector(("redo:")), keyEquivalent: "z")
        redo.keyEquivalentModifierMask = [.command, .shift]
        edit.addItem(.separator())
        edit.addItem(withTitle: "剪切", action: #selector(NSText.cut(_:)), keyEquivalent: "x")
        edit.addItem(withTitle: "复制", action: #selector(NSText.copy(_:)), keyEquivalent: "c")
        edit.addItem(withTitle: "粘贴", action: #selector(NSText.paste(_:)), keyEquivalent: "v")
        edit.addItem(withTitle: "全选", action: #selector(NSText.selectAll(_:)), keyEquivalent: "a")
        menu.addItem(withTitle: "编辑", action: nil, keyEquivalent: "").submenu = edit

        let windows = NSMenu(title: "窗口")
        windows.addItem(withTitle: "关闭窗口", action: #selector(NSWindow.performClose(_:)), keyEquivalent: "w")
        menu.addItem(withTitle: "窗口", action: nil, keyEquivalent: "").submenu = windows
        NSApp.mainMenu = menu
        NSApp.windowsMenu = windows
    }

    private static var statusIcon: NSImage {
        let icon = NSImage(size: NSSize(width: 18, height: 18), flipped: false) { _ in
            NSColor.black.setStroke()
            let body = NSBezierPath(roundedRect: NSRect(x: 4.75, y: 1, width: 8.5, height: 11), xRadius: 4.25, yRadius: 4.25)
            body.lineWidth = 1.2
            body.stroke()

            let details = NSBezierPath()
            details.lineWidth = 1.15
            details.lineCapStyle = .round
            details.move(to: NSPoint(x: 9, y: 9.75))
            details.line(to: NSPoint(x: 9, y: 7.75))
            details.move(to: NSPoint(x: 6.8, y: 14.1))
            details.curve(to: NSPoint(x: 11.2, y: 14.1), controlPoint1: NSPoint(x: 8, y: 15.1),
                          controlPoint2: NSPoint(x: 10, y: 15.1))
            details.move(to: NSPoint(x: 5.2, y: 15.8))
            details.curve(to: NSPoint(x: 12.8, y: 15.8), controlPoint1: NSPoint(x: 7.4, y: 17.6),
                          controlPoint2: NSPoint(x: 10.6, y: 17.6))
            details.stroke()
            return true
        }
        icon.isTemplate = true
        return icon
    }
}
