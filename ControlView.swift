import SwiftUI

enum SoftboxTheme {
    static let canvas = Color(red: 0.068, green: 0.069, blue: 0.075)
    static let rail = Color(red: 0.092, green: 0.093, blue: 0.10)
    static let surface = Color(red: 0.112, green: 0.115, blue: 0.123)
    static let field = Color(red: 0.145, green: 0.148, blue: 0.157)
    static let line = Color.white.opacity(0.10)
    static let text = Color(red: 0.969, green: 0.961, blue: 0.948)
    static let muted = Color(red: 0.665, green: 0.667, blue: 0.687)
    static let accent = Color(red: 1, green: 0.411, blue: 0.18)
    static let accentText = Color(red: 1, green: 0.59, blue: 0.40)

    static func mono(_ size: CGFloat, weight: Font.Weight = .medium) -> Font {
        .system(size: size, weight: weight, design: .monospaced)
    }
}

private typealias Theme = SoftboxTheme

struct ControlView: View {
    @ObservedObject var lighting: Lighting
    @ObservedObject var camera: CameraPreview
    @ObservedObject var presentation: ControlPresentation
    @ObservedObject var prompter: Prompter
    let toggleFullScreen: () -> Void
    let hidePanel: () -> Void
    let toggleCamera: () -> Void
    let showContact: () -> Void
    let toggleTeleprompter: () -> Void

    private var fullScreen: Bool { !lighting.lit.isEmpty }

    var body: some View {
        VStack(spacing: 0) {
            header
            Rectangle().fill(Theme.line).frame(height: 1)
            stage
            Rectangle().fill(Theme.line).frame(height: 1)
            footer
        }
        .allowsHitTesting(presentation.sheet == nil)
        .accessibilityHidden(presentation.sheet != nil)
        .overlay {
            if let sheet = presentation.sheet {
                ZStack {
                    Color.black.opacity(0.55).contentShape(Rectangle())
                        .onTapGesture { presentation.sheet = nil }
                        .accessibilityHidden(true)
                    VStack(alignment: .leading, spacing: 12) {
                        HStack {
                            if sheet == .prompter {
                                Text("提词器").font(.system(size: 18, weight: .semibold))
                            }
                            Spacer()
                            if sheet == .prompter && prompter.isVisible {
                                Button("收起文字") { prompter.hide() }
                                    .buttonStyle(DeskButton(kind: .quiet))
                            }
                            Button { presentation.sheet = nil } label: {
                                Image(systemName: "xmark").font(.system(size: 11, weight: .semibold))
                                    .frame(width: 26, height: 26)
                                    .background(Theme.field, in: RoundedRectangle(cornerRadius: 6))
                            }
                            .buttonStyle(.plain).accessibilityLabel("关闭")
                        }
                        if sheet == .contact {
                            ContactAuthorView().frame(width: 565, height: 362)
                        } else {
                            PrompterEditor(model: prompter)
                        }
                    }
                    .padding(16)
                    .background(Theme.surface, in: RoundedRectangle(cornerRadius: 13))
                    .overlay(RoundedRectangle(cornerRadius: 13).strokeBorder(Theme.line))
                    .shadow(color: .black.opacity(0.45), radius: 24, y: 12)
                }
            }
        }
        .frame(minWidth: 650, minHeight: 520)
        .foregroundStyle(Theme.text)
        .background(Theme.canvas)
        .environment(\.colorScheme, .dark)
        .tint(Theme.accent)
    }

    private var header: some View {
        HStack(spacing: 9) {
            Image(nsImage: NSApp.applicationIconImage).resizable().interpolation(.high)
                .frame(width: 39, height: 39)
                .background(Theme.field, in: RoundedRectangle(cornerRadius: 9))
                .accessibilityHidden(true)
            Text("大羽柔光灯")
                .font(.system(size: 25, weight: .semibold)).tracking(-0.6)
            Button(action: showContact) { Text("联系作者") }
                .buttonStyle(DeskButton(kind: .quiet))
            Spacer()
            HStack(spacing: 7) {
                Circle().fill(fullScreen ? Theme.accent : Theme.muted)
                    .frame(width: 6, height: 6).accessibilityHidden(true)
                Text(fullScreen ? "柔光中" : "待机")
                    .font(.system(size: 12, weight: .medium))
                    .foregroundStyle(fullScreen ? Theme.accentText : Theme.muted)
            }
            Rectangle().fill(Theme.line).frame(width: 1, height: 15).padding(.horizontal, 5)
            Text("\(lighting.displays.count) 块显示器")
                .font(Theme.mono(11)).foregroundStyle(Theme.muted)
        }
        .padding(.horizontal, 26)
        .frame(height: 69)
        .background(Theme.rail)
    }

    private var stage: some View {
        GeometryReader { geometry in
            if lighting.displays.isEmpty {
                VStack(spacing: 12) {
                    Image(systemName: "display").font(.system(size: 31, weight: .light))
                    Text("未检测到显示器").font(.system(size: 14, weight: .medium))
                }
                .foregroundStyle(Theme.muted)
                .frame(maxWidth: .infinity, maxHeight: .infinity)
            } else {
                let count = CGFloat(lighting.displays.count)
                let width = max(190, floor((geometry.size.width - 48) / count))
                ScrollView(.horizontal) {
                    HStack(spacing: 0) {
                        ForEach(lighting.displays) { display in
                            DisplayChannel(lighting: lighting, display: display, compact: width < 220)
                                .frame(width: width)
                                .overlay(alignment: .trailing) {
                                    if display.id != lighting.displays.last?.id {
                                        Rectangle().fill(Theme.line)
                                            .frame(width: 1).padding(.vertical, 1)
                                    }
                                }
                        }
                    }
                    .background(Theme.surface, in: RoundedRectangle(cornerRadius: 13))
                    .overlay(RoundedRectangle(cornerRadius: 13).strokeBorder(Theme.line))
                    .padding(.horizontal, 24).padding(.vertical, 16)
                    .frame(minHeight: geometry.size.height)
                }
                .scrollBounceBehavior(.basedOnSize)
            }
        }
        .background(alignment: .top) {
            LinearGradient(colors: [Theme.field.opacity(0.31), .clear],
                           startPoint: .top, endPoint: .bottom)
        }
    }

    private var footer: some View {
        HStack(spacing: 7) {
            Button(action: toggleFullScreen) {
                Label(fullScreen ? "退出全屏" : "开启全屏柔光灯", systemImage: fullScreen ? "arrow.down.right.and.arrow.up.left" : "arrow.up.left.and.arrow.down.right")
            }
            .buttonStyle(DeskButton(kind: .primary))
            .disabled(!lighting.hasIncludedDisplays && !fullScreen)

            Button(action: hidePanel) { Label("隐藏软件", systemImage: "eye.slash") }
                .buttonStyle(DeskButton())
                .help("全屏时点击任一柔光屏可唤回面板")

            Button(action: toggleCamera) {
                Label(camera.isOpen ? "关闭光影预览" : "预览光影效果", systemImage: "video")
            }
            .buttonStyle(DeskButton(kind: camera.isOpen ? .active : .neutral))

            Button(action: toggleTeleprompter) {
                Label("提词器", systemImage: "text.alignleft")
            }
            .buttonStyle(DeskButton())

            Spacer(minLength: 7)
            if fullScreen {
                ViewThatFits(in: .horizontal) {
                    HStack(spacing: 5) {
                        Text("Esc").font(Theme.mono(10)).padding(.horizontal, 5).padding(.vertical, 3)
                            .background(Theme.field, in: RoundedRectangle(cornerRadius: 4))
                        Text("退出全屏").font(.system(size: 11))
                    }
                    Color.clear.frame(width: 1, height: 1).accessibilityHidden(true)
                }
                .foregroundStyle(Theme.muted)
                .padding(.trailing, 5)
            }
            Button(action: lighting.identify) { Label("识别屏幕", systemImage: "rectangle.on.rectangle") }
                .buttonStyle(DeskButton(kind: .quiet))
                .disabled(lighting.displays.isEmpty)
            Button(action: lighting.restoreHardware) { Label("恢复背光", systemImage: "arrow.counterclockwise") }
                .buttonStyle(DeskButton(kind: .quiet))
                .help("恢复启动时的硬件背光（⇧⌘B）")
                .disabled(!lighting.displays.contains {
                    guard let initial = $0.originalHardware, !$0.readingHardware else { return false }
                    return initial != ($0.targetHardware ?? $0.currentHardware)
                })
        }
        .padding(.horizontal, 24).padding(.vertical, 13)
        .background(Theme.rail)
    }
}

private struct DeskButton: ButtonStyle {
    enum Kind { case neutral, primary, active, quiet }
    var kind: Kind = .neutral
    @Environment(\.isEnabled) private var enabled

    func makeBody(configuration: Configuration) -> some View {
        let foreground: Color = switch kind {
        case .primary: Theme.canvas
        case .active: Theme.accentText
        case .quiet: Theme.muted
        case .neutral: Theme.text
        }
        let fill: Color = switch kind {
        case .primary: Theme.accent
        case .active: Theme.accent.opacity(0.14)
        case .quiet: .clear
        case .neutral: Theme.field
        }
        configuration.label
            .font(.system(size: 12, weight: kind == .primary ? .semibold : .medium))
            .lineLimit(1)
            .padding(.horizontal, 10).frame(height: 35)
            .foregroundStyle(foreground)
            .background(fill, in: RoundedRectangle(cornerRadius: 7))
            .overlay(RoundedRectangle(cornerRadius: 7).strokeBorder(
                kind == .neutral ? Theme.line : .clear
            ))
            .opacity(enabled ? configuration.isPressed ? 0.72 : 1 : 0.42)
    }
}

private struct DisplayChannel: View {
    @ObservedObject var lighting: Lighting
    let display: LightDisplay
    let compact: Bool
    @State private var hexDraft = ""
    @FocusState private var editingHex: Bool

    private var color: LightSettings { lighting.setting(display.id) }
    private var included: Bool { !lighting.excluded.contains(display.id) }
    private var lit: Bool { lighting.lit.contains(display.id) }

    var body: some View {
        VStack(spacing: 0) {
            HStack(spacing: 9) {
                Text(String(format: "%02d", display.number))
                    .font(Theme.mono(12, weight: .semibold))
                    .foregroundStyle(lit ? Theme.accentText : Theme.muted)
                Text(display.name).font(.system(size: 14, weight: .semibold)).lineLimit(1)
                    .layoutPriority(1)
                Spacer(minLength: 2)
                participation
            }
            .padding(.bottom, 13)

            monitor
                .padding(.bottom, 14)
            ColorWheel(color: color, diameter: compact ? 124 : 140) { lighting.set($0, for: display.id) }
                .frame(maxWidth: .infinity)
                .padding(.bottom, 12)
                .opacity(included ? 1 : 0.70)

            HStack(spacing: 5) {
                preset("暖白", .init(red: 1, green: 0.84, blue: 0.68))
                preset("白", .init())
                preset("冷白", .init(red: 0.80, green: 0.89, blue: 1))
                Spacer(minLength: 0)
                hexField
            }
            .padding(.bottom, 14)

            Rectangle().fill(Theme.line).frame(height: 1).padding(.bottom, 11)
            backlight
        }
        .padding(.horizontal, compact ? 10 : 16).padding(.vertical, 15)
    }

    private var participation: some View {
        Button {
            lighting.setIncluded(!included, for: display.id)
        } label: {
            Image(systemName: included ? "checkmark" : "minus")
                .font(.system(size: 9, weight: .semibold))
                .frame(width: 21, height: 20)
                .foregroundStyle(included ? Theme.accentText : Theme.muted)
                .background(included ? Theme.accent.opacity(0.13) : Theme.field, in: RoundedRectangle(cornerRadius: 5))
                .overlay(RoundedRectangle(cornerRadius: 5).strokeBorder(included ? Theme.accent.opacity(0.30) : Theme.line))
        }
        .buttonStyle(.plain)
        .accessibilityLabel("参与全屏柔化")
        .accessibilityValue(Text(included ? "已勾选" : "未勾选"))
        .help(included ? "取消这块屏幕的全屏柔化资格" : "让这块屏幕参与全屏柔化")
    }

    private var monitor: some View {
        ZStack {
            RoundedRectangle(cornerRadius: 8).fill(Theme.canvas)
            RoundedRectangle(cornerRadius: 5).fill(color.color).padding(5)
                .opacity(included ? 1 : 0.48)
            RoundedRectangle(cornerRadius: 8).strokeBorder(lit ? Theme.accent.opacity(0.90) : Theme.line)
        }
        .frame(height: 57)
        .accessibilityLabel("当前灯面颜色 \(color.hex)")
    }

    private var hexField: some View {
        TextField("RGB 十六进制", text: $hexDraft)
            .textFieldStyle(.plain)
            .font(Theme.mono(10))
            .foregroundStyle(Theme.text)
            .multilineTextAlignment(.center)
            .frame(width: 61, height: 23)
            .background(Theme.canvas, in: RoundedRectangle(cornerRadius: 5))
            .overlay(RoundedRectangle(cornerRadius: 5).strokeBorder(editingHex ? Theme.accent : Theme.line))
            .focused($editingHex)
            .onSubmit { commitHex() }
            .onChange(of: editingHex) { _, focused in if !focused { commitHex() } }
            .onChange(of: color.hex, initial: true) { _, newValue in
                if !editingHex { hexDraft = newValue }
            }
    }

    private func commitHex() {
        let input = hexDraft.trimmingCharacters(in: .whitespacesAndNewlines)
        let rgb = input.hasPrefix("#") ? String(input.dropFirst()) : input
        guard rgb.count == 6,
              rgb.utf8.allSatisfy({ (48...57).contains($0) || (65...70).contains($0) || (97...102).contains($0) }),
              let value = UInt32(rgb, radix: 16) else {
            hexDraft = color.hex
            return
        }
        let selected = LightSettings(red: Double((value >> 16) & 255) / 255,
                                     green: Double((value >> 8) & 255) / 255,
                                     blue: Double(value & 255) / 255)
        if selected.hex != color.hex { lighting.set(selected, for: display.id) }
        hexDraft = selected.hex
    }

    private func preset(_ title: String, _ shade: LightSettings) -> some View {
        Button {
            lighting.set(shade, for: display.id)
        } label: {
            HStack(spacing: 4) {
                if !compact {
                    Circle().fill(shade.color).frame(width: 5, height: 5).accessibilityHidden(true)
                }
                Text(title).font(.system(size: 10, weight: .medium)).lineLimit(1)
            }
            .fixedSize(horizontal: true, vertical: false)
            .padding(.horizontal, 5).frame(height: 23)
            .background(color.hex == shade.hex ? Theme.accent.opacity(0.12) : Theme.field, in: RoundedRectangle(cornerRadius: 5))
            .overlay(RoundedRectangle(cornerRadius: 5).strokeBorder(color.hex == shade.hex ? Theme.accent.opacity(0.37) : Theme.line))
        }
        .buttonStyle(.plain)
    }

    private var backlight: some View {
        VStack(alignment: .leading, spacing: 4) {
            HStack {
                Text("硬件背光").font(.system(size: 11, weight: .medium)).foregroundStyle(Theme.muted)
                Spacer()
                if let percent = display.targetHardware ?? display.currentHardware {
                    Text("\(percent)%").font(Theme.mono(14, weight: .semibold))
                        .foregroundStyle(Theme.text)
                }
            }
            if let current = display.currentHardware {
                Slider(value: Binding(
                    get: { Double(display.targetHardware ?? current) },
                    set: { lighting.applyHardware(Int($0.rounded()), to: display.id) }
                ), in: 0...100) { Text("硬件背光") }
                .labelsHidden()
                .controlSize(.small)
                .accessibilityValue(Text("\(display.targetHardware ?? current)%"))
                .help(display.hardwareError ? "背光读回值与设定值不同，可重试" : "拖动即调节硬件背光")
                if display.hardwareError {
                    Text("背光读回值与设定值不同").font(.system(size: 10)).foregroundStyle(Theme.accentText)
                }
            } else {
                Text(display.readingHardware ? "正在读取背光…" : "当前连接不支持硬件背光调节")
                    .font(.system(size: 10)).foregroundStyle(Theme.muted)
                    .frame(height: 17, alignment: .leading)
            }
        }
    }
}

struct WheelColor {
    var hue: Double
    var saturation: Double
    var value: Double

    init(_ color: LightSettings) {
        let rgb = color.output
        hue = rgb.hueComponent
        saturation = rgb.saturationComponent
        value = rgb.brightnessComponent
    }

    var rgb: LightSettings {
        // Convert HSV directly in the sRGB component space used by both the wheel and the lamps.
        let channel = hue * 6
        let low = value * (1 - saturation)
        let high = value
        let middle = high - high * saturation * abs(channel.truncatingRemainder(dividingBy: 2) - 1)
        switch Int(channel) % 6 {
        case 0: return .init(red: high, green: middle, blue: low)
        case 1: return .init(red: middle, green: high, blue: low)
        case 2: return .init(red: low, green: high, blue: middle)
        case 3: return .init(red: low, green: middle, blue: high)
        case 4: return .init(red: middle, green: low, blue: high)
        default: return .init(red: high, green: low, blue: middle)
        }
    }

    mutating func pick(at point: CGPoint, radius: Double) {
        let x = point.x - radius
        let y = point.y - radius
        hue = (atan2(y, x) / (2 * .pi) + 1).truncatingRemainder(dividingBy: 1)
        saturation = min(hypot(x, y) / radius, 1)
        if value == 0 { value = 1 }
    }
}

struct ColorWheel: View {
    let color: LightSettings
    let diameter: CGFloat
    let select: (LightSettings) -> Void
    @State private var lastChromatic: WheelColor?
    private let hueStops = (0...6).map { Color(hue: Double($0 % 6) / 6, saturation: 1, brightness: 1) }

    private var hsv: WheelColor {
        let sampled = WheelColor(color)
        if sampled.value > 0 || lastChromatic == nil { return sampled }
        var previous = lastChromatic!
        previous.value = 0
        return previous
    }

    var body: some View {
        let radius = diameter / 2
        let angle = hsv.hue * 2 * .pi
        HStack(spacing: 11) {
            Circle()
                .fill(AngularGradient(colors: hueStops, center: .center))
                .overlay(Circle().fill(RadialGradient(colors: [.white, .white.opacity(0)],
                                                       center: .center, startRadius: 0, endRadius: radius)))
                .overlay(Circle().strokeBorder(Color.white.opacity(0.20)))
                .overlay(alignment: .topLeading) {
                    marker(color: color.color)
                        .position(x: radius + cos(angle) * hsv.saturation * (radius - 4),
                                  y: radius + sin(angle) * hsv.saturation * (radius - 4))
                        .allowsHitTesting(false)
                }
                .frame(width: diameter, height: diameter)
                .contentShape(Circle())
                .gesture(DragGesture(minimumDistance: 0).onChanged { event in
                    var next = hsv
                    next.pick(at: event.location, radius: radius)
                    lastChromatic = next
                    select(next.rgb)
                })
                .accessibilityHidden(true)
            shade
        }
    }

    private var shade: some View {
        var top = hsv
        top.value = 1
        let band = RoundedRectangle(cornerRadius: 6)
        return band
            .fill(LinearGradient(colors: [top.rgb.color, .black], startPoint: .top, endPoint: .bottom))
            .overlay(band.strokeBorder(Color.white.opacity(0.20)))
            .overlay(alignment: .top) {
                marker(color: color.color).offset(y: 1 + (1 - hsv.value) * (diameter - 18))
                    .allowsHitTesting(false)
            }
            .frame(width: 16, height: diameter)
            .padding(.horizontal, 3)
            .contentShape(Rectangle())
            .gesture(DragGesture(minimumDistance: 0).onChanged { event in
                adjustShade(1 - Double(event.location.y / diameter))
            })
            .accessibilityLabel("颜色明暗色阶")
            .accessibilityValue(Text("\(Int(hsv.value * 100))%"))
            .accessibilityAdjustableAction { direction in
                switch direction {
                case .increment: adjustShade(hsv.value + 0.05)
                case .decrement: adjustShade(hsv.value - 0.05)
                @unknown default: break
                }
            }
    }

    private func adjustShade(_ value: Double) {
        var next = hsv
        next.value = min(max(value, 0), 1)
        lastChromatic = next
        select(next.rgb)
    }

    private func marker(color: Color) -> some View {
        Circle().fill(color).frame(width: 15, height: 15)
            .overlay(Circle().strokeBorder(.white, lineWidth: 2))
            .shadow(color: .black.opacity(0.65), radius: 1.2, x: 0, y: 1)
    }
}
