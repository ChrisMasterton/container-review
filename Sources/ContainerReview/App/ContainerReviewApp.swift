import AppKit
import ContainerReviewCore
import SwiftUI

struct MenuBarContent: View {
    @Environment(\.openWindow) private var openWindow

    var body: some View {
        Button("Open Container Review") {
            openWindow(id: "main")
            NSApp.activate(ignoringOtherApps: true)
        }
        Divider()
        Button("Quit") { NSApp.terminate(nil) }
    }
}

@main
struct ContainerReviewApp: App {
    @StateObject private var store = ContainerStore()

    var body: some Scene {
        Window("Container Review", id: "main") {
            ContentView().environmentObject(store)
        }
        .commands {
            CommandGroup(after: .newItem) {
                Button("Refresh") { Task { await store.refreshActive() } }
                    .keyboardShortcut("r", modifiers: [.command])
            }
        }
        MenuBarExtra("Container Review", systemImage: "shippingbox") {
            MenuBarContent()
        }
    }
}
