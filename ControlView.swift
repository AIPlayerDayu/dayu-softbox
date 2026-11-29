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
    @State private var hoveringUpdate = false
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
                GeometryReader { geometry in
                    let width = min(sheet == .update ? 388 : sheet == .contact ? 572.0 : 680.0, geometry.size.width - 72)
                    ZStack {
                        Color.black.opacity(0.63)
                            .contentShape(Rectangle())
                            .onTapGesture { presentation.sheet = nil }
                            .accessibilityHidden(true)
                        Group {
                            if sheet == .update {
                                UpdateView { presentation.sheet = nil }
                            } else {
                                SoftboxSheet(sheet: sheet, prompter: prompter) { presentation.sheet = nil }
                            }
                        }
                            .frame(width: width)
                    }
                    .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .center)
                }
            }
        }
        .frame(minWidth: 650, minHeight: 600)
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
            HStack(alignment: .firstTextBaseline, spacing: 9) {
                Text("大羽柔光灯")
                    .font(.system(size: 25, weight: .semibold)).tracking(-0.6)
                Button(action: showContact) {
                    Text("和作者交个朋友").font(.system(size: 14.4, weight: .medium))
                        .foregroundStyle(Theme.muted)
                        .padding(.horizontal, 9).padding(.vertical, 8)
                        .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
            }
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
            Button { presentation.sheet = .update } label: {
                Text("查看更新")
                    .font(.system(size: 12))
                    .foregroundStyle(hoveringUpdate ? Theme.text : Theme.muted.opacity(0.85))
                    .padding(.horizontal, 7).frame(height: 42)
                    .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .onHover { hoveringUpdate = $0 }
            .padding(.leading, 5)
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
                let compact = width < 220
                let sceneWidth = min(width - (compact ? 20 : 32), min(410, max(240, (geometry.size.height - 365) * 2.5)))
                ScrollView(.horizontal) {
                    HStack(spacing: 0) {
                        ForEach(lighting.displays) { display in
                            DisplayChannel(lighting: lighting, display: display, compact: compact, sceneWidth: sceneWidth)
                                .frame(width: count == 1 ? min(width, sceneWidth + 32) : width)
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
                    .frame(minWidth: geometry.size.width, minHeight: geometry.size.height)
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
        GeometryReader { geometry in
            footerRow(compact: geometry.size.width < 780)
        }
        .frame(height: 68)
        .background(Theme.rail)
    }

    private func footerRow(compact: Bool) -> some View {
        HStack(spacing: compact ? 5 : 7) {
            Button(action: toggleFullScreen) {
                toolbarLabel(fullScreen ? "退出全屏" : "开启全屏柔光灯",
                             icon: fullScreen ? "arrow.down.right.and.arrow.up.left" : "arrow.up.left.and.arrow.down.right",
                             compact: compact)
            }
            .buttonStyle(DeskButton(kind: .primary))
            .disabled(!lighting.hasIncludedDisplays && !fullScreen)

            Button(action: hidePanel) { toolbarLabel("隐藏软件", icon: "eye.slash", compact: compact) }
                .buttonStyle(DeskButton())
                .help("全屏时点击任一柔光屏可唤回面板")

            Button(action: toggleCamera) {
                toolbarLabel("录制视频", icon: "video", compact: compact)
            }
            .buttonStyle(DeskButton(kind: camera.isOpen ? .active : .neutral))

            Button(action: toggleTeleprompter) {
                toolbarLabel("提词器", icon: "text.alignleft", compact: compact)
            }
            .buttonStyle(DeskButton())

            Spacer(minLength: 7)
            if fullScreen && !compact {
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
            Button(action: lighting.identify) { toolbarLabel("识别屏幕", icon: "rectangle.on.rectangle", compact: compact) }
                .buttonStyle(DeskButton(kind: .quiet))
                .disabled(lighting.displays.isEmpty)
            Button(action: lighting.restoreHardware) { toolbarLabel("恢复背光", icon: "arrow.counterclockwise", compact: compact) }
                .buttonStyle(DeskButton(kind: .quiet))
                .help("恢复启动时的硬件背光（⇧⌘B）")
                .disabled(!lighting.displays.contains {
                    guard let initial = $0.originalHardware, !$0.readingHardware else { return false }
                    return initial != ($0.targetHardware ?? $0.currentHardware)
                })
        }
        .padding(.horizontal, compact ? 14 : 24).padding(.vertical, 13)
    }

    @ViewBuilder
    private func toolbarLabel(_ title: String, icon: String, compact: Bool) -> some View {
        if compact { Text(title).fixedSize() }
        else { Label(title, systemImage: icon) }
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
            .font(.system(size: 14.4, weight: kind == .primary ? .semibold : .medium))
            .lineLimit(1)
            .padding(.horizontal, 12).frame(height: 42)
            .foregroundStyle(foreground)
            .background(fill, in: RoundedRectangle(cornerRadius: 7))
            .overlay(RoundedRectangle(cornerRadius: 7).strokeBorder(
                kind == .neutral ? Theme.line : .clear
            ))
            .contentShape(Rectangle())
            .opacity(enabled ? configuration.isPressed ? 0.72 : 1 : 0.42)
    }
}

private struct DisplayChannel: View {
    @ObservedObject var lighting: Lighting
    let display: LightDisplay
    let compact: Bool
    let sceneWidth: CGFloat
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

            VStack(spacing: 0) {
                lightPass(ambient: Self.ambient, key: Self.keyLight)
                    .frame(width: sceneWidth, height: sceneWidth / 2.5)
                    .accessibilityRepresentation { Text("模拟布光，当前灯面颜色 \(color.hex)") }
                ColorWheel(color: color, diameter: compact ? 124 : 140) { lighting.set($0, for: display.id) }
                    .opacity(included ? 1 : 0.70)
                    .shadow(color: .black.opacity(0.30), radius: 3, y: 2)
                    .padding(.top, compact ? 12 : 20)
                    .frame(maxWidth: .infinity)
                    .background { lightPass(ambient: Self.reflectionAmbient, key: Self.reflectionKey) }
            }
            .frame(width: sceneWidth)
            .padding(.bottom, 12)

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
                .font(.system(size: 11, weight: .semibold))
                .frame(width: 26, height: 24)
                .foregroundStyle(included ? Theme.accentText : Theme.muted)
                .background(included ? Theme.accent.opacity(0.13) : Theme.field, in: RoundedRectangle(cornerRadius: 5))
                .overlay(RoundedRectangle(cornerRadius: 5).strokeBorder(included ? Theme.accent.opacity(0.30) : Theme.line))
        }
        .buttonStyle(.plain)
        .accessibilityLabel("参与全屏柔化")
        .accessibilityValue(Text(included ? "已勾选" : "未勾选"))
        .help(included ? "取消这块屏幕的全屏柔化资格" : "让这块屏幕参与全屏柔化")
    }

    private func lightPass(ambient: NSImage?, key: NSImage?) -> some View {
        let backlight = Double(display.targetHardware ?? display.currentHardware ?? 100) / 100
        // Lift midrange backlight in the photographic preview while preserving black and full output.
        let level = pow(backlight, 0.62)
        let tint = Color(.sRGB, red: color.red * level, green: color.green * level,
                         blue: color.blue * level, opacity: 1)
        return ZStack {
            if let ambient, let key {
                Image(nsImage: ambient).resizable()
                Image(nsImage: key).resizable().colorMultiply(tint).blendMode(.plusLighter)
            }
        }
        .drawingGroup(opaque: true, colorMode: .nonLinear)
        .accessibilityHidden(true)
        .allowsHitTesting(false)
    }

    private static let ambient = Bundle.main.image(forResource: "studio-ambient")
    private static let keyLight = Bundle.main.image(forResource: "studio-key")
    private static let reflectionAmbient = Bundle.main.image(forResource: "studio-reflection-ambient")
    private static let reflectionKey = Bundle.main.image(forResource: "studio-reflection-key")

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
                Text(title).font(.system(size: 12, weight: .medium)).lineLimit(1)
            }
            .fixedSize(horizontal: true, vertical: false)
            .padding(.horizontal, compact ? 5 : 6).frame(height: 28)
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
            .frame(width: 19, height: diameter)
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
        Circle().fill(color).frame(width: 18, height: 18)
            .overlay(Circle().strokeBorder(.white, lineWidth: 2))
            .shadow(color: .black.opacity(0.65), radius: 1.2, x: 0, y: 1)
    }
}
