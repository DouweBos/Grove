// CI/GitCIHost.swift
// GroveUIKit
//
// What only the app around the Actions tab can do.

#if os(macOS)
import AppKit
import GroveKit
import SwiftUI
import UniformTypeIdentifiers

/// The app's part of the Actions tab. Every closure is optional; nil does the kit's own.
/// Copying goes through `GitUIHost.copy`; notifications through the view model's `CIRunWatcher`.
public struct GitCIHost {
    /// Where an artifact's zip is saved, nil when cancelled; nil asks with a save panel.
    public var chooseArtifactDestination: ((CIArtifact) async -> URL?)?
    /// Shows a downloaded artifact; nil reveals it in Finder.
    public var revealFile: ((URL) -> Void)?
    /// Opens a run on the host's website; nil uses the environment's `openURL`.
    public var openURL: ((URL) -> Void)?
    /// Shows a run's workflow file at the commit it ran on, e.g. in the app's own viewer; nil shows the kit's sheet.
    public var openWorkflowFile: ((_ path: String, _ ref: String) -> Void)?
    /// Log wrapping, kept by the app so it matches its diffs; nil keeps it for the view's life.
    public var diffOptions: GitDiffOptions?
    /// The app's view for runs that can't be read, e.g. with a way to add an account; nil shows the kit's.
    public var unavailable: ((_ failure: HostLoadFailure, _ isLoading: Bool, _ retry: @escaping () -> Void) -> AnyView)?

    public init() {}

    func chooseDestination(for artifact: CIArtifact) async -> URL? {
        if let chooseArtifactDestination { return await chooseArtifactDestination(artifact) }
        let panel = NSSavePanel()
        panel.nameFieldStringValue = "\(artifact.name).zip"
        panel.message = "Save the artifact\u{2019}s zip archive."
        panel.allowedContentTypes = [.zip]
        panel.canCreateDirectories = true
        return await panel.begin() == .OK ? panel.url : nil
    }

    func reveal(_ url: URL) {
        if let revealFile { return revealFile(url) }
        NSWorkspace.shared.activateFileViewerSelecting([url])
    }
}

extension EnvironmentValues {
    @Entry var ciHost = GitCIHost()
}

/// Shows a run's workflow file through the host, else in the kit's sheet.
struct CIOpenWorkflowFileAction {
    let host: GitCIHost
    let detail: CIRunDetailViewModel

    func callAsFunction(_ run: CIRun) {
        guard !run.workflowPath.isEmpty else { return }
        if let open = host.openWorkflowFile { return open(run.workflowPath, run.headSHA) }
        Task { await detail.showWorkflowFile(of: run) }
    }
}

/// Opens a run's page through the host, else the environment's `openURL`.
struct CIOpenRunAction {
    let host: GitCIHost
    let openURL: OpenURLAction

    func callAsFunction(_ run: CIRun) {
        guard let url = URL(string: run.webURL) else { return }
        if let open = host.openURL { open(url) } else { openURL(url) }
    }
}

#endif
