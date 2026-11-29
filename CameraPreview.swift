import AppKit
import AVFoundation
import SwiftUI

final class CameraPreview: NSObject, ObservableObject, NSWindowDelegate, AVCaptureFileOutputRecordingDelegate {
    @Published private(set) var isOpen = false
    @Published private(set) var status: String?
    @Published private(set) var devices: [AVCaptureDevice] = []
    @Published private(set) var selectedCamera: String?
    enum RecordingState { case idle, preparing, recording, finishing }
    @Published private(set) var recording: RecordingState = .idle
    @Published private(set) var started = Date()
    @Published var withAudio = true
    @Published private(set) var notice: String?
    @Published private(set) var lastMovie: URL?
    var isBusy: Bool { recording != .idle }
    private let movie = AVCaptureMovieFileOutput()
    private var closeAfterSave = false
    private var afterQuit: ((Bool) -> Void)?
    let session = AVCaptureSession()

    private let captureQueue = DispatchQueue(label: "online.dayuai.display-softbox.camera")
    private var panel: NSPanel?
    private var generation = 0

    func open(near anchor: NSWindow, aboveLights: Bool) {
        if isOpen { panel?.makeKeyAndOrderFront(nil); return }
        generation += 1
        let request = generation
        isOpen = true
        notice = nil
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
        window.title = "录制视频"
        window.appearance = NSAppearance(named: .darkAqua)
        window.contentMinSize = NSSize(width: 350, height: 255)
        window.setContentSize(NSSize(width: 468, height: 360))
        window.isReleasedWhenClosed = false
        window.hidesOnDeactivate = false
        window.collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary]
        window.delegate = self
        panel = window
        setLevel(aboveLights: aboveLights)
        place(near: anchor)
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

    func setLevel(aboveLights: Bool) {
        guard let panel else { return }
        panel.level = aboveLights ? NSWindow.Level(rawValue: NSWindow.Level.screenSaver.rawValue + 2) : .floating
    }

    private func place(near anchor: NSWindow) {
        guard let panel, let bounds = anchor.screen?.visibleFrame else { return }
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
        if isBusy {
            closeAfterSave = true
            if recording == .recording { stopRecording() }
            return
        }
        generation += 1
        isOpen = false
        panel?.orderOut(nil)
        panel = nil
        captureQueue.async {
            if self.session.isRunning { self.session.stopRunning() }
            for input in self.session.inputs { self.session.removeInput(input) }
            for output in self.session.outputs { self.session.removeOutput(output) }
        }
    }

    func owns(_ window: NSWindow?) -> Bool {
        window != nil && window === panel
    }

    func selectCamera(_ id: String?) {
        guard !isBusy, selectedCamera != id else { return }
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
           currentInput.device.uniqueID == device.uniqueID, session.outputs.contains(movie), session.isRunning { return nil }
        session.beginConfiguration()
        let previousInputs = session.inputs
        for oldInput in previousInputs { session.removeInput(oldInput) }
        guard session.canAddInput(input) else {
            for oldInput in previousInputs where session.canAddInput(oldInput) { session.addInput(oldInput) }
            session.commitConfiguration()
            return "无法切换到所选摄像头。"
        }
        if session.canSetSessionPreset(.high) { session.sessionPreset = .high }
        session.addInput(input)
        if !session.outputs.contains(movie) {
            guard session.canAddOutput(movie) else {
                session.commitConfiguration()
                return "当前设备无法提供录像输出。"
            }
            session.addOutput(movie)
        }
        session.commitConfiguration()
        if !session.isRunning { session.startRunning() }
        return session.isRunning ? nil : "无法打开摄像头，请关闭预览后重试。"
    }

    func startRecording() {
        guard isOpen, status == nil, !isBusy else { return }
        recording = .preparing
        notice = nil
        let audio = withAudio
        if audio {
            AVCaptureDevice.requestAccess(for: .audio) { granted in
                DispatchQueue.main.async {
                    guard granted else {
                        self.finished(error: "麦克风未获授权。可在系统设置中允许访问，或关闭麦克风后录制。")
                        return
                    }
                    self.beginMovie(audio: true)
                }
            }
        } else {
            beginMovie(audio: false)
        }
    }

    private func beginMovie(audio: Bool) {
        if closeAfterSave || afterQuit != nil { finished(error: nil); return }
        captureQueue.async {
            do {
                if audio {
                    guard let device = AVCaptureDevice.default(for: .audio) else {
                        throw RecordingError("未找到麦克风。连接设备或关闭麦克风后重试。")
                    }
                    let input = try AVCaptureDeviceInput(device: device)
                    self.session.beginConfiguration()
                    let allowed = self.session.canAddInput(input)
                    if allowed { self.session.addInput(input) }
                    self.session.commitConfiguration()
                    guard allowed else { throw RecordingError("无法连接麦克风。可关闭麦克风后录制。") }
                }
                guard self.session.isRunning, self.movie.connection(with: .video)?.isActive == true else {
                    throw RecordingError("摄像头已断开，请重新打开监视器。")
                }
                if audio && self.movie.connection(with: .audio)?.isActive != true {
                    throw RecordingError("录音输入不可用，请检查麦克风。")
                }
                let movies = try FileManager.default.url(for: .moviesDirectory, in: .userDomainMask,
                                                         appropriateFor: nil, create: true)
                let folder = movies.appendingPathComponent("大羽柔光灯", isDirectory: true)
                try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
                let stamp = DateFormatter()
                stamp.dateFormat = "yyyy-MM-dd HH-mm-ss"
                let name = "口播 " + stamp.string(from: Date()) + " " + UUID().uuidString.prefix(6) + ".mov"
                self.movie.startRecording(to: folder.appendingPathComponent(name), recordingDelegate: self)
            } catch {
                self.detachMicrophone()
                DispatchQueue.main.async { self.finished(error: error.localizedDescription) }
            }
        }
    }

    private func detachMicrophone() {
        if let input = session.inputs.compactMap({ $0 as? AVCaptureDeviceInput }).first(where: { $0.device.hasMediaType(.audio) }) {
            session.beginConfiguration()
            session.removeInput(input)
            session.commitConfiguration()
        }
    }

    func stopRecording() {
        guard recording == .recording else { return }
        recording = .finishing
        captureQueue.async { if self.movie.isRecording { self.movie.stopRecording() } }
    }

    func finishBeforeQuit(_ callback: @escaping (Bool) -> Void) {
        afterQuit = callback
        if recording == .recording { stopRecording() }
    }

    func fileOutput(_ output: AVCaptureFileOutput, didStartRecordingTo url: URL, from connections: [AVCaptureConnection]) {
        DispatchQueue.main.async {
            self.started = Date()
            self.recording = .recording
            if self.closeAfterSave || self.afterQuit != nil { self.stopRecording() }
        }
    }

    func fileOutput(_ output: AVCaptureFileOutput, didFinishRecordingTo url: URL, from connections: [AVCaptureConnection], error: Error?) {
        let saved = FileManager.default.fileExists(atPath: url.path) &&
            (error == nil || (error as NSError?)?.userInfo[AVErrorRecordingSuccessfullyFinishedKey] as? Bool == true)
        captureQueue.async {
            self.detachMicrophone()
            DispatchQueue.main.async {
                if saved { self.lastMovie = url }
                self.finished(error: saved ? nil : "录制未完成：" + (error?.localizedDescription ?? "未写入视频文件"))
                if saved && self.isOpen { self.notice = "已保存到「影片 / 大羽柔光灯」。" }
            }
        }
    }

    private func finished(error: String?) {
        recording = .idle
        notice = error
        let shouldClose = closeAfterSave && error == nil
        closeAfterSave = false
        let callback = afterQuit
        afterQuit = nil
        if shouldClose { close() }
        callback?(error == nil)
    }

}

private struct RecordingError: LocalizedError {
    let message: String
    init(_ message: String) { self.message = message }
    var errorDescription: String? { message }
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
                    .labelsHidden().controlSize(.regular).disabled(preview.isBusy)
                } else {
                    Text(preview.devices.first?.localizedName ?? "摄像头").lineLimit(1)
                }
                Spacer()
                if preview.recording == .recording {
                    Circle().fill(.red).frame(width: 8, height: 8)
                    Text(preview.started, style: .timer).monospacedDigit().fixedSize()
                } else if preview.status == nil {
                    Circle().fill(SoftboxTheme.accent).frame(width: 6, height: 6)
                    Text("实时").foregroundStyle(SoftboxTheme.accentText)
                }
            }
            .font(.system(size: 13, weight: .medium))
            .foregroundStyle(SoftboxTheme.muted)
            .padding(.horizontal, 14).frame(height: 40)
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
            if let notice = preview.notice {
                Text(notice).font(.system(size: 12)).foregroundStyle(SoftboxTheme.accentText)
                    .padding(.horizontal, 12).padding(.vertical, 5)
            }
            HStack(spacing: 10) {
                Toggle("麦克风", isOn: $preview.withAudio).toggleStyle(.checkbox)
                    .disabled(preview.isBusy)
                if let url = preview.lastMovie {
                    Button { NSWorkspace.shared.activateFileViewerSelecting([url]) } label: {
                        Label("查看录像", systemImage: "folder")
                    }.help("在访达中显示上次录像").accessibilityLabel("显示上次录像")
                }
                Spacer(minLength: 3)
                Button {
                    if preview.recording == .recording { preview.stopRecording() } else { preview.startRecording() }
                } label: {
                    Label(recordTitle, systemImage: preview.recording == .recording ? "stop.fill" : "record.circle")
                }
                .buttonStyle(.borderedProminent).tint(preview.recording == .recording ? .red : SoftboxTheme.accent)
                .disabled(preview.status != nil || preview.recording == .preparing || preview.recording == .finishing)
            }
            .controlSize(.large).padding(.horizontal, 12).frame(height: 52).background(SoftboxTheme.rail)
        }
        .frame(minWidth: 350, minHeight: 255)
    }

    private var recordTitle: String {
        switch preview.recording {
        case .idle: "开始录制"
        case .preparing: "准备中…"
        case .recording: "停止并保存"
        case .finishing: "正在保存…"
        }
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
