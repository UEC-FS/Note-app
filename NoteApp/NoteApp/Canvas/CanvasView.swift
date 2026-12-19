import SwiftUI
import PencilKit

@MainActor
final class CanvasController {
    weak var canvasView: PKCanvasView?

    func undo() {
        canvasView?.undoManager?.undo()
    }

    func redo() {
        canvasView?.undoManager?.redo()
    }
}

// SwiftUI と CanvasViewController をつなぐラッパー
struct CanvasView: UIViewControllerRepresentable {
    let noteID: UUID
    let drawingData: Data
    let toolState: ToolState
    let controller: CanvasController
    let onDrawingChange: (Data) -> Void
    var onSwipeLeft: () -> Void = {}
    var onSwipeRight: () -> Void = {}

    func makeUIViewController(context: Context) -> CanvasViewController {
        let vc = CanvasViewController()
        vc.onDrawingChange = onDrawingChange
        vc.onSwipeLeft = onSwipeLeft
        vc.onSwipeRight = onSwipeRight
        vc.applyToolIfNeeded(toolState)
        vc.loadNoteIfNeeded(noteID: noteID, drawingData: drawingData)
        controller.canvasView = vc.canvasView
        return vc
    }

    func updateUIViewController(_ uiViewController: CanvasViewController, context: Context) {
        uiViewController.onDrawingChange = onDrawingChange
        uiViewController.onSwipeLeft = onSwipeLeft
        uiViewController.onSwipeRight = onSwipeRight
        controller.canvasView = uiViewController.canvasView
        uiViewController.applyToolIfNeeded(toolState)
        uiViewController.loadNoteIfNeeded(noteID: noteID, drawingData: drawingData)
    }
}