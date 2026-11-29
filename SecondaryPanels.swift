import AppKit
import SwiftUI

struct SoftboxSheet: View {
    let sheet: ControlSheet
    @ObservedObject var prompter: Prompter
    let close: () -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            header
            Rectangle().fill(SoftboxTheme.line).frame(height: 1)
            if sheet == .contact {
                ContactAuthorView()
            } else {
                PrompterEditor(model: prompter)

            }
        }
        .background(SoftboxTheme.surface)
        .clipShape(RoundedRectangle(cornerRadius: 14))
        .overlay(RoundedRectangle(cornerRadius: 14).strokeBorder(Color.white.opacity(0.14))
            .allowsHitTesting(false))
        .shadow(color: .black.opacity(0.58), radius: 26, y: 13)
        .foregroundStyle(SoftboxTheme.text)
    }

    private var header: some View {
        HStack(spacing: 12) {
            Image(systemName: sheet == .contact ? "person.crop.circle" : "text.alignleft")
                .font(.system(size: 16, weight: .medium))
                .foregroundStyle(SoftboxTheme.accentText)
                .frame(width: 38, height: 38)
                .background(SoftboxTheme.accent.opacity(0.10), in: RoundedRectangle(cornerRadius: 9))
                .overlay(RoundedRectangle(cornerRadius: 9).strokeBorder(SoftboxTheme.accent.opacity(0.22)))
                .accessibilityHidden(true)
            VStack(alignment: .leading, spacing: 3) {
                Text(sheet == .contact ? "联系大羽" : "提词器")
                    .font(.system(size: 20, weight: .semibold))
                Text(sheet == .contact ? "微信交流 · 关注「大羽玩AI」" : "修改稿件与样式，悬浮文字实时更新")
                    .font(.system(size: 11))
                    .foregroundStyle(SoftboxTheme.muted)
            }
            Spacer(minLength: 8)
            if sheet == .prompter && prompter.isVisible {
                Button("收起文字") { prompter.hide() }
                    .buttonStyle(SheetActionStyle())
            }
            Button(action: close) {
                Image(systemName: "xmark")
                    .font(.system(size: 13, weight: .semibold))
                    .frame(width: 35, height: 35)
                    .foregroundStyle(SoftboxTheme.muted)
                    .background(SoftboxTheme.field, in: RoundedRectangle(cornerRadius: 7))
            }
            .buttonStyle(.plain)
            .accessibilityLabel("关闭")
        }
        .padding(.horizontal, 22)
        .padding(.vertical, 16)
        .background(SoftboxTheme.rail)
    }


}

private struct SheetActionStyle: ButtonStyle {
    var featured = false

    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .font(.system(size: 13, weight: .medium))
            .lineLimit(1)
            .padding(.horizontal, 13)
            .frame(height: 37)
            .foregroundStyle(featured ? SoftboxTheme.accentText : SoftboxTheme.text)
            .background(featured ? SoftboxTheme.accent.opacity(0.11) : SoftboxTheme.field,
                        in: RoundedRectangle(cornerRadius: 6))
            .overlay(RoundedRectangle(cornerRadius: 6).strokeBorder(
                featured ? SoftboxTheme.accent.opacity(0.28) : SoftboxTheme.line))
            .opacity(configuration.isPressed ? 0.70 : 1)
    }
}

private struct ContactAuthorView: View {
    private let links = [
        ("个人网站", "https://dayuai.online/"),
        ("B 站", "https://space.bilibili.com/271280096"),
        ("GitHub", "https://github.com/AIPlayerDayu"),
        ("大羽音效库", "https://sfx.dayuai.online/"),
        ("大羽创作台", "https://studio.dayuai.online/")
    ]

    var body: some View {
        VStack(spacing: 15) {
            if let url = Bundle.main.url(forResource: "dayu-contact", withExtension: "png"),
               let image = NSImage(contentsOf: url) {
                Image(nsImage: image).resizable().interpolation(.high).scaledToFit()
                    .clipShape(RoundedRectangle(cornerRadius: 8))
                    .accessibilityLabel("添加大羽微信和关注大羽玩AI公众号的二维码")
            }
            HStack(spacing: 7) {
                ForEach(links, id: \.0) { link in
                    Link(destination: URL(string: link.1)!) {
                        HStack(spacing: 5) {
                            Text(link.0)
                            Image(systemName: "arrow.up.right")
                                .font(.system(size: 8, weight: .semibold))
                        }
                    }
                    .buttonStyle(SheetActionStyle(featured: link.0 == "个人网站"))
                }
            }
            .frame(maxWidth: .infinity)
        }
        .padding(.horizontal, 23).padding(.vertical, 18)
    }
}

enum ControlSheet: Equatable { case contact, prompter, update }

final class ControlPresentation: ObservableObject {
    @Published var sheet: ControlSheet?
}

final class Prompter: ObservableObject {
    @Published var text = UserDefaults.standard.string(forKey: "teleprompter.script") ?? "" {
        didSet {
            guard oldValue != text else { return }
            UserDefaults.standard.set(text, forKey: "teleprompter.script")
            restart()
            updateVisibility()
        }
    }
    @Published var speed = UserDefaults.standard.object(forKey: "teleprompter.speed") as? Double ?? 42 {
        didSet { UserDefaults.standard.set(speed, forKey: "teleprompter.speed") }
    }
    @Published var size = UserDefaults.standard.object(forKey: "teleprompter.fontSize") as? Double ?? 38 {
        didSet { UserDefaults.standard.set(size, forKey: "teleprompter.fontSize") }
    }
    @Published var mirror = UserDefaults.standard.bool(forKey: "teleprompter.mirrored") {
        didSet { UserDefaults.standard.set(mirror, forKey: "teleprompter.mirrored") }
    }
    @Published var color: LightSettings = {
        guard let data = UserDefaults.standard.data(forKey: "teleprompter.color"),
              let rgb = try? JSONDecoder().decode(LightSettings.self, from: data) else {
            return LightSettings(red: 0, green: 0, blue: 0)
        }
        return rgb
    }() {
        didSet {
            if let data = try? JSONEncoder().encode(color) { UserDefaults.standard.set(data, forKey: "teleprompter.color") }
        }
    }
    @Published var playing = false
    @Published private(set) var manipulating = false
    @Published private(set) var rewind = 0
    @Published private(set) var isVisible = false

    private var panel: CaptionPanel?
    private weak var anchor: NSWindow?
    private var requested = false
    private var aboveLights = false

    func show(near anchor: NSWindow, aboveLights: Bool) {
        self.anchor = anchor
        self.aboveLights = aboveLights
        requested = true
        updateVisibility()
    }

    func hide() {
        requested = false
        playing = false
        panel?.orderOut(nil)
        isVisible = false
    }

    func setLevel(aboveLights: Bool) {
        self.aboveLights = aboveLights
        panel?.level = aboveLights ? NSWindow.Level(rawValue: NSWindow.Level.screenSaver.rawValue + 4) : .floating
    }

    func owns(_ window: NSWindow?) -> Bool { window != nil && window === panel }

    func togglePlayback() { if isVisible { playing.toggle() } }

    func restart() {
        playing = false
        rewind += 1
    }

    func handle(_ event: NSEvent) -> Bool {
        guard isVisible, !event.isARepeat,
              event.modifierFlags.intersection([.command, .control, .option, .shift]).isEmpty else { return false }
        switch event.keyCode {
        case 49: togglePlayback()
        case 36, 76: restart()
        default: return false
        }
        return true
    }

    private func updateVisibility() {
        guard requested, !text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else {
            panel?.orderOut(nil)
            isVisible = false
            return
        }
        if panel == nil {
            let room = (anchor?.screen ?? NSScreen.main)?.visibleFrame ?? NSRect(x: 0, y: 0, width: 1000, height: 800)
            let panel = CaptionPanel(contentRect: NSRect(x: room.midX - 270, y: room.maxY - 253, width: 540, height: 230),
                                     styleMask: [.borderless], backing: .buffered, defer: false)
            panel.isOpaque = false
            panel.acceptsMouseMovedEvents = true
            panel.backgroundColor = .clear
            panel.hasShadow = false
            panel.onManipulation = { [weak self] in self?.manipulating = $0 }
            panel.hidesOnDeactivate = false
            panel.isReleasedWhenClosed = false
            panel.collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary, .ignoresCycle]
            let hosting = NSHostingController(rootView: CaptionOverlay(model: self))
            hosting.sizingOptions = [.minSize]
            panel.contentViewController = hosting
            panel.setContentSize(NSSize(width: 540, height: 230))
            if panel.setFrameUsingName("DayuSoftboxPrompter"),
               !NSScreen.screens.contains(where: { $0.visibleFrame.intersection(panel.frame).width > 100 }) {
                panel.setFrameOrigin(NSPoint(x: room.midX - 270, y: room.maxY - panel.frame.height - 23))
            }
            let restored = panel.frame
            let width = max(restored.width, CaptionCorner.minimum.width)
            let height = max(restored.height, CaptionCorner.minimum.height)
            panel.setFrame(NSRect(x: restored.minX, y: restored.maxY - height, width: width, height: height),
                           display: false)
            panel.setFrameAutosaveName("DayuSoftboxPrompter")
            self.panel = panel
        }
        setLevel(aboveLights: aboveLights)
        if !isVisible { panel?.orderFrontRegardless() }
        isVisible = true
    }
}

enum CaptionCorner: CaseIterable {
    case topLeft, topRight, bottomLeft, bottomRight

    static let hitSize: CGFloat = 22
    static let controlsHeight: CGFloat = 48
    static let minimum = NSSize(width: 310, height: 140)

    var isLeft: Bool { self == .topLeft || self == .bottomLeft }
    var isTop: Bool { self == .topLeft || self == .topRight }

    var alignment: Alignment {
        switch self {
        case .topLeft: .topLeading
        case .topRight: .topTrailing
        case .bottomLeft: .bottomLeading
        case .bottomRight: .bottomTrailing
        }
    }

    var cursor: NSCursor {
        let position: NSCursor.FrameResizePosition = switch self {
        case .topLeft: .topLeft
        case .topRight: .topRight
        case .bottomLeft: .bottomLeft
        case .bottomRight: .bottomRight
        }
        return .frameResize(position: position, directions: .all)
    }

    static func at(_ point: NSPoint, in size: NSSize) -> CaptionCorner? {
        guard point.x >= 0, point.y >= 0, point.x <= size.width, point.y <= size.height else { return nil }
        let left = point.x <= hitSize
        let right = point.x >= size.width - hitSize
        let top = point.y >= size.height - hitSize
        let bottom = point.y <= hitSize
        if left && top { return .topLeft }
        if right && top { return .topRight }
        if left && bottom { return .bottomLeft }
        if right && bottom { return .bottomRight }
        return nil
    }

    func resize(_ start: NSRect, by delta: NSPoint) -> NSRect {
        let left = isLeft ? min(start.minX + delta.x, start.maxX - Self.minimum.width) : start.minX
        let right = isLeft ? start.maxX : max(start.maxX + delta.x, start.minX + Self.minimum.width)
        let bottom = isTop ? start.minY : min(start.minY + delta.y, start.maxY - Self.minimum.height)
        let top = isTop ? max(start.maxY + delta.y, start.minY + Self.minimum.height) : start.maxY
        return NSRect(x: left, y: bottom, width: right - left, height: top - bottom)
    }
}

final class CaptionPanel: NSPanel {
    override var canBecomeKey: Bool { true }
    var onManipulation: ((Bool) -> Void)?
    private var resizeStart: (corner: CaptionCorner, frame: NSRect, pointer: NSPoint)?

    override func sendEvent(_ event: NSEvent) {
        let point = event.locationInWindow
        switch event.type {
        case .leftMouseDown:
            if let corner = CaptionCorner.at(point, in: frame.size) {
                makeKey()
                resizeStart = (corner, frame, NSEvent.mouseLocation)
                corner.cursor.set()
                onManipulation?(true)
                return
            }
            if canDrag(at: point) {
                makeKey()
                onManipulation?(true)
                NSCursor.closedHand.push()
                performDrag(with: event)
                NSCursor.pop()
                onManipulation?(false)
                return
            }
        case .leftMouseDragged:
            if let start = resizeStart {
                let pointer = NSEvent.mouseLocation
                let delta = NSPoint(x: pointer.x - start.pointer.x, y: pointer.y - start.pointer.y)
                setFrame(start.corner.resize(start.frame, by: delta), display: true)
                return
            }
        case .leftMouseUp:
            if resizeStart != nil {
                resizeStart = nil
                onManipulation?(false)
                updateCursor(at: point)
                return
            }
        case .mouseMoved, .cursorUpdate:
            super.sendEvent(event)
            updateCursor(at: point)
            return
        default:
            break
        }
        super.sendEvent(event)
    }

    func canDrag(at point: NSPoint) -> Bool {
        NSRect(origin: .zero, size: frame.size).contains(point) &&
            point.y > CaptionCorner.controlsHeight && CaptionCorner.at(point, in: frame.size) == nil
    }

    private func updateCursor(at point: NSPoint) {
        if let corner = CaptionCorner.at(point, in: frame.size) { corner.cursor.set() }
        else if canDrag(at: point) { NSCursor.openHand.set() }
        else { NSCursor.arrow.set() }
    }
}

private struct PrompterEditor: View {
    @ObservedObject var model: Prompter
    @FocusState private var editing: Bool

    var body: some View {
        HStack(alignment: .top, spacing: 18) {
            VStack(alignment: .leading, spacing: 9) {
                HStack {
                    Text("口播稿")
                    Spacer()
                    Text("\(model.text.count) 字")
                        .font(SoftboxTheme.mono(10))
                        .foregroundStyle(SoftboxTheme.muted)
                }
                .font(.system(size: 12, weight: .semibold))
                ZStack(alignment: .topLeading) {
                    TextEditor(text: $model.text)
                        .focused($editing)
                        .onAppear { editing = true }
                        .font(.system(size: 15))
                        .scrollContentBackground(.hidden)
                        .scrollIndicators(.hidden)
                        .accessibilityLabel("口播稿")
                    if model.text.isEmpty {
                        Text("在这里粘贴或输入口播稿。")
                            .font(.system(size: 14)).foregroundStyle(SoftboxTheme.muted)
                            .padding(.leading, 5).padding(.top, 5)
                            .allowsHitTesting(false).accessibilityHidden(true)
                    }
                }
                .padding(11)
                .frame(height: 242)
                .background(SoftboxTheme.canvas, in: RoundedRectangle(cornerRadius: 8))
                .overlay(RoundedRectangle(cornerRadius: 8).strokeBorder(SoftboxTheme.line).allowsHitTesting(false))
            }

            VStack(alignment: .leading, spacing: 11) {
                HStack(spacing: 6) {
                    Text("文字颜色").font(.system(size: 12, weight: .semibold))
                    Spacer(minLength: 0)
                    Circle().fill(model.color.color).frame(width: 10, height: 10)
                        .overlay(Circle().strokeBorder(.white.opacity(0.35)))
                    Text(model.color.hex).font(SoftboxTheme.mono(10)).foregroundStyle(SoftboxTheme.muted)
                }
                ColorWheel(color: model.color, diameter: 112) { model.color = $0 }
                    .frame(maxWidth: .infinity)
                HStack(spacing: 5) {
                    colorChip("黑色", .init(red: 0, green: 0, blue: 0))
                    colorChip("白色", .init())
                    colorChip("暖黄", .init(red: 1, green: 0.82, blue: 0.38))
                }
                Rectangle().fill(SoftboxTheme.line).frame(height: 1)
                HStack(spacing: 6) {
                    Text("字号")
                    Slider(value: $model.size, in: 22...72) { Text("字号") }.labelsHidden()
                    Text("\(Int(model.size))").font(SoftboxTheme.mono(10)).frame(width: 19)
                }
                Toggle("镜像文字", isOn: $model.mirror).toggleStyle(.checkbox)
            }
            .font(.system(size: 11))
            .frame(width: 174)
            .padding(12)
            .background(SoftboxTheme.rail, in: RoundedRectangle(cornerRadius: 8))
            .overlay(RoundedRectangle(cornerRadius: 8).strokeBorder(SoftboxTheme.line))
        }
        .padding(.horizontal, 23).padding(.vertical, 17)
    }

    private func colorChip(_ title: String, _ color: LightSettings) -> some View {
        Button { model.color = color } label: {
            HStack(spacing: 4) {
                Circle().fill(color.color).frame(width: 6, height: 6)
                    .overlay(Circle().strokeBorder(.white.opacity(0.48)))
                Text(title).font(.system(size: 12))
            }
            .padding(.horizontal, 7).frame(height: 27)
            .background(SoftboxTheme.field, in: RoundedRectangle(cornerRadius: 4))
        }
        .buttonStyle(.plain)
    }
}

private struct CaptionOverlay: View {
    @ObservedObject var model: Prompter
    @State private var hovered = false

    var body: some View {
        ZStack {
            Color.white.opacity(0.008)
            PromptReel(model: model)
                .scaleEffect(x: model.mirror ? -1 : 1, y: 1)
                .padding(.top, 8)
                .padding(.bottom, CaptionCorner.controlsHeight)
            if hovered || model.manipulating {
                RoundedRectangle(cornerRadius: 9)
                    .strokeBorder(SoftboxTheme.accent.opacity(0.87), lineWidth: 1)
                    .allowsHitTesting(false)
                ForEach(CaptionCorner.allCases, id: \.self) { corner in
                    RoundedRectangle(cornerRadius: 1.5)
                        .fill(SoftboxTheme.accent)
                        .frame(width: 7, height: 7)
                        .padding(3)
                        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: corner.alignment)
                        .allowsHitTesting(false)
                }
                VStack {
                    Spacer(minLength: 0)
                    HStack(spacing: 8) {
                        captionButton(model.playing ? "pause.fill" : "play.fill",
                                      title: model.playing ? "暂停" : "播放",
                                      hint: "空格键播放或暂停", action: model.togglePlayback)
                        captionButton("backward.end", title: "回到开头",
                                      hint: "回车键回到开头", action: model.restart)
                        Text("速度")
                        Slider(value: $model.speed, in: 10...140) { Text("滚动速度") }.labelsHidden()
                        Text("\(Int(model.speed))").font(SoftboxTheme.mono(12)).frame(width: 27)
                        captionButton("xmark", title: "收起文字",
                                      hint: "收起文字", action: model.hide)
                    }
                    .font(.system(size: 13))
                    .padding(.horizontal, 15)
                    .frame(height: 42)
                    .background(SoftboxTheme.rail.opacity(0.95), in: RoundedRectangle(cornerRadius: 8))
                }
                .padding(.horizontal, 9).padding(.bottom, 4)
            }
        }
        .contentShape(Rectangle())
        .onHover { hovered = $0 }
        .foregroundStyle(SoftboxTheme.text)
        .environment(\.colorScheme, .dark)
        .tint(SoftboxTheme.accent)
        .frame(minWidth: CaptionCorner.minimum.width, minHeight: CaptionCorner.minimum.height)
    }

    private func captionButton(_ icon: String, title: String, hint: String, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Image(systemName: icon)
                .font(.system(size: 13, weight: .semibold))
                .frame(width: 34, height: 32)
                .background(SoftboxTheme.field, in: RoundedRectangle(cornerRadius: 6))
        }
        .buttonStyle(.plain)
        .help(hint)
        .accessibilityLabel(title)
    }
}

private struct PromptReel: NSViewRepresentable {
    @ObservedObject var model: Prompter

    func makeNSView(context: Context) -> ReelView { ReelView() }

    func updateNSView(_ view: ReelView, context: Context) {
        view.update(text: model.text, fontSize: model.size, speed: model.speed, color: model.color,
                    playing: model.playing, rewind: model.rewind)
        view.onEnd = { [weak model] in model?.playing = false }
    }

    static func dismantleNSView(_ view: ReelView, coordinator: ()) { view.stop() }
}
final class ReelView: NSScrollView {
    private let caption = NSTextView()
    private var timer: Timer?
    private var lastFrame = 0.0
    private var scrollPosition = 0.0
    private var rewind = 0
    private var speed = 42.0
    private var configuredText = ""
    private var configuredFont = 0.0
    private var configuredColor = ""
    var onEnd: (() -> Void)?

    init() {
        super.init(frame: .zero)
        drawsBackground = false
        hasVerticalScroller = false
        autohidesScrollers = true
        caption.isEditable = false
        caption.isSelectable = false
        caption.drawsBackground = false
        caption.textContainerInset = NSSize(width: 21, height: 22)
        caption.isVerticallyResizable = true
        caption.textContainer?.widthTracksTextView = true
        caption.autoresizingMask = [.width]
        documentView = caption
    }

    required init?(coder: NSCoder) { nil }

    func update(text: String, fontSize: Double, speed: Double, color: LightSettings, playing: Bool, rewind: Int) {
        self.speed = speed
        if configuredText != text || configuredFont != fontSize || configuredColor != color.hex {
            configuredText = text
            configuredFont = fontSize
            configuredColor = color.hex
            let paragraph = NSMutableParagraphStyle()
            paragraph.lineSpacing = fontSize * 0.38
            caption.textStorage?.setAttributedString(NSAttributedString(string: text, attributes: [
                .font: NSFont.systemFont(ofSize: fontSize, weight: .medium),
                .foregroundColor: color.output, .paragraphStyle: paragraph
            ]))
            caption.layoutManager?.ensureLayout(for: caption.textContainer!)
        }
        if self.rewind != rewind {
            self.rewind = rewind
            scrollPosition = 0
            contentView.scroll(to: .zero)
            reflectScrolledClipView(contentView)
        }
        if playing && timer == nil {
            scrollPosition = contentView.bounds.minY
            lastFrame = ProcessInfo.processInfo.systemUptime
            let ticker = Timer(timeInterval: 1 / 60, repeats: true) { [weak self] _ in self?.advance() }
            timer = ticker
            RunLoop.main.add(ticker, forMode: .common)
        } else if !playing {
            stop()
        }
    }

    func stop() {
        timer?.invalidate()
        timer = nil
    }

    override func scrollWheel(with event: NSEvent) {
        super.scrollWheel(with: event)
        scrollPosition = contentView.bounds.minY
    }

    private func advance() {
        let now = ProcessInfo.processInfo.systemUptime
        let limit = max(0, caption.frame.height - contentView.bounds.height)
        scrollPosition = min(limit, scrollPosition + speed * min(now - lastFrame, 0.10))
        lastFrame = now
        contentView.scroll(to: NSPoint(x: 0, y: scrollPosition))
        reflectScrolledClipView(contentView)
        if scrollPosition >= limit {
            stop()
            onEnd?()
        }
    }
}
