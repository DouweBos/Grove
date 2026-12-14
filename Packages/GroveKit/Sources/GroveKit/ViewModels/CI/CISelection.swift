// ViewModels/CI/CISelection.swift
// GroveKit

import Foundation

/// Why a run or job became selected, so an app can tell a pick from the tab moving on by itself.
public enum CISelectionSource: Sendable, Equatable {
    /// Picked in the list, the graph, an annotation or a menu.
    case user
    /// The tab chose it: the newest run when nothing was selected, or back to the summary when the job went away.
    case automatic
    /// The run a workflow started from Run Workflow became.
    case dispatched
    /// Asked for by the app, e.g. from a clicked notification.
    case revealed
}

/// A workflow's definition file at the commit a run ran on.
public struct CIWorkflowFile: Identifiable, Equatable, Sendable {
    public enum Content: Equatable, Sendable {
        case loading
        case loaded(String)
        case failed(String)
    }

    public let path: String
    /// The commit the run ran on, since the file may have changed since.
    public let ref: String
    public internal(set) var content: Content

    public init(path: String, ref: String, content: Content) {
        self.path = path
        self.ref = ref
        self.content = content
    }

    public var id: String { "\(path)@\(ref)" }
    public var name: String { (path as NSString).lastPathComponent }
}
