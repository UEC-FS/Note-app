import UIKit
import PencilKit

// 表示完了後に drawing を読み込み、内部タイルを安定表示するコントローラー
final class CanvasViewController: UIViewController, PKCanvasViewDelegate {
    let canvasView = PKCanvasView()
    var onDrawingChange: ((Data) -> Void)?
    var onSwipeLeft: (() -> Void)?
    var onSwipeRight: (() -> Void)?

    private(set) var currentNoteID: UUID?
    private var currentToolState: ToolState?
    private var pendingDrawing: (noteID: UUID, data: Data)?
    private var isProgrammaticUpdate = false
    private var hasAppeared = false
    private var lastLaidOutSize: CGSize = .zero

    override func viewDidLoad() {
        super.viewDidLoad()
        view.backgroundColor = .systemBackground

        canvasView.translatesAutoresizingMaskIntoConstraints = false
        canvasView.drawingPolicy = .pencilOnly
        setupPageSwipeGestures()
        canvasView.backgroundColor = .systemBackground
        canvasView.delegate = self
        canvasView.contentInsetAdjustmentBehavior = .never
        canvasView.contentInset = .zero
        canvasView.contentOffset = .zero
        // スクロール自体は contentSize == bounds.size と bounces = false で抑えつつ
        // PKCanvasView 本来のタイル更新処理を有効にしておく
        canvasView.isScrollEnabled = true
        canvasView.bounces = false
        canvasView.alwaysBounceVertical = false
        canvasView.alwaysBounceHorizontal = false
        canvasView.showsVerticalScrollIndicator = false
        canvasView.showsHorizontalScrollIndicator = false
        canvasView.minimumZoomScale = 1
        canvasView.maximumZoomScale = 1

        view.addSubview(canvasView)
        NSLayoutConstraint.activate([
            canvasView.topAnchor.constraint(equalTo: view.topAnchor),
            canvasView.bottomAnchor.constraint(equalTo: view.bottomAnchor),
            canvasView.leadingAnchor.constraint(equalTo: view.leadingAnchor),
            canvasView.trailingAnchor.constraint(equalTo: view.trailingAnchor)
        ])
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
        canvasView.setContentOffset(.zero, animated: false)
        canvasView.drawing = drawing
        canvasView.undoManager?.removeAllActions()
        isProgrammaticUpdate = false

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

        // 肉眼で見えないズーム往復（1.0 → 1.001 → 1.0）でタイル描画を強制更新する
        UIView.performWithoutAnimation {
            canvasView.maximumZoomScale = 1.001
            canvasView.setZoomScale(1.001, animated: false)
            canvasView.layoutIfNeeded()
            canvasView.setZoomScale(1.0, animated: false)
            canvasView.maximumZoomScale = 1.0
            canvasView.contentSize = size
            canvasView.setContentOffset(.zero, animated: false)
        }

        markSubtreeNeedsDisplay(canvasView)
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
    private func setupPageSwipeGestures() {
        // Apple Pencil専用(.pencilOnly)なら指1本スワイプ、
        // 指でも描ける設定(.anyInput)のままなら描画と干渉しないよう指2本スワイプにする
        let requiredTouches = (canvasView.drawingPolicy == .pencilOnly) ? 1 : 2

        let swipeLeft = UISwipeGestureRecognizer(target: self, action: #selector(handlePageSwipe(_:)))
        swipeLeft.direction = .left
        swipeLeft.numberOfTouchesRequired = requiredTouches
        swipeLeft.allowedTouchTypes = [NSNumber(value: UITouch.TouchType.direct.rawValue)]
        swipeLeft.cancelsTouchesInView = false
        swipeLeft.delegate = self

        let swipeRight = UISwipeGestureRecognizer(target: self, action: #selector(handlePageSwipe(_:)))
        swipeRight.direction = .right
        swipeRight.numberOfTouchesRequired = requiredTouches
        swipeRight.allowedTouchTypes = [NSNumber(value: UITouch.TouchType.direct.rawValue)]
        swipeRight.cancelsTouchesInView = false
        swipeRight.delegate = self

        view.addGestureRecognizer(swipeLeft)
        view.addGestureRecognizer(swipeRight)
    }

    @objc private func handlePageSwipe(_ gesture: UISwipeGestureRecognizer) {
        guard gesture.state == .ended else { return }
        switch gesture.direction {
        case .left:
            onSwipeLeft?()
        case .right:
            onSwipeRight?()
        default:
            break
        }
    }
}

extension CanvasViewController: UIGestureRecognizerDelegate {
    func gestureRecognizer(
        _ gestureRecognizer: UIGestureRecognizer,
        shouldRecognizeSimultaneouslyWith otherGestureRecognizer: UIGestureRecognizer
    ) -> Bool {
        !(otherGestureRecognizer is UISwipeGestureRecognizer)
    }
}