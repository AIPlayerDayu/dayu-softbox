import SwiftUI

struct PublishedRelease: Decodable {
    struct Asset: Decodable { let name: String }
    let tag_name: String
    let assets: [Asset]

    static func components(_ label: String) -> [Int]? {
        let text = label.hasPrefix("v") ? String(label.dropFirst()) : label
        let parts = text.split(separator: ".", omittingEmptySubsequences: false)
        let numbers = parts.compactMap { Int($0) }
        guard (2...3).contains(parts.count), parts.allSatisfy({ !$0.isEmpty && $0.utf8.allSatisfy { (48...57).contains($0) } }),
              numbers.count == parts.count else { return nil }
        return numbers + Array(repeating: 0, count: 3 - numbers.count)
    }

    func check(local: String) throws -> (String, URL?) {
        guard let current = Self.components(local), let available = Self.components(tag_name) else {
            throw URLError(.cannotParseResponse)
        }
        if current == available { return ("当前已是最新版本。", nil) }
        if available.lexicographicallyPrecedes(current) { return ("公开版为 " + tag_name + "，本机版本较新。", nil) }
        let name = "Dayu-Softbox-Mac.dmg"
        guard assets.contains(where: { $0.name == name }) else { return ("发现 " + tag_name + "，macOS 安装包尚未就绪。", nil) }
        return ("发现新版本 " + tag_name, URL(string: "https://github.com/AIPlayerDayu/dayu-softbox/releases/download/" + tag_name + "/" + name))
    }
}

struct UpdateView: View {
    let close: () -> Void
    @State private var message = "正在查询最新公开版本…"
    @State private var download: URL?
    @State private var retry = 0
    @State private var failed = false
    private let version = Bundle.main.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String ?? ""

    var body: some View {
        VStack(alignment: .leading, spacing: 16) {
            HStack {
                Label("查看更新", systemImage: "arrow.down.circle").font(.title3.weight(.semibold))
                Spacer()
                Text("v" + version).font(SoftboxTheme.mono(12)).foregroundStyle(SoftboxTheme.muted)
            }
            Text(message).font(.system(size: 14))
            HStack {
                Spacer()
                if let download { Link("下载 macOS 安装包", destination: download).buttonStyle(.borderedProminent) }
                if failed { Button("重试") { retry += 1 } }
                Button("关闭", action: close)
            }.controlSize(.large)
        }
        .padding(22)
        .background(SoftboxTheme.surface, in: RoundedRectangle(cornerRadius: 14))
        .overlay(RoundedRectangle(cornerRadius: 14).strokeBorder(SoftboxTheme.line).allowsHitTesting(false))
        .task(id: retry) {
            failed = false
            message = "正在查询最新公开版本…"
            do {
                var request = URLRequest(url: URL(string: "https://api.github.com/repos/AIPlayerDayu/dayu-softbox/releases/latest")!,
                                         cachePolicy: .reloadIgnoringLocalCacheData, timeoutInterval: 12)
                request.setValue("Dayu-Softbox/" + version, forHTTPHeaderField: "User-Agent")
                let (data, response) = try await URLSession.shared.data(for: request)
                guard (response as? HTTPURLResponse)?.statusCode == 200 else { throw URLError(.badServerResponse) }
                let release = try JSONDecoder().decode(PublishedRelease.self, from: data)
                (message, download) = try release.check(local: version)
            } catch {
                guard !Task.isCancelled else { return }
                message = "暂时无法连接更新服务，请稍后重试。"
                failed = true
            }
        }
    }
}
