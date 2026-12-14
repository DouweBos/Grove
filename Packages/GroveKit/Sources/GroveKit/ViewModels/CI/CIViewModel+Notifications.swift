// ViewModels/CI/CIViewModel+Notifications.swift
// GroveKit

import Foundation

extension CIViewModel {

    /// Watches are keyed by this, and a clicked notification opens it.
    public var repositoryPath: String { repository.path.path }

    /// Whether runs can be watched at all: the app gave a watcher.
    public var canNotify: Bool { watcher != nil }

    public func isWatching(_ run: CIRun) -> Bool { watcher?.isWatching(run.id, in: repositoryPath) ?? false }

    /// Notify when an active run finishes, or stop doing so.
    public func toggleNotification(for run: CIRun) {
        guard let watcher else { return }
        if isWatching(run) {
            watcher.stopWatching(run.id, in: repositoryPath)
        } else {
            watcher.watch(run, in: repositoryPath, repository: repository)
        }
    }

    /// Selects `runID`, e.g. from its notification; clears the filters when they hide it.
    public func reveal(runID: Int) async {
        if !runs.contains(where: { $0.id == runID }) {
            await clearFilters()
            if !runs.contains(where: { $0.id == runID }), let run = try? await repository.ciRun(id: runID) {
                await insert(run)
            }
        }
        guard let run = runs.first(where: { $0.id == runID }) else { return }
        await select(run, source: .revealed)
    }
}
