// CIHostWriteTests.swift
// GroveTests
//
// GitHub Actions writes, logs and artifacts against a fake HTTP client, and the Actions tab inside Grove's session.

import Foundation
@testable import GroveKit
import Testing
@testable import Grove

@MainActor
struct CIHostWriteTests {

    private func body(_ request: URLRequest?) -> [String: Any] {
        request?.httpBody.flatMap { try? JSONSerialization.jsonObject(with: $0) as? [String: Any] } ?? [:]
    }

    @Test func rerunAndCancelPostToTheRunsEndpoints() async throws {
        let http = FakeHTTPClient { _ in (201, "{}") }
        let host = CIHostTests.github(http)

        try await host.rerun(runID: 30, failedOnly: false)
        try await host.rerun(runID: 30, failedOnly: true)
        try await host.cancel(runID: 30)

        #expect(http.requests.map { "\($0.httpMethod ?? "") \($0.url?.path ?? "")" } == [
            "POST /repos/o/r/actions/runs/30/rerun", "POST /repos/o/r/actions/runs/30/rerun-failed-jobs",
            "POST /repos/o/r/actions/runs/30/cancel"
        ])
        #expect(http.requests.allSatisfy { $0.value(forHTTPHeaderField: "Authorization") == "Bearer tok" && $0.httpBody == nil })
    }

    @Test func aRefusedWriteSurfacesTheHostsMessage() async {
        let host = CIHostTests.github(FakeHTTPClient { _ in (409, #"{"message":"Cannot cancel a workflow run that is completed."}"#) })
        await #expect(throws: HostingError.http(status: 409, message: "Cannot cancel a workflow run that is completed.")) {
            try await host.cancel(runID: 30)
        }
    }

    @Test func theLogIsFetchedFromTheRedirectWithoutTheToken() async throws {
        let http = FakeHTTPClient(responses: { request in
            request.url?.host == "api.github.com"
                ? .init(status: 302, headers: ["Location": "https://results.blob.example.net/log.txt?sig=abc"])
                : .init(body: Data("2026-09-01T10:00:00.0000000Z Hello\n".utf8))
        })
        let log = try await CIHostTests.github(http).log(jobID: 5)

        #expect(log == "2026-09-01T10:00:00.0000000Z Hello\n")
        #expect(http.requests.map { $0.url?.absoluteString ?? "" } == [
            "https://api.github.com/repos/o/r/actions/jobs/5/logs", "https://results.blob.example.net/log.txt?sig=abc"
        ])
        #expect(http.requests[0].value(forHTTPHeaderField: "Authorization") == "Bearer tok")
        #expect(http.requests[1].value(forHTTPHeaderField: "Authorization") == nil, "The signed storage URL must not get the token")
    }

    @Test func logErrorsSurface() async {
        let gone = CIHostTests.github(FakeHTTPClient { _ in (410, #"{"message":"Logs have expired"}"#) })
        await #expect(throws: HostingError.http(status: 410, message: "Logs have expired")) { _ = try await gone.log(jobID: 5) }
        let refused = CIHostTests.github(FakeHTTPClient { _ in (401, "") })
        await #expect(throws: HostingError.notSignedIn(.github)) { _ = try await refused.log(jobID: 5) }
        let storage = CIHostTests.github(FakeHTTPClient(responses: { request in
            request.url?.host == "api.github.com" ? .init(status: 302, headers: ["Location": "https://blob.example.net/x"]) : .init(status: 404)
        }))
        await #expect(throws: HostingError.http(status: 404, message: "")) { _ = try await storage.log(jobID: 5) }
    }

    @Test func theHostIsAskedForTheNextPage() async throws {
        let http = FakeHTTPClient { _ in (200, #"{"workflow_runs":[]}"#) }
        _ = try await CIHostTests.github(http).runs(CIRunQuery(branch: "main").page(3))
        #expect(http.requests[0].url?.query == "per_page=50&branch=main&page=3")
    }

    @Test func theZipIsDownloadedFromTheRedirectWithoutTheToken() async throws {
        let http = FakeHTTPClient(responses: { request in
            request.url?.host == "api.github.com"
                ? .init(status: 302, headers: ["Location": "https://blob.example.net/artifact.zip?sig=abc"])
                : .init(body: Data([0x50, 0x4B, 0x03, 0x04]))
        })
        let destination = FileManager.default.temporaryDirectory.appendingPathComponent("grove-artifact-\(UUID().uuidString).zip")
        defer { try? FileManager.default.removeItem(at: destination) }

        try await CIHostTests.github(http).downloadArtifact(id: 9, to: destination)

        #expect(try Data(contentsOf: destination) == Data([0x50, 0x4B, 0x03, 0x04]))
        #expect(http.requests.map { $0.url?.absoluteString ?? "" } == [
            "https://api.github.com/repos/o/r/actions/artifacts/9/zip", "https://blob.example.net/artifact.zip?sig=abc"
        ])
        #expect(http.requests[1].value(forHTTPHeaderField: "Authorization") == nil)
    }

    @Test func anExpiredArtifactFailsWithoutWritingAFile() async {
        let destination = FileManager.default.temporaryDirectory.appendingPathComponent("grove-artifact-\(UUID().uuidString).zip")
        let host = CIHostTests.github(FakeHTTPClient { _ in (410, #"{"message":"Artifact has expired"}"#) })
        await #expect(throws: HostingError.http(status: 410, message: "Artifact has expired")) {
            try await host.downloadArtifact(id: 9, to: destination)
        }
        #expect(!FileManager.default.fileExists(atPath: destination.path))
    }

    @Test func dispatchPostsTheRefAndInputs() async throws {
        let http = FakeHTTPClient { _ in (204, "") }
        try await CIHostTests.github(http).dispatch(CIDispatch(workflowID: 7, ref: "main", inputs: ["channel": "beta", "notarize": "true"]))

        let request = try #require(http.requests.first)
        #expect(request.httpMethod == "POST" && request.url?.path == "/repos/o/r/actions/workflows/7/dispatches")
        #expect(body(request)["ref"] as? String == "main")
        #expect(body(request)["inputs"] as? [String: String] == ["channel": "beta", "notarize": "true"])
    }

    @Test func theDefinitionIsReadRawFromTheRef() async throws {
        let http = FakeHTTPClient { _ in (200, "on: workflow_dispatch\n") }
        let file = try await CIHostTests.github(http).workflowFile(path: ".github/workflows/my release.yml", ref: "feature/a+b")

        #expect(file == "on: workflow_dispatch\n")
        #expect(http.requests[0].url?.absoluteString
                == "https://api.github.com/repos/o/r/contents/.github/workflows/my%20release.yml?ref=feature/a%2Bb")
        #expect(http.requests[0].value(forHTTPHeaderField: "Accept") == "application/vnd.github.raw+json")
    }

    @Test func aRefusedDispatchSurfacesTheReason() async {
        let host = CIHostTests.github(FakeHTTPClient { _ in (422, #"{"message":"Required input 'version' not provided"}"#) })
        await #expect(throws: HostingError.http(status: 422, message: "Required input 'version' not provided")) {
            try await host.dispatch(CIDispatch(workflowID: 7, ref: "main"))
        }
    }

    // MARK: - Grove's session and notifications

    @Test func afterADispatchTheNewRunIsSelectedAndPolledFast() async throws {
        let repo = MockGitRepository()
        let session = RepositorySession(repository: repo)
        let vm = session.ciVM
        await vm.refresh()
        await vm.setStatusFilter(.failure)

        session.handleAction(.runWorkflow)
        let sheet = try #require(vm.dispatch)
        #expect(sheet.workflowID == vm.selectedRun?.workflowID, "The sheet opens on the selected run's workflow")
        await sheet.setWorkflow(3)
        await sheet.load()
        await sheet.setWorkflow(2)
        sheet.setValue("1.4.0", for: try #require(sheet.inputs.first { $0.name == "version" }))
        await sheet.submit()

        #expect(vm.dispatch == nil && session.sidebarVM.selection == .ci)
        #expect(vm.query.isEmpty, "A filter that would hide the new run is cleared")
        let started = try #require(vm.selectedRun)
        #expect(started.event == "workflow_dispatch" && started.workflowID == 2 && started.status == .queued)
        #expect(!MockData.ciRuns.contains { $0.id == started.id } && vm.pollInterval == 5)
    }

    @Test func outcomesReadAsSentences() {
        #expect(SystemCIRunNotifier.outcome(.success) == "passed")
        #expect(SystemCIRunNotifier.outcome(.failure) == "failed")
        #expect(SystemCIRunNotifier.outcome(.cancelled) == "was cancelled")
    }
}
