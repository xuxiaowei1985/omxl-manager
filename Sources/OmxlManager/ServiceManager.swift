import SwiftUI
import Combine

// MARK: - Enums

enum LogLevel: String, CaseIterable, Codable {
    case trace, debug, info, warning, error
}

enum MemoryGuard: String, CaseIterable, Codable {
    case safe, balanced, aggressive, custom
}

enum SSEKeepalive: String, CaseIterable, Codable {
    case chunk, comment, off
}

// MARK: - Launch Parameters

struct LaunchParams: Codable {
    var modelDir: String = ""
    var host: String = "127.0.0.1"
    var port: Int = 21000
    var logLevel: LogLevel = .info
    var apiKey: String = ""

    var memoryGuard: MemoryGuard = .balanced
    var memoryGuardGb: Double? = nil
    var maxConcurrentRequests: Int? = 1
    var pagedSsdCacheDir: String = ""
    var pagedSsdCacheMaxSize: String = ""
    var hotCacheMaxSize: String = ""
    var noCache: Bool = false
    var initialCacheBlocks: Int? = nil
    var sseKeepaliveMode: SSEKeepalive = .chunk
    var hfEndpoint: String = ""
    var msEndpoint: String = ""

    func buildArgs() -> [String] {
        var args: [String] = ["serve"]
        if !modelDir.isEmpty { args += ["--model-dir", modelDir] }
        if !host.isEmpty && host != "127.0.0.1" { args += ["--host", host] }
        args += ["--port", "\(port)"]
        args += ["--log-level", logLevel.rawValue]
        if !apiKey.isEmpty { args += ["--api-key", apiKey] }
        args += ["--memory-guard", memoryGuard.rawValue]
        if let gb = memoryGuardGb { args += ["--memory-guard-gb", String(format: "%.0f", gb)] }
        if let cr = maxConcurrentRequests { args += ["--max-concurrent-requests", "\(cr)"] }
        if !pagedSsdCacheDir.isEmpty {
            args += ["--paged-ssd-cache-dir", pagedSsdCacheDir]
            if !pagedSsdCacheMaxSize.isEmpty { args += ["--paged-ssd-cache-max-size", pagedSsdCacheMaxSize] }
        }
        if !hotCacheMaxSize.isEmpty { args += ["--hot-cache-max-size", hotCacheMaxSize] }
        if noCache { args += ["--no-cache"] }
        if let cb = initialCacheBlocks { args += ["--initial-cache-blocks", "\(cb)"] }
        if sseKeepaliveMode != .chunk { args += ["--sse-keepalive-mode", sseKeepaliveMode.rawValue] }
        if !hfEndpoint.isEmpty { args += ["--hf-endpoint", hfEndpoint] }
        if !msEndpoint.isEmpty { args += ["--ms-endpoint", msEndpoint] }
        return args
    }

    func buildCommandString() -> String {
        "omlx " + buildArgs().map { $0.contains(" ") ? "\"\($0)\"" : $0 }.joined(separator: " ")
    }
}

// MARK: - Service Manager

enum ServiceStatus { case idle, starting, running, stopping, error }

class ServiceManager: ObservableObject {
    @Published var params = LaunchParams()
    @Published var status: ServiceStatus = .idle
    @Published var statusMessage = "未运行"
    @Published var logs: [String] = []
    @Published var profiles: [String: LaunchParams] = [:]
    @Published var activeProfile = ""
    @Published var availableProfiles: [String] = []
    @Published var discoveredDirs: [String] = []

    private var process: Process?
    private var timer: AnyCancellable?
    private var logPipe: Pipe?

    private var configURL: URL {
        let dir = FileManager.default.homeDirectoryForCurrentUser
            .appendingPathComponent("Library/Application Support/omxl-manager")
        try? FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        return dir.appendingPathComponent("profiles.json")
    }

    init() {
        loadProfiles()
        loadConfig()
        discoverModels()
        startPolling()
    }

    // MARK: - Profiles

    func loadProfiles() {
        guard let data = try? Data(contentsOf: configURL),
              let dict = try? JSONDecoder().decode([String: LaunchParams].self, from: data)
        else { return }
        profiles = dict
        availableProfiles = Array(dict.keys).sorted()
    }

    func saveProfiles() {
        if let data = try? JSONEncoder().encode(profiles) {
            try? data.write(to: configURL)
        }
        availableProfiles = Array(profiles.keys).sorted()
    }

    func saveProfile(name: String) {
        profiles[name] = params
        activeProfile = name
        saveProfiles()
    }

    func deleteProfile(name: String) {
        profiles.removeValue(forKey: name)
        if activeProfile == name { activeProfile = "" }
        saveProfiles()
    }

    func loadProfile(name: String) {
        guard let p = profiles[name] else { return }
        params = p
        activeProfile = name
    }

    func loadConfig() {
        if !activeProfile.isEmpty, let p = profiles[activeProfile] { params = p }
    }

    func saveConfig() {
        if !activeProfile.isEmpty { profiles[activeProfile] = params; saveProfiles() }
    }

    func refreshProfiles() {
        availableProfiles = Array(profiles.keys).sorted()
    }

    // MARK: - Model Discovery

    func discoverModels() {
        var dirs: [String] = []
        let home = FileManager.default.homeDirectoryForCurrentUser.path
        for base in ["\(home)/Downloads/model", "\(home)/.omlx/models", "\(home)/.cache/huggingface/hub"] {
            guard let items = try? FileManager.default.contentsOfDirectory(atPath: base) else { continue }
            for item in items {
                let p = "\(base)/\(item)"
                var isDir: ObjCBool = false
                guard FileManager.default.fileExists(atPath: p, isDirectory: &isDir), isDir.boolValue else { continue }
                if FileManager.default.fileExists(atPath: "\(p)/config.json") {
                    dirs.append(p)
                }
            }
        }
        discoveredDirs = dirs.sorted()
    }

    // MARK: - Service

    func startService() {
        guard status != .running, status != .starting else { return }
        status = .starting; statusMessage = "启动中..."
        logs = []

        let task = Process()
        task.launchPath = _findOmlxPath()
        task.arguments = params.buildArgs()

        logPipe = Pipe()
        task.standardOutput = logPipe
        task.standardError = logPipe
        logPipe?.fileHandleForReading.readabilityHandler = { [weak self] h in
            let d = h.availableData
            if !d.isEmpty, let s = String(data: d, encoding: .utf8) {
                DispatchQueue.main.async { self?.logs.append(s.trimmingCharacters(in: .whitespacesAndNewlines)) }
            }
        }

        do {
            try task.run()
            process = task
            status = .running; statusMessage = "运行中"
        } catch {
            status = .error; statusMessage = "启动失败: \(error.localizedDescription)"
        }
    }

    func stopService() {
        status = .stopping; statusMessage = "停止中..."
        process?.terminate()
        process = nil
        status = .idle; statusMessage = "已停止"
    }

    func isPortOpen(_ port: Int) -> Bool {
        let task = Process()
        task.launchPath = "/usr/sbin/lsof"
        task.arguments = ["-i", ":\(port)", "-sTCP:LISTEN", "-t"]
        let pipe = Pipe(); task.standardOutput = pipe; task.standardError = Pipe()
        try? task.run(); task.waitUntilExit()
        return !pipe.fileHandleForReading.readDataToEndOfFile().isEmpty
    }

    private func startPolling() {
        timer = Timer.publish(every: 1, on: .main, in: .common).autoconnect()
            .sink { [weak self] _ in
                guard let self = self else { return }
                let open = self.isPortOpen(self.params.port)
                if self.status == .running && !open { self.status = .error; self.statusMessage = "端口断开" }
                if self.status == .idle && open { self.status = .running; self.statusMessage = "运行中" }
            }
    }

    private func _findOmlxPath() -> String {
        for c in ["/opt/homebrew/bin/omlx", "/usr/local/bin/omlx"] {
            if FileManager.default.fileExists(atPath: c) { return c }
        }
        return "omlx"
    }
}
