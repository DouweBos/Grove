// ViewModels/CI/CIViewModel.swift
// GroveKit

import Foundation
import Observation

/// The Actions tab: workflow runs of the repository's hosting service, filtered by workflow, branch and status.
@MainActor
@Observable
public final class CIViewModel {

    public enum Operation: String { case rerun, rerunFailed, cancel }

    public struct PendingOperation: Identifiable {
        public let operation: Operation
        public let run: CIRun
        public var id: String { "\(operation.rawValue)-\(run.id)" }
    }

    // MARK: - List State

    public private(set) var runs: [CIRun] = []
    public private(set) var workflows: [CIWorkflow] = []
    public private(set) var query = CIRunQuery()
    public private(set) var isLoading = false
    /// The host has runs past the ones listed, read page by page as the list scrolls to its end.
    public private(set) var hasMoreRuns = false
    public private(set) var isLoadingMore = false
    public private(set) var hasLoaded = false
    public private(set) var loadFailure: HostLoadFailure?
    /// The service the repository's remote points at, for labels like "Open on GitHub".
    public private(set) var service: HostingServiceKind?
    public private(set) var selectedRunID: Int?
    /// Why the selected run is selected; nil while nothing is.
    public private(set) var runSelectionSource: CISelectionSource?
    /// Each change of the selected run and why; a user's pick reports even when it picks the selected run.
    @ObservationIgnored public var onSelectRun: ((_ run: CIRun, _ source: CISelectionSource) -> Void)?
    public private(set) var actionError: String?
    public private(set) var pendingOperation: PendingOperation?
    public private(set) var isPerforming = false
    /// The open "Run Workflow" sheet.
    public private(set) var dispatch: DispatchWorkflowViewModel?
    /// Set by the app: brings the Actions tab up, e.g. after running a workflow from the menu.
    @ObservationIgnored public var onShowCI: (() -> Void)?
    /// Whether Run Workflow starts with "Notify me" on; the app restores it and keeps it through `onNotifyOnDispatchChange`.
    @ObservationIgnored public var notifiesOnDispatch = false
    @ObservationIgnored public var onNotifyOnDispatchChange: ((Bool) -> Void)?
    /// A workflow just started by hand, and the runs known then; its run is selected once the host lists it.
    @ObservationIgnored private var awaitedDispatch: (workflowID: Int, known: Set<Int>)?

    /// Bumped by every list read, so an answer to an outdated filter is dropped.
    @ObservationIgnored private var loadGeneration = 0
    @ObservationIgnored private var pagesLoaded = 1
    /// When the list first showed a queued or running run; nil while everything is finished.
    @ObservationIgnored private(set) var activeSince: Date?
    @ObservationIgnored private(set) var consecutiveFailures = 0
    /// After starting something on the host, polls stay fast until then even if no run shows as active yet.
    @ObservationIgnored private var expectsActivityUntil: Date?
    /// The poll loop's current wait, cancelled to poll at once.
    @ObservationIgnored var pollWait: Task<Void, Error>?
    @ObservationIgnored var isWakingPoll = false

    public let repository: any GitRepositoryProtocol
    public let refs: RepositoryRefs
    /// Jobs of the selected run.
    public let detail: CIRunDetailViewModel
    /// Announces watched runs when they finish; nil offers no notifications.
    public let watcher: CIRunWatcher?

    public init(repository: any GitRepositoryProtocol, refs: RepositoryRefs? = nil, watcher: CIRunWatcher? = nil) {
        self.repository = repository
        self.refs = refs ?? RepositoryRefs(repository: repository)
        self.watcher = watcher
        detail = CIRunDetailViewModel(repository: repository)
    }

    // MARK: - Derived

    public var selectedRun: CIRun? { runs.first { $0.id == selectedRunID } }

    /// "GitHub", …; generic until the remote has been read.
    public var serviceName: String { service?.displayName ?? "the Host" }

    /// Local branches, plus the filtered one when it only exists on the remote.
    public var branchCandidates: [String] {
        let names = refs.localBranches.map(\.name)
        let all = query.branch.map { names.contains($0) ? names : names + [$0] } ?? names
        return all.sorted { $0.localizedStandardCompare($1) == .orderedAscending }
    }

    // MARK: - Loading

    /// Reads workflows and runs; the list on screen stays until the new one lands.
    public func refresh() async {
        service = await repository.hostingService()
        async let loadedWorkflows = try? repository.ciWorkflows()
        await loadRuns()
        if let loadedWorkflows = await loadedWorkflows, loadedWorkflows != workflows { workflows = loadedWorkflows }
    }

    /// `quietly` leaves the header spinner alone, for polls.
    private func loadRuns(quietly: Bool = false) async {
        loadGeneration += 1
        let generation = loadGeneration
        if !quietly { isLoading = true }
        defer { if generation == loadGeneration { isLoading = false; hasLoaded = true } }
        do {
            let loaded = try await repository.ciRuns(query)
            guard generation == loadGeneration else { return }
            pagesLoaded = 1
            hasMoreRuns = loaded.count >= query.limit
            await apply(loaded)
        } catch {
            guard generation == loadGeneration else { return }
            fail(error)
        }
    }

    /// Adds the next page of runs under the ones listed.
    public func loadMore() async {
        guard hasMoreRuns, !isLoadingMore, !isLoading, hasLoaded else { return }
        let generation = loadGeneration
        isLoadingMore = true
        defer { isLoadingMore = false }
        do {
            let page = try await repository.ciRuns(query.page(pagesLoaded + 1))
            // A filter change or reload while this was read makes it a page of something else.
            guard generation == loadGeneration else { return }
            pagesLoaded += 1
            hasMoreRuns = page.count >= query.limit
            let listed = Set(runs.map(\.id))
            await apply(runs + page.filter { !listed.contains($0.id) })
        } catch {
            guard generation == loadGeneration else { return }
            actionError = "Couldn\u{2019}t load more runs: \(error.localizedDescription)"
        }
    }

    /// Lists a run read on its own, e.g. one older than the pages loaded.
    public func insert(_ run: CIRun) async {
        await apply(Self.merge([run], into: runs, query: query))
    }

    private func apply(_ loaded: [CIRun]) async {
        // A run that just finished changes its branch's status in the sidebar.
        let finished = loaded.contains { run in !run.status.isActive && runs.contains { $0.id == run.id && $0.status.isActive } }
        if finished { refs.refreshCIStatuses(force: true) }
        watcher?.observe(loaded, in: repositoryPath)
        if loaded != runs { runs = loaded }
        loadFailure = nil
        consecutiveFailures = 0
        if !runs.contains(where: \.status.isActive) {
            if expectsActivityUntil.map({ $0 < Date() }) ?? true { activeSince = nil }
        } else if activeSince == nil {
            activeSince = Date()
        }
        if let awaited = awaitedDispatch,
           let started = runs.first(where: { $0.workflowID == awaited.workflowID && $0.event == "workflow_dispatch" && !awaited.known.contains($0.id) }) {
            setSelectedRun(started.id, .dispatched)
            awaitedDispatch = nil
        }
        if selectedRun == nil { setSelectedRun(runs.first?.id, .automatic) }
        await detail.show(selectedRun)
    }

    private func fail(_ error: Error) {
        loadFailure = HostLoadFailure(error)
        consecutiveFailures += 1
    }

    // MARK: - Polling

    /// Runs the poll reads: the newest few, plus each run that was still going when last seen.
    public static let pollPageSize = 10
    public static let pollFollowUpLimit = 5

    /// One poll. With active runs only what can have changed is read; with nothing active the first page is read again,
    /// replacing the list unless more pages were loaded, which stay under it.
    public func poll() async {
        guard hasLoaded, !isLoading, !isLoadingMore else { return }
        let isActive = runs.contains(where: \.status.isActive)
        guard isActive || pagesLoaded > 1 else { return await loadRuns(quietly: true) }
        loadGeneration += 1
        let generation = loadGeneration
        do {
            let newest = try await repository.ciRuns(query.limited(to: isActive ? Self.pollPageSize : CIRunQuery.pageSize))
            let seen = Set(newest.map(\.id))
            var updated = newest
            var deleted: Set<Int> = []
            for run in runs.filter({ $0.status.isActive && !seen.contains($0.id) }).prefix(Self.pollFollowUpLimit) {
                do {
                    updated.append(try await repository.ciRun(id: run.id))
                } catch HostingError.http(status: 404, _) {
                    deleted.insert(run.id)
                }
            }
            guard generation == loadGeneration else { return }
            await apply(Self.merge(updated, into: runs.filter { !deleted.contains($0.id) }, query: query))
        } catch {
            guard generation == loadGeneration else { return }
            fail(error)
        }
    }

    /// `updates` replace the runs they describe and add new ones, newest first; a run that left the status filter is dropped.
    /// The list keeps its length, so pages loaded by scrolling stay.
    public nonisolated static func merge(_ updates: [CIRun], into runs: [CIRun], query: CIRunQuery) -> [CIRun] {
        var byID = Dictionary(runs.map { ($0.id, $0) }) { $1 }
        for run in updates { byID[run.id] = run }
        return byID.values.filter { query.status == nil || $0.status == query.status }
            .sorted { ($0.createdDate, $0.id) > ($1.createdDate, $1.id) }
            .prefix(max(runs.count, query.limit)).map { $0 }
    }

    /// Seconds until the next poll should run.
    public var pollInterval: TimeInterval {
        CIPollSchedule.interval(activeFor: activeSince.map { Date().timeIntervalSince($0) }, consecutiveFailures: consecutiveFailures)
    }

    // MARK: - Filters

    public func setWorkflowFilter(_ id: Int?) async {
        await setQuery(CIRunQuery(workflowID: id, branch: query.branch, status: query.status))
    }

    public func setBranchFilter(_ branch: String?) async {
        await setQuery(CIRunQuery(workflowID: query.workflowID, branch: branch, status: query.status))
    }

    public func setStatusFilter(_ status: CIRunStatus?) async {
        await setQuery(CIRunQuery(workflowID: query.workflowID, branch: query.branch, status: status))
    }

    public func clearFilters() async {
        await setQuery(CIRunQuery())
    }

    /// Lists only `branch`'s runs, e.g. from a branch's context menu; reads even when the filter was already set.
    public func showRuns(for branch: String) async {
        query = CIRunQuery(branch: branch)
        await refresh()
    }

    private func setQuery(_ new: CIRunQuery) async {
        guard new != query else { return }
        query = new
        await loadRuns()
    }

    // MARK: - Selection and actions

    public func select(_ run: CIRun, source: CISelectionSource = .user) async {
        setSelectedRun(run.id, source)
        await detail.show(run)
    }

    /// The tab's own choices report only when they change the run; any other source always reports.
    private func setSelectedRun(_ id: Int?, _ source: CISelectionSource) {
        guard id != selectedRunID || source != .automatic else { return }
        selectedRunID = id
        runSelectionSource = id == nil ? nil : source
        if let run = selectedRun { onSelectRun?(run, source) }
    }

    public func clearActionError() {
        actionError = nil
    }

    // MARK: - Re-running and cancelling

    public func canRerunFailed(_ run: CIRun) -> Bool { run.status == .failure || run.status == .cancelled }

    public func request(_ operation: Operation, on run: CIRun) {
        pendingOperation = PendingOperation(operation: operation, run: run)
    }

    public func cancelPendingOperation() {
        pendingOperation = nil
    }

    /// Takes the dialog item because the dialog clears `pendingOperation` before running its action.
    public func confirm(_ pending: PendingOperation) async {
        pendingOperation = nil
        isPerforming = true
        defer { isPerforming = false }
        do {
            switch pending.operation {
            case .rerun: try await repository.rerunCIRun(id: pending.run.id, failedOnly: false)
            case .rerunFailed: try await repository.rerunCIRun(id: pending.run.id, failedOnly: true)
            case .cancel: try await repository.cancelCIRun(id: pending.run.id)
            }
        } catch {
            actionError = error.localizedDescription
            return
        }
        await followUp()
    }

    /// The host takes a moment to show what was just started, so the list is re-read now and polled fast for a while.
    public func followUp() async {
        activeSince = Date()
        expectsActivityUntil = Date().addingTimeInterval(30)
        await loadRuns(quietly: true)
        pollNow()
    }

    // MARK: - Running a workflow

    /// Opens the sheet on the filtered workflow, else the selected run's.
    public func beginDispatch() {
        let sheet = DispatchWorkflowViewModel(repository: repository, refs: refs, workflows: workflows,
                                              workflowID: query.workflowID ?? selectedRun?.workflowID,
                                              canNotify: watcher != nil, notifiesWhenFinished: notifiesOnDispatch)
        sheet.onDispatched = { [weak self] dispatch in await self?.didDispatch(dispatch) }
        sheet.onNotifiesWhenFinishedChange = { [weak self] isOn in
            self?.notifiesOnDispatch = isOn
            self?.onNotifyOnDispatchChange?(isOn)
        }
        dispatch = sheet
    }

    public func cancelDispatch() {
        dispatch = nil
    }

    /// The host doesn't say which run a dispatch became, so the next new run of that workflow is taken to be it.
    private func didDispatch(_ started: CIDispatch) async {
        if dispatch?.notifiesWhenFinished == true {
            watcher?.watchDispatch(started, known: Set(runs.map(\.id)), in: repositoryPath, repository: repository)
        }
        dispatch = nil
        onShowCI?()
        awaitedDispatch = (started.workflowID, Set(runs.map(\.id)))
        let hidesIt = query.status != nil || (query.workflowID ?? started.workflowID) != started.workflowID
            || (query.branch ?? started.ref) != started.ref
        if hidesIt { query = CIRunQuery() }
        await followUp()
    }
}
