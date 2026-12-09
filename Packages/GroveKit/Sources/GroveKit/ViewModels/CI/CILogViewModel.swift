// ViewModels/CI/CILogViewModel.swift
// GroveKit

import Foundation
import Observation

/// One visible row of a job log.
public enum CILogRow: Identifiable, Hashable {
    case step(CILogSection)
    case line(CILogLine)

    public var id: Int {
        switch self {
        case .step(let section): -1 - section.id
        case .line(let line): line.id
        }
    }
}

/// The selected job's log: its steps, which of them and their groups are open, and the rows that leaves visible.
@MainActor
@Observable
public final class CILogViewModel {

    public private(set) var job: CIJob?
    public private(set) var document: CILogDocument?
    public private(set) var rows: [CILogRow] = []
    // Tracked by job: a flag would stay set when the selection moves to a cached or running job mid-load.
    private var loadingJobID: Int?
    public private(set) var errorMessage: String?
    public private(set) var expandedSteps: Set<Int> = []
    public private(set) var expandedGroups: Set<Int> = []
    public private(set) var searchText = ""
    /// Ids of the lines containing the search text, in log order.
    public private(set) var matches: [Int] = []
    public private(set) var currentMatchIndex: Int?

    // Finished jobs only: a running job's log isn't there yet, and logs are too big to keep many.
    @ObservationIgnored private var cache = LRUCache<Int, CILogDocument>(capacity: 8)

    public let repository: any GitRepositoryProtocol

    public init(repository: any GitRepositoryProtocol) {
        self.repository = repository
    }

    public var isLoading: Bool { job != nil && loadingJobID == job?.id }

    /// GitHub only serves a job's log once the job is done.
    public var isWaitingForJob: Bool { job?.status.isActive == true }

    // MARK: - Loading

    /// Shows `job`'s steps at once and, when it has finished, its log under them.
    public func show(_ job: CIJob?) async {
        guard let job else { return clear() }
        let previous = self.job
        guard previous != job || (document == nil && !isLoading) else { return }
        self.job = job
        errorMessage = nil
        if previous?.id != job.id {
            expandedSteps = []
            expandedGroups = []
        }
        if job.status.isActive || job.steps.isEmpty && job.status == .skipped {
            return apply(CILogDocument(steps: job), for: job)
        }
        if let cached = cache.value(for: job.id) {
            apply(cached, for: job)
            return openFailedSteps(of: job)
        }
        if previous?.id != job.id { apply(CILogDocument(steps: job), for: job) }
        await load(job)
    }

    public func reload() async {
        guard let job, !job.status.isActive else { return }
        await load(job)
    }

    public func dismissError() {
        errorMessage = nil
    }

    private func load(_ job: CIJob) async {
        loadingJobID = job.id
        defer { if loadingJobID == job.id { loadingJobID = nil } }
        do {
            let text = try await repository.ciJobLog(jobID: job.id)
            let parsed = await Self.parse(text, job: job)
            cache.insert(parsed, for: job.id)
            guard self.job?.id == job.id else { return }
            errorMessage = nil
            apply(parsed, for: job)
            openFailedSteps(of: job)
        } catch {
            guard self.job?.id == job.id else { return }
            errorMessage = error.localizedDescription
        }
    }

    /// Opens what went wrong, unless the user already opened something.
    private func openFailedSteps(of job: CIJob) {
        guard expandedSteps.isEmpty else { return }
        expandedSteps = Set(job.steps.filter { $0.status == .failure }.map(\.number))
        rebuildRows()
    }

    /// Logs run to tens of megabytes, so they're parsed off the main actor.
    @concurrent
    private nonisolated static func parse(_ text: String, job: CIJob) async -> CILogDocument {
        CILogParser.parse(text, job: job)
    }

    private func apply(_ document: CILogDocument, for job: CIJob) {
        self.document = document
        rebuildRows()
        if !searchText.isEmpty { Task { await search() } }
    }

    private func clear() {
        job = nil
        document = nil
        rows = []
        errorMessage = nil
        matches = []
        currentMatchIndex = nil
    }

    // MARK: - Folding

    public func isExpanded(_ section: CILogSection) -> Bool { expandedSteps.contains(section.id) }

    public func toggleStep(_ section: CILogSection) {
        guard !section.lines.isEmpty else { return }
        expandedSteps.formSymmetricDifference([section.id])
        rebuildRows()
    }

    public func toggleGroup(_ line: CILogLine) {
        guard line.kind == .group else { return }
        expandedGroups.formSymmetricDifference([line.id])
        rebuildRows()
    }

    private func rebuildRows() {
        guard let document else { return rows = [] }
        var visible: [CILogRow] = []
        for section in document.sections {
            if document.isSplitBySteps {
                visible.append(.step(section))
                guard expandedSteps.contains(section.id) else { continue }
            }
            for line in section.lines where line.group.map(expandedGroups.contains) ?? true {
                visible.append(.line(line))
            }
        }
        rows = visible
    }

    // MARK: - Search

    public var currentMatch: Int? { currentMatchIndex.map { matches[$0] } }

    /// Finds the lines containing `text`, ignoring case and escape sequences, and goes to the first.
    public func setSearchText(_ text: String) async {
        guard text != searchText else { return }
        searchText = text
        await search()
    }

    private func search() async {
        let query = searchText
        guard !query.isEmpty, let document else {
            matches = []
            currentMatchIndex = nil
            return
        }
        let found = await Self.lines(matching: query, in: document)
        guard query == searchText, document == self.document else { return }
        matches = found
        currentMatchIndex = nil
        if !found.isEmpty { show(match: 0) }
    }

    @concurrent
    private nonisolated static func lines(matching query: String, in document: CILogDocument) async -> [Int] {
        document.sections.flatMap(\.lines).filter { ANSIParser.strip($0.text).range(of: query, options: .caseInsensitive) != nil }.map(\.id)
    }

    public func nextMatch() { step(by: 1) }

    public func previousMatch() { step(by: -1) }

    private func step(by offset: Int) {
        guard !matches.isEmpty else { return }
        show(match: ((currentMatchIndex ?? -offset) + offset + matches.count) % matches.count)
    }

    /// Opens the step and group holding the match so its row exists to scroll to.
    private func show(match index: Int) {
        currentMatchIndex = index
        let id = matches[index]
        guard let section = document?.sections.first(where: { ($0.lines.first?.id ?? .max) <= id && id <= ($0.lines.last?.id ?? .min) }),
              let line = section.lines.first(where: { $0.id == id }) else { return }
        let opened = expandedSteps.insert(section.id).inserted
        let unfolded = line.group.map { expandedGroups.insert($0).inserted } ?? false
        if opened || unfolded { rebuildRows() }
    }

    // MARK: - Copying

    /// The whole log without escape sequences, one line per log line.
    public var plainText: String {
        (document?.sections ?? []).flatMap(\.lines).map { ANSIParser.strip($0.text) }.joined(separator: "\n")
    }

    public func plainText(of section: CILogSection) -> String {
        section.lines.map { ANSIParser.strip($0.text) }.joined(separator: "\n")
    }
}
