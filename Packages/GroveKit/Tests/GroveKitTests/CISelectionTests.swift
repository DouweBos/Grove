// CISelectionTests.swift
// GroveKitTests
//
// The Actions tab says why a run or job is selected, and shows a run's workflow file at the commit it ran on.

import Foundation
@testable import GroveKit
import Testing

@MainActor
struct CISelectionTests {

    @Test func theNewestRunIsSelectedAutomaticallyAndAPickIsTheUsers() async throws {
        let vm = CIViewModel(repository: MockGitRepository())
        var reported: [(id: Int, source: CISelectionSource)] = []
        vm.onSelectRun = { reported.append(($0.id, $1)) }

        await vm.refresh()
        let newest = try #require(vm.runs.first)
        #expect(vm.selectedRunID == newest.id && vm.runSelectionSource == .automatic)
        #expect(reported.map(\.id) == [newest.id] && reported.map(\.source) == [.automatic])

        await vm.poll()
        #expect(reported.count == 1, "Keeping the selection reports nothing")

        await vm.select(newest)
        #expect(vm.runSelectionSource == .user && reported.last?.source == .user,
                "Picking the run the tab chose still counts as the user's choice")

        let other = vm.runs[2]
        await vm.select(other)
        await vm.refresh()
        #expect(vm.selectedRunID == other.id && vm.runSelectionSource == .user, "A refresh keeps the user's pick")
    }

    @Test func aRevealedRunSaysSo() async throws {
        let vm = CIViewModel(repository: MockGitRepository())
        var sources: [CISelectionSource] = []
        vm.onSelectRun = { sources.append($1) }
        await vm.refresh()
        await vm.reveal(runID: vm.runs[3].id)

        #expect(sources == [.automatic, .revealed] && vm.runSelectionSource == .revealed)
    }

    @Test func aDispatchedRunSaysSo() async throws {
        let repo = MockGitRepository()
        let vm = CIViewModel(repository: repo)
        await vm.refresh()
        vm.beginDispatch()
        let sheet = try #require(vm.dispatch)
        await sheet.load()
        await sheet.setWorkflow(2)
        sheet.setValue("1.4.0", for: try #require(sheet.inputs.first { $0.name == "version" }))
        await sheet.submit()

        #expect(vm.runSelectionSource == .dispatched && vm.selectedRun?.event == "workflow_dispatch")
    }

    @Test func jobsSayWhetherTheUserOrTheTabChoseThem() async throws {
        let detail = CIRunDetailViewModel(repository: MockGitRepository())
        var reported: [(id: Int?, source: CISelectionSource)] = []
        detail.onSelectJob = { reported.append(($0?.id, $1)) }

        await detail.show(MockData.ciRuns[3])
        #expect(reported.isEmpty && detail.jobSelectionSource == nil, "Showing the summary of a new run is no choice")

        let job = try #require(detail.jobs.first)
        await detail.selectJob(job)
        await detail.showSummary()
        await detail.selectJob(job)
        #expect(reported.map(\.id) == [job.id, nil, job.id] && reported.allSatisfy { $0.source == .user })

        await detail.show(MockData.ciRuns[2])
        #expect(reported.last?.id == nil && reported.last?.source == .automatic && detail.jobSelectionSource == .automatic,
                "Another run's jobs leave the job behind")
    }

    @Test func theWorkflowFileIsShownAtTheRunsCommitAndReadOnce() async throws {
        let repo = MockGitRepository()
        let detail = CIRunDetailViewModel(repository: repo)
        let run = MockData.ciRuns[3]
        await detail.show(run)
        #expect(repo.ci.workflowFileRequests == ["\(run.workflowPath)@\(run.headSHA)"])

        await detail.showWorkflowFile(of: run)
        let file = try #require(detail.workflowFile)
        #expect(file.path == run.workflowPath && file.ref == run.headSHA && file.name == "ci.yml")
        guard case .loaded(let text) = file.content else { Issue.record("Not loaded"); return }
        #expect(text == MockData.ciWorkflowFiles[run.workflowPath])
        #expect(repo.ci.workflowFileRequests.count == 1, "The graph's read is reused")

        detail.hideWorkflowFile()
        #expect(detail.workflowFile == nil)
    }

    @Test func anUnreadableWorkflowFileSaysWhyAndCanBeReadAgain() async throws {
        let repo = MockGitRepository()
        repo.ci.workflowFiles = [:]
        let detail = CIRunDetailViewModel(repository: repo)
        await detail.showWorkflowFile(path: ".github/workflows/gone.yml", ref: "abc")
        #expect(detail.workflowFile?.content == .failed("Not Found"))

        repo.ci.workflowFiles[".github/workflows/gone.yml"] = "on: push\n"
        await detail.showWorkflowFile(path: ".github/workflows/gone.yml", ref: "abc")
        #expect(detail.workflowFile?.content == .loaded("on: push\n"))
    }
}
