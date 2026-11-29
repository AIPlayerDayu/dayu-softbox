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
                Rectangle().fill(SoftboxTheme.line).frame(height: 1)
                HStack(spacing: 8) {
                    Image(systemName: "hand.draw")
                    Text("直接拖动悬浮文字即可移动")
                    Spacer()
                    key("空格", "播放或暂停")
                    key("回车", "回到开头")
                }
                .padding(.horizontal, 23).frame(height: 46)
                .font(.system(size: 10, weight: .medium))
                .foregroundStyle(SoftboxTheme.muted)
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
                    .font(.system(size: 11, weight: .semibold))
                    .frame(width: 29, height: 29)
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

    private func key(_ value: String, _ action: String) -> some View {
        HStack(spacing: 5) {
            Text(value).font(SoftboxTheme.mono(9))
                .padding(.horizontal, 5).padding(.vertical, 3)
                .background(SoftboxTheme.field, in: RoundedRectangle(cornerRadius: 4))
            Text(action)
        }
        .fixedSize()
    }
}

private struct SheetActionStyle: ButtonStyle {
    var featured = false

    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .font(.system(size: 11, weight: .medium))
            .lineLimit(1)
            .padding(.horizontal, 11)
            .frame(height: 31)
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

enum ControlSheet: Equatable { case contact, prompter }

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
            panel.backgroundColor = .clear
            panel.hasShadow = false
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
            panel.setFrameAutosaveName("DayuSoftboxPrompter")
            self.panel = panel
        }
        setLevel(aboveLights: aboveLights)
        if !isVisible { panel?.orderFrontRegardless() }
        isVisible = true
    }
}

private final class CaptionPanel: NSPanel {
    override var canBecomeKey: Bool { true }
}

private struct PrompterEditor: View {
    @ObservedObject var model: Prompter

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
                .overlay(RoundedRectangle(cornerRadius: 8).strokeBorder(SoftboxTheme.line))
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
                Text(title).font(.system(size: 10))
            }
            .padding(.horizontal, 6).frame(height: 22)
            .background(SoftboxTheme.field, in: RoundedRectangle(cornerRadius: 4))
        }
        .buttonStyle(.plain)
    }
}

private struct CaptionOverlay: View {
    @ObservedObject var model: Prompter
    @State private var hovered = false
    @State private var interacting = false

    var body: some View {
        ZStack {
            Color.clear
            PromptReel(model: model)
                .scaleEffect(x: model.mirror ? -1 : 1, y: 1)
                .padding(.top, 14).padding(.bottom, 31)
            if hovered || interacting {
                RoundedRectangle(cornerRadius: 9)
                    .strokeBorder(SoftboxTheme.accent.opacity(0.87), lineWidth: 1)
                    .allowsHitTesting(false)
                VStack(spacing: 0) {
                    ZStack {
                        RoundedRectangle(cornerRadius: 2).fill(SoftboxTheme.accent)
                            .frame(width: 28, height: 2)
                        WindowGrip(resizing: false) { interacting = $0 }
                    }
                    .frame(height: 15)
                    Spacer()
                    HStack(spacing: 8) {
                        Button { model.togglePlayback() } label: {
                            Image(systemName: model.playing ? "pause.fill" : "play.fill")
                                .frame(width: 14)
                        }
                        .help("空格键播放或暂停")
                        .accessibilityLabel(model.playing ? "暂停" : "播放")
                        Button { model.restart() } label: {
                            Image(systemName: "backward.end").frame(width: 13)
                        }
                        .help("回车键回到开头").accessibilityLabel("回到开头")
                        Text("速度")
                        Slider(value: $model.speed, in: 10...140) { Text("滚动速度") }.labelsHidden()
                        Text("\(Int(model.speed))").font(SoftboxTheme.mono(10)).frame(width: 23)
                        Button { model.hide() } label: {
                            Image(systemName: "xmark").frame(width: 12)
                        }
                        .help("收起文字").accessibilityLabel("收起文字")
                        ZStack {
                            Image(systemName: "arrow.up.left.and.arrow.down.right")
                                .font(.system(size: 9))
                            WindowGrip(resizing: true) { interacting = $0 }
                        }
                        .frame(width: 15)
                    }
                    .buttonStyle(.borderless)
                    .font(.system(size: 11))
                    .padding(.horizontal, 8)
                    .frame(height: 30)
                    .background(SoftboxTheme.rail.opacity(0.94), in: RoundedRectangle(cornerRadius: 8))
                }
                .padding(2)
            }
        }
        .contentShape(Rectangle())
        .onHover { hovered = $0 }
        .foregroundStyle(SoftboxTheme.text)
        .environment(\.colorScheme, .dark)
        .tint(SoftboxTheme.accent)
        .frame(minWidth: 280, minHeight: 115)
    }
}

private struct WindowGrip: NSViewRepresentable {
    let resizing: Bool
    let interaction: (Bool) -> Void
    func makeNSView(context: Context) -> Grip { Grip(resizing, interaction: interaction) }
    func updateNSView(_ view: Grip, context: Context) {}

    final class Grip: NSView {
        private let resizing: Bool
        private let interaction: (Bool) -> Void
        private var origin = NSPoint.zero
        private var frameAtStart = NSRect.zero

        init(_ resizing: Bool, interaction: @escaping (Bool) -> Void) {
            self.resizing = resizing
            self.interaction = interaction
            super.init(frame: .zero)
        }

        required init?(coder: NSCoder) { nil }

        override func acceptsFirstMouse(for event: NSEvent?) -> Bool { true }
        override func resetCursorRects() {
            addCursorRect(bounds, cursor: resizing ? .crosshair : .openHand)
        }

        override func mouseDown(with event: NSEvent) {
            guard let window else { return }
            interaction(true)
            if resizing {
                origin = NSEvent.mouseLocation
                frameAtStart = window.frame
            } else {
                window.performDrag(with: event)
                interaction(false)
            }
        }

        override func mouseDragged(with event: NSEvent) {
            guard resizing, let window else { return }
            let mouse = NSEvent.mouseLocation
            let width = max(280, frameAtStart.width + mouse.x - origin.x)
            let height = max(115, frameAtStart.height - mouse.y + origin.y)
            window.setFrame(NSRect(x: frameAtStart.minX, y: frameAtStart.maxY - height,
                                   width: width, height: height), display: true)
        }

        override func mouseUp(with event: NSEvent) { interaction(false) }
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
    private let caption = DraggableCaptionTextView()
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

final class DraggableCaptionTextView: NSTextView {
    override func acceptsFirstMouse(for event: NSEvent?) -> Bool { true }

    override func resetCursorRects() {
        addCursorRect(visibleRect, cursor: .openHand)
    }

    override func mouseDown(with event: NSEvent) {
        window?.makeKey()
        window?.performDrag(with: event)
    }
}
