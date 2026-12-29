import SwiftUI

@main
struct FolioApp: App {
    var body: some Scene {
        // `Window` (not `WindowGroup`) means there is exactly one window.
        Window("Folio", id: "main") {
            Text("Folio")
                .frame(minWidth: 900, minHeight: 560)
        }
    }
}
