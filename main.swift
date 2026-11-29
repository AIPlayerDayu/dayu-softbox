import AppKit
import SwiftUI

final class SoftboxApp: NSObject, NSApplicationDelegate, NSWindowDelegate {
    private let lighting = Lighting()
    private let camera = CameraPreview()
    private let presentation = ControlPresentation()
    private let teleprompter = Prompter()
    private var panel: NSWindow!
    private var statusItem: NSStatusItem?
    private var eventMonitor: Any?

    func applicationDidFinishLaunching(_ notification: Notification) {
        configureMenus()
        let view = NSHostingController(rootView: ControlView(
            lighting: lighting, camera: camera, presentation: presentation, prompter: teleprompter,
            toggleFullScreen: { [weak self] in self?.toggleFullScreen() },
            hidePanel: { [weak self] in self?.hidePanel() },
            toggleCamera: { [weak self] in self?.toggleCamera() },
            showContact: { [weak self] in self?.showContact() },
            toggleTeleprompter: { [weak self] in self?.toggleTeleprompter() }
        ))
        panel = NSWindow(contentViewController: view)
        panel.title = "大羽柔光灯"
        panel.setContentSize(NSSize(width: 1060, height: 640))
        panel.contentMinSize = NSSize(width: 650, height: 600)
        panel.isReleasedWhenClosed = false
        panel.appearance = NSAppearance(named: .darkAqua)
        panel.collectionBehavior = [.moveToActiveSpace, .fullScreenAuxiliary]
        panel.delegate = self
        panel.center()

        lighting.onLightingChange = { [weak self] in self?.updateWindowLevels() }
        lighting.onSurfaceClick = { [weak self] screen in
            guard let self, !self.panel.isVisible else { return }
            self.revealPanel(on: screen)
        }
        NotificationCenter.default.addObserver(self, selector: #selector(refreshScreens),
                                               name: NSApplication.didChangeScreenParametersNotification, object: nil)
        eventMonitor = NSEvent.addLocalMonitorForEvents(matching: .keyDown) { [weak self] event in
            guard let self else { return event }
            if event.keyCode == 53 {
                if self.presentation.sheet != nil, event.window === self.panel {
                    self.presentation.sheet = nil
                    return nil
                }
                if !self.lighting.lit.isEmpty {
                    self.stopLighting()
                    return nil
                }
            }
            let canControlPrompt = self.teleprompter.owns(event.window) || event.window is LightSurface ||
                (event.window === self.panel && self.presentation.sheet == nil &&
                 !(self.panel.firstResponder is NSTextView))
            if canControlPrompt && self.teleprompter.handle(event) { return nil }
            return event
        }
        showPanel()
    }

    @objc private func refreshScreens() { lighting.refresh() }

    private func updateWindowLevels() {
        let full = !lighting.lit.isEmpty
        panel.level = full ? NSWindow.Level(rawValue: NSWindow.Level.screenSaver.rawValue + 1) : .normal
        camera.setLevel(aboveLights: full)
        teleprompter.setLevel(aboveLights: full)
    }

    @objc private func showPanel() { revealPanel(on: nil) }

    private func revealPanel(on screen: NSScreen?) {
        if let screen, panel.screen?.persistentID != screen.persistentID {
            let bounds = screen.visibleFrame
            panel.setFrameOrigin(NSPoint(x: bounds.midX - panel.frame.width / 2,
                                         y: bounds.midY - panel.frame.height / 2))
        }
        updateWindowLevels()
        NSApp.activate(ignoringOtherApps: true)
        panel.makeKeyAndOrderFront(nil)
        panel.makeFirstResponder(nil)
    }

    @objc private func hidePanel() {
        presentation.sheet = nil
        panel.orderOut(nil)
        lighting.activeSurface?.makeKey()
    }

    @objc private func closeKeyWindow() {
        if camera.owns(NSApp.keyWindow) { camera.close() }
        else if teleprompter.owns(NSApp.keyWindow) { teleprompter.hide() }
        else { hidePanel() }
    }

    @objc private func toggleFullScreen() {
        if lighting.lit.isEmpty {
            lighting.enterFullScreen()
            showPanel()
        } else {
            stopLighting()
        }
    }

    @objc private func stopLighting() {
        lighting.stop()
        showPanel()
    }

    private func toggleCamera() {
        camera.open(near: panel, aboveLights: !lighting.lit.isEmpty)
    }

    @objc private func showContact() {
        presentation.sheet = .contact
    }

    @objc private func toggleTeleprompter() {
        if presentation.sheet == .prompter {
            presentation.sheet = nil
        } else {
            presentation.sheet = .prompter
            teleprompter.show(near: panel, aboveLights: !lighting.lit.isEmpty)
        }
    }

    @objc private func restoreBacklight() { lighting.restoreHardware() }

    @objc private func quit() { NSApp.terminate(nil) }

    private func configureMenus() {
        let main = NSMenu()
        let root = NSMenuItem()
        main.addItem(root)
        let appMenu = NSMenu()
        root.submenu = appMenu
        addItem("打开控制台", action: #selector(showPanel), to: appMenu, key: "0")
        addItem("关闭当前窗口", action: #selector(closeKeyWindow), to: appMenu, key: "w")
        addItem("开启全屏柔光灯 / 退出全屏", action: #selector(toggleFullScreen), to: appMenu, key: "f")
        addItem("退出全屏", action: #selector(stopLighting), to: appMenu, key: ".")
        addItem("提词器", action: #selector(toggleTeleprompter), to: appMenu, key: "t")
        addItem("和作者交个朋友", action: #selector(showContact), to: appMenu)
        addItem("恢复背光", action: #selector(restoreBacklight), to: appMenu, key: "B")
        appMenu.addItem(.separator())
        addItem("退出大羽柔光灯", action: #selector(quit), to: appMenu, key: "q")
        let editRoot = NSMenuItem()
        main.addItem(editRoot)
        let edit = NSMenu(title: "编辑")
        editRoot.submenu = edit
        for (title, action, key) in [("撤销", "undo:", "z"), ("重做", "redo:", "Z"),
                                     ("剪切", "cut:", "x"), ("复制", "copy:", "c"),
                                     ("粘贴", "paste:", "v"), ("全选", "selectAll:", "a")] {
            edit.addItem(withTitle: title, action: Selector(action), keyEquivalent: key)
        }
        NSApp.mainMenu = main

        let status = NSStatusBar.system.statusItem(withLength: NSStatusItem.squareLength)
        status.button?.image = NSImage(systemSymbolName: "light.max", accessibilityDescription: "大羽柔光灯")
        status.button?.toolTip = "大羽柔光灯"
        let menu = NSMenu()
        addItem("打开控制台", action: #selector(showPanel), to: menu)
        addItem("开启全屏柔光灯 / 退出全屏", action: #selector(toggleFullScreen), to: menu)
        menu.addItem(.separator())
        addItem("退出大羽柔光灯", action: #selector(quit), to: menu)
        status.menu = menu
        statusItem = status
    }

    private func addItem(_ title: String, action: Selector, to menu: NSMenu, key: String = "") {
        let item = NSMenuItem(title: title, action: action, keyEquivalent: key)
        item.target = self
        menu.addItem(item)
    }

    func applicationShouldTerminate(_ sender: NSApplication) -> NSApplication.TerminateReply {
        guard camera.isBusy else { return .terminateNow }
        camera.finishBeforeQuit { success in sender.reply(toApplicationShouldTerminate: success) }
        return .terminateLater
    }

    func applicationShouldHandleReopen(_ sender: NSApplication, hasVisibleWindows: Bool) -> Bool {
        showPanel()
        return true
    }

    func windowShouldClose(_ sender: NSWindow) -> Bool {
        hidePanel()
        return false
    }

    func applicationWillTerminate(_ notification: Notification) {
        camera.close()
        teleprompter.hide()
        lighting.onLightingChange = nil
        lighting.stop()
        if let eventMonitor { NSEvent.removeMonitor(eventMonitor) }
    }
}

let app = NSApplication.shared
let delegate = SoftboxApp()
app.delegate = delegate
app.setActivationPolicy(.regular)
app.run()
