import AppKit
import ContainerReviewCore
import SwiftUI

struct ContainerSidebar: View {
    @EnvironmentObject private var store: ContainerStore

    var body: some View {
        ListHeader(title: "Containers", symbol: "shippingbox")

        HStack(spacing: 10) {
            Picker("Scope", selection: $store.scope) {
                ForEach(ContainerScope.allCases) { scope in
                    Text(scope.label).tag(scope)
                }
            }
            .pickerStyle(.segmented)
            .labelsHidden()

            Picker("Sort", selection: $store.sortOrder) {
                ForEach(ContainerSortOrder.allCases) { order in
                    Text(order.label).tag(order)
                }
            }
            .pickerStyle(.menu)
            .labelsHidden()
            .fixedSize()
            .help("Sort containers by \(store.sortOrder.label.lowercased())")
        }
        .padding(.horizontal, 14)
        .padding(.bottom, 10)
        .background(.bar)

        List(selection: $store.selectedContainerID) {
            ForEach(store.filteredContainers) { container in
                ContainerRow(container: container)
                    .tag(container.id)
            }
        }
        .listStyle(.sidebar)
        .overlay {
            switch store.containerListState {
            case let .failure(error):
                ContentUnavailableView("Docker Unavailable", systemImage: "exclamationmark.triangle", description: Text(error))
            case .loading:
                ProgressView("Loading containers…")
            case .empty, .noMatches:
                ContentUnavailableView {
                    Label(store.emptyListTitle, systemImage: "shippingbox")
                } description: {
                    Text(store.emptyListDescription)
                } actions: {
                    if store.canShowHiddenContainers {
                        Button("Show All Containers") {
                            store.scope = .all
                        }
                    }
                }
            case .content:
                EmptyView()
            }
        }
    }
}

struct ContainerRow: View {
    let container: ContainerSummary

    var body: some View {
        HStack(alignment: .top, spacing: 10) {
            StatusDot(state: container.state, status: container.status, size: 9)
                .padding(.top, 5)

            VStack(alignment: .leading, spacing: 5) {
                HStack(spacing: 8) {
                    Text(container.displayName)
                        .font(.body.weight(.semibold))
                        .lineLimit(1)
                    Text(container.projectServiceText)
                        .font(.caption)
                        .foregroundStyle(.secondary)
                        .lineLimit(1)
                }

                Text(container.image)
                    .font(.caption)
                    .foregroundStyle(.secondary)
                    .lineLimit(1)

                HStack(spacing: 10) {
                    Label(container.createdAgeText, systemImage: "calendar")
                    Label(container.portSummary, systemImage: "network")
                }
                .font(.caption2)
                .foregroundStyle(.tertiary)
                .lineLimit(1)
            }
        }
        .padding(.vertical, 5)
    }
}

struct DetailView: View {
    @EnvironmentObject private var store: ContainerStore

    var body: some View {
        if let container = store.selectedContainer {
            ContainerInspectionView(container: container)
                .id(container.id)
        } else {
            ContentUnavailableView(
                "Select a Container", systemImage: "shippingbox",
                description: Text("Choose a Docker container to inspect metadata and logs.")
            )
        }
    }
}

struct ContainerInspectionView: View {
    let container: ContainerSummary
    @StateObject private var inspection: ContainerInspection

    init(container: ContainerSummary) {
        self.container = container
        _inspection = StateObject(wrappedValue: ContainerInspection(id: container.id))
    }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 18) {
                DetailHeader(container: container, inspection: inspection)
                if inspection.isLoadingDetail && inspection.detail == nil {
                    ProgressView("Loading container details…")
                        .frame(maxWidth: .infinity, minHeight: 160)
                } else if let detail = inspection.detail {
                    MetadataGrid(detail: detail)
                    ResourceSections(detail: detail)
                } else if let error = inspection.detailError {
                    ContentUnavailableView("Details Unavailable", systemImage: "exclamationmark.triangle", description: Text(error))
                }
                LogsSection(inspection: inspection, containerState: container.state)
            }
            .padding(24)
            .frame(maxWidth: .infinity, alignment: .leading)
        }
        .task(id: container.state) {
            await inspection.refreshDetails()
        }
    }
}

struct DetailHeader: View {
    @EnvironmentObject private var store: ContainerStore
    let container: ContainerSummary
    @ObservedObject var inspection: ContainerInspection

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            HStack(spacing: 12) {
                StatusDot(state: container.state, status: container.status, size: 12)
                Text(container.displayName)
                    .font(.title2.weight(.semibold))
                    .lineLimit(1)
                    .truncationMode(.middle)
                Spacer()
            }
            StatusPill(text: container.status)

            HStack(spacing: 10) {
                Button("Copy ID") { copyText(container.id) }
                Menu("Open as HTTP") {
                    ForEach(inspection.detail?.ports.filter { $0.url != nil } ?? []) { port in
                        if let url = port.url { Link(url.absoluteString, destination: url) }
                    }
                }
                .disabled(inspection.detail?.ports.contains { $0.url != nil } != true)
                OpenShellButton(path: inspection.detail?.workingDirectory)
                    .labelStyle(.titleOnly)
            }
            HStack(spacing: 10) {
                Button("Refresh Details") { Task { await inspection.refreshDetails() } }
                    .disabled(inspection.isLoadingDetail)
                Button("Stop Container", role: .destructive) { Task { await store.stop(container) } }
                    .disabled(store.isStopping || !container.isRunning)
            }
        }
    }
}

struct MetadataGrid: View {
    let detail: ContainerDetail

    var body: some View {
        Grid(alignment: .leading, horizontalSpacing: 34, verticalSpacing: 8) {
            GridRow {
                MetadataColumn(items: [
                    ("Image", detail.image),
                    ("Image ID", String(detail.imageID.prefix(24))),
                    ("Container ID", detail.shortID),
                    ("Command", detail.command),
                    ("Created", formatDockerDate(detail.created))
                ])
                MetadataColumn(items: [
                    ("Compose Project", detail.composeProject ?? "-"),
                    ("Compose Service", detail.composeService ?? "-"),
                    ("Working Directory", detail.workingDirectory ?? "-"),
                    ("Restart Policy", detail.restartPolicy),
                    ("Started", formatDockerDate(detail.startedAt ?? "-"))
                ])
            }
        }
        .padding(.vertical, 4)
    }
}

struct MetadataColumn: View {
    let items: [(String, String)]

    var body: some View {
        Grid(alignment: .leading, horizontalSpacing: 14, verticalSpacing: 8) {
            ForEach(items, id: \.0) { label, value in
                GridRow {
                    Text(label)
                        .font(.callout.weight(.medium))
                        .foregroundStyle(.secondary)
                    Text(value.isEmpty ? "-" : value)
                        .font(.callout)
                        .textSelection(.enabled)
                        .lineLimit(1)
                        .truncationMode(.middle)
                }
            }
        }
    }
}

private func formatDockerDate(_ value: String) -> String {
    guard !value.isEmpty, value != "-" else { return "-" }
    let formatter = ISO8601DateFormatter()
    formatter.formatOptions = [.withInternetDateTime, .withFractionalSeconds]
    if let date = formatter.date(from: value) {
        return date.formatted(date: .abbreviated, time: .shortened)
    }
    formatter.formatOptions = [.withInternetDateTime]
    if let date = formatter.date(from: value) {
        return date.formatted(date: .abbreviated, time: .shortened)
    }
    return value
}
