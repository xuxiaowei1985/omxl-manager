import SwiftUI

struct ContentView: View {
    @ObservedObject var serviceManager: ServiceManager
    @State private var showAddSheet = false

    var body: some View {
        VStack(spacing: 0) {
            // Header
            HStack {
                Text("oMLX Manager").font(.title2).bold()
                Spacer()
                Button(action: { serviceManager.discoverModels() }) {
                    Image(systemName: "arrow.clockwise")
                }
                .help("刷新模型列表")
                Button(action: { showAddSheet = true }) {
                    Label("添加", systemImage: "plus")
                }
            }
            .padding()

            Divider()

            // Service list
            if serviceManager.services.isEmpty {
                Spacer()
                VStack(spacing: 8) {
                    Image(systemName: "server.rack").font(.largeTitle).foregroundColor(.secondary)
                    Text("点击「添加」来管理 oMLX 服务").foregroundColor(.secondary)
                }
                Spacer()
            } else {
                ScrollView {
                    LazyVStack(spacing: 8) {
                        ForEach(serviceManager.services) { svc in
                            ServiceCard(serviceManager: serviceManager, service: svc)
                        }
                    }
                    .padding()
                }
            }

            Divider()

            // Footer
            HStack {
                Circle().fill(Color.green).frame(width: 8, height: 8)
                Text("\(serviceManager.runningServices.count) 运行中")
                Spacer()
                Text("\(serviceManager.services.count) 个服务").foregroundColor(.secondary)
            }
            .padding(.horizontal)
            .padding(.vertical, 6)
            .font(.caption)
        }
        .sheet(isPresented: $showAddSheet) {
            AddServiceSheet(serviceManager: serviceManager)
        }
    }
}
