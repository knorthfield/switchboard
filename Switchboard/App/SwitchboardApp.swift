import SwiftUI

@main
struct SwitchboardApp: App {
    @State private var matrix: MatrixService
    @State private var call: CallService

    init() {
        let matrix = MatrixService()
        self.matrix = matrix
        call = CallService(matrix: matrix)
    }

    var body: some Scene {
        WindowGroup {
            SpikeView()
                .environment(matrix)
                .environment(call)
                .task { await matrix.restoreSession() }
        }
    }
}
