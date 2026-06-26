import SwiftUI
import Combine

// MARK: - Config Models

struct ServiceConfig: Codable, Identifiable {
    var id: String { "\(displayName)-\(port)" }
    var displayName: String
    var modelDir: String
    var port: Int
    var extraArgs: String = ""
    var launchAtStartup: Bool = false

    var label: String { "com.omxl-manager.\(displayName.lowercased().replacingOccurrences(of: " ", with: "-"))" }
}

// MARK: - Platform Paths

enum Platform {
    static let homeDir: String = {
        #if os(macOS)
        FileManager.default.homeDirectoryForCurrentUser.path
        #elseif os(Linux)
        FileManager.default.homeDirectoryForCurrentUser.path
        #elseif os(Windows)
        ProcessInfo.processInfo.environment["USERPROFILE"] ?? "C:\\Users\\default"
        #else
        FileManager.default.homeDirectoryForCurrentUser.path
        #endif
    }()

    static let configDir: String = {
        #if os(macOS)
        "\(homeDir)/Library/Application Support/omxl-manager"
        #elseif os(Linux)
        "\(homeDir)/.config/omxl-manager"
        #elseif os(Windows)
        "\(homeDir)/AppData/Roaming/omxl-manager"
        #else
        "\(homeDir)/.omxl-manager"
        #endif
    }()

    static let logDir: String = {
        #if os(macOS)
        "\(homeDir)/Library/Logs/omxl-manager"
        #elseif os(Linux)
        "\(homeDir)/.local/share/omxl-manager/logs"
        #elseif os(Windows)
        "\(homeDir)/AppData/Local/omxl-manager/logs"
        #else
        "\(homeDir)/.omxl-manager/logs"
        #endif
    }()
}

// MARK: - Service Manager

class ServiceManager: ObservableObject {
    @Published var services: [ServiceConfig] = []
    @Published var runningServices: Set<String> = []
    @Published var discoveredModels: [String] = []

    private var timer: AnyCancellable?
    private var processMap: [String: Process] = [:]
    private let configFile = "\(Platform.configDir)/services.json"

    let defaultModelDirs: [String] = {
        let home = Platform.homeDir
        return [
            "\(home)/Downloads/model",
            "\(home)/.omlx/models"
        ]
    }()

    init() {
        loadServices()
        discoverModels()
        startPolling()
    }

    // MARK: - Persistence

    func saveServices() {
        try? FileManager.default.createDirectory(atPath: Platform.configDir, withIntermediateDirectories: true)
        if let data = try? JSONEncoder().encode(services) {
            try? data.write(to: URL(fileURLWithPath: configFile))
        }
    }

    func loadServices() {
        guard let data = try? Data(contentsOf: URL(fileURLWithPath: configFile)),
              let loaded = try? JSONDecoder().decode([ServiceConfig].self, from: data)
        else { return }
        services = loaded
    }

    // MARK: - Model Discovery

    func discoverModels() {
        var models: Set<String> = []
        let fm = FileManager.default
        for dir in defaultModelDirs {
            guard let contents = try? fm.contentsOfDirectory(atPath: dir) else { continue }
            for item in contents {
                let sub = "\(dir)/\(item)"
                var isDir: ObjCBool = false
                guard fm.fileExists(atPath: sub, isDirectory: &isDir), isDir.boolValue else { continue }
                if fm.fileExists(atPath: "\(sub)/config.json") {
                    models.insert(item)
                }
            }
        }
        discoveredModels = Array(models).sorted()
    }

    // MARK: - Start / Stop

    func startService(_ svc: ServiceConfig) {
        let label = svc.label

        // 1. Port check
        if _portInUse(svc.port) {
            print("[OmxlMgr] Port \(svc.port) already in use")
            return
        }

        // 2. Launch omlx
        let task = Process()
        task.launchPath = _findOmlxPath()
        task.arguments = [
            "serve",
            "--model-dir", svc.modelDir,
            "--port", "\(svc.port)",
            "--log-level", "info"
        ] + svc.extraArgs.split(separator: " ").map(String.init)

        let stdoutPipe = Pipe()
        let stderrPipe = Pipe()
        task.standardOutput = stdoutPipe
        task.standardError = stderrPipe

        let logPath = "\(Platform.logDir)/\(label.replacingOccurrences(of: ".", with: "-"))"
        try? FileManager.default.createDirectory(atPath: logPath, withIntermediateDirectories: true)
        stdoutPipe.fileHandleForReading.readabilityHandler = { h in
            let d = h.availableData
            if !d.isEmpty, let s = String(data: d, encoding: .utf8) {
                try? s.appendToFile("\(logPath)/stdout.log")
            }
        }
        stderrPipe.fileHandleForReading.readabilityHandler = { h in
            let d = h.availableData
            if !d.isEmpty, let s = String(data: d, encoding: .utf8) {
                try? s.appendToFile("\(logPath)/stderr.log")
            }
        }

        do {
            try task.run()
            processMap[label] = task
            runningServices.insert(label)
            print("[OmxlMgr] Started \(label) on port \(svc.port)")
        } catch {
            print("[OmxlMgr] Failed to start \(label): \(error)")
        }
    }

    func stopService(_ svc: ServiceConfig) {
        let label = svc.label
        if let proc = processMap[label] {
            proc.terminate()
            processMap.removeValue(forKey: label)
        }
        _killPort(svc.port)
        runningServices.remove(label)
    }

    // MARK: - Status Polling

    func startPolling() {
        timer = Timer.publish(every: 1, on: .main, in: .common)
            .autoconnect()
            .sink { [weak self] _ in
                self?.refreshAllStatuses()
            }
    }

    func refreshAllStatuses() {
        for svc in services {
            let alive = _portInUse(svc.port)
            if alive { runningServices.insert(svc.label) }
            else { runningServices.remove(svc.label) }
        }
    }

    // MARK: - View Logs

    func viewLogs(for svc: ServiceConfig) {
        let logDir = "\(Platform.logDir)/\(svc.label.replacingOccurrences(of: ".", with: "-"))"
        let cmd = "clear; echo '=== stderr ==='; tail -100 '\(logDir)/stderr.log'; echo ''; echo '--- 实时监控中 Ctrl+C 退出 ---'; tail -f '\(logDir)/stderr.log'"
        #if os(macOS)
        let task = Process()
        task.launchPath = "/usr/bin/osascript"
        task.arguments = ["-e", "tell app \"Terminal\" to do script \"\(cmd)\""]
        try? task.run()
        #else
        print("[OmxlMgr] Open log at: \(logDir)")
        #endif
    }

    // MARK: - Helpers

    private func _findOmlxPath() -> String {
        let candidates = [
            "/opt/homebrew/bin/omlx",
            "/usr/local/bin/omlx",
            "\(Platform.homeDir)/.local/bin/omlx"
        ]
        for c in candidates where FileManager.default.fileExists(atPath: c) {
            return c
        }
        return "omlx"
    }

    private func _portInUse(_ port: Int) -> Bool {
        let task = Process()
        #if os(Windows)
        task.launchPath = "cmd"
        task.arguments = ["/c", "netstat -ano | findstr :\(port)"]
        #else
        task.launchPath = "/usr/sbin/lsof"
        task.arguments = ["-i", ":\(port)", "-sTCP:LISTEN", "-t"]
        #endif
        let pipe = Pipe()
        task.standardOutput = pipe
        task.standardError = Pipe()
        try? task.run()
        task.waitUntilExit()
        let data = pipe.fileHandleForReading.readDataToEndOfFile()
        return !data.isEmpty
    }

    private func _killPort(_ port: Int) {
        let task = Process()
        #if os(Windows)
        task.launchPath = "cmd"
        task.arguments = ["/c", "for /f \"tokens=5\" %a in ('netstat -ano ^| findstr :\(port)') do taskkill /PID %a /F"]
        #else
        task.launchPath = "/usr/bin/env"
        task.arguments = ["lsof", "-i", ":\(port)", "-sTCP:LISTEN", "-t"]
        let pipe = Pipe()
        task.standardOutput = pipe
        try? task.run()
        task.waitUntilExit()
        let data = pipe.fileHandleForReading.readDataToEndOfFile()
        if let pidStr = String(data: data, encoding: .utf8)?.trimmingCharacters(in: .whitespacesAndNewlines),
           let pid = Int32(pidStr), pid > 0 {
            kill(pid, SIGTERM)
        }
        #endif
    }
}

// MARK: - String Extension

extension String {
    func appendToFile(_ path: String) throws {
        if let data = self.data(using: .utf8) {
            if FileManager.default.fileExists(atPath: path) {
                let fh = try FileHandle(forWritingTo: URL(fileURLWithPath: path))
                fh.seekToEndOfFile()
                fh.write(data)
                fh.closeFile()
            } else {
                try data.write(to: URL(fileURLWithPath: path))
            }
        }
    }
}
