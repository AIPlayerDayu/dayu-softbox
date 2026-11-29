import AppKit
import SwiftUI

final class AuxiliaryPanel: NSObject, NSWindowDelegate {
    private var window: NSPanel?
    var isOpen: Bool { window?.isVisible == true }

    func show<Content: View>(_ content: Content, title: String, size: NSSize,
                             near anchor: NSWindow, aboveLights: Bool, nearCamera: Bool = false) {
        if let window {
            setLevel(aboveLights: aboveLights)
            window.makeKeyAndOrderFront(nil)
            return
        }
        let panel = NSPanel(contentRect: .zero, styleMask: [.titled, .closable, .resizable, .utilityWindow],
                            backing: .buffered, defer: false)
        panel.title = title
        panel.appearance = NSAppearance(named: .darkAqua)
        panel.contentViewController = NSHostingController(rootView: content)
        panel.setContentSize(size)
        panel.contentMinSize = NSSize(width: nearCamera ? 390 : 440, height: nearCamera ? 270 : 370)
        panel.hidesOnDeactivate = false
        panel.isReleasedWhenClosed = false
        panel.collectionBehavior = [.moveToActiveSpace, .fullScreenAuxiliary]
        panel.delegate = self
        window = panel
        setLevel(aboveLights: aboveLights)
        if let screen = anchor.screen ?? NSScreen.main {
            let bounds = screen.visibleFrame
            panel.setFrameOrigin(NSPoint(
                x: bounds.midX - panel.frame.width / 2,
                y: nearCamera ? bounds.maxY - panel.frame.height - 18 : bounds.midY - panel.frame.height / 2
            ))
        }
        panel.makeKeyAndOrderFront(nil)
    }

    func setLevel(aboveLights: Bool) {
        window?.level = aboveLights ? NSWindow.Level(rawValue: NSWindow.Level.screenSaver.rawValue + 3) : .floating
    }

    func owns(_ candidate: NSWindow?) -> Bool {
        candidate != nil && candidate === window
    }

    func close() {
        window?.orderOut(nil)
        window = nil
    }

    func windowShouldClose(_ sender: NSWindow) -> Bool {
        close()
        return false
    }
}

struct ContactAuthorView: View {
    private let links = [
        ("个人网站", "https://dayuai.online/"),
        ("bilibili", "https://space.bilibili.com/271280096"),
        ("GitHub", "https://github.com/AIPlayerDayu"),
        ("大羽音效库", "https://sfx.dayuai.online/"),
        ("大羽创作台", "https://studio.dayuai.online/")
    ]

    var body: some View {
        VStack(alignment: .leading, spacing: 13) {
            Text("联系大羽").font(.system(size: 25, weight: .semibold))
            Text("扫码添加微信或关注「大羽玩AI」公众号。")
                .font(.system(size: 13)).foregroundStyle(SoftboxTheme.muted)
            if let url = Bundle.main.url(forResource: "dayu-contact", withExtension: "png"),
               let image = NSImage(contentsOf: url) {
                Image(nsImage: image).resizable().scaledToFit()
                    .clipShape(RoundedRectangle(cornerRadius: 8))
                    .accessibilityLabel("添加大羽微信与关注大羽玩AI公众号的二维码")
            }
            HStack(spacing: 7) {
                ForEach(links, id: \.0) { link in
                    Link(destination: URL(string: link.1)!) {
                        Label(link.0, systemImage: "arrow.up.right")
                            .font(.system(size: 11, weight: .medium))
                            .padding(.horizontal, 9).padding(.vertical, 7)
                            .background(SoftboxTheme.field, in: RoundedRectangle(cornerRadius: 6))
                    }
                }
            }
        }
        .padding(20)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .foregroundStyle(SoftboxTheme.text)
        .background(SoftboxTheme.canvas)
    }
}

struct TeleprompterView: View {
    @AppStorage("teleprompter.script") private var script = ""
    @AppStorage("teleprompter.speed") private var speed = 42.0
    @AppStorage("teleprompter.fontSize") private var fontSize = 38.0
    @AppStorage("teleprompter.mirrored") private var mirrored = false
    @State private var reading = false
    @State private var playing = false
    @State private var rewind = 0

    var body: some View {
        VStack(spacing: 0) {
            HStack(spacing: 10) {
                Button(reading ? "编辑稿件" : "进入提词") {
                    playing = false
                    reading.toggle()
                }
                .disabled(!reading && script.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
                if reading {
                    Button(playing ? "暂停" : "播放") { playing.toggle() }
                        .keyboardShortcut(.space, modifiers: [])
                    Button("回到开头") { playing = false; rewind += 1 }
                }
                Spacer()
                Toggle("镜像", isOn: $mirrored).toggleStyle(.checkbox)
            }
            .font(.system(size: 12, weight: .medium)).padding(11)
            .background(SoftboxTheme.rail)

            if reading {
                PromptReel(text: script, fontSize: fontSize, speed: speed, playing: $playing, rewind: rewind)
                    .scaleEffect(x: mirrored ? -1 : 1, y: 1)
                    .background(.black)
            } else {
                ZStack(alignment: .topLeading) {
                    TextEditor(text: $script)
                        .font(.system(size: 16))
                        .scrollContentBackground(.hidden)
                    if script.isEmpty {
                        Text("粘贴或输入口播稿").foregroundStyle(SoftboxTheme.muted)
                            .padding(.horizontal, 5).padding(.top, 5)
                            .allowsHitTesting(false).accessibilityHidden(true)
                    }
                }
                .padding(10)
                .background(SoftboxTheme.canvas)
            }

            HStack(spacing: 10) {
                Text("速度")
                Slider(value: $speed, in: 10...140) { Text("滚动速度") }.labelsHidden()
                Text("\(Int(speed))").monospacedDigit().frame(width: 25)
                Text("字号")
                Slider(value: $fontSize, in: 22...72) { Text("提词字号") }.labelsHidden()
                Text("\(Int(fontSize))").monospacedDigit().frame(width: 23)
            }
            .font(.system(size: 11)).padding(11)
            .background(SoftboxTheme.rail)
        }
        .foregroundStyle(SoftboxTheme.text)
        .environment(\.colorScheme, .dark)
        .tint(SoftboxTheme.accent)
        .frame(minWidth: 390, minHeight: 270)
    }
}

private struct PromptReel: NSViewRepresentable {
    let text: String
    let fontSize: Double
    let speed: Double
    @Binding var playing: Bool
    let rewind: Int

    func makeNSView(context: Context) -> ReelView { ReelView() }

    func updateNSView(_ view: ReelView, context: Context) {
        view.update(text: text, fontSize: fontSize, speed: speed, playing: playing, rewind: rewind)
        view.onEnd = { playing = false }
    }

    static func dismantleNSView(_ view: ReelView, coordinator: ()) {
        view.stop()
    }
}

final class ReelView: NSScrollView {
    private let caption = NSTextView()
    private var timer: Timer?
    private var lastFrame = 0.0
    private var rewind = 0
    private var speed = 42.0
    private var configuredText = ""
    private var configuredFont = 0.0
    var onEnd: (() -> Void)?

    init() {
        super.init(frame: .zero)
        drawsBackground = false
        hasVerticalScroller = true
        autohidesScrollers = true
        caption.isEditable = false
        caption.drawsBackground = false
        caption.textContainerInset = NSSize(width: 21, height: 22)
        caption.isVerticallyResizable = true
        caption.textContainer?.widthTracksTextView = true
        caption.autoresizingMask = [.width]
        documentView = caption
    }

    required init?(coder: NSCoder) { nil }

    func update(text: String, fontSize: Double, speed: Double, playing: Bool, rewind: Int) {
        self.speed = speed
        if configuredText != text || configuredFont != fontSize {
            configuredText = text
            configuredFont = fontSize
            let paragraph = NSMutableParagraphStyle()
            paragraph.lineSpacing = fontSize * 0.38
            caption.textStorage?.setAttributedString(NSAttributedString(string: text, attributes: [
                .font: NSFont.systemFont(ofSize: fontSize, weight: .medium),
                .foregroundColor: NSColor.white, .paragraphStyle: paragraph
            ]))
            caption.layoutManager?.ensureLayout(for: caption.textContainer!)
        }
        if self.rewind != rewind {
            self.rewind = rewind
            contentView.scroll(to: .zero)
            reflectScrolledClipView(contentView)
        }
        if playing && timer == nil {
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

    private func advance() {
        let now = ProcessInfo.processInfo.systemUptime
        let limit = max(0, caption.frame.height - contentView.bounds.height)
        let next = min(limit, contentView.bounds.minY + speed * min(now - lastFrame, 0.10))
        lastFrame = now
        contentView.scroll(to: NSPoint(x: 0, y: next))
        reflectScrolledClipView(contentView)
        if next >= limit {
            stop()
            onEnd?()
        }
    }
}
