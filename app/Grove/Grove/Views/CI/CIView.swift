// Views/CI/CIView.swift
// Grove

import GroveKit
import GroveUIKit
import SwiftUI
import UniformTypeIdentifiers

/// GroveUIKit's Actions tab with Grove's save panel, diff settings and account-aware unavailable state.
struct CIView: View {
    let viewModel: CIViewModel
    private let diffSettings = DiffSettings()

    var body: some View {
        // Run Workflow is presented by the router, so menus can start a run from any tab.
        GitCIView(viewModel: viewModel, host: host, presentsDispatch: false)
            .padding(.bottom, Theme.Spacing.md)
    }

    private var host: GitCIHost {
        var host = GitCIHost()
        host.chooseArtifactDestination = { artifact in
            await SavePanel.choose(name: "\(artifact.name).zip", message: "Save the artifact's zip archive.", type: .zip)
        }
        host.diffOptions = diffSettings.options
        host.unavailable = { failure, isLoading, retry in
            AnyView(HostUnavailableView(failure: failure, feature: .ci, isLoading: isLoading, onRetry: retry))
        }
        return host
    }
}
