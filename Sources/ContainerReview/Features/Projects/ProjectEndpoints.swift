import AppKit
import ContainerReviewCore
import SwiftUI

struct ProjectEndpointsSection: View {
    @EnvironmentObject private var store: ContainerStore
    let project: ComposeProjectSnapshot

    var body: some View {
        let primaryID = store.preferredEndpoint(for: project)?.id
        VStack(alignment: .leading, spacing: 10) {
            ProjectSectionHeading(title: "Endpoints", count: project.endpoints.count)

            if project.endpoints.isEmpty {
                EmptySectionText("No host ports are published by this project.")
            } else {
                VStack(spacing: 0) {
                    ForEach(project.endpoints) { endpoint in
                        if endpoint.id != project.endpoints.first?.id {
                            Divider()
                                .padding(.horizontal, 12)
                        }
                        ProjectEndpointRow(
                            project: project,
                            endpoint: endpoint,
                            isPrimary: primaryID == endpoint.id
                        )
                    }
                }
                .background(.quaternary.opacity(0.3))
                .clipShape(RoundedRectangle(cornerRadius: 9))
            }
        }
    }
}

struct ProjectEndpointRow: View {
    @EnvironmentObject private var store: ContainerStore
    let project: ComposeProjectSnapshot
    let endpoint: ComposeProjectEndpoint
    let isPrimary: Bool

    var body: some View {
        HStack(spacing: 12) {
            Image(systemName: "network")
                .foregroundStyle(.secondary)
                .frame(width: 18)
                .accessibilityHidden(true)

            VStack(alignment: .leading, spacing: 4) {
                Text(endpoint.serviceName)
                    .font(.callout.weight(.medium))
                Text(endpoint.mappingText)
                    .font(.system(.caption, design: .monospaced))
                    .foregroundStyle(.secondary)
                    .textSelection(.enabled)
            }
            .lineLimit(1)
            .truncationMode(.middle)
            .frame(maxWidth: .infinity, alignment: .leading)
            .help("\(endpoint.serviceName) · \(endpoint.mappingText)")

            if isPrimary {
                Label("Primary", systemImage: "checkmark.circle.fill")
                    .font(.caption.weight(.medium))
                    .foregroundStyle(.tint)
                    .fixedSize()
            } else {
                Button("Use for App") {
                    store.setPreferredProjectEndpoint(endpoint, for: project)
                }
                .disabled(endpoint.browserURL == nil)
                .fixedSize()
            }

            Button("Open as HTTP") {
                if let url = endpoint.browserURL { NSWorkspace.shared.open(url) }
            }
            .disabled(endpoint.browserURL == nil)
            .fixedSize()
        }
        .padding(12)
    }
}
