import SwiftUI
import UIKit

// ノート編集画面（タブバー＋キャンバス＋ツールリスト＋ハンバーガーメニュー）
struct NoteEditorView: View {
    @State private var currentPageIndex: Int = 0
    @State private var isSwitchingPage: Bool = false
    @State private var pageAddProgress: CGFloat = 0
    @State private var isShowingPageAddProgress: Bool = false
    @State private var canvasDragOffset: CGFloat = 0
    @State private var didHapticForPageAddThreshold = false
    @State private var canvasWidth: CGFloat = 0
    @State private var pageTransitionToken = 0

    private var safePageIndex: Int {
        guard let note = currentNote, !note.pages.isEmpty else { return 0 }
        return min(max(currentPageIndex, 0), note.pages.count - 1)
    }

    private var currentPage: NotePage? {
        guard let note = currentNote, !note.pages.isEmpty else { return nil }
        return note.pages[safePageIndex]
    }
    let store: NoteStore
    var onBackToHome: () -> Void = {}

    @State private var isMenuOpen: Bool = false
    @State private var selectedTool: DrawingTool = .pen
    @State private var selectedColor: Color = .black
    @State private var toolWidths: [DrawingTool: CGFloat] = [
        .pen: 4,
        .marker: 18,
        .pencil: 3,
        .eraser: 20
    ]
    @State private var eraserMode: EraserMode = .bitmap
    @State private var isPaletteExpanded: Bool = true
    @State private var showToolOptions: Bool = false
    @State private var canvasController = CanvasController()
    @State private var zoomScale: CGFloat = 1

    private var currentNote: Note? {
        guard let selectedID = store.selectedNoteID else { return nil }
        return store.notes.first(where: { $0.id == selectedID })
    }

    private var openNotes: [Note] {
        store.openNoteIDs.compactMap { noteID in
            store.notes.first(where: { $0.id == noteID })
        }
    }

private var defaultWidth: CGFloat {
        selectedTool == .eraser ? 20 : 4
    }

    private var currentToolState: ToolState {
        ToolState(
            tool: selectedTool,
            color: selectedColor,
            width: toolWidths[selectedTool] ?? defaultWidth,
            eraserMode: eraserMode
        )
    }

    private var currentWidthBinding: Binding<CGFloat> {
        Binding(
            get: { toolWidths[selectedTool] ?? defaultWidth },
            set: { toolWidths[selectedTool] = $0 }
        )
    }

    var body: some View {
        ZStack(alignment: .leading) {
            Color(.systemBackground)
                .ignoresSafeArea()

            VStack(spacing: 0) {
                noteTabBar
                Divider()
                canvasArea
            }
            .ignoresSafeArea([.container, .keyboard], edges: .bottom)

            if isMenuOpen {
                Color.black.opacity(0.25)
                    .ignoresSafeArea()
                    .transition(.opacity)
                    .zIndex(1)
                    .onTapGesture {
                        closeMenu()
                    }

                NoteListDrawerView(store: store, onClose: { closeMenu() })
                    .frame(width: 300)
                    .transition(.move(edge: .leading))
                    .zIndex(2)
            }
        }
        .onChange(of: store.selectedNoteID) { _, _ in
            currentPageIndex = 0
            isSwitchingPage = false
            pageTransitionToken += 1
            resetPagePanPreview()
        }
        .onChange(of: store.openNoteIDs) { _, openNoteIDs in
            if openNoteIDs.isEmpty {
                returnToHome()
            }
        }
    }

    private var noteTabBar: some View {
        HStack(spacing: 8) {
            Button(action: returnToHome) {
                Image(systemName: "house")
                    .font(.system(size: 16, weight: .semibold))
                    .frame(width: 40, height: 36)
                    .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .accessibilityLabel("ホームに戻る")

            Divider()
                .frame(height: 24)

            ScrollViewReader { proxy in
                ScrollView(.horizontal) {
                    HStack(spacing: 6) {
                        ForEach(openNotes) { note in
                            noteTab(note)
                                .id(note.id)
                        }
                    }
                    .padding(.horizontal, 4)
                }
                .scrollIndicators(.hidden)
                .onAppear {
                    if let selectedNoteID = store.selectedNoteID {
                        proxy.scrollTo(selectedNoteID, anchor: .center)
                    }
                }
                .onChange(of: store.selectedNoteID) { _, selectedNoteID in
                    if let selectedNoteID {
                        withAnimation(.easeInOut(duration: 0.2)) {
                            proxy.scrollTo(selectedNoteID, anchor: .center)
                        }
                    }
                }
            }

            Button {
                store.addNote()
            } label: {
                Image(systemName: "plus")
                    .font(.system(size: 16, weight: .semibold))
                    .frame(width: 40, height: 36)
                    .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .accessibilityLabel("新しいノートタブ")
        }
        .padding(.horizontal, 8)
        .frame(height: 48)
        .background(Color(.secondarySystemBackground))
    }

    private func noteTab(_ note: Note) -> some View {
        let isSelected = note.id == store.selectedNoteID

        return HStack(spacing: 0) {
            Button {
                store.openNote(id: note.id)
            } label: {
                Text(note.title.isEmpty ? "無題のノート" : note.title)
                    .font(.subheadline.weight(isSelected ? .semibold : .regular))
                    .lineLimit(1)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .padding(.leading, 12)
                    .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .accessibilityLabel(note.title.isEmpty ? "無題のノート" : note.title)

            Button {
                withAnimation(.easeInOut(duration: 0.2)) {
                    store.closeOpenNote(id: note.id)
                }
            } label: {
                Image(systemName: "xmark")
                    .font(.system(size: 11, weight: .semibold))
                    .foregroundStyle(.secondary)
                    .frame(width: 32, height: 36)
                    .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .accessibilityLabel("タブを閉じる")
        }
        .frame(width: 190, height: 36)
        .background(
            isSelected ? Color.accentColor.opacity(0.14) : Color(.systemBackground).opacity(0.55),
            in: RoundedRectangle(cornerRadius: 9, style: .continuous)
        )
        .overlay(
            RoundedRectangle(cornerRadius: 9, style: .continuous)
                .stroke(Color.accentColor.opacity(isSelected ? 0.65 : 0), lineWidth: 1)
        )
    }

    private func returnToHome() {
        showToolOptions = false
        isMenuOpen = false
        onBackToHome()
    }

    @ViewBuilder
    private var canvasArea: some View {
        if let note = currentNote, currentPage != nil {
            GeometryReader { geometry in
                ZStack(alignment: .trailing) {
                    pageStrip(for: note, size: geometry.size)

                    CompactToolListView(
                        selectedTool: $selectedTool,
                        selectedColor: $selectedColor,
                        lineWidth: currentWidthBinding,
                        eraserMode: $eraserMode,
                        isExpanded: $isPaletteExpanded,
                        showOptions: $showToolOptions,
                        onUndo: { canvasController.undo() },
                        onRedo: { canvasController.redo() }
                    )
                    .padding(.trailing, 12)
                }
                .overlay(alignment: .trailing) {
                    if isShowingPageAddProgress {
                        pageAddProgressIndicator
                            .padding(.trailing, 72)
                            .transition(.opacity.combined(with: .move(edge: .trailing)))
                    }
                }
                .overlay(alignment: .bottomLeading) {
                    zoomControls
                        .padding(.leading, 12)
                        .padding(.bottom, 12)
                }
                .overlay(alignment: .bottom) {
                    pageIndicator(for: note)
                        .padding(.bottom, 12)
                }
                .onAppear {
                    canvasWidth = geometry.size.width
                }
                .onChange(of: geometry.size.width) { _, width in
                    canvasWidth = width
                }
            }
        } else {
            ContentUnavailableView {
                Label("ノートがありません", systemImage: "note.text")
            } description: {
                Text("右上のボタンから新しいノートを作成してください")
            } actions: {
                Button("新規ノートを作成", action: store.addNote)
                    .buttonStyle(.borderedProminent)
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
        }
    }

    private func pageStrip(for note: Note, size: CGSize) -> some View {
        let currentIndex = safePageIndex
        let lastPageIndex = note.pages.count - 1

        return ZStack(alignment: .leading) {
            ForEach(visiblePageSlots(in: note)) { slot in
                PageCanvasHost(
                    noteID: note.id,
                    page: slot.page,
                    toolState: currentToolState,
                    isCurrent: slot.index == currentIndex,
                    isPagePanEnabled: !isSwitchingPage,
                    onDrawingChange: { data in
                        store.updateDrawing(for: note.id, pageID: slot.page.id, data: data)
                    },
                    onZoomChange: { scale in
                        if slot.index == safePageIndex {
                            zoomScale = scale
                        }
                    },
                    onPagePan: { event in
                        handlePagePan(event, in: note)
                    },
                    onControllerReady: { controller in
                        if slot.index == safePageIndex {
                            canvasController = controller
                            zoomScale = controller.canvasView?.zoomScale ?? 1
                        }
                    }
                )
                .frame(width: size.width, height: size.height)
                .offset(
                    x: CGFloat(slot.index - currentIndex) * size.width + canvasDragOffset
                )
            }

            if currentIndex == lastPageIndex {
                newPagePreview
                    .frame(width: size.width, height: size.height)
                    .offset(x: size.width + canvasDragOffset)
                    .allowsHitTesting(false)
            }
        }
        .frame(width: size.width, height: size.height, alignment: .leading)
        .clipped()
    }

    private func visiblePageSlots(in note: Note) -> [PageSlot] {
        let lowerBound = max(0, safePageIndex - 1)
        let upperBound = min(note.pages.count - 1, safePageIndex + 1)
        guard lowerBound <= upperBound else { return [] }
        return (lowerBound...upperBound).map { PageSlot(index: $0, page: note.pages[$0]) }
    }

    private var newPagePreview: some View {
        Color(.systemBackground)
            .overlay(alignment: .center) {
                Image(systemName: "plus")
                    .font(.system(size: 30, weight: .light))
                    .foregroundStyle(.secondary.opacity(0.35))
            }
            .overlay(alignment: .leading) {
                Rectangle()
                    .fill(Color.primary.opacity(0.08))
                    .frame(width: 1)
            }
    }

    private var pageAddProgressIndicator: some View {
        let isReady = pageAddProgress >= 1
        let remainingPercent = Int(ceil((1 - pageAddProgress) * 100))

        return HStack(spacing: 10) {
            ZStack {
                Circle()
                    .stroke(Color.secondary.opacity(0.2), lineWidth: 4)
                Circle()
                    .trim(from: 0, to: pageAddProgress)
                    .stroke(
                        isReady ? Color.accentColor : Color.secondary,
                        style: StrokeStyle(lineWidth: 4, lineCap: .round)
                    )
                    .rotationEffect(.degrees(-90))
                Image(systemName: isReady ? "plus.circle.fill" : "plus")
                    .font(.system(size: isReady ? 20 : 16, weight: .semibold))
                    .foregroundStyle(isReady ? Color.accentColor : Color.secondary)
            }
            .frame(width: 36, height: 36)
            .scaleEffect(isReady ? 1.1 : 1)

            VStack(alignment: .leading, spacing: 2) {
                Text(isReady ? "離してページを追加" : "左に引いてページを追加")
                    .font(.subheadline.weight(isReady ? .semibold : .regular))
                if !isReady {
                    Text("あと \(remainingPercent)%")
                        .font(.caption.monospacedDigit())
                        .foregroundStyle(.secondary)
                }
            }
        }
        .foregroundStyle(isReady ? Color.accentColor : Color.primary)
        .padding(.horizontal, 12)
        .padding(.vertical, 8)
        .background(.regularMaterial, in: Capsule())
        .shadow(color: .black.opacity(0.12), radius: 8, x: 0, y: 3)
        .accessibilityElement(children: .combine)
        .accessibilityLabel(
            isReady
                ? "離してページを追加"
                : "左に引いてページを追加、あと\(remainingPercent)%"
        )
        .allowsHitTesting(false)
        .animation(.spring(response: 0.25, dampingFraction: 0.65), value: isReady)
    }

    private func handlePagePan(_ event: PagePanEvent, in note: Note) {
        switch event.phase {
        case .began, .changed:
            updatePagePanPreview(event, in: note)
        case .ended:
            let width = max(0, event.canvasWidth)
            let distance = abs(event.translationX)
            let isLastPage = safePageIndex == note.pages.count - 1
            guard !isSwitchingPage, width > 0 else {
                resetPagePanPreview(velocityX: event.velocityX)
                return
            }

            if event.translationX < 0 {
                if isLastPage {
                    guard distance >= width / 3,
                          let newIndex = store.addPage(to: note.id) else {
                        resetPagePanPreview(velocityX: event.velocityX)
                        return
                    }
                    settleOnPage(
                        newIndex,
                        width: width,
                        velocityX: event.velocityX,
                        showsAddProgress: true
                    )
                } else if distance >= width / 6 || event.velocityX <= -900 {
                    settleOnPage(
                        safePageIndex + 1,
                        width: width,
                        velocityX: event.velocityX
                    )
                } else {
                    resetPagePanPreview(velocityX: event.velocityX)
                }
            } else if event.translationX > 0,
                      safePageIndex > 0,
                      (distance >= width / 6 || event.velocityX >= 900) {
                settleOnPage(
                    safePageIndex - 1,
                    width: width,
                    velocityX: event.velocityX
                )
            } else {
                resetPagePanPreview(velocityX: event.velocityX)
            }
        case .cancelled, .failed:
            resetPagePanPreview(velocityX: event.velocityX)
        }
    }

    private func updatePagePanPreview(_ event: PagePanEvent, in note: Note) {
        guard !isSwitchingPage else {
            resetPagePanPreview()
            return
        }

        let width = max(0, event.canvasWidth)
        let isAddDrag = safePageIndex == note.pages.count - 1 && event.translationX < 0
        let threshold = width / 3
        let pullDistance = max(0, -event.translationX)
        let progress = threshold > 0 ? min(max(pullDistance / threshold, 0), 1) : 0

        isShowingPageAddProgress = isAddDrag
        pageAddProgress = isAddDrag ? progress : 0

        let hasNeighbor = event.translationX < 0
            ? safePageIndex < note.pages.count - 1 || isAddDrag
            : safePageIndex > 0
        if hasNeighbor {
            canvasDragOffset = event.translationX
        } else {
            // 先頭ページの外側だけ、ドラッグ量に抵抗をつける
            let maximumOffset = min(max(24, width * 0.08), 48)
            let resistance = event.translationX * 0.18
            let direction: CGFloat = resistance < 0 ? -1 : 1
            canvasDragOffset = direction * min(abs(resistance), maximumOffset)
        }

        if isAddDrag, progress >= 1, !didHapticForPageAddThreshold {
            didHapticForPageAddThreshold = true
            UIImpactFeedbackGenerator(style: .light).impactOccurred()
        }
    }

    private func resetPagePanPreview(velocityX: CGFloat = 0) {
        let initialVelocity = normalizedSpringVelocity(
            velocityX,
            distance: abs(canvasDragOffset)
        )
        let animation = Animation.interpolatingSpring(
            mass: 1,
            stiffness: 300,
            damping: 32,
            initialVelocity: initialVelocity
        )
        withAnimation(animation) {
            pageAddProgress = 0
            isShowingPageAddProgress = false
            canvasDragOffset = 0
        }
        didHapticForPageAddThreshold = false
    }

    private func settleOnPage(
        _ targetIndex: Int,
        width: CGFloat,
        velocityX: CGFloat,
        showsAddProgress: Bool = false
    ) {
        guard !isSwitchingPage, width > 0 else {
            resetPagePanPreview(velocityX: velocityX)
            return
        }

        isSwitchingPage = true
        showToolOptions = false
        pageTransitionToken += 1
        let transitionToken = pageTransitionToken
        let targetOffset = CGFloat(safePageIndex - targetIndex) * width
        let initialVelocity = normalizedSpringVelocity(
            velocityX,
            distance: abs(targetOffset - canvasDragOffset)
        )
        let animation = Animation.interpolatingSpring(
            mass: 1,
            stiffness: 300,
            damping: 32,
            initialVelocity: initialVelocity
        )
        if showsAddProgress {
            pageAddProgress = 1
            isShowingPageAddProgress = true
        }

        withAnimation(animation, completionCriteria: .removed) {
            canvasDragOffset = targetOffset
        } completion: {
            guard pageTransitionToken == transitionToken else { return }
            var transaction = Transaction()
            transaction.disablesAnimations = true
            withTransaction(transaction) {
                currentPageIndex = targetIndex
                canvasDragOffset = 0
                pageAddProgress = 0
                isShowingPageAddProgress = false
                isSwitchingPage = false
                didHapticForPageAddThreshold = false
            }
        }
    }

    private func normalizedSpringVelocity(_ velocityX: CGFloat, distance: CGFloat) -> CGFloat {
        guard distance > 0 else { return 0 }
        // SwiftUI の初速はアニメーション距離に対する比率なので正規化する
        return min(max(velocityX / distance, -3), 3)
    }

    private var zoomControls: some View {
        HStack(spacing: 4) {
            Button {
                canvasController.setZoomScale(zoomScale / 1.25)
            } label: {
                Image(systemName: "minus.magnifyingglass")
                    .frame(width: 28, height: 28)
            }
            .buttonStyle(.plain)
            .disabled(zoomScale <= 1)
            .accessibilityLabel("縮小")

            Button {
                canvasController.resetZoom()
            } label: {
                Text("\(Int(round(zoomScale * 100)))%")
                    .font(.caption.monospacedDigit().weight(.medium))
                    .frame(minWidth: 44, minHeight: 28)
            }
            .buttonStyle(.plain)
            .accessibilityLabel("ズームを100%に戻す")

            Button {
                canvasController.setZoomScale(zoomScale * 1.25)
            } label: {
                Image(systemName: "plus.magnifyingglass")
                    .frame(width: 28, height: 28)
            }
            .buttonStyle(.plain)
            .disabled(zoomScale >= 4)
            .accessibilityLabel("拡大")
        }
        .padding(.horizontal, 6)
        .padding(.vertical, 4)
        .background(.regularMaterial, in: Capsule())
        .overlay(
            Capsule()
                .stroke(Color.primary.opacity(0.08), lineWidth: 1)
        )
        .shadow(color: .black.opacity(0.08), radius: 6, x: 0, y: 2)
    }

    private func closeMenu() {
        withAnimation(.easeInOut(duration: 0.25)) {
            isMenuOpen = false
        }
    }

    private func pageIndicator(for note: Note) -> some View {
        let index = safePageIndex
        let total = note.pages.count
        let isFirstPage = index == 0
        let isLastPage = index >= total - 1

        return HStack(spacing: 12) {
            Button {
                goToPreviousPage()
            } label: {
                Image(systemName: "chevron.left")
                    .font(.caption.weight(.semibold))
                    .frame(width: 28, height: 28)
                    .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .disabled(isFirstPage)
            .opacity(isFirstPage ? 0.35 : 1)
            .accessibilityLabel("前のページ")

            Text("\(index + 1) / \(total)")
                .font(.caption.monospacedDigit().weight(.medium))
                .foregroundStyle(.primary)

            Button {
                goToNextOrAddPage(in: note)
            } label: {
                Image(systemName: isLastPage ? "plus" : "chevron.right")
                    .font(.caption.weight(.semibold))
                    .frame(width: 28, height: 28)
                    .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .accessibilityLabel(isLastPage ? "ページを追加" : "次のページ")
        }
        .padding(.horizontal, 10)
        .padding(.vertical, 4)
        .background(.regularMaterial, in: Capsule())
        .overlay(
            Capsule()
                .stroke(Color.primary.opacity(0.08), lineWidth: 1)
        )
        .shadow(color: .black.opacity(0.08), radius: 6, x: 0, y: 2)
    }

    private func goToNextOrAddPage(in note: Note) {
        guard !isSwitchingPage, canvasWidth > 0 else { return }
        let nextIndex = safePageIndex + 1
        if nextIndex < note.pages.count {
            settleOnPage(nextIndex, width: canvasWidth, velocityX: 0)
        } else if let newIndex = store.addPage(to: note.id) {
            settleOnPage(newIndex, width: canvasWidth, velocityX: 0)
        }
    }

    private func goToPreviousPage() {
        guard !isSwitchingPage, canvasWidth > 0 else { return }
        let index = safePageIndex
        guard index > 0 else { return }
        settleOnPage(index - 1, width: canvasWidth, velocityX: 0)
    }
}

private struct PageSlot: Identifiable {
    let index: Int
    let page: NotePage

    var id: UUID { page.id }
}

private struct PageCanvasHost: View {
    let page: NotePage
    let toolState: ToolState
    let isCurrent: Bool
    let isPagePanEnabled: Bool
    let onDrawingChange: (Data) -> Void
    let onZoomChange: (CGFloat) -> Void
    let onPagePan: (PagePanEvent) -> Void
    let onControllerReady: (CanvasController) -> Void

    @State private var controller = CanvasController()

    var body: some View {
        CanvasView(
            noteID: page.id,
            drawingData: page.drawingData,
            toolState: toolState,
            controller: controller,
            onDrawingChange: onDrawingChange,
            onZoomChange: { scale in
                if isCurrent {
                    onZoomChange(scale)
                }
            },
            isPagePanEnabled: isCurrent && isPagePanEnabled,
            onPagePan: { event in
                if isCurrent {
                    onPagePan(event)
                }
            }
        )
        .allowsHitTesting(isCurrent && isPagePanEnabled)
        .onAppear {
            if isCurrent {
                onControllerReady(controller)
            }
        }
        .onChange(of: isCurrent) { _, active in
            if active {
                onControllerReady(controller)
            }
        }
    }
}