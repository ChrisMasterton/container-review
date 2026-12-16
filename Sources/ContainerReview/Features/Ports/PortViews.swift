import AppKit
import ContainerReviewCore
import SwiftUI

extension LsofListener {
    var addressText: String {
        "\(address):\(port)"
    }

    var pidText: String {
        "PID \(pid)"
    }

    var url: URL? { LocalHTTPURL.make(host: address, port: port) }
}

struct PortSidebar: View {
    @EnvironmentObject private var store: ContainerStore

    var body: some View {
        ListHeader(title: "Listening Ports", symbol: "network")

        if let error = store.socketPressureError {
            Label("Couldn't check TIME_WAIT sockets: \(error)", systemImage: "exclamationmark.triangle")
                .font(.caption)
                .foregroundStyle(.secondary)
                .padding(.horizontal, 14)
                .padding(.vertical, 8)
                .frame(maxWidth: .infinity, alignment: .leading)
        }

        List(selection: $store.selectedPortID) {
            ForEach(store.filteredPortListeners) { listener in
                PortRow(listener: listener)
                    .tag(listener.id)
            }
        }
        .listStyle(.sidebar)
        .overlay {
            switch store.portListState {
            case let .failure(error):
                ContentUnavailableView("Ports Unavailable", systemImage: "exclamationmark.triangle", description: Text(error))
            case .loading:
                ProgressView("Loading listeners…")
            case .empty, .noMatches:
                ContentUnavailableView(
                    store.portListeners.isEmpty ? "No Listening Ports" : "No Matches",
                    systemImage: "network",
                    description: Text(store.portListeners.isEmpty ? "No TCP listeners were reported by the OS." : "Try a different filter.")
                )
            case .content:
                EmptyView()
            }
        }
    }
}

struct PortRow: View {
    let listener: LsofListener

    var body: some View {
        HStack(alignment: .top, spacing: 10) {
            Circle()
                .fill(Color.blue)
                .frame(width: 9, height: 9)
                .padding(.top, 5)

            VStack(alignment: .leading, spacing: 5) {
                Text(String(listener.port))
                    .font(.body.weight(.semibold))
                    .lineLimit(1)

                Text("\(listener.command) \(listener.pidText)")
                    .font(.caption)
                    .foregroundStyle(.secondary)
                    .lineLimit(1)

                HStack(spacing: 10) {
                    Label(listener.addressText, systemImage: "network")
                    Label(listener.family, systemImage: "point.3.connected.trianglepath.dotted")
                }
                .font(.caption2)
                .foregroundStyle(.tertiary)
                .lineLimit(1)
            }
        }
        .padding(.vertical, 5)
    }
}

struct PortDetailView: View {
    @EnvironmentObject private var store: ContainerStore

    var body: some View {
        Group {
            if let listener = store.selectedPort {
                ScrollView {
                    VStack(alignment: .leading, spacing: 18) {
                        PortDetailHeader(listener: listener)
                        PortMetadataGrid(listener: listener)
                    }
                    .padding(24)
                    .frame(maxWidth: .infinity, alignment: .leading)
                }
            } else {
                ContentUnavailableView(
                    "Select a Port",
                    systemImage: "network",
                    description: Text("Choose a listening TCP port to inspect the owning process.")
                )
            }
        }
    }
}

struct PortDetailHeader: View {
    @EnvironmentObject private var store: ContainerStore
    let listener: LsofListener

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            HStack(alignment: .center, spacing: 12) {
                Image(systemName: "network")
                    .font(.title3)
                    .foregroundStyle(.blue)
                Text("Port \(String(listener.port))")
                    .font(.title2.weight(.semibold))
                    .lineLimit(1)

                StatusPill(text: listener.family)

                Spacer()
            }

            HStack(spacing: 10) {
                Button { copyText(String(listener.port)) } label: {
                    Label("Copy Port", systemImage: "doc.on.doc")
                }

                if let url = listener.url {
                    Link("Open as HTTP", destination: url)
                }
            }
            .controlSize(.regular)
        }
    }
}

struct PortMetadataGrid: View {
    let listener: LsofListener

    var body: some View {
        Grid(alignment: .leading, horizontalSpacing: 34, verticalSpacing: 8) {
            GridRow {
                MetadataColumn(items: [
                    ("Command", listener.command),
                    ("PID", String(listener.pid)),
                    ("User", listener.user),
                    ("File Descriptor", listener.fileDescriptor),
                    ("Endpoint", listener.endpoint)
                ])
                MetadataColumn(items: [
                    ("Address", listener.address),
                    ("Port", String(listener.port)),
                    ("Family", listener.family)
                ])
            }
        }
        .padding(.vertical, 4)
    }
}
