import SwiftUI

struct OpenShellButton: View {
    @EnvironmentObject private var store: ContainerStore
    @State private var launch: ShellLaunchState = .idle
    let path: String?

    var body: some View {
        let directory = ShellLauncher.directory(for: path)
        Button {
            guard let target = launch.request(directory: ShellLauncher.directory(for: path)) else { return }
            Task {
                defer { launch.finish() }
                do { try await ShellLauncher.open(target) }
                catch { store.reportActionError(error) }
            }
        } label: {
            Label("Open Shell", systemImage: "terminal")
        }
        .disabled(!launch.canOpen(directory))
        .help(directory?.path ?? "No available host working directory")
    }
}
