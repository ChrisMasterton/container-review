import AppKit
import ContainerReviewCore
import SwiftUI

struct ProjectSidebar: View {
    @EnvironmentObject private var store: ContainerStore

    var body: some View {
        ListHeader(title: "Projects", symbol: "square.grid.2x2")

        List(selection: $store.selectedProjectID) {
            ForEach(store.filteredProjects) { project in
                ProjectRow(project: project)
                    .tag(project.id)

            }
        }
        .listStyle(.sidebar)
        .overlay {
            switch store.projectListState {
            case let .failure(error):
                ContentUnavailableView("Docker Unavailable", systemImage: "exclamationmark.triangle", description: Text(error))
            case .loading:
                ProgressView("Loading projects…")
            case .empty, .noMatches:
                ContentUnavailableView(
                    store.projects.isEmpty ? "No Docker Projects" : "No Matches",
                    systemImage: "square.grid.2x2",
                    description: Text(store.projects.isEmpty
                        ? "Docker did not report any Compose projects or standalone containers."
                        : "Try a different filter.")
                )
            case .content:
                EmptyView()
            }
        }
    }
}

struct ProjectRow: View {
    let project: ComposeProjectSnapshot

    var body: some View {
        HStack(alignment: .top, spacing: 10) {
            StatusDot(state: project.aggregateState, status: project.aggregateStatus, size: 9)
                .padding(.top, 5)

            VStack(alignment: .leading, spacing: 5) {
                HStack(spacing: 8) {
                    Text(project.name)
                        .font(.body.weight(.semibold))
                        .lineLimit(1)
                    if project.isStandalone {
                        Text("Unlabeled")
                            .font(.caption)
                            .foregroundStyle(.secondary)
                    }
                }

                Text(project.serviceSummary)
                    .font(.caption)
                    .foregroundStyle(.secondary)
                    .lineLimit(1)

                HStack(spacing: 10) {
                    Label(project.runningSummary, systemImage: "shippingbox")
                    Label("\(project.endpoints.count) endpoint\(project.endpoints.count == 1 ? "" : "s")", systemImage: "network")
                }
                .font(.caption2)
                .foregroundStyle(.secondary)
                .lineLimit(1)
            }
        }
        .padding(.vertical, 5)
    }
}

struct ProjectDetailView: View {
    @EnvironmentObject private var store: ContainerStore

    var body: some View {
        Group {
            if let project = store.selectedProject {
                ScrollView {
                    VStack(alignment: .leading, spacing: 22) {
                        VStack(alignment: .leading, spacing: 16) {
                            ProjectDetailHeader(project: project)
                            ProjectOverview(project: project)
                        }

                        Divider()

                        VStack(alignment: .leading, spacing: 10) {
                            ProjectSectionHeading(title: "Services", count: project.containerCount)
                            ForEach(project.containers, id: \.containerID) { container in
                                ProjectServiceCard(project: project, container: container)
                            }
                        }

                        ProjectEndpointsSection(project: project)
                    }
                    .padding(24)
                    .frame(maxWidth: .infinity, alignment: .leading)
                }
            } else {
                ContentUnavailableView(
                    "Select a Project",
                    systemImage: "square.grid.2x2",
                    description: Text("Choose a Compose project to review its services, endpoints, workspace, and recent logs.")
                )
            }
        }
    }
}

struct ProjectDetailHeader: View {
    @EnvironmentObject private var store: ContainerStore
    let project: ComposeProjectSnapshot
    var body: some View {
        VStack(alignment: .leading, spacing: 18) {
            VStack(alignment: .leading, spacing: 8) {
                HStack(spacing: 10) {
                    Text(project.name)
                        .font(.title.weight(.semibold))
                        .lineLimit(1)
                        .truncationMode(.middle)
                        .help(project.name)
                    Spacer(minLength: 12)
                    Label {
                        Text(project.aggregateStatus)
                            .font(.callout.weight(.medium))
                    } icon: {
                        StatusDot(state: project.aggregateState, status: project.aggregateStatus, size: 8)
                            .accessibilityHidden(true)
                    }
                    .fixedSize()
                }

                if let directory = project.workingDirectory {
                    Label(directory, systemImage: "folder")
                        .font(.callout)
                        .foregroundStyle(.secondary)
                        .lineLimit(1)
                        .truncationMode(.middle)
                        .textSelection(.enabled)
                        .help(directory)
                }
            }

            ViewThatFits(in: .horizontal) {
                HStack(spacing: 10) { actions }
                VStack(alignment: .leading, spacing: 10) { actions }
            }
            .controlSize(.regular)
        }
    }

    @ViewBuilder
    private var actions: some View {
        Button {
            if let url = store.preferredEndpoint(for: project)?.browserURL { NSWorkspace.shared.open(url) }
        } label: {
            Label("Open App", systemImage: "arrow.up.forward.square")
        }
        .buttonStyle(.borderedProminent)
        .tint(store.preferredEndpoint(for: project) == nil ? Color.secondary : Color.accentColor)
        .disabled(store.preferredEndpoint(for: project) == nil)
        .help(openAppHelp)

        ProjectEndpointPicker(project: project)

        OpenShellButton(path: project.workingDirectory)
    }

    private var openAppHelp: String {
        switch store.endpointResolution(for: project) {
        case let .resolved(endpoint, _):
            return "Open \(endpoint.browserURL?.absoluteString ?? endpoint.mappingText)."
        case .unavailable:
            return "This project does not publish a TCP endpoint to open as HTTP."
        case .needsChoice:
            return "Choose the project's app endpoint first."
        }
    }
}

struct ProjectEndpointPicker: View {
    @EnvironmentObject private var store: ContainerStore
    let project: ComposeProjectSnapshot

    private var appEndpoints: [ComposeProjectEndpoint] {
        project.endpoints.filter { $0.browserURL != nil }
    }

    var body: some View {
        let preferredID = store.preferredEndpoint(for: project)?.id
        let choices = appEndpoints
        Menu {
            if choices.isEmpty {
                Text("No published TCP endpoints")
            } else {
                ForEach(choices) { endpoint in
                    Button {
                        store.setPreferredProjectEndpoint(endpoint, for: project)
                    } label: {
                        Label(
                            "\(endpoint.serviceName) · \(endpoint.mappingText)",
                            systemImage: preferredID == endpoint.id ? "checkmark" : "network"
                        )
                    }
                }
            }
        } label: {
            Label(endpointLabel, systemImage: "network")
        }
        .disabled(choices.isEmpty)
    }

    private var endpointLabel: String {
        guard let endpoint = store.preferredEndpoint(for: project) else { return "Choose App Endpoint" }
        return "App :\(endpoint.hostPort)"
    }
}

struct ProjectOverview: View {
    let project: ComposeProjectSnapshot

    var body: some View {
        HStack(spacing: 16) {
            Label("\(project.runningCount) of \(project.containerCount) running", systemImage: "shippingbox")

            if project.healthyCount > 0 {
                Label("\(project.healthyCount) healthy", systemImage: "checkmark.circle")
            }

            if project.unhealthyCount > 0 {
                Label("\(project.unhealthyCount) unhealthy", systemImage: "exclamationmark.circle")
                    .foregroundStyle(.red)
            }
        }
        .font(.callout)
        .foregroundStyle(.secondary)
    }
}

extension ComposeProjectSnapshot {
    var aggregateState: String {
        runtimeState.rawValue
    }

    var aggregateStatus: String {
        statusState.rawValue
    }

    var runningSummary: String {
        "\(runningCount)/\(containerCount) running"
    }

    var serviceSummary: String {
        let names = containers.map(\.displayName)
        guard names.count > 3 else { return names.joined(separator: " · ") }
        return names.prefix(3).joined(separator: " · ") + " +\(names.count - 3)"
    }
}
