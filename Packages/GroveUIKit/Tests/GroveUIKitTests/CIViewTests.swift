// CIViewTests.swift
// GroveUIKitTests
//
// The Actions tab lays out, its graph's nodes stay apart, and log search marks what it found.

#if os(macOS)
import AppKit
@testable import GroveKit
import SwiftUI
import Testing
@testable import GroveUIKit

@MainActor
struct CIViewTests {

    private let workflow = """
    jobs:
      build:
        name: Build
      smoke-ios:
        name: Smoke Test iOS (${{ matrix.device }})
        needs: [build]
      report:
        needs: [smoke-ios, build]
    """

    private func job(_ id: Int, _ name: String) -> CIJob {
        CIJob(id: id, runID: 1, name: name, status: .success, startedDate: nil, completedDate: nil, steps: [], webURL: "")
    }

    @Test func graphNodesDoNotOverlap() {
        let graph = CIGraph.build(definitions: WorkflowJobsParser.parse(workflow),
                                  jobs: [job(4, "Smoke Test iOS (iPhone)"), job(5, "Smoke Test iOS (iPad)")])
        let layout = CIGraphLayout(graph)
        let frames = Array(layout.frames.values)
        for (index, frame) in frames.enumerated() {
            #expect(!frames[(index + 1)...].contains { $0.intersects(frame) })
            #expect(CGRect(origin: .zero, size: layout.size).contains(frame))
        }
        #expect(layout.frames["smoke-ios"]?.height ?? 0 > CIGraphLayout.headerHeight, "A matrix node lists its jobs")
    }

    @Test func searchMarksEveryOccurrenceAcrossStyles() {
        let text = CILogText.attributed("\u{1B}[32mPass\u{1B}[0med: passing", searchText: "pass", style: .system)
        let marked = text.runs.filter { $0.backgroundColor != nil }.map { String(text[$0.range].characters) }
        #expect(String(text.characters) == "Passed: passing" && marked == ["Pass", "pass"])
    }

    @Test func theTabLaysOutWithAndWithoutNotifications() async {
        for watcher in [nil, CIRunWatcher(notifier: PreviewCINotifier(), sleep: { _ in throw CancellationError() })] {
            let vm = CIViewModel(repository: MockGitRepository(), watcher: watcher)
            await vm.refresh()
            let controller = NSHostingController(rootView: GitCIView(viewModel: vm).frame(width: 1000, height: 600))
            #expect(controller.sizeThatFits(in: NSSize(width: 1000, height: 600)).height > 0)
            #expect(vm.canNotify == (watcher != nil) && vm.selectedRun != nil)
        }
    }

    @Test func theDispatchSheetOnlyOffersNotifyingWhenRunsCanBeWatched() {
        let repo = MockGitRepository()
        let refs = RepositoryRefs(repository: repo)
        let plain = DispatchWorkflowViewModel(repository: repo, refs: refs, notifiesWhenFinished: true)
        let watched = DispatchWorkflowViewModel(repository: repo, refs: refs, canNotify: true, notifiesWhenFinished: true)
        #expect(!plain.notifiesWhenFinished && watched.notifiesWhenFinished)
        let sheet = NSHostingController(rootView: GitDispatchWorkflowSheet(viewModel: watched) {})
        #expect(sheet.sizeThatFits(in: NSSize(width: 600, height: 800)).height > 0)
    }
}
#endif
