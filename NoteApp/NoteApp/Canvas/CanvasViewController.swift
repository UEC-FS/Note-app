import UIKit
import PencilKit

// 表示完了後に drawing を読み込み、内部タイルを安定表示するコントローラー
final class CanvasViewController: UIViewController, PKCanvasViewDelegate {
    let canvasView = PKCanvasView()
    var onDrawingChange: ((Data) -> Void)?
    var onZoomChange: ((CGFloat) -> Void)?
    var onPagePan: ((PagePanEvent) -> Void)?
    var isPagePanEnabled = true

    private(set) var currentNoteID: UUID?
    private var currentToolState: ToolState?
    private var pendingDrawing: (noteID: UUID, data: Data)?
    private var isProgrammaticUpdate = false
    private var isTrackingPagePan = false
    private var hasAppeared = false
    private var lastLaidOutSize: CGSize = .zero

    override func viewDidLoad() {
        super.viewDidLoad()
        view.backgroundColor = .systemBackground

        canvasView.translatesAutoresizingMaskIntoConstraints = false
        canvasView.drawingPolicy = .pencilOnly
        canvasView.backgroundColor = .systemBackground
        canvasView.delegate = self
        canvasView.contentInsetAdjustmentBehavior = .never
        canvasView.contentInset = .zero
        canvasView.contentOffset = .zero
        // contentSize をキャンバス表示領域に合わせ、ピンチズーム時は PKCanvasView にスクロール領域を管理させる
        canvasView.isScrollEnabled = true
        canvasView.bounces = false
        canvasView.alwaysBounceVertical = false
        canvasView.alwaysBounceHorizontal = false
        canvasView.showsVerticalScrollIndicator = false
        canvasView.showsHorizontalScrollIndicator = false
        canvasView.minimumZoomScale = 1
        canvasView.maximumZoomScale = 4
        canvasView.setZoomScale(1, animated: false)

        view.addSubview(canvasView)
        NSLayoutConstraint.activate([
            canvasView.topAnchor.constraint(equalTo: view.topAnchor),
            canvasView.bottomAnchor.constraint(equalTo: view.bottomAnchor),
            canvasView.leadingAnchor.constraint(equalTo: view.leadingAnchor),
            canvasView.trailingAnchor.constraint(equalTo: view.trailingAnchor)
        ])
        setupPagePanGesture()
    }


    override func viewDidAppear(_ animated: Bool) {
        super.viewDidAppear(animated)
        hasAppeared = true
        applyPendingIfReady()
    }

    override func viewDidLayoutSubviews() {
        super.viewDidLayoutSubviews()
        applyPendingIfReady()

        let size = canvasView.bounds.size
        if size.width > 0, size.height > 0, size != lastLaidOutSize {
            lastLaidOutSize = size
            canvasView.contentSize = size
            canvasView.setContentOffset(.zero, animated: false)
            markSubtreeNeedsDisplay(canvasView)
        }
    }

    func applyToolIfNeeded(_ toolState: ToolState) {
        guard currentToolState != toolState else { return }
        currentToolState = toolState
        canvasView.tool = toolState.makePKTool()
    }

    func loadNoteIfNeeded(noteID: UUID, drawingData: Data) {
        guard currentNoteID != noteID else { return }
        currentNoteID = noteID
        pendingDrawing = (noteID, drawingData)
        applyPendingIfReady()
    }

    private func applyPendingIfReady() {
        guard hasAppeared,
              let pending = pendingDrawing,
              isViewLoaded,
              view.window != nil,
              canvasView.bounds.width > 0,
              canvasView.bounds.height > 0 else {
            return
        }
        pendingDrawing = nil
        applyDrawing(data: pending.data)
    }

    private func applyDrawing(data: Data) {
        isProgrammaticUpdate = true
        let drawing = data.isEmpty ? PKDrawing() : ((try? PKDrawing(data: data)) ?? PKDrawing())
        lastLaidOutSize = canvasView.bounds.size
        canvasView.contentSize = canvasView.bounds.size
        canvasView.setZoomScale(1, animated: false)
        canvasView.setContentOffset(.zero, animated: false)
        canvasView.drawing = drawing
        canvasView.undoManager?.removeAllActions()
        isProgrammaticUpdate = false
        onZoomChange?(1)

        // 表示確定後の次フレームで、内部タイルの再計算を促す
        Task { @MainActor [weak self] in
            await Task.yield()
            self?.forceTileRefresh()
        }
    }

    private func forceTileRefresh() {
        guard isViewLoaded,
              view.window != nil,
              canvasView.bounds.width > 0,
              canvasView.bounds.height > 0 else { return }

        let size = canvasView.bounds.size
        lastLaidOutSize = size

        canvasView.contentSize = size
        canvasView.layoutIfNeeded()

        markSubtreeNeedsDisplay(canvasView)
    }

    func scrollViewDidZoom(_ scrollView: UIScrollView) {
        onZoomChange?(scrollView.zoomScale)
    }

    private func markSubtreeNeedsDisplay(_ target: UIView) {
        target.setNeedsDisplay()
        target.layer.setNeedsDisplay()
        for subview in target.subviews {
            markSubtreeNeedsDisplay(subview)
        }
    }

    func canvasViewDrawingDidChange(_ canvasView: PKCanvasView) {
        guard !isProgrammaticUpdate, pendingDrawing == nil else { return }
        onDrawingChange?(canvasView.drawing.dataRepresentation())
    }
    private func setupPagePanGesture() {
        // Pencil専用なら指1本、それ以外は描画との競合を避けて指2本にする
        let requiredTouches = (canvasView.drawingPolicy == .pencilOnly) ? 1 : 2

        let pagePan = UIPanGestureRecognizer(target: self, action: #selector(handlePagePan(_:)))
        pagePan.minimumNumberOfTouches = requiredTouches
        pagePan.maximumNumberOfTouches = requiredTouches
        pagePan.allowedTouchTypes = [NSNumber(value: UITouch.TouchType.direct.rawValue)]
        pagePan.cancelsTouchesInView = false
        pagePan.delegate = self
        view.addGestureRecognizer(pagePan)
    }

    @objc private func handlePagePan(_ gesture: UIPanGestureRecognizer) {
        switch gesture.state {
        case .began:
            guard canProcessPagePan else { return }
            isTrackingPagePan = true
            notifyPagePan(gesture, phase: .began)
        case .changed:
            guard isTrackingPagePan else { return }
            guard canProcessPagePan else {
                isTrackingPagePan = false
                notifyPagePan(gesture, phase: .cancelled)
                return
            }
            notifyPagePan(gesture, phase: .changed)
        case .ended:
            guard isTrackingPagePan else { return }
            isTrackingPagePan = false
            notifyPagePan(gesture, phase: .ended)
        case .cancelled:
            isTrackingPagePan = false
            notifyPagePan(gesture, phase: .cancelled)
        case .failed:
            isTrackingPagePan = false
            notifyPagePan(gesture, phase: .failed)
        default:
            break
        }
    }

    private var canProcessPagePan: Bool {
        // 拡大中はPencilKitのキャンバス移動を優先する
        isPagePanEnabled && canvasView.zoomScale <= 1.01 && !canvasView.isZooming
    }

    private func notifyPagePan(_ gesture: UIPanGestureRecognizer, phase: PagePanPhase) {
        // 紙面自身が移動するため、画面座標で指の移動量を計測する
        let translation = gesture.translation(in: nil)
        let velocity = gesture.velocity(in: nil)
        onPagePan?(
            PagePanEvent(
                phase: phase,
                translationX: translation.x,
                canvasWidth: view.bounds.width,
                velocityX: velocity.x
            )
        )
    }
}

extension CanvasViewController: UIGestureRecognizerDelegate {
    func gestureRecognizerShouldBegin(_ gestureRecognizer: UIGestureRecognizer) -> Bool {
        guard let pan = gestureRecognizer as? UIPanGestureRecognizer,
              isPagePanEnabled,
              canvasView.zoomScale <= 1.01,
              !canvasView.isZooming else { return false }
        let translation = pan.translation(in: nil)
        return abs(translation.x) > abs(translation.y)
    }

    func gestureRecognizer(
        _ gestureRecognizer: UIGestureRecognizer,
        shouldRecognizeSimultaneouslyWith otherGestureRecognizer: UIGestureRecognizer
    ) -> Bool {
        if otherGestureRecognizer === canvasView.panGestureRecognizer {
            // 等倍時だけページ用パンとスクロールビューのパンを共存させる
            return canvasView.zoomScale <= 1.01 && !canvasView.isZooming
        }
        return otherGestureRecognizer !== canvasView.pinchGestureRecognizer
    }
}