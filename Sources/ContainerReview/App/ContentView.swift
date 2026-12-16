import AppKit
import ContainerReviewCore
import SwiftUI

struct ContentView: View {
    @EnvironmentObject private var store: ContainerStore

    private var activeSearchText: Binding<String> {
        Binding(
            get: {
                switch store.mode {
                case .projects: store.projectQuery
                case .containers: store.query
                case .ports: store.portQuery
                }
            },
            set: {
                switch store.mode {
                case .projects:
                    store.projectQuery = $0
                case .containers:
                    store.query = $0
                case .ports:
                    store.portQuery = $0
                }
            }
        )
    }

    private var searchPrompt: String {
        switch store.mode {
        case .projects: "Filter projects"
        case .containers: "Filter containers"
        case .ports: "Filter ports"
        }
    }

    private var actionErrorPresented: Binding<Bool> {
        Binding(
            get: { store.actionError != nil },
            set: { if !$0 { store.dismissActionError() } }
        )
    }

    var body: some View {
        NavigationSplitView {
            VStack(spacing: 0) {
                if let warning = store.systemWarning {
                    SystemWarningBanner(warning: warning)
                }

                switch store.mode {
                case .projects:
                    ProjectSidebar()
                case .containers:
                    ContainerSidebar()
                case .ports:
                    PortSidebar()
                }

                Divider()
                StatusBar()
            }
            .frame(idealWidth: 300)
            .navigationSplitViewColumnWidth(min: 280, ideal: 300, max: 420)
        } detail: {
            switch store.mode {
            case .projects:
                ProjectDetailView()
            case .containers:
                DetailView()
            case .ports:
                PortDetailView()
            }
        }
        .frame(minWidth: 1000, minHeight: 620)
        .toolbar {
            ToolbarItem(placement: .navigation) {
                Picker("View", selection: $store.mode) {
                    ForEach(ReviewMode.allCases) { mode in
                        Text(mode.label).tag(mode)
                    }
                }
                .pickerStyle(.segmented)
                .frame(width: 285)
            }

            ToolbarItemGroup {
                Button {
                    Task { await store.refreshActive() }
                } label: {
                    Label("Refresh", systemImage: "arrow.clockwise")
                }
                .help("Refresh the current view (⌘R)")
            }
        }
        .searchable(
            text: activeSearchText,
            placement: .sidebar,
            prompt: Text(searchPrompt)
        )
        .alert("Action Failed", isPresented: actionErrorPresented) {
            Button("OK", role: .cancel) {
                store.dismissActionError()
            }
        } message: {
            Text(store.actionError ?? "")
        }
        .task(id: RefreshSource(mode: store.mode)) {
            await PollingLoop.run(every: .seconds(4)) { await store.refreshActive() }
        }
    }
}

struct StatusBar: View {
    @EnvironmentObject private var store: ContainerStore

    var body: some View {
        HStack(spacing: 8) {
            Text(store.statusText)
                .font(.caption)
                .foregroundStyle(.secondary)
                .lineLimit(1)
                .help(store.statusText)
            Spacer()
            if store.mode == .containers {
                Text(store.scope == .running ? "Running only" : "All containers")
                    .font(.caption2)
                    .foregroundStyle(.secondary)
            }
        }
        .padding(.horizontal, 12)
        .padding(.vertical, 8)
    }
}
