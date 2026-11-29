import AppKit

func displayIdentity(_ id: CGDirectDisplayID) -> String {
    guard let uuid = CGDisplayCreateUUIDFromDisplayID(id)?.takeRetainedValue() else { return String(id) }
    return CFUUIDCreateString(nil, uuid) as String
}

final class HardwareBrightness {
    private typealias NativeRead = @convention(c) (CGDirectDisplayID, UnsafeMutablePointer<Float>) -> Int32
    private typealias NativeWrite = @convention(c) (CGDirectDisplayID, Float) -> Int32

    private let queue = DispatchQueue(label: "online.dayuai.display-softbox.brightness")
    private let framework = dlopen("/System/Library/PrivateFrameworks/DisplayServices.framework/DisplayServices", RTLD_LAZY)
    private var maxima: [CGDirectDisplayID: Int] = [:]
    private var native: Set<CGDirectDisplayID> = []

    deinit { if let framework { dlclose(framework) } }

    func read(_ id: CGDirectDisplayID, completion: @escaping (Int?) -> Void) {
        queue.async {
            let value = self.probe(id)
            DispatchQueue.main.async { completion(value) }
        }
    }

    func write(_ percent: Int, to id: CGDirectDisplayID, identity: String, completion: @escaping (Int?) -> Void) {
        queue.async {
            let value = displayIdentity(id) == identity ? self.set(percent, display: id) : nil
            DispatchQueue.main.async { completion(value) }
        }
    }

    private func nativeBrightness(_ id: CGDirectDisplayID) -> Int? {
        guard let framework, let symbol = dlsym(framework, "DisplayServicesGetBrightness") else { return nil }
        var brightness: Float = -1
        let read = unsafeBitCast(symbol, to: NativeRead.self)
        guard read(id, &brightness) == 0, (0...1).contains(brightness) else { return nil }
        return Int((brightness * 100).rounded())
    }

    private func probe(_ id: CGDirectDisplayID) -> Int? {
        maxima[id] = nil
        native.remove(id)
        if let brightness = nativeBrightness(id) {
            native.insert(id)
            return brightness
        }
        guard CGDisplayIsBuiltin(id) == 0,
              let current = ddcNumber(id, "get"),
              let maximum = ddcNumber(id, "max"), maximum > 0 else { return nil }
        maxima[id] = maximum
        return Int((Double(current) * 100 / Double(maximum)).rounded())
    }

    private func set(_ percent: Int, display id: CGDirectDisplayID) -> Int? {
        guard CGDisplayIsOnline(id) != 0 else { return nil }
        if native.contains(id) {
            guard let framework, let symbol = dlsym(framework, "DisplayServicesSetBrightness") else { return nil }
            let write = unsafeBitCast(symbol, to: NativeWrite.self)
            guard write(id, Float(percent) / 100) == 0 else { return nil }
            return nativeBrightness(id)
        }
        guard let maximum = maxima[id] else { return nil }
        let target = Int((Double(percent) * Double(maximum) / 100).rounded())
        guard runDDC(id, ["set", "luminance", String(target)]) != nil,
              let current = ddcNumber(id, "get") else { return nil }
        return Int((Double(current) * 100 / Double(maximum)).rounded())
    }

    private func ddcNumber(_ id: CGDirectDisplayID, _ verb: String) -> Int? {
        guard let output = runDDC(id, [verb, "luminance"]) else { return nil }
        return Int(output.trimmingCharacters(in: .whitespacesAndNewlines))
    }

    private func runDDC(_ id: CGDirectDisplayID, _ arguments: [String]) -> String? {
        guard let url = Bundle.main.url(forAuxiliaryExecutable: "m1ddc") else { return nil }
        let process = Process()
        let output = Pipe()
        process.executableURL = url
        process.arguments = ["display", "id=\(id)"] + arguments
        process.standardOutput = output
        process.standardError = FileHandle.nullDevice
        do { try process.run() } catch { return nil }
        let data = output.fileHandleForReading.readDataToEndOfFile()
        process.waitUntilExit()
        guard process.terminationStatus == 0 else { return nil }
        return String(decoding: data, as: UTF8.self)
    }
}
