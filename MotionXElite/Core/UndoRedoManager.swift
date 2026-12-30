import Foundation

/// Non-destructive undo/redo stack using immutable StudioProject snapshots with bounded memory footprint.
@MainActor
public final class UndoRedoManager: ObservableObject {
    @Published public private(set) var canUndo: Bool = false
    @Published public private(set) var canRedo: Bool = false
    @Published public private(set) var lastActionName: String = ""

    private struct Snapshot {
        let project: StudioProject
        let actionName: String
        let timestamp: Date
    }

    private var undoStack: [Snapshot] = []
    private var redoStack: [Snapshot] = []
    private let maxHistoryDepth: Int

    public init(maxHistoryDepth: Int = 80) {
        self.maxHistoryDepth = maxHistoryDepth
    }

    public func recordState(_ project: StudioProject, actionName: String) {
        undoStack.append(Snapshot(project: project, actionName: actionName, timestamp: Date()))
        if undoStack.count > maxHistoryDepth {
            undoStack.removeFirst(undoStack.count - maxHistoryDepth)
        }
        redoStack.removeAll()
        lastActionName = actionName
        syncFlags()
    }

    public func undo(current: StudioProject) -> StudioProject? {
        guard let previous = undoStack.popLast() else { return nil }
        redoStack.append(Snapshot(project: current, actionName: previous.actionName, timestamp: Date()))
        lastActionName = previous.actionName
        syncFlags()
        return previous.project
    }

    public func redo(current: StudioProject) -> StudioProject? {
        guard let next = redoStack.popLast() else { return nil }
        undoStack.append(Snapshot(project: current, actionName: next.actionName, timestamp: Date()))
        lastActionName = next.actionName
        syncFlags()
        return next.project
    }

    public func clear() {
        undoStack.removeAll()
        redoStack.removeAll()
        lastActionName = ""
        syncFlags()
    }

    private func syncFlags() {
        canUndo = !undoStack.isEmpty
        canRedo = !redoStack.isEmpty
    }
}
