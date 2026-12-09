// CI/GitDispatchWorkflowSheet.swift
// GroveUIKit

#if os(macOS)
import GroveKit
import SwiftUI

/// Starts a workflow by hand on a branch or tag, with the inputs its definition asks for.
/// `gitCIDispatchSheet(_:)` presents it for a `CIViewModel`; on its own it fits a sheet the app presents.
public struct GitDispatchWorkflowSheet: View {
    @Environment(\.gitStyle) private var style
    private let viewModel: DispatchWorkflowViewModel
    private let onCancel: () -> Void

    public init(viewModel: DispatchWorkflowViewModel, onCancel: @escaping () -> Void) {
        self.viewModel = viewModel
        self.onCancel = onCancel
    }

    public var body: some View {
        GitDialogSheet(
            title: "Run Workflow",
            message: "Starts \(viewModel.workflow?.name ?? "a workflow") on \(viewModel.ref.isEmpty ? "a branch or tag" : viewModel.ref).",
            symbol: "play.circle",
            width: 520,
            progress: viewModel.progressTitle,
            errorMessage: viewModel.errorMessage,
            primaryTitle: "Run",
            isPrimaryDisabled: !viewModel.canSubmit,
            onCancel: onCancel,
            onPrimary: { Task { await viewModel.submit() } }
        ) {
            GitDialogCard {
                GitDialogField("Workflow") {
                    Picker("Workflow", selection: Binding(get: { viewModel.workflowID },
                                                          set: { id in Task { await viewModel.setWorkflow(id) } })) {
                        ForEach(viewModel.workflows) { Text($0.name).tag(Int?.some($0.id)) }
                    }
                    .labelsHidden()
                }
                GitDialogField("Branch or Tag") {
                    GitComboBox(text: Binding(get: { viewModel.ref }, set: { name in Task { await viewModel.setRef(name) } }),
                             items: viewModel.refCandidates, placeholder: "main", isMonospaced: true)
                }
            }
            form
            if viewModel.canNotify {
                GitDialogCard {
                    GitDialogOptionRow(isOn: Binding(get: { viewModel.notifiesWhenFinished }, set: { viewModel.setNotifiesWhenFinished($0) }),
                                       label: "Notify me when it finishes",
                                       description: "Sends a notification when the run passes, fails or is cancelled.")
                }
            }
        }
        .task { await viewModel.load() }
    }

    @ViewBuilder
    private var form: some View {
        switch viewModel.form {
        case .loading:
            HStack(spacing: GitMetrics.Spacing.sm) {
                ProgressView().controlSize(.small)
                Text("Reading the workflow\u{2019}s inputs\u{2026}").font(style.font(13)).foregroundStyle(style.textSecondary)
            }
        case .notDispatchable:
            GitBanner(symbol: "hand.raised", message: viewModel.workflows.isEmpty
                   ? "This repository has no workflows to run."
                   : "This workflow can\u{2019}t be started by hand: it has no workflow_dispatch trigger on \(viewModel.ref).")
        case .inputs(let inputs):
            if !inputs.isEmpty {
                GitDialogCard { ForEach(inputs) { DispatchInputField(viewModel: viewModel, input: $0) } }
            }
        case .freeForm:
            GitDialogCard {
                Text("This workflow\u{2019}s inputs couldn\u{2019}t be read. Add the ones it needs by name.")
                    .font(style.font(12))
                    .foregroundStyle(style.textSecondary)
                    .fixedSize(horizontal: false, vertical: true)
                ForEach(viewModel.freeFormRows) { row in
                    HStack(spacing: GitMetrics.Spacing.sm) {
                        TextField("Name", text: Binding(get: { row.name }, set: { viewModel.setFreeFormRow(row, name: $0) }))
                            .font(style.monoCaption)
                            .frame(width: 160)
                        TextField("Value", text: Binding(get: { row.value }, set: { viewModel.setFreeFormRow(row, value: $0) }))
                        Button { viewModel.removeFreeFormRow(row) } label: { Image(systemName: "minus.circle") }
                            .buttonStyle(.borderless)
                            .help("Remove Input")
                    }
                    .textFieldStyle(.roundedBorder)
                }
                Button("Add Input", systemImage: "plus") { viewModel.addFreeFormRow() }
                    .buttonStyle(.borderless)
            }
        }
    }
}

/// One typed input: a checkbox, a menu of choices, or a text field, with its description underneath.
private struct DispatchInputField: View {
    @Environment(\.gitStyle) private var style
    let viewModel: DispatchWorkflowViewModel
    let input: CIDispatchInput

    private var text: Binding<String> {
        Binding(get: { viewModel.value(for: input) }, set: { viewModel.setValue($0, for: input) })
    }

    var body: some View {
        if input.kind == .boolean {
            GitDialogOptionRow(isOn: Binding(get: { viewModel.value(for: input) == "true" },
                                          set: { viewModel.setValue($0 ? "true" : "false", for: input) }),
                            label: input.name, description: input.description.isEmpty ? nil : input.description)
                .padding(.leading, 96 + GitMetrics.Spacing.md)
        } else {
            GitDialogField(input.isRequired ? "\(input.name) *" : input.name) {
                VStack(alignment: .leading, spacing: 3) {
                    control
                    if !input.description.isEmpty {
                        Text(input.description)
                            .font(style.font(12))
                            .foregroundStyle(style.textSecondary)
                            .fixedSize(horizontal: false, vertical: true)
                    }
                }
            }
        }
    }

    @ViewBuilder
    private var control: some View {
        switch input.kind {
        case .choice(let options):
            Picker(input.name, selection: text) {
                ForEach(options, id: \.self) { Text($0).tag($0) }
            }
            .labelsHidden()
        case .number:
            TextField("Number", text: text).textFieldStyle(.roundedBorder).font(style.monoCaption)
        case .environment:
            TextField("Environment name", text: text).textFieldStyle(.roundedBorder)
        case .string, .boolean:
            TextField(input.isRequired ? "Required" : "Optional", text: text).textFieldStyle(.roundedBorder)
        }
    }
}

#Preview {
    let repo = MockGitRepository()
    let refs = RepositoryRefs(repository: repo)
    refs.replace(remoteBranches: MockData.branches.filter(\.isRemote), remotes: MockData.remotes)
    return GitDispatchWorkflowSheet(viewModel: DispatchWorkflowViewModel(repository: repo, refs: refs, workflows: MockData.ciWorkflows,
                                                                         workflowID: 2, canNotify: true)) {}
}
#endif
