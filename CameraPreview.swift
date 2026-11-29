import AppKit
import AVFoundation
import SwiftUI

final class CameraPreview: NSObject, ObservableObject, NSWindowDelegate {
    @Published private(set) var isOpen = false
    @Published private(set) var status: String?
    @Published private(set) var devices: [AVCaptureDevice] = []
    @Published private(set) var selectedCamera: String?
    let session = AVCaptureSession()

    private let captureQueue = DispatchQueue(label: "online.dayuai.display-softbox.camera")
    private var panel: NSPanel?
    private var generation = 0

    func open(near anchor: NSWindow, aboveLights: Bool) {
        guard !isOpen else { return }
        generation += 1
        let request = generation
        isOpen = true
        status = "正在打开摄像头…"
        devices = AVCaptureDevice.DiscoverySession(
            deviceTypes: [.builtInWideAngleCamera, .external, .continuityCamera],
            mediaType: .video, position: .unspecified
        ).devices
        if !devices.contains(where: { $0.uniqueID == selectedCamera }) {
            selectedCamera = AVCaptureDevice.default(for: .video)?.uniqueID ?? devices.first?.uniqueID
        }
        let view = NSHostingController(rootView: CameraView(preview: self))
        let window = NSPanel(contentRect: .zero, styleMask: [.titled, .closable, .resizable, .utilityWindow],
                             backing: .buffered, defer: false)
        window.contentViewController = view
        window.title = "预览光影效果"
        window.appearance = NSAppearance(named: .darkAqua)
        window.contentMinSize = NSSize(width: 280, height: 180)
        window.setContentSize(NSSize(width: 360, height: 230))
        window.isReleasedWhenClosed = false
        window.hidesOnDeactivate = false
        window.collectionBehavior = [.moveToActiveSpace, .fullScreenAuxiliary]
        window.delegate = self
        panel = window
        updatePlacement(near: anchor, aboveLights: aboveLights)
        window.orderFrontRegardless()

        switch AVCaptureDevice.authorizationStatus(for: .video) {
        case .authorized:
            beginCapture(request)
        case .notDetermined:
            AVCaptureDevice.requestAccess(for: .video) { [weak self] granted in
                DispatchQueue.main.async {
                    guard let self, self.generation == request else { return }
                    if granted { self.beginCapture(request) }
                    else { self.status = "请在「系统设置 → 隐私与安全性 → 摄像头」允许访问。" }
                }
            }
        case .denied, .restricted:
            status = "请在「系统设置 → 隐私与安全性 → 摄像头」允许访问。"
        @unknown default:
            status = "无法读取摄像头权限。"
        }
    }

    func updatePlacement(near anchor: NSWindow, aboveLights: Bool) {
        guard let panel else { return }
        panel.level = aboveLights ? NSWindow.Level(rawValue: NSWindow.Level.screenSaver.rawValue + 2) : .floating
        guard let bounds = anchor.screen?.visibleFrame else { return }
        let frame = anchor.frame
        let width = panel.frame.width
        let height = panel.frame.height
        var x = frame.maxX + 12
        if x + width > bounds.maxX - 10 { x = frame.minX - width - 12 }
        if x < bounds.minX + 10 { x = bounds.maxX - width - 14 }
        panel.setFrameOrigin(NSPoint(x: x, y: min(max(frame.maxY - height, bounds.minY + 10), bounds.maxY - height)))
    }

    func close() {
        guard isOpen else { return }
        generation += 1
        isOpen = false
        panel?.orderOut(nil)
        panel = nil
        captureQueue.async {
            if self.session.isRunning { self.session.stopRunning() }
            for input in self.session.inputs { self.session.removeInput(input) }
        }
    }

    func owns(_ window: NSWindow?) -> Bool {
        window != nil && window === panel
    }

    func selectCamera(_ id: String?) {
        guard selectedCamera != id else { return }
        selectedCamera = id
        guard isOpen, AVCaptureDevice.authorizationStatus(for: .video) == .authorized else { return }
        generation += 1
        status = "正在切换摄像头…"
        beginCapture(generation)
    }

    func windowShouldClose(_ sender: NSWindow) -> Bool {
        close()
        return false
    }

    private func beginCapture(_ request: Int) {
        let device = devices.first(where: { $0.uniqueID == selectedCamera })
        captureQueue.async {
            let error = self.startSession(with: device)
            DispatchQueue.main.async {
                guard self.generation == request else { return }
                self.status = error
            }
        }
    }

    private func startSession(with selected: AVCaptureDevice?) -> String? {
        guard let device = selected ?? AVCaptureDevice.default(for: .video) else { return "未检测到摄像头。" }
        guard let input = try? AVCaptureDeviceInput(device: device) else {
            return "摄像头暂不可用，请检查是否被其他应用占用。"
        }
        if let currentInput = session.inputs.first as? AVCaptureDeviceInput,
           currentInput.device.uniqueID == device.uniqueID, session.isRunning { return nil }
        session.beginConfiguration()
        let previousInputs = session.inputs
        for oldInput in previousInputs { session.removeInput(oldInput) }
        guard session.canAddInput(input) else {
            for oldInput in previousInputs where session.canAddInput(oldInput) { session.addInput(oldInput) }
            session.commitConfiguration()
            return "无法切换到所选摄像头。"
        }
        if session.canSetSessionPreset(.medium) { session.sessionPreset = .medium }
        session.addInput(input)
        session.commitConfiguration()
        if !session.isRunning { session.startRunning() }
        return session.isRunning ? nil : "无法打开摄像头，请关闭预览后重试。"
    }
}

private struct CameraView: View {
    @ObservedObject var preview: CameraPreview

    var body: some View {
        VStack(spacing: 0) {
            HStack(spacing: 8) {
                Image(systemName: "video")
                if preview.devices.count > 1 {
                    Picker("摄像头", selection: Binding(get: { preview.selectedCamera }, set: preview.selectCamera)) {
                        ForEach(preview.devices, id: \.uniqueID) { device in
                            Text(device.localizedName).tag(Optional(device.uniqueID))
                        }
                    }
                    .labelsHidden().controlSize(.small)
                } else {
                    Text(preview.devices.first?.localizedName ?? "摄像头").lineLimit(1)
                }
                Spacer()
                if preview.status == nil {
                    Circle().fill(SoftboxTheme.accent).frame(width: 6, height: 6)
                    Text("实时").foregroundStyle(SoftboxTheme.accentText)
                }
            }
            .font(.system(size: 11, weight: .medium))
            .foregroundStyle(SoftboxTheme.muted)
            .padding(.horizontal, 12).frame(height: 33)
            .background(SoftboxTheme.rail)
            Rectangle().fill(SoftboxTheme.line).frame(height: 1)

            ZStack {
                CameraLayer(session: preview.session)
                if let status = preview.status {
                    VStack(spacing: 11) {
                        Image(systemName: "viewfinder")
                            .font(.system(size: 26, weight: .light))
                            .foregroundStyle(SoftboxTheme.accentText)
                        Text(status).font(.system(size: 12)).foregroundStyle(SoftboxTheme.text)
                            .multilineTextAlignment(.center)
                    }
                    .padding(22)
                }
            }
            .background(.black)
        }
        .frame(minWidth: 280, minHeight: 180)
    }
}

private struct CameraLayer: NSViewRepresentable {
    let session: AVCaptureSession

    func makeNSView(context: Context) -> CameraFeedView {
        let view = CameraFeedView()
        view.wantsLayer = true
        view.layer = view.feed
        view.feed.session = session
        view.feed.videoGravity = .resizeAspect
        return view
    }

    func updateNSView(_ view: CameraFeedView, context: Context) {
        view.updateMirror()
    }
}

private final class CameraFeedView: NSView {
    let feed = AVCaptureVideoPreviewLayer()

    override func layout() {
        super.layout()
        updateMirror()
    }

    func updateMirror() {
        if let connection = feed.connection, connection.isVideoMirroringSupported {
            connection.automaticallyAdjustsVideoMirroring = false
            connection.isVideoMirrored = true
        }
    }
}
