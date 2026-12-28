import SwiftUI
import PencilKit

enum PagePanPhase {
    case began
    case changed
    case ended
    case cancelled
    case failed
}

struct PagePanEvent {
    let phase: PagePanPhase
    let translationX: CGFloat
    let canvasWidth: CGFloat
    let velocityX: CGFloat
}

@MainActor
final class CanvasController {
    weak var canvasView: PKCanvasView?
    var onZoomChange: ((CGFloat) -> Void)?

    func undo() {
        canvasView?.undoManager?.undo()
    }

    func redo() {
        canvasView?.undoManager?.redo()
    }

    func setZoomScale(_ scale: CGFloat) {
        guard let canvasView else { return }
        let clampedScale = min(max(scale, canvasView.minimumZoomScale), canvasView.maximumZoomScale)
        canvasView.setZoomScale(clampedScale, animated: true)
        onZoomChange?(clampedScale)
    }

    func resetZoom() {
        setZoomScale(1)
    }
}

// SwiftUI と CanvasViewController をつなぐラッパー
struct CanvasView: UIViewControllerRepresentable {
    let noteID: UUID
    let drawingData: Data
    let toolState: ToolState
    let controller: CanvasController
    let onDrawingChange: (Data) -> Void
    var onZoomChange: (CGFloat) -> Void = { _ in }
    var canBeginPagePan: (CGFloat) -> Bool = { _ in true }
    var onPagePan: (PagePanEvent) -> Void = { _ in }

    func makeUIViewController(context: Context) -> CanvasViewController {
        let vc = CanvasViewController()
        vc.onDrawingChange = onDrawingChange
        vc.onZoomChange = onZoomChange
        vc.canBeginPagePan = canBeginPagePan
        vc.onPagePan = onPagePan
        controller.onZoomChange = onZoomChange
        vc.applyToolIfNeeded(toolState)
        vc.loadNoteIfNeeded(noteID: noteID, drawingData: drawingData)
        controller.canvasView = vc.canvasView
        return vc
    }

    func updateUIViewController(_ uiViewController: CanvasViewController, context: Context) {
        uiViewController.onDrawingChange = onDrawingChange
        uiViewController.onZoomChange = onZoomChange
        uiViewController.canBeginPagePan = canBeginPagePan
        uiViewController.onPagePan = onPagePan
        controller.onZoomChange = onZoomChange
        controller.canvasView = uiViewController.canvasView
        uiViewController.applyToolIfNeeded(toolState)
        uiViewController.loadNoteIfNeeded(noteID: noteID, drawingData: drawingData)
    }
}