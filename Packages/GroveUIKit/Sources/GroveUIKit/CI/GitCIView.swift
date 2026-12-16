// CI/GitCIView.swift
// GroveUIKit
//
// The Actions tab: workflow runs on the left, the selected run's jobs, graph and logs on the right.

#if os(macOS)
import GroveKit
import SwiftUI

/// Data comes from the repository's `CIRepositoryProtocol` side. The view doesn't load or poll on its own: run
/// `viewModel.refresh()` when it appears and `viewModel.pollWhileVisible()` in its `.task` to keep it current.
public struct GitCIView: View {
    private let viewModel: CIViewModel
    private let host: GitCIHost
    private let presentsDispatch: Bool

    /// - Parameters:
    ///   - viewModel: Lists, filters, re-runs and cancels; notifications show when it has a `CIRunWatcher`.
    ///   - host: Saving artifacts, opening runs, log wrapping and the unavailable state, where the app does them its own way.
    ///   - presentsDispatch: Shows Run Workflow as a sheet on this view; false when the app presents it with
    ///     `gitCIDispatchSheet(_:)` higher up, e.g. so a menu can start a run from another tab.
    public init(viewModel: CIViewModel, host: GitCIHost = GitCIHost(), presentsDispatch: Bool = true) {
        self.viewModel = viewModel
        self.host = host
        self.presentsDispatch = presentsDispatch
    }

    public var body: some View {
        CIContent()
            .environment(viewModel)
            .environment(\.ciHost, host)
            .modifier(CIDispatchPresentation(viewModel: presentsDispatch ? viewModel : nil))
    }
}

private struct CIContent: View {
    @Environment(\.ciHost) private var host
    @Environment(CIViewModel.self) private var viewModel

    var body: some View {
        HStack(spacing: GitMetrics.Spacing.md) {
            CIRunListPanel()
                .frame(width: 360)
            if let failure = viewModel.loadFailure, viewModel.runs.isEmpty {
                CIUnavailable(failure: failure)
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
                    .gitPanel()
            } else {
                CIRunDetailView()
                    .environment(viewModel.detail)
            }
        }
        .modifier(CIOperationPresentation())
    }
}

/// One run on its own: its summary, job graph, jobs and the picked job's log, for an app that picks the
/// run itself (e.g. from a pull request's checks) with `viewModel.reveal(runID:)`. Like `GitCIView`, it
/// doesn't load or poll on its own: run `viewModel.pollWhileVisible()` in its `.task` to keep it current.
public struct GitCIRunView: View {
    private let viewModel: CIViewModel
    private let host: GitCIHost

    public init(viewModel: CIViewModel, host: GitCIHost = GitCIHost()) {
        self.viewModel = viewModel
        self.host = host
    }

    public var body: some View {
        Group {
            if let failure = viewModel.loadFailure, viewModel.selectedRun == nil {
                CIUnavailable(failure: failure)
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
                    .gitPanel()
            } else {
                CIRunDetailView()
                    .environment(viewModel.detail)
            }
        }
        .modifier(CIOperationPresentation())
        .environment(viewModel)
        .environment(\.ciHost, host)
    }
}

/// Runs that can't be read: the host's view when it has one, else the kit's.
private struct CIUnavailable: View {
    @Environment(\.ciHost) private var host
    @Environment(CIViewModel.self) private var viewModel
    let failure: HostLoadFailure

    var body: some View {
        let retry = { Task { await viewModel.refresh() } }
        if let custom = host.unavailable {
            custom(failure, viewModel.isLoading) { _ = retry() }
        } else {
            CIUnavailableView(failure: failure, isLoading: viewModel.isLoading) { _ = retry() }
        }
    }
}

/// Re-run and cancel confirmations, the workflow file sheet and failed actions, for the tab and a run alone.
private struct CIOperationPresentation: ViewModifier {
    @Environment(\.gitStyle) private var style
    @Environment(\.gitHost) private var uiHost
    @Environment(CIViewModel.self) private var viewModel

    func body(content: Content) -> some View {
        content
            .confirmationDialog(dialogTitle, isPresented: Binding(get: { viewModel.pendingOperation != nil },
                                                                  set: { if !$0 { viewModel.cancelPendingOperation() } }),
                                titleVisibility: .visible, presenting: viewModel.pendingOperation) { pending in
                Button(confirmTitle(pending.operation), role: pending.operation == .cancel ? .destructive : nil) {
                    Task { await viewModel.confirm(pending) }
                }
                Button(pending.operation == .cancel ? "Keep Running" : "Cancel", role: .cancel) { viewModel.cancelPendingOperation() }
            } message: { pending in
                Text(message(pending))
            }
            .sheet(item: Binding(get: { viewModel.detail.workflowFile }, set: { if $0 == nil { viewModel.detail.hideWorkflowFile() } })) { file in
                CIWorkflowFileSheet(file: file, onRetry: { retryWorkflowFile(file) }, onClose: { viewModel.detail.hideWorkflowFile() })
                    .gitUIStyle(style)
                    .gitUIHost(uiHost)
            }
            .alert("Action Failed", isPresented: Binding(get: { viewModel.actionError != nil },
                                                        set: { if !$0 { viewModel.clearActionError() } })) {
                Button("OK") { viewModel.clearActionError() }
            } message: {
                Text(viewModel.actionError ?? "")
            }
    }

    private func retryWorkflowFile(_ file: CIWorkflowFile) {
        Task { await viewModel.detail.showWorkflowFile(path: file.path, ref: file.ref) }
    }

    private var dialogTitle: String {
        guard let pending = viewModel.pendingOperation else { return "" }
        let name = "\(pending.run.workflowName) #\(pending.run.number)"
        return pending.operation == .cancel ? "Cancel \(name)?" : "Re-run \(name)?"
    }

    private func confirmTitle(_ operation: CIViewModel.Operation) -> String {
        switch operation {
        case .rerun: "Re-run All Jobs"
        case .rerunFailed: "Re-run Failed Jobs"
        case .cancel: "Cancel Run"
        }
    }

    private func message(_ pending: CIViewModel.PendingOperation) -> String {
        let target = pending.run.branch.map { "\($0) at \(pending.run.shortSHA)" } ?? pending.run.shortSHA
        switch pending.operation {
        case .rerun: return "Runs every job again on \(target), as attempt \(pending.run.attempt + 1)."
        case .rerunFailed: return "Runs the failed jobs, and the jobs that depend on them, again on \(target)."
        case .cancel: return "Stops the run on \(viewModel.serviceName). Jobs that already finished keep their results."
        }
    }
}

// MARK: - List Panel

private struct CIRunListPanel: View {
    @Environment(\.gitHost) private var uiHost
    @Environment(\.ciHost) private var host
    @Environment(\.openURL) private var openURL
    @Environment(CIViewModel.self) private var viewModel

    var body: some View {
        VStack(spacing: 0) {
            GitPanelHeader(title: "Workflow Runs", detail: "\(viewModel.runs.count)\(viewModel.hasMoreRuns ? "+" : "")") {
                if viewModel.isLoading || viewModel.isLoadingMore { ProgressView().controlSize(.small) }
                Button { viewModel.beginDispatch() } label: { Image(systemName: "play") }
                    .buttonStyle(.borderless)
                    .help("Run Workflow")
                    .disabled(isUnavailable)
                Button { Task { await viewModel.refresh() } } label: { Image(systemName: "arrow.clockwise") }
                    .buttonStyle(.borderless)
                    .help("Reload from \(viewModel.serviceName)")
            }
            CIRunFilterBar()
                .padding([.horizontal, .top], GitMetrics.Spacing.sm)
                .disabled(isUnavailable)
            content
        }
        .frame(maxHeight: .infinity, alignment: .top)
        .gitPanel()
    }

    private var isUnavailable: Bool { viewModel.loadFailure != nil && viewModel.runs.isEmpty }

    @ViewBuilder
    private var content: some View {
        if !viewModel.hasLoaded {
            ProgressView().controlSize(.small).frame(maxWidth: .infinity, maxHeight: .infinity)
        } else if isUnavailable {
            GitEmptyState(systemImage: "exclamationmark.triangle", title: "Not Available")
        } else if viewModel.runs.isEmpty {
            if viewModel.query.isEmpty {
                GitEmptyState(systemImage: "play.circle", title: "No Workflow Runs",
                              subtitle: "This repository has no workflow runs on \(viewModel.serviceName).")
            } else {
                GitEmptyState(systemImage: "line.3.horizontal.decrease.circle", title: "No Matching Runs",
                              actionTitle: "Clear Filters") { Task { await viewModel.clearFilters() } }
            }
        } else {
            GitSelectableList(items: viewModel.runs, selection: viewModel.selectedRunID, onSelect: { run in Task { await viewModel.select(run) } }) { run in
                GitCIRunRow(run: run, isWatched: viewModel.isWatching(run))
                    .onAppear {
                        // The last row coming into view reads the next page.
                        if run.id == viewModel.runs.last?.id { Task { await viewModel.loadMore() } }
                    }
                    .contextMenu {
                        Button("Open on \(viewModel.serviceName)", systemImage: "safari") { CIOpenRunAction(host: host, openURL: openURL)(run) }
                        if !run.workflowPath.isEmpty {
                            Button("View Workflow File", systemImage: "doc.text") {
                                CIOpenWorkflowFileAction(host: host, detail: viewModel.detail)(run)
                            }
                        }
                        CIRunActions(run: run)
                        Divider()
                        Button("Copy SHA", systemImage: "doc.on.doc") { uiHost.copy(run.headSHA) }
                        if let branch = run.branch {
                            Button("Copy Branch Name", systemImage: "doc.on.doc") { uiHost.copy(branch) }
                        }
                    }
            }
        }
    }
}

// MARK: - Dispatch

private struct CIDispatchPresentation: ViewModifier {
    let viewModel: CIViewModel?

    @ViewBuilder
    func body(content: Content) -> some View {
        if let viewModel { content.gitCIDispatchSheet(viewModel) } else { content }
    }
}

private struct CIDispatchSheet: ViewModifier {
    @Environment(\.gitStyle) private var style
    @Environment(\.gitHost) private var host
    let viewModel: CIViewModel

    func body(content: Content) -> some View {
        content.sheet(item: Binding(get: { viewModel.dispatch }, set: { if $0 == nil { viewModel.cancelDispatch() } })) { dispatch in
            // A sheet is its own window: the style is handed over again.
            GitDispatchWorkflowSheet(viewModel: dispatch) { viewModel.cancelDispatch() }
                .gitUIStyle(style)
                .gitUIHost(host)
        }
    }
}

extension View {
    /// Shows the view model's Run Workflow sheet on this view's window, e.g. when it's started from a menu.
    public func gitCIDispatchSheet(_ viewModel: CIViewModel) -> some View {
        modifier(CIDispatchSheet(viewModel: viewModel))
    }
}

/// Notifications go nowhere; for previews.
final class PreviewCINotifier: CIRunNotifying {
    func requestAuthorization() async {}
    func notify(_ run: CIRun, repositoryPath: String) {}
}

#Preview {
    let vm = CIViewModel(repository: MockGitRepository(), watcher: CIRunWatcher(notifier: PreviewCINotifier()))
    return GitCIView(viewModel: vm)
        .frame(width: 1000, height: 620)
        .padding()
        .background(GitUIStyle.system.background)
        .task { await vm.refresh() }
}
#endif
