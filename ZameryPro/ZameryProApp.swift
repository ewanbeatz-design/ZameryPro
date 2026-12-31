import SwiftUI

@main
struct ZameryProApp: App {
    @StateObject private var store = ProjectStore()
    var body: some Scene {
        WindowGroup {
            ContentView()
                .environmentObject(store)
                .preferredColorScheme(.light)
        }
    }
}