import SwiftUI

struct ServiceCard: View {
    @ObservedObject var serviceManager: ServiceManager
    let service: ServiceConfig
    @State private var showEditor = false

    var isRunning: Bool { serviceManager.runningServices.contains(service.label) }

    var body: some View {
        HStack {
            Circle()
                .fill(isRunning ? Color.green : Color.gray)
                .frame(width: 10, height: 10)

            VStack(alignment: .leading, spacing: 4) {
                Text(service.displayName).font(.headline)
                Text("端口 \(service.port)").font(.caption).foregroundColor(.secondary)
                if !service.modelDir.isEmpty {
                    Text((service.modelDir as NSString).lastPathComponent)
                        .font(.caption2).foregroundColor(.secondary).lineLimit(1)
                }
            }

            Spacer()

            Button(action: { serviceManager.viewLogs(for: service) }) {
                Image(systemName: "doc.text.magnifyingglass")
            }
            .help("查看日志")

            Button(action: {
                isRunning ? serviceManager.stopService(service) : serviceManager.startService(service)
            }) {
                Image(systemName: isRunning ? "stop.fill" : "play.fill")
            }
            .help(isRunning ? "停止" : "启动")

            Button(action: { showEditor = true }) {
                Image(systemName: "pencil")
            }
            .help("编辑")
        }
        .padding(.horizontal)
        .padding(.vertical, 8)
        .background(Color.secondary.opacity(0.05))
        .cornerRadius(8)
        .sheet(isPresented: $showEditor) {
            AddServiceSheet(serviceManager: serviceManager, editService: service)
        }
    }
}
