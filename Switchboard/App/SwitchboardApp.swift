import SwiftUI

@main
struct SwitchboardApp: App {
    @State private var matrix = MatrixService()

    var body: some Scene {
        WindowGroup {
            SpikeView()
                .environment(matrix)
                .task { await matrix.restoreSession() }
        }
    }
}
