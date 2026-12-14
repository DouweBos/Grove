---
"grove": minor
---

- The Actions tab shows a run's workflow file as it was at the run's commit, from the graph's header or a run's menu.
- Menu items for re-running and cancelling workflow runs no longer end in an ellipsis.
- For other apps: the Actions tab moved into the packages. GroveKit adds `CIViewModel`, `CIRunDetailViewModel`, `CILogViewModel`, `DispatchWorkflowViewModel`, `CIRunWatcher` with `CIRunNotifying`, `CISelectionSource` (`onSelectRun`, `onSelectJob`), `CIWorkflowFile` and `HostLoadFailure`; GroveUIKit adds `GitCIView`, `GitCIHost`, `GitDispatchWorkflowSheet`, `gitCIDispatchSheet(_:)`, `GitCIWorkflowFileView`, `GitCIRunRow` and `GitCIStatusIcon`; `GitCIHost.openWorkflowFile` shows workflow files the app's way. `GitUIStyle` takes optional `ansiMagenta` and `ansiCyan` for terminal colours in logs.
