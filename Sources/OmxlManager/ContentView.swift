import SwiftUI

struct ContentView: View {
    @StateObject private var mgr = ServiceManager()
    @State private var showSaveOverlay = false
    @State private var newProfileName = ""
    @State private var modelExpanded = true
    @State private var cacheExpanded = false
    @State private var advancedExpanded = false

    var body: some View {
        VStack(spacing: 0) {
            headerView
            Divider().padding(.horizontal, 16)
            ScrollView {
                VStack(alignment: .leading, spacing: 8) {
                    profileSection; Divider()
                    DisclosureGroup("模型 & 服务", isExpanded: $modelExpanded) { modelSection.padding(.top, 4) }; Divider()
                    DisclosureGroup("缓存 & 内存", isExpanded: $cacheExpanded) { cacheSection.padding(.top, 4) }; Divider()
                    DisclosureGroup("高级") { advancedSection.padding(.top, 4) }; Divider()
                    commandPreview; Divider()
                    logSection
                }.padding(16)
            }
            if showSaveOverlay { saveOverlay }
        }
        .frame(minWidth: 640, minHeight: 600)
        .background(Color(NSColor.windowBackgroundColor))
        .onAppear { mgr.loadConfig(); mgr.refreshProfiles(); mgr.discoverModels() }
        .onDisappear { mgr.saveConfig() }
    }

    // MARK: - Header

    var headerView: some View {
        HStack {
            statusDot.frame(width: 10, height: 10)
            Text(mgr.statusMessage).font(.system(.headline, design: .rounded)).foregroundColor(statusColor)
            Spacer()
            Button(action: { mgr.startService() }) { Label("启动", systemImage: "play.fill").frame(width: 80) }
                .buttonStyle(.borderedProminent).tint(.green)
                .disabled(mgr.status == .running || mgr.status == .starting || mgr.params.modelDir.isEmpty)
            Button(action: { mgr.stopService() }) { Label("停止", systemImage: "stop.fill").frame(width: 80) }
                .buttonStyle(.borderedProminent).tint(.red)
                .disabled(mgr.status != .running && mgr.status != .starting)
        }.padding(.horizontal, 20).padding(.vertical, 12)
    }

    var statusDot: some View {
        Circle().fill(statusColor).overlay(Circle().stroke(statusColor.opacity(0.4), lineWidth: 3))
    }

    var statusColor: Color {
        switch mgr.status {
        case .idle: .gray; case .starting: .yellow; case .running: .green
        case .stopping: .orange; case .error: .red
        }
    }

    // MARK: - Profile

    var profileSection: some View {
        GroupBox {
            HStack(spacing: 8) {
                Picker("", selection: Binding<String>(get: { mgr.activeProfile }, set: { if !$0.isEmpty { mgr.loadProfile(name: $0) } })) {
                    Text("无 (当前参数)").tag("")
                    ForEach(mgr.availableProfiles, id: \.self) { Text($0).tag($0) }
                }.labelsHidden().frame(maxWidth: 200)
                Button(action: { showSaveOverlay = true; newProfileName = mgr.activeProfile }) {
                    Label("保存", systemImage: "square.and.arrow.down").frame(width: 72)
                }.buttonStyle(.bordered).controlSize(.small)
                Button(action: {
                    guard !mgr.activeProfile.isEmpty else { return }
                    let a = NSAlert(); a.messageText = "删除配置文件"
                    a.informativeText = "确定删除 \"\(mgr.activeProfile)\" 吗？"; a.alertStyle = .warning
                    a.addButton(withTitle: "删除"); a.addButton(withTitle: "取消")
                    if a.runModal() == .alertFirstButtonReturn { mgr.deleteProfile(name: mgr.activeProfile) }
                }) { Label("删除", systemImage: "trash").frame(width: 72) }
                    .buttonStyle(.bordered).controlSize(.small).disabled(mgr.activeProfile.isEmpty)
            }.padding(.vertical, 4)
        } label: { Label("配置文件", systemImage: "folder.badge.gearshape").font(.system(.headline, design: .rounded)) }
    }

    // MARK: - Model

    var modelSection: some View {
        VStack(alignment: .leading, spacing: 8) {
            Picker("模型目录", selection: $mgr.params.modelDir) {
                Text("选择...").tag("")
                ForEach(mgr.discoveredDirs, id: \.self) { d in
                    Text((d as NSString).lastPathComponent).tag(d)
                }
            }
            HStack(spacing: 6) {
                Text("Host").frame(width: 50, alignment: .trailing).font(.system(.caption))
                TextField("127.0.0.1", text: $mgr.params.host).textFieldStyle(.roundedBorder)
            }
            HStack(spacing: 6) {
                Text("端口").frame(width: 50, alignment: .trailing).font(.system(.caption))
                TextField("", value: $mgr.params.port, format: .number).textFieldStyle(.roundedBorder).frame(width: 80)
                Text(mgr.isPortOpen(mgr.params.port) ? "已占用" : "空闲").font(.system(.caption))
                    .foregroundColor(mgr.isPortOpen(mgr.params.port) ? .orange : .secondary)
            }
            hPicker("日志级别", selection: $mgr.params.logLevel)
            hStrField("API Key", text: $mgr.params.apiKey, placeholder: "留空=无认证")
        }
    }

    // MARK: - Cache & Memory

    var cacheSection: some View {
        VStack(alignment: .leading, spacing: 8) {
            hPicker("内存保护", selection: $mgr.params.memoryGuard)
            if mgr.params.memoryGuard == .custom {
                HStack(spacing: 6) { Text("内存上限 GB").frame(width: 100, alignment: .trailing).font(.system(.caption))
                    TextField("", value: $mgr.params.memoryGuardGb, format: .number).textFieldStyle(.roundedBorder).frame(width: 80) }
            }
            hOptField("最大并发请求", value: $mgr.params.maxConcurrentRequests)
            hStrField("SSD 缓存目录", text: $mgr.params.pagedSsdCacheDir, placeholder: "留空=禁用")
            if !mgr.params.pagedSsdCacheDir.isEmpty {
                hStrField("SSD 缓存上限", text: $mgr.params.pagedSsdCacheMaxSize, placeholder: "如 100GB")
            }
            hStrField("热缓存上限", text: $mgr.params.hotCacheMaxSize, placeholder: "如 4GB，0=禁用")
            hToggle("关闭缓存", isOn: $mgr.params.noCache)
            hOptField("初始缓存块", value: $mgr.params.initialCacheBlocks)
        }
    }

    // MARK: - Advanced

    var advancedSection: some View {
        VStack(alignment: .leading, spacing: 8) {
            hPicker("SSE Keepalive", selection: $mgr.params.sseKeepaliveMode)
            hStrField("HF Endpoint", text: $mgr.params.hfEndpoint, placeholder: "https://hf-mirror.com")
            hStrField("ModelScope Endpoint", text: $mgr.params.msEndpoint)
        }
    }

    // MARK: - Command Preview

    var commandPreview: some View {
        GroupBox {
            VStack(alignment: .leading, spacing: 6) {
                Text(mgr.params.buildCommandString()).font(.system(.caption, design: .monospaced))
                    .foregroundColor(.secondary).textSelection(.enabled).lineLimit(6)
                    .padding(8).frame(maxWidth: .infinity, alignment: .leading)
                    .background(Color.black.opacity(0.06)).cornerRadius(6)
                HStack { Spacer()
                    Button(action: { NSPasteboard.general.clearContents(); NSPasteboard.general.setString(mgr.params.buildCommandString(), forType: .string) }) {
                        Label("复制命令", systemImage: "doc.on.doc").frame(width: 90)
                    }.buttonStyle(.bordered).controlSize(.small) }
            }
        } label: { Label("预览命令", systemImage: "terminal").font(.system(.headline, design: .rounded)) }
    }

    // MARK: - Log

    var logSection: some View {
        GroupBox {
            VStack(alignment: .leading, spacing: 6) {
                ScrollViewReader { proxy in
                    ScrollView {
                        Text(mgr.logs.joined(separator: "\n")).font(.system(.caption, design: .monospaced))
                            .textSelection(.enabled).frame(maxWidth: .infinity, alignment: .leading).padding(8)
                            .id("logBottom")
                    }.frame(height: 120).background(Color.black.opacity(0.04)).cornerRadius(6)
                    .onChange(of: mgr.logs.count) { _ in proxy.scrollTo("logBottom", anchor: .bottom) }
                }
                HStack { Spacer()
                    Button(action: { NSPasteboard.general.clearContents(); NSPasteboard.general.setString(mgr.logs.joined(separator: "\n"), forType: .string) }) {
                        Label("复制日志", systemImage: "doc.on.doc").frame(width: 90)
                    }.buttonStyle(.bordered).controlSize(.small) }
            }
        } label: { Label("日志", systemImage: "doc.text").font(.system(.headline, design: .rounded)) }
    }

    // MARK: - Save Overlay

    var saveOverlay: some View {
        ZStack {
            Color.black.opacity(0.3).ignoresSafeArea().onTapGesture { showSaveOverlay = false }
            VStack(spacing: 16) {
                Text("保存配置文件").font(.headline)
                TextField("配置名称", text: $newProfileName).textFieldStyle(.roundedBorder).frame(width: 220)
                HStack(spacing: 12) {
                    Button("取消") { showSaveOverlay = false }.keyboardShortcut(.escape)
                    Button("保存") { mgr.saveProfile(name: newProfileName); showSaveOverlay = false }
                        .buttonStyle(.borderedProminent).tint(.green)
                        .keyboardShortcut(.return)
                        .disabled(newProfileName.trimmingCharacters(in: .whitespaces).isEmpty)
                }
            }.padding(24).background(Color(NSColor.windowBackgroundColor)).cornerRadius(12).shadow(radius: 10)
        }
    }

    // MARK: - Helpers

    func hStrField(_ label: String, text: Binding<String>, placeholder: String = "") -> some View {
        HStack(spacing: 6) {
            Text(label).frame(width: 130, alignment: .trailing).font(.system(.caption))
            TextField(placeholder, text: text).textFieldStyle(.roundedBorder)
        }
    }

    func hOptField(_ label: String, value: Binding<Int?>) -> some View {
        HStack(spacing: 6) {
            Text(label).frame(width: 130, alignment: .trailing).font(.system(.caption))
            if let v = value.wrappedValue {
                TextField("", value: Binding(get: { v }, set: { value.wrappedValue = $0 }), format: .number)
                    .textFieldStyle(.roundedBorder).frame(width: 80)
                Button("×") { value.wrappedValue = nil }.buttonStyle(.borderless).foregroundColor(.red).controlSize(.small)
            } else {
                Button("设置") { value.wrappedValue = 0 }.buttonStyle(.borderless).foregroundColor(.blue).controlSize(.small)
            }
        }
    }

    func hToggle(_ label: String, isOn: Binding<Bool>) -> some View {
        Toggle(label, isOn: isOn).toggleStyle(.switch).controlSize(.small)
    }

    func hPicker<T: Hashable & RawRepresentable>(_ label: String, selection: Binding<T>) -> some View where T.RawValue == String, T: CaseIterable {
        HStack(spacing: 6) {
            Text(label).frame(width: 130, alignment: .trailing).font(.system(.caption))
            Picker("", selection: selection) {
                ForEach(Array(T.allCases), id: \.self) { Text($0.rawValue).tag($0) }
            }.labelsHidden()
        }
    }
}
