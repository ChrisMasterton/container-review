import AppKit
import ContainerReviewCore
import SwiftUI

struct ProjectServiceCard: View {
    let project: ComposeProjectSnapshot
    let container: ProjectContainerSnapshot
    @State private var isExpanded = false
    @StateObject private var inspection: ContainerInspection

    init(project: ComposeProjectSnapshot, container: ProjectContainerSnapshot) {
        self.project = project
        self.container = container
        _inspection = StateObject(wrappedValue: ContainerInspection(id: container.containerID, tailLines: 100))
    }

    private var endpoints: [ComposeProjectEndpoint] {
        project.endpointsByContainer[container.containerID] ?? []
    }

    var body: some View {
        DisclosureGroup(isExpanded: $isExpanded) {
            VStack(alignment: .leading, spacing: 10) {
                HStack {
                    Text("Last 100 log lines")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                    Spacer()
                    Button("Refresh") {
                        Task { await inspection.refreshLogs() }
                    }
                    .disabled(inspection.isLoadingLogs)
                }

                if inspection.isLoadingLogs && inspection.logs.isEmpty {
                    ProgressView("Loading logs...")
                        .frame(maxWidth: .infinity, minHeight: 90)
                } else {
                    ScrollView([.vertical, .horizontal]) {
                        Text(inspection.logsError ?? (inspection.logs.isEmpty ? "No log output returned." : inspection.logs))
                            .foregroundStyle(Color(nsColor: NSColor(calibratedWhite: 0.84, alpha: 1)))
                            .font(.system(size: 11, design: .monospaced))
                            .textSelection(.enabled)
                            .frame(maxWidth: .infinity, alignment: .leading)
                            .padding(10)
                    }
                    .frame(minHeight: 100, maxHeight: 220)
                    .background(Color(nsColor: NSColor(calibratedWhite: 0.055, alpha: 1)))
                    .clipShape(RoundedRectangle(cornerRadius: 7))
                }
            }
            .padding(.top, 10)
        } label: {
            HStack(spacing: 10) {
                StatusDot(state: container.state, status: container.status, size: 9)
                VStack(alignment: .leading, spacing: 4) {
                    Text(container.displayName)
                        .font(.body.weight(.semibold))
                    if container.containerName != container.displayName {
                        Text(container.containerName)
                            .font(.caption)
                            .foregroundStyle(.secondary)
                    }
                }
                .lineLimit(1)
                .truncationMode(.middle)
                .frame(maxWidth: .infinity, alignment: .leading)
                .help(container.containerName)

                if !endpoints.isEmpty {
                    Text(endpoints.map { ":\($0.hostPort)" }.joined(separator: ", "))
                        .font(.caption.monospacedDigit())
                        .foregroundStyle(.secondary)
                        .lineLimit(1)
                }
                StatusPill(
                    text: container.status.isEmpty ? container.state.capitalized : container.status
                )
                .lineLimit(1)
                .help(container.status.isEmpty ? container.state.capitalized : container.status)
            }
        }
        .padding(12)
        .background(.quaternary.opacity(0.35))
        .clipShape(RoundedRectangle(cornerRadius: 9))
        .task(id: isExpanded) {
            if isExpanded { await inspection.refreshLogs() }
        }
    }
}
