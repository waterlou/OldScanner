import SwiftUI

@main
struct OldScannerApp: App {
    var body: some Scene {
        Window("OldScanner", id: "main") {
            ContentView()
        }
        .windowResizability(.contentSize)
        .defaultSize(width: 900, height: 650)
    }
}
