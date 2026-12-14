// ViewModels/CI/CIRunDetailViewModel+WorkflowFile.swift
// GroveKit

import Foundation

extension CIRunDetailViewModel {

    /// Shows `run`'s workflow file as it was at the run's commit.
    public func showWorkflowFile(of run: CIRun) async {
        guard !run.workflowPath.isEmpty else { return }
        await showWorkflowFile(path: run.workflowPath, ref: run.headSHA)
    }

    /// Shows a workflow file at `ref`; read once per file and ref, and again after a failed read.
    public func showWorkflowFile(path: String, ref: String) async {
        let key = "\(path)@\(ref)"
        if let text = workflowFileCache[key] {
            workflowFile = CIWorkflowFile(path: path, ref: ref, content: .loaded(text))
            return
        }
        workflowFile = CIWorkflowFile(path: path, ref: ref, content: .loading)
        let content: CIWorkflowFile.Content
        do {
            let text = try await repository.ciWorkflowFile(path: path, ref: ref)
            workflowFileCache[key] = text
            content = .loaded(text)
        } catch {
            content = .failed(error.localizedDescription)
        }
        // Closed or replaced while it was read.
        guard workflowFile?.id == key else { return }
        workflowFile?.content = content
    }

    public func hideWorkflowFile() {
        workflowFile = nil
    }
}
