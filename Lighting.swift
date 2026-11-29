import AppKit
import IOKit.pwr_mgt
import SwiftUI

struct LightSettings: Codable {
    var red: Double
    var green: Double
    var blue: Double

    init(red: Double = 1, green: Double = 1, blue: Double = 1) {
        self.red = red
        self.green = green
        self.blue = blue
    }

    private enum CodingKeys: String, CodingKey { case red, green, blue, intensity }

    init(from decoder: Decoder) throws {
        let values = try decoder.container(keyedBy: CodingKeys.self)
        let level = (try values.decodeIfPresent(Double.self, forKey: .intensity) ?? 100) / 100
        red = try values.decode(Double.self, forKey: .red) * level
        green = try values.decode(Double.self, forKey: .green) * level
        blue = try values.decode(Double.self, forKey: .blue) * level
    }

    func encode(to encoder: Encoder) throws {
        var values = encoder.container(keyedBy: CodingKeys.self)
        try values.encode(red, forKey: .red)
        try values.encode(green, forKey: .green)
        try values.encode(blue, forKey: .blue)
    }

    var color: Color {
        Color(.sRGB, red: red, green: green, blue: blue, opacity: 1)
    }

    var output: NSColor {
        NSColor(srgbRed: red, green: green, blue: blue, alpha: 1)
    }

    var hex: String {
        String(format: "#%02X%02X%02X",
               Int((red * 255).rounded()), Int((green * 255).rounded()), Int((blue * 255).rounded()))
    }
}

extension NSScreen {
    var displayID: CGDirectDisplayID {
        (deviceDescription[NSDeviceDescriptionKey("NSScreenNumber")] as? NSNumber)?.uint32Value ?? 0
    }

    var persistentID: String {
        displayIdentity(displayID)
    }
}

struct LightDisplay: Identifiable {
    let id: String
    let screen: NSScreen
    let number: Int
    var currentHardware: Int?
    var originalHardware: Int?
    var targetHardware: Int?
    var readingHardware = true
    var hardwareError = false

    var name: String {
        CGDisplayIsBuiltin(screen.displayID) != 0 ? "内建显示器" : screen.localizedName
    }
}

final class LightSurface: NSWindow {
    override var canBecomeKey: Bool { true }
    var onClick: ((NSScreen?) -> Void)?

    init(screen: NSScreen) {
        super.init(contentRect: screen.frame, styleMask: .borderless, backing: .buffered, defer: false)
        setFrame(screen.frame, display: false)
        isReleasedWhenClosed = false
        isOpaque = true
        hasShadow = false
        isMovable = false
        level = .screenSaver
        collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary, .stationary, .ignoresCycle]
        contentView = LightSurfaceView(frame: CGRect(origin: .zero, size: screen.frame.size))
        contentView?.wantsLayer = true
    }

    func paint(_ color: NSColor) {
        backgroundColor = color
        contentView?.layer?.backgroundColor = color.cgColor
    }
}

private final class LightSurfaceView: NSView {
    override func acceptsFirstMouse(for event: NSEvent?) -> Bool { true }

    override func mouseDown(with event: NSEvent) {
        guard let surface = window as? LightSurface else { return }
        surface.onClick?(surface.screen)
    }
}

final class Lighting: ObservableObject {
    @Published private(set) var displays: [LightDisplay] = []
    @Published private(set) var lit: Set<String> = []
    @Published private(set) var excluded: Set<String> = []
    @Published private(set) var settings: [String: LightSettings] = [:]

    private var surfaces: [String: LightSurface] = [:]
    private var identifiers: [LightSurface] = []
    private var identificationTimer: Timer?
    private let hardware = HardwareBrightness()
    private var hardwareWriting: Set<String> = []
    private var sleepAssertion: IOPMAssertionID = 0
    private var topology = 0
    var onLightingChange: (() -> Void)?
    var onSurfaceClick: ((NSScreen?) -> Void)?

    init() {
        if let data = UserDefaults.standard.data(forKey: "LightSettings"),
           let saved = try? JSONDecoder().decode([String: LightSettings].self, from: data) {
            settings = saved
        }
        refresh()
    }

    func refresh() {
        topology += 1
        let generation = topology
        hardwareWriting.removeAll()
        let previous = Dictionary(uniqueKeysWithValues: displays.map { ($0.id, $0) })
        let screens = NSScreen.screens.filter {
            $0.displayID != 0 && CGDisplayMirrorsDisplay($0.displayID) == kCGNullDirectDisplay
        }.sorted {
            if $0.frame.minX != $1.frame.minX { return $0.frame.minX < $1.frame.minX }
            return $0.frame.maxY > $1.frame.maxY
        }
        displays = screens.enumerated().map { index, screen in
            LightDisplay(id: screen.persistentID, screen: screen, number: index + 1,
                         originalHardware: previous[screen.persistentID]?.originalHardware)
        }
        let connected = Set(displays.map(\.id))
        for id in lit.subtracting(connected) {
            surfaces.removeValue(forKey: id)?.orderOut(nil)
        }
        lit.formIntersection(connected)
        for display in displays {
            surfaces[display.id]?.setFrame(display.screen.frame, display: true)
            hardware.read(display.screen.displayID) { reading in
                guard generation == self.topology,
                      let index = self.displays.firstIndex(where: { $0.id == display.id }) else { return }
                self.displays[index].currentHardware = reading
                self.displays[index].readingHardware = false
                if self.displays[index].originalHardware == nil {
                    self.displays[index].originalHardware = reading
                }
            }
        }
        updateSleep()
        onLightingChange?()
    }

    func setting(_ id: String) -> LightSettings { settings[id] ?? LightSettings() }

    func set(_ value: LightSettings, for id: String) {
        settings[id] = value
        surfaces[id]?.paint(value.output)
        if let data = try? JSONEncoder().encode(settings) {
            UserDefaults.standard.set(data, forKey: "LightSettings")
        }
    }

    var hasIncludedDisplays: Bool { displays.contains { !excluded.contains($0.id) } }
    var activeSurface: LightSurface? { displays.lazy.compactMap { self.surfaces[$0.id] }.first }

    func setIncluded(_ included: Bool, for id: String) {
        if included { excluded.remove(id) }
        else { excluded.insert(id) }
        if !lit.isEmpty { enterFullScreen() }
    }

    func enterFullScreen() {
        let enabled = displays.filter { !excluded.contains($0.id) }
        let next = Set(enabled.map(\.id))
        for removed in lit.subtracting(next) {
            surfaces.removeValue(forKey: removed)?.orderOut(nil)
        }
        for display in enabled where surfaces[display.id] == nil {
            let surface = LightSurface(screen: display.screen)
            surface.onClick = { [weak self] screen in self?.onSurfaceClick?(screen) }
            surface.paint(setting(display.id).output)
            surfaces[display.id] = surface
            surface.orderFrontRegardless()
        }
        lit = next
        updateSleep()
        onLightingChange?()
    }

    func stop() {
        for surface in surfaces.values { surface.orderOut(nil) }
        surfaces.removeAll()
        lit.removeAll()
        updateSleep()
        onLightingChange?()
    }

    private func updateSleep() {
        if !lit.isEmpty && sleepAssertion == 0 {
            IOPMAssertionCreateWithName(kIOPMAssertionTypePreventUserIdleDisplaySleep as CFString,
                                        IOPMAssertionLevel(kIOPMAssertionLevelOn),
                                        "大羽柔光灯正在补光" as CFString, &sleepAssertion)
        } else if lit.isEmpty && sleepAssertion != 0 {
            IOPMAssertionRelease(sleepAssertion)
            sleepAssertion = 0
        }
    }

    func identify() {
        clearIdentifiers()
        for display in displays {
            let badge = LightSurface(screen: display.screen)
            badge.level = NSWindow.Level(rawValue: NSWindow.Level.screenSaver.rawValue + 2)
            badge.ignoresMouseEvents = true
            let frame = display.screen.frame
            badge.setFrame(NSRect(x: frame.midX - 135, y: frame.midY - 62, width: 270, height: 124), display: false)
            badge.paint(.black)
            badge.contentView = NSHostingView(rootView:
                VStack(spacing: 5) {
                    Text(String(format: "%02d", display.number)).font(.system(size: 53, weight: .medium, design: .monospaced))
                    Text(display.name).font(.system(size: 15, weight: .medium))
                }
                .foregroundStyle(.white).frame(maxWidth: .infinity, maxHeight: .infinity)
            )
            badge.orderFrontRegardless()
            identifiers.append(badge)
        }
        identificationTimer = Timer.scheduledTimer(withTimeInterval: 1.45, repeats: false) { [weak self] _ in
            self?.clearIdentifiers()
        }
    }

    private func clearIdentifiers() {
        identificationTimer?.invalidate()
        for badge in identifiers { badge.orderOut(nil) }
        identifiers.removeAll()
    }

    func applyHardware(_ value: Int, to id: String) {
        guard let i = displays.firstIndex(where: { $0.id == id }),
              !displays[i].readingHardware, displays[i].currentHardware != nil else { return }
        displays[i].targetHardware = max(0, min(100, value))
        displays[i].hardwareError = false
        flushHardware(for: id)
    }

    private func flushHardware(for id: String) {
        guard !hardwareWriting.contains(id),
              let index = displays.firstIndex(where: { $0.id == id }),
              let target = displays[index].targetHardware else { return }
        if target == displays[index].currentHardware {
            displays[index].targetHardware = nil
            return
        }
        let screen = displays[index].screen.displayID
        let generation = topology
        hardwareWriting.insert(id)
        hardware.write(target, to: screen, identity: id) { reading in
            guard generation == self.topology,
                  let i = self.displays.firstIndex(where: { $0.id == id }) else { return }
            self.hardwareWriting.remove(id)
            if let reading { self.displays[i].currentHardware = reading }
            if self.displays[i].targetHardware == target {
                self.displays[i].targetHardware = nil
                self.displays[i].hardwareError = reading != target
            }
            self.flushHardware(for: id)
        }
    }

    func restoreHardware() {
        for display in displays {
            if let original = display.originalHardware { applyHardware(original, to: display.id) }
        }
    }
}
