import SwiftUI

@main
struct OmxlManagerApp: App {
    @StateObject private var serviceManager = ServiceManager()

    var body: some Scene {
        WindowGroup {
            ContentView(serviceManager: serviceManager)
                .frame(minWidth: 650, minHeight: 500)
        }
        .windowResizability(.contentMinSize)
    }
}
