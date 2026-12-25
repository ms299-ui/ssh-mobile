import SwiftUI

@main
struct SSHMobileApp: App {
    @StateObject private var store = ConnectionStore()

    var body: some Scene {
        WindowGroup {
            ConnectionListView()
                .environmentObject(store)
        }
    }
}
