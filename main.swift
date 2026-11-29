import AppKit
import SwiftUI

final class SoftboxApp: NSObject, NSApplicationDelegate, NSWindowDelegate {
    private let lighting = Lighting()
    private let camera = CameraPreview()
    private let contact = AuxiliaryPanel()
    private let teleprompter = AuxiliaryPanel()
    private var panel: NSWindow!
    private var statusItem: NSStatusItem?
    private var eventMonitor: Any?

    func applicationDidFinishLaunching(_ notification: Notification) {
        configureMenus()
        let view = NSHostingController(rootView: ControlView(
            lighting: lighting, camera: camera,
            toggleFullScreen: { [weak self] in self?.toggleFullScreen() },
            hidePanel: { [weak self] in self?.hidePanel() },
            toggleCamera: { [weak self] in self?.toggleCamera() },
            showContact: { [weak self] in self?.showContact() },
            toggleTeleprompter: { [weak self] in self?.toggleTeleprompter() }
        ))
        panel = NSWindow(contentViewController: view)
        panel.title = "大羽柔光灯"
        panel.setContentSize(NSSize(width: 1060, height: 538))
        panel.contentMinSize = NSSize(width: 650, height: 520)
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
            guard let self, !self.lighting.lit.isEmpty, event.keyCode == 53,
                  event.window === self.panel || event.window is LightSurface ||
                    self.camera.owns(event.window) || self.teleprompter.owns(event.window) ||
                    self.contact.owns(event.window) || event.window == nil else { return event }
            self.stopLighting()
            return nil
        }
        showPanel()
    }

    @objc private func refreshScreens() { lighting.refresh() }

    private func updateWindowLevels() {
        let full = !lighting.lit.isEmpty
        panel.level = full ? NSWindow.Level(rawValue: NSWindow.Level.screenSaver.rawValue + 1) : .normal
        camera.updatePlacement(near: panel, aboveLights: full)
        contact.setLevel(aboveLights: full)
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
        camera.close()
        contact.close()
        panel.orderOut(nil)
        lighting.activeSurface?.makeKey()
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
        if camera.isOpen { camera.close() }
        else { camera.open(near: panel, aboveLights: !lighting.lit.isEmpty) }
    }

    @objc private func showContact() {
        contact.show(ContactAuthorView(), title: "联系作者", size: NSSize(width: 640, height: 455),
                     near: panel, aboveLights: !lighting.lit.isEmpty)
    }

    @objc private func toggleTeleprompter() {
        if teleprompter.isOpen {
            teleprompter.close()
        } else {
            teleprompter.show(TeleprompterView(), title: "提词器", size: NSSize(width: 570, height: 350),
                             near: panel, aboveLights: !lighting.lit.isEmpty, nearCamera: true)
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
        addItem("隐藏软件", action: #selector(hidePanel), to: appMenu, key: "w")
        addItem("开启全屏柔光灯 / 退出全屏", action: #selector(toggleFullScreen), to: appMenu, key: "f")
        addItem("退出全屏", action: #selector(stopLighting), to: appMenu, key: ".")
        addItem("提词器", action: #selector(toggleTeleprompter), to: appMenu, key: "t")
        addItem("联系作者", action: #selector(showContact), to: appMenu)
        addItem("恢复背光", action: #selector(restoreBacklight), to: appMenu, key: "B")
        appMenu.addItem(.separator())
        addItem("退出大羽柔光灯", action: #selector(quit), to: appMenu, key: "q")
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

    func windowDidMove(_ notification: Notification) {
        camera.updatePlacement(near: panel, aboveLights: !lighting.lit.isEmpty)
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
        teleprompter.close()
        contact.close()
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
