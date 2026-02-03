import SwiftUI

@main
struct DashCamApp: App {
    @StateObject private var viewModel = DashCamViewModel()

    var body: some Scene {
        WindowGroup {
            ContentView()
                .environmentObject(viewModel)
                .preferredColorScheme(.dark)
        }
    }
}
