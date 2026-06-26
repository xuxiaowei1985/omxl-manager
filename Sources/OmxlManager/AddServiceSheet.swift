import SwiftUI

// MARK: - Add Service Sheet

struct AddServiceData {
    var displayName = ""
    var modelDir = ""
    var port = 21000
    var extraArgs = ""
    var launchAtStartup = false

    var toConfig: ServiceConfig {
        ServiceConfig(displayName: displayName, modelDir: modelDir, port: port, extraArgs: extraArgs, launchAtStartup: launchAtStartup)
    }
}

struct AddServiceSheet: View {
    @Environment(\.dismiss) var dismiss
    @ObservedObject var serviceManager: ServiceManager
    var editService: ServiceConfig?

    @State private var data = AddServiceData()

    var body: some View {
        VStack(alignment: .leading, spacing: 16) {
            Text(editService == nil ? "添加服务" : "编辑服务").font(.headline)

            TextField("名称", text: $data.displayName)

            Picker("模型", selection: $data.modelDir) {
                Text("选择模型目录...").tag("")
                ForEach(serviceManager.discoveredModels, id: \.self) { m in
                    Text(m).tag(data.modelDir != "" ? data.modelDir : "\(Platform.homeDir)/Downloads/model/\(m)")
                }
            }

            HStack {
                Text("端口")
                TextField("", value: $data.port, formatter: NumberFormatter()).frame(width: 80)
            }

            TextField("额外参数", text: $data.extraArgs)

            Toggle("开机启动", isOn: $data.launchAtStartup)

            HStack {
                Button("取消") { dismiss() }
                Spacer()
                Button("保存") {
                    if let edit = editService {
                        if let i = serviceManager.services.firstIndex(where: { $0.id == edit.id }) {
                            serviceManager.services[i] = data.toConfig
                        }
                    } else {
                        serviceManager.services.append(data.toConfig)
                    }
                    serviceManager.saveServices()
                    dismiss()
                }
                .disabled(data.displayName.isEmpty || data.port == 0)
            }
        }
        .padding()
        .frame(width: 400)
        .onAppear {
            serviceManager.discoverModels()
            if let edit = editService {
                data.displayName = edit.displayName
                data.modelDir = edit.modelDir
                data.port = edit.port
                data.extraArgs = edit.extraArgs
                data.launchAtStartup = edit.launchAtStartup
            }
        }
    }
}
